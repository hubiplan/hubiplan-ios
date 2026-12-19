import HubiplanKern
import SwiftUI

/// Zeitraum eines Dienstes: Tag und Uhrzeiten; über Mitternacht mit beiden Tagen.
func zeitraum(_ from: String, _ to: String) -> String {
    guard let start = Zeit.parse(from) else { return from }
    let locale = Texte.locale
    let day = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().locale(locale)
    let time = Date.FormatStyle.dateTime.hour().minute().locale(locale)
    let first = start.formatted(day) + ", " + start.formatted(time)
    guard let end = Zeit.parse(to), end > start else { return first }
    if Calendar.current.isDate(start, inSameDayAs: end) { return first + "–" + end.formatted(time) }
    return first + " – " + end.formatted(day) + ", " + end.formatted(time)
}

/// Reiter „Aufgaben“: freigegebene Aufgaben und Helferdienste des Mitgliederbereichs.
struct AufgabenView: View {
    @EnvironmentObject private var model: AppModel
    @State private var helpers: Bool
    @State private var done = false
    /// Geöffnete Aufgabe; auf dem iPad steht sie rechts neben der Liste
    @State private var path: [Int] = []

    /// `helfer`: gleich die Helferdienste zeigen (aus „Ich“)
    init(helfer: Bool = false) {
        _helpers = State(initialValue: helfer || Demo.section == "helfer")
    }

    private var both: Bool { model.access?.hasTodos == true && model.access?.hasHelpers == true }
    private var showHelpers: Bool {
        guard let access = model.access else { return false }
        return access.hasHelpers && (helpers || !access.hasTodos)
    }

    var body: some View {
        ListeDetail(path: $path, leer: tr("Aufgabe auswählen")) { auswahl in
            HubiListe(selection: auswahl) {
                if let message = model.error {
                    Section {
                        MeldungText(message, .fehler)
                        Button(tr("Erneut versuchen")) { Task { await model.refreshTasks() } }
                    }
                }
                if let notice = model.taskNotice {
                    Section { MeldungText(notice, .gut) }
                }
                if both {
                    Picker(tr("Aufgaben"), selection: $helpers) {
                        Text(tr("Aufgaben")).tag(false)
                        Text(tr("Helferdienste")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                if let access = model.access, !access.hasTodos, !access.hasHelpers {
                    Text(tr("{club} nutzt keine Aufgaben.", ["club": access.clubDisplayName.isEmpty ? access.clubName : access.clubDisplayName]))
                        .foregroundStyle(.secondary)
                } else if showHelpers {
                    HelferListe()
                } else {
                    aufgaben
                }
            }
            .navigationTitle(showHelpers ? tr("Helferdienste") : tr("Aufgaben"))
            .zugangsWahl()
            .refreshable { await model.refreshTasks() }
            .lesebreite()
            .task { await model.refreshTasks() }
            .onDisappear { model.taskNotice = nil }
        } detail: { id in
            AufgabeView(id: id)
        }
    }

    @ViewBuilder private var aufgaben: some View {
        let shown = model.todos.filter { $0.done == done }
        Section {
            Picker(tr("Offen"), selection: $done) {
                Text(tr("Offen")).tag(false)
                Text(tr("Erledigt")).tag(true)
            }
            .pickerStyle(.segmented)
            if shown.isEmpty && !model.loading {
                Leerzustand(symbol: .aufgaben, text: tr("Keine Aufgaben in dieser Ansicht."))
            }
            ForEach(shown) { todo in
                NavigationLink(value: todo.id) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(todo.title).font(.hubi(.headline))
                        Text(todo.dueText).font(.hubi(.footnote)).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        } footer: {
            Text(tr("Für dich freigegebene Aufgaben und offene Angebote deines Vereins oder deiner Gruppe."))
        }
    }
}

/// Eine Aufgabe: übernehmen, freigeben, erledigen. Anhänge öffnet der Browser.
struct AufgabeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    let id: Int

    var body: some View {
        HubiListe {
            if let todo = model.todos.first(where: { $0.id == id }) {
                if let message = model.error {
                    Section { MeldungText(message, .fehler) }
                }
                if let notice = model.taskNotice {
                    Section { MeldungText(notice, .gut) }
                }
                Section {
                    Text(todo.title).font(.hubi(.title3).bold())
                    Text((todo.done ? tr("Erledigt") : tr("Offen")) + " · " + todo.dueText).foregroundStyle(.secondary)
                    if !todo.description.isEmpty { Text(todo.description) }
                    if todo.claimed {
                        Text(todo.claimedByMe ? tr("Von dir übernommen") : tr("Bereits übernommen")).foregroundStyle(.secondary)
                    }
                }
                Section {
                    if todo.canClaim {
                        Button(tr("Aufgabe übernehmen")) { Task { await model.change(todo, action: "claim") } }
                    }
                    if todo.claimedByMe && !todo.done {
                        Button(tr("Übernahme freigeben")) { Task { await model.change(todo, action: "release") } }
                    }
                    if todo.canComplete {
                        Button(todo.done ? tr("Wieder öffnen") : tr("Erledigen")) { Task { await model.change(todo, action: "status") } }
                    }
                }
                .disabled(model.loading)
                if !todo.attachments.isEmpty {
                    Section(tr("Anhänge")) {
                        ForEach(todo.attachments) { file in Text(file.name) }
                        if let access = model.access, let server = model.account?.server,
                           let url = URL(string: "\(server)/mein-bereich/aufgaben?zugang=\(access.id)&aufgabe=\(todo.id)") {
                            Button(tr("Mit Anhängen im Browser öffnen")) { openURL(url) }
                        }
                    }
                }
            } else {
                Text(tr("Die Aufgabe ist nicht mehr verfügbar oder nicht freigegeben.")).foregroundStyle(.secondary)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Helferdienste: eigene Dienste mit Absage bis zur Frist, Pläne mit freien Schichten zum Eintragen.
struct HelferListe: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    @State private var cancel: MyShift?
    /// Eintragen ohne spätere Selbstabsage: vorher nachfragen (wie Android AND-22)
    @State private var confirmSignup: (duty: HelperDuty, shift: HelperShift)?

    var body: some View {
        let data = model.helpers
        Section(tr("Meine Dienste")) {
            if data?.mine.isEmpty ?? true {
                Text(tr("Du hast noch keine Dienste.")).foregroundStyle(.secondary)
            }
            ForEach(data?.mine ?? []) { shift in
                VStack(alignment: .leading, spacing: 4) {
                    Text(shift.title).font(.hubi(.headline))
                    Text(zeitraum(shift.startsAt, shift.endsAt)).font(.hubi(.subheadline))
                    if !shift.location.isEmpty { Text(shift.location).font(.hubi(.subheadline)).foregroundStyle(.secondary) }
                    if data?.canCancel(shift.id) == true {
                        Button(tr("Dienst absagen"), role: .destructive) { cancel = shift }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(tr("Dienst absagen: {title}", ["title": shift.title]))
                            .disabled(model.loading)
                    } else {
                        Text(tr("Absage nur über die Verwaltung")).font(.hubi(.footnote)).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .alert(
            tr("Verbindlich eintragen?"),
            isPresented: Binding(get: { confirmSignup != nil }, set: { if !$0 { confirmSignup = nil } })
        ) {
            Button(tr("Mich eintragen")) {
                if let shift = confirmSignup?.shift { Task { await model.signup(shift) } }
                confirmSignup = nil
            }
            Button(tr("Abbrechen"), role: .cancel) { confirmSignup = nil }
        } message: {
            if let pick = confirmSignup {
                Text(tr(
                    "Für {dienst}, {zeit} eintragen? Absagen geht danach nur über die Verwaltung.",
                    ["dienst": pick.duty.name, "zeit": zeitraum(pick.shift.startsAt, pick.shift.endsAt)]
                ))
            }
        }
        .confirmationDialog(
            tr("Dienst absagen"),
            isPresented: Binding(get: { cancel != nil }, set: { if !$0 { cancel = nil } }),
            titleVisibility: .visible
        ) {
            Button(tr("Dienst absagen"), role: .destructive) {
                if let shift = cancel { Task { await model.cancelShift(shift) } }
                cancel = nil
            }
            Button(tr("Abbrechen"), role: .cancel) { cancel = nil }
        } message: {
            Text(cancel.map { $0.title + "\n" + zeitraum($0.startsAt, $0.endsAt) } ?? "")
        }
        if data?.openPlans.isEmpty ?? true {
            Section(tr("Dienstpläne")) {
                Text(tr("Zurzeit gibt es keine offenen Dienstpläne.")).foregroundStyle(.secondary)
            }
        }
        ForEach(data?.openPlans ?? []) { plan in
            Section {
                if !plan.info.isEmpty { Text(plan.info).font(.hubi(.footnote)).foregroundStyle(.secondary) }
                if !plan.note.isEmpty { Text(plan.note) }
                if plan.signup != "self" {
                    Text(tr("In diesen Plan trägt nur die Verwaltung ein.")).font(.hubi(.footnote)).foregroundStyle(.secondary)
                }
                if let most = plan.maxShifts, most > 0 {
                    Text(tr("Höchstens {n} Schichten je Person.", ["n": most])).font(.hubi(.footnote)).foregroundStyle(.secondary)
                }
                ForEach(plan.duties.filter { !$0.open.isEmpty }) { duty in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(duty.line).font(.hubi(.headline))
                        if !duty.description.isEmpty { Text(duty.description).font(.hubi(.footnote)).foregroundStyle(.secondary) }
                        ForEach(duty.open) { shift in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(zeitraum(shift.startsAt, shift.endsAt)).font(.hubi(.subheadline))
                                Text(shift.freeLabel).font(.hubi(.footnote)).foregroundStyle(.secondary)
                                if !shift.note.isEmpty { Text(shift.note).font(.hubi(.footnote)).foregroundStyle(.secondary) }
                                if !shift.names.isEmpty {
                                    Text(shift.names.joined(separator: ", ")).font(.hubi(.footnote)).foregroundStyle(.secondary)
                                }
                                if shift.mine != nil {
                                    ZustandText(tr("Du bist eingetragen."), .gut).font(.hubi(.footnote).weight(.semibold))
                                } else if plan.canSignup(shift) {
                                    Button(tr("Mich eintragen")) {
                                        if plan.cancellableAfterSignup(shift) {
                                            Task { await model.signup(shift) }
                                        } else {
                                            confirmSignup = (duty, shift)
                                        }
                                    }
                                        .buttonStyle(.hauptknopf)
                                        .accessibilityLabel(tr("Mich eintragen: {title}", ["title": duty.line + ", " + zeitraum(shift.startsAt, shift.endsAt)]))
                                        .disabled(model.loading)
                                        .padding(.top, 2)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text(plan.title)
            }
        }
        if let access = model.access, let server = model.account?.server,
           let url = URL(string: "\(server)/mein-bereich/helferdienste?zugang=\(access.id)") {
            Section {
                Button(tr("Im Browser öffnen")) { openURL(url) }
            }
        }
    }
}
