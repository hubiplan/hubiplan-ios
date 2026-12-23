import HubiplanKern
import SwiftUI

// „Meine Leitung“ wie in der Android-App (`LeitungAnsicht.kt`): Trainings, Kurse, Mannschaften und
// Dienste, die das Konto leitet. Die Zuordnung ist das Recht, eine Rolle in der Verwaltung braucht es
// nicht. Mitarbeitende ohne Mitgliedschaft sehen das unter „Start“, alle anderen unter „Mein Konto“.

struct LeitungView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HubiListe { LeitungAbschnitte() }
            .navigationTitle(tr("Meine Leitung"))
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await model.refresh() }
    }
}

/// Je Verein ein Abschnitt mit den Bereichen, die das Konto dort leitet.
struct LeitungAbschnitte: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ForEach(model.leading, id: \.key) { leitung in
            Section {
                if leitung.bereiche.isEmpty {
                    Text(tr("Du leitest gerade kein Training, keinen Kurs und keine Mannschaft. Das trägt der Verein ein."))
                        .foregroundStyle(.secondary)
                }
                ForEach(leitung.bereiche, id: \.self) { bereich in
                    NavigationLink {
                        ziel(bereich, leitung)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bereich.titel)
                                Text(bereich.hinweis).font(.hubi(.footnote)).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(uiImage: SymbolZeichner.bild(bereich.symbol))
                        }
                    }
                }
            } header: {
                Text(leitung.title)
            }
        }
    }

    @ViewBuilder
    private func ziel(_ bereich: LeitungBereich, _ leitung: LeadingEntry) -> some View {
        switch bereich {
        case .training: TrainingLeitenView(leitung: leitung)
        case .kurse: KurseLeitenView(leitung: leitung)
        case .mannschaften: MannschaftenView(leitung: leitung)
        case .dienste: LeitungDiensteView(leitung: leitung)
        }
    }
}

private struct KurseLeitenView: View {
    @EnvironmentObject private var model: AppModel
    let leitung: LeadingEntry
    @State private var courses: [LedCourseRow]?
    @State private var error: String?

    var body: some View {
        HubiListe {
            if let error { Section { MeldungText(error, .fehler) } }
            if let courses {
                Section {
                    if courses.isEmpty { Text(tr("Du leitest gerade keinen Kurs.")).foregroundStyle(.secondary) }
                    ForEach(courses) { kurs in
                        NavigationLink {
                            KursAnwesenheitView(leitung: leitung, event: kurs.event)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(kurs.title).font(.hubi(.headline))
                                Text(kurs.line).font(.hubi(.footnote)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else if error == nil {
                Laedt()
            }
        }
        .navigationTitle(tr("Kurse"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        switch await model.leitungCall(leitung, { api, base in try await api.ledCourses(base: base) }) {
        case let .success(fresh)?:
            courses = fresh.courses
            error = nil
        case let .failure(failure)?:
            error = failure.text
        case nil:
            break
        }
    }
}

/// Anwesenheit eines Kurses: Kurstag wählen, Teilnehmende abhaken.
private struct KursAnwesenheitView: View {
    @EnvironmentObject private var model: AppModel
    let leitung: LeadingEntry
    let event: Int
    @State private var course: LedCourse?
    @State private var day = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        HubiListe {
            if let error { Section { MeldungText(error, .fehler) } }
            if let k = course {
                if k.days.isEmpty {
                    Text(tr("Der Kurs hat keine Kurstage.")).foregroundStyle(.secondary)
                } else {
                    inhalt(k)
                }
            } else if error == nil {
                Laedt()
            }
        }
        .navigationTitle(course?.title ?? tr("Kurse"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func inhalt(_ k: LedCourse) -> some View {
        Section {
            Picker(tr("Kurstag"), selection: $day) {
                ForEach(k.days, id: \.self) { Text(Zeit.plainDate($0)).tag($0) }
            }
            .disabled(busy)
        } footer: {
            if k.isFuture(day) { Text(tr("Anwesenheit gibt es erst am Kurstag.")) }
        }
        Section {
            if k.participants.isEmpty { Text(tr("Noch keine Teilnehmenden.")).foregroundStyle(.secondary) }
            ForEach(k.participants) { p in
                Toggle(isOn: Binding(
                    get: { p.attended.contains(day) },
                    set: { on in save(k.presentOn(day, id: p.id, present: on)) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name)
                        Text(tr("{n} von {total} Kurstagen", ["n": p.count, "total": k.days.count]))
                            .font(.hubi(.footnote)).foregroundStyle(.secondary)
                    }
                }
                .disabled(busy || !k.canEdit || k.isFuture(day))
            }
        }
    }

    private func load() async {
        let event = self.event
        take(await model.leitungCall(leitung) { api, base in try await api.ledCourse(base: base, event: event) })
    }

    private func save(_ present: [Int]) {
        guard !busy else { return }
        busy = true
        let event = self.event
        let day = self.day
        Task {
            take(await model.leitungCall(leitung) { api, base in
                try await api.setCourseDay(base: base, event: event, day: day, present: present)
            })
            busy = false
        }
    }

    private func take(_ result: Result<LedCourse, ApiError>?) {
        switch result {
        case let .success(fresh)?:
            course = fresh
            if !fresh.days.contains(day) { day = fresh.startDay }
            error = nil
        case let .failure(failure)?:
            error = failure.text
        case nil:
            break
        }
    }
}

private struct LeitungDiensteView: View {
    @EnvironmentObject private var model: AppModel
    let leitung: LeadingEntry
    @State private var duties: [MyShift]?
    @State private var error: String?

    var body: some View {
        HubiListe {
            if let error { Section { MeldungText(error, .fehler) } }
            if let duties {
                Section {
                    if duties.isEmpty { Text(tr("Du bist gerade für keinen Dienst eingeteilt.")).foregroundStyle(.secondary) }
                    ForEach(duties) { d in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(d.duty).font(.hubi(.headline))
                            Text(terminZeit(d.startsAt, d.endsAt, allDay: false)).font(.hubi(.subheadline))
                            let line = [d.location, d.plan].filter { !$0.isEmpty }.joined(separator: " · ")
                            if !line.isEmpty { Text(line).font(.hubi(.footnote)).foregroundStyle(.secondary) }
                        }
                    }
                }
            } else if error == nil {
                Laedt()
            }
        }
        .navigationTitle(tr("Meine Dienste"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        switch await model.leitungCall(leitung, { api, base in try await api.ledDuties(base: base) }) {
        case let .success(fresh)?:
            duties = fresh.mine
            error = nil
        case let .failure(failure)?:
            error = failure.text
        case nil:
            break
        }
    }
}
