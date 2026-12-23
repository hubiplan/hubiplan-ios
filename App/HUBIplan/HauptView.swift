import HubiplanKern
import SwiftUI

struct HauptView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var phase
    /// „Mein Konto“ liegt im Reiter „Ich“ (das iPhone zeigt höchstens fünf Reiter)
    /// Vorführmodus: Noten und Aufgaben öffnet der Reiter „Verein“, die Verwaltung der Reiter „Ich“
    @State private var tab = Demo.active ? (Demo.tab == "konto" ? "ausweis" : Vereinsreiter.leistenReiter(Demo.tab)) : "start"
    /// Zuletzt gewählter Reiter, übersteht das Beenden durch das System (UX-Audit 16.11., IOS-25)
    @SceneStorage("gewaehlterReiter") private var savedTab = ""

    /// Dieselben fünf Reiter für alle (Richtung „Heute und Verein“)
    private var availableTabs: [String] { Zustand.festeReiter }
    @State private var exportURL: URL?
    /// Nur Verwaltung: gewählte Einheit, nach ihr richten sich die Reiter
    @State private var verwaltungEinheit: String?

    private var verwaltungReiter: [VerwaltungReiter] { model.verwaltungReiter(einheit: verwaltungEinheit) }

    /// Leiste der Verwaltung: bei Konten nur mit Verwaltung immer, sonst im gewählten Arbeitsbereich
    private var verwaltungModus: Bool {
        VerwaltungReiter.modus(
            nurVerwaltung: model.nurVerwaltung,
            gewaehlt: model.arbeitsbereichVerwaltung,
            verwaltet: !(model.adminOverview?.allUnits.isEmpty ?? true)
        )
    }

    /// Arbeitsbereich Verwaltung: nicht auf einem Reiter bleiben, den es (in dieser Einheit) nicht gibt
    private func reiterPruefen() {
        if let neu = Reiterfuehrung.verwaltungKorrektur(tab: tab, nurVerwaltung: verwaltungModus, reiter: verwaltungReiter.map(\.key)) {
            tab = neu
        }
    }

    /// Eigene Teile, damit der Übersetzer `body` in vertretbarer Zeit prüfen kann
    @ViewBuilder private var alteVorgaengeKnoepfe: some View {
        // Nur Vorgänge eines verbundenen Kontos, und erst nach Face ID oder Gerätecode (SEC-02)
        if model.staleExportable {
            Button(tr("Exportieren")) { exportNachEntsperren() }
        }
        Button(tr("Jetzt löschen"), role: .destructive) { model.deleteStaleQuarantine() }
        Button(tr("Später"), role: .cancel) { model.staleQuarantine = 0 }
    }

    private func exportNachEntsperren() {
        Task { @MainActor in
            let frei: Bool = await model.unlockForExport()
            if frei { exportURL = model.exportStaleQuarantine() }
        }
    }

    private func phaseGewechselt(_ now: ScenePhase) {
        model.sceneChanged(active: now == .active, background: now == .background)
        // Entschlüsselte Exportdatei nicht im Hintergrund liegen lassen (IOS-M02)
        if now == .background, exportURL != nil {
            exportURL = nil
            AppModel.clearExports()
        }
    }

    var body: some View {
        TabView(selection: $tab) {
            if verwaltungModus {
                // Arbeitsbereich Verwaltung: Zu tun, bis zu drei Reiter der Verwaltung, dann Ich
                // (Konto ohne Mitgliederbereich) oder „Mitglied“ zurück in den Mitgliederbereich
                ForEach(verwaltungReiter) { reiter in
                    NavigationStack { VerwaltungView(reiter: reiter, einheit: $verwaltungEinheit) }
                        .tabItem {
                            Label {
                                Text(reiter.titel)
                            } icon: {
                                Image(uiImage: SymbolZeichner.bild(reiter.symbol))
                            }
                        }
                        .tag("v:\(reiter.key)")
                }
                if model.nurVerwaltung {
                    NavigationStack { KontoView() }
                        .tabItem { Reiter.marke("ausweis") }
                        .tag("v:\(VerwaltungReiter.ich)")
                } else {
                    Color.clear
                        .tabItem {
                            Label {
                                Text(tr("Mitglied"))
                            } icon: {
                                Image(uiImage: SymbolZeichner.bild(.start))
                            }
                        }
                        .tag("v:\(VerwaltungReiter.mitglied)")
                }
            } else {
            // Reiter wie in der Android-App: Start, Termine, Neues, Verein, Ich, für alle gleich
            StartView(tab: $tab)
                .tabItem { Reiter.marke("start") }
                .tag("start")
            if model.ohneInhalt {
                // Für dieses Konto gibt es nichts: keine Reiter, die ins Leere führen (wie Android)
                NavigationStack { KontoView() }
                    .tabItem { Reiter.marke("ausweis") }
                    .tag("konto")
            } else {
            TermineView()
                .tabItem { Reiter.marke("termine") }
                .tag("termine")
            MitteilungenView()
                .tabItem { Reiter.marke("mitteilungen") }
                // Zahl der ungelesenen Mitteilungen (IOS-22, wie Android AND-15)
                .badge(model.unreadCirculars.count)
                .tag("mitteilungen")
            VereinView()
                .tabItem { Reiter.marke("verein") }
                .tag("verein")
            AusweisView()
                .tabItem { Reiter.marke("ausweis") }
                .tag("ausweis")
            }
            }
        }
        .onChange(of: model.nurVerwaltung) { _, _ in reiterPruefen() }
        // In den Arbeitsbereich Verwaltung und zurück
        .onChange(of: model.arbeitsbereichVerwaltung) { _, an in
            // Bereich merken: dort weiter, wo die Verwaltung zuletzt war
            tab = an ? "v:\(model.gemerkterReiter(einheit: verwaltungEinheit))" : "start"
            reiterPruefen()
        }
        .onChange(of: model.ohneInhalt) { _, leer in
            if let neu = Reiterfuehrung.leerKorrektur(tab: tab, leer: leer) { tab = neu }
        }
        .onChange(of: verwaltungReiter.map(\.key)) { _, _ in reiterPruefen() }
        .task {
            model.checkStaleQuarantine()
            await model.refresh()
            // Nur, solange niemand schon einen anderen Reiter gewählt hat
            // Ein früher eigener Reiter (Noten, Aufgaben, Verwaltung) führt zu „Verein“ oder „Ich“
            if !Demo.active, tab == "start", !model.nurVerwaltung {
                tab = Zustand.reiter(Vereinsreiter.leistenReiter(savedTab), available: availableTabs, fallback: tab)
            } else if !Demo.active, model.nurVerwaltung, tab == "start" || tab == "v:\(VerwaltungReiter.start)" {
                tab = "v:\(model.gemerkterReiter(einheit: verwaltungEinheit))"
            }
            reiterPruefen()
        }
        .onChange(of: tab) { _, new in
            // „Mitglied“ in der Leiste der Verwaltung: zurück in den Mitgliederbereich
            if new == "v:\(VerwaltungReiter.mitglied)" {
                model.arbeitsbereichVerwaltung = false
                return
            }
            if new.hasPrefix("v:"), !Demo.active { model.reiterMerken(String(new.dropFirst(2)), einheit: verwaltungEinheit) }
            if !Demo.active { savedTab = new }
        }
        // Alte Vorgänge aus beendeten Verbindungen (APP-04, FQ24): exportieren oder löschen
        .alert(
            tr("Alte Vorgänge"),
            isPresented: Binding(get: { model.staleQuarantine > 0 && exportURL == nil }, set: { if !$0 { model.staleQuarantine = 0 } })
        ) {
            alteVorgaengeKnoepfe
        } message: {
            Text(model.staleQuarantineText)
        }
        // Die Exportdatei ist entschlüsselt: beim Schließen gleich löschen. Die Vorgänge bleiben
        // (wie Android), die Rückfrage erscheint danach wieder mit „Jetzt löschen“ und „Später“.
        .sheet(
            item: Binding(get: { exportURL.map(ExportFile.init) }, set: { if $0 == nil { exportURL = nil } }),
            onDismiss: { AppModel.clearExports() }
        ) { file in
            ShareLink(item: file.url) { Label(tr("Exportieren"), systemImage: "square.and.arrow.up") }
                .padding()
        }
        .onChange(of: model.showEvents) { _, _ in if !model.nurVerwaltung { tab = "termine" } }
        // Widget „Ausweis“ (V7)
        .onChange(of: model.showCard) { _, _ in
            if model.nurVerwaltung {
                tab = "v:\(VerwaltungReiter.ich)"
            } else {
                model.arbeitsbereichVerwaltung = false
                tab = model.ohneInhalt ? "konto" : "ausweis"
            }
        }
        // Geteilte Kalenderdatei (W4): Einheit mit Terminrecht suchen, dann „Neuer Termin“ vorausgefüllt
        .sheet(isPresented: Binding(get: { model.sharedEvent != nil }, set: { if !$0 { model.sharedEvent = nil } })) {
            if let termin = model.sharedEvent {
                TerminAusDateiBlatt(termin: termin)
            }
        }
        // Vom Server abgemeldet, ein anderes Konto rückt nach: nicht still wechseln (wie Android AND-16)
        .alert(
            tr("Konto abgemeldet"),
            isPresented: Binding(get: { model.signedOut != nil && !model.adding }, set: { if !$0 { model.signedOut = nil } })
        ) {
            Button(tr("Neu verbinden")) {
                model.signedOut = nil
                model.adding = true
            }
            Button(tr("Schließen"), role: .cancel) { model.signedOut = nil }
        } message: {
            if let info = model.signedOut {
                Text(tr("{dropped} wurde auf diesem Gerät abgemeldet. Du siehst jetzt {now}.", ["dropped": info.dropped, "now": info.now]))
            }
        }
        // Verwaltung: nach mehr als einer Minute im Hintergrund neu entsperren
        .onChange(of: phase) { _, now in phaseGewechselt(now) }
        // Link zum Verbinden kam von außen (hubiplan://…), während schon ein Konto verbunden ist
        .verbindenFrage(aktiv: !model.adding)
        // Kurzer Titel, der Fehlertext steht darunter (IOS-23)
        .alert(
            tr("Das hat nicht geklappt"),
            isPresented: Binding(get: { !model.adding && model.linkError != nil }, set: { if !$0 { model.linkError = nil } })
        ) {
            Button(tr("Schließen"), role: .cancel) {
                model.linkError = nil
                model.retiredDrafts = 0
            }
        } message: {
            Text([
                model.linkError ?? "",
                model.retiredDrafts > 0 ? trn(
                    "1 nicht gesendeter Vorgang der Kasse bleibt verschlüsselt auf diesem Gerät. Er kommt zurück, wenn du dasselbe Konto wieder verbindest.",
                    "{n} nicht gesendete Vorgänge der Kasse bleiben verschlüsselt auf diesem Gerät. Sie kommen zurück, wenn du dasselbe Konto wieder verbindest.",
                    model.retiredDrafts
                ) : "",
            ].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        }
    }
}

struct TermineView: View {
    @EnvironmentObject private var model: AppModel
    /// Vorführmodus: `-abschnitt termin` öffnet gleich das Detail eines Termins
    @State private var path: [String] = Demo.active && Demo.section == "termin" ? ["1"] : []
    /// Nur Termine zeigen, die noch auf eine Rückmeldung warten
    @State private var nurOffene = false
    /// Zu- oder Absage aus dem Widget: erst nach dieser Rückfrage senden
    @State private var widgetFrage: (event: Occurrence, antwort: String)?

    /// Termin aus dem Widget öffnen; eine Antwort nur, solange sie noch offen ist
    private func widgetOeffnen(_ ziel: WidgetZiel?) {
        guard let ziel else { return }
        model.widgetTermin = nil
        // Mit Antwort nur die Rückfrage (über der Liste, die das Ergebnis an der Zeile zeigt);
        // ist die Antwort nicht mehr offen, das Detail wie bei einem Tipp auf den Termin
        if let antwort = ziel.antwort, let event = model.events.first(where: { $0.key == ziel.key }),
           WidgetRegeln.antworten(event, jetzt: Date()) {
            path = []
            widgetFrage = (event, antwort)
        } else {
            path = [ziel.key]
        }
    }

    private var widgetFrageTitel: String {
        guard let frage = widgetFrage else { return "" }
        return frage.antwort == "yes"
            ? tr("Für „{titel}“ zusagen?", ["titel": frage.event.title])
            : tr("Für „{titel}“ absagen?", ["titel": frage.event.title])
    }

    var body: some View {
        let offen = model.events.filter(\.responseMissing)
        // Ist alles beantwortet, zeigt die Liste wieder alle Termine
        let gefiltert = nurOffene && !offen.isEmpty
        ListeDetail(path: $path, leer: tr("Termin auswählen"), blatt: true) { auswahl in
            HubiListe(selection: auswahl) {
                if model.offlineSince != nil {
                    OfflineStand()
                } else if let message = model.error {
                    Section {
                        MeldungText(message, .fehler)
                        Button(tr("Erneut versuchen")) { Task { await model.refresh() } }
                    }
                }
                if model.ohneInhalt && !model.loading && model.error == nil {
                    Text(tr("Für dieses Konto gibt es in der App nichts: Es hat weder Zugang zum Mitgliederbereich noch etwas zu verwalten. Bitte wende dich an deinen Verein."))
                        .foregroundStyle(.secondary)
                } else if model.events.isEmpty && !model.loading && model.error == nil {
                    Leerzustand(symbol: .termine, text: tr("Keine Termine in den nächsten Monaten."))
                }
                if model.offerHints {
                    HinweisAngebot()
                }
                if !offen.isEmpty {
                    Toggle(tr("{n} ohne Rückmeldung", ["n": offen.count]), isOn: $nurOffene)
                        .font(.hubi(.subheadline))
                }
                // Nach Monaten gegliedert (Gestaltung „Frisch mobil“)
                ForEach(Startseite.monate(gefiltert ? offen : model.events)) { monat in
                    Section {
                        ForEach(monat.termine) { event in
                            TerminZeile(event: event)
                        }
                    } header: {
                        Text(monat.titel)
                    }
                }
            }
            .navigationTitle(tr("Termine"))
            .zugangsWahl()
            .refreshable { await model.refresh() }
            .lesebreite()
            .overlay { if model.loading && model.events.isEmpty { Laedt() } }
        } detail: { key in
            if let event = model.events.first(where: { $0.key == key }) {
                TerminDetailView(event: event, series: model.events.filter { $0.eventId == event.eventId }.count > 1)
            } else {
                Text(tr("Diesen Termin gibt es nicht mehr.")).foregroundStyle(.secondary)
            }
        }
        .onAppear { widgetOeffnen(model.widgetTermin) }
        .onChange(of: model.widgetTermin) { _, ziel in widgetOeffnen(ziel) }
        .confirmationDialog(
            widgetFrageTitel,
            isPresented: Binding(get: { widgetFrage != nil }, set: { if !$0 { widgetFrage = nil } }),
            titleVisibility: .visible
        ) {
            if let frage = widgetFrage {
                Button(frage.antwort == "yes" ? tr("Zusagen") : tr("Absagen")) {
                    widgetFrage = nil
                    Task { await model.respond(frage.event, status: frage.antwort) }
                }
            }
            Button(tr("Abbrechen"), role: .cancel) { widgetFrage = nil }
        }
    }
}

/// Wann ein Termin ist (Liste und Detail).
func terminWann(_ event: Occurrence) -> String {
    guard let start = event.start else { return event.startsAt }
    // Ganztägige Termine sind Kalendertage der Verwaltung, unabhängig von der Zeitzone (AND-27)
    if event.allDay { return terminZeit(event.startsAt, event.endsAt, allDay: true) }
    let day = start.formatted(.dateTime.weekday(.abbreviated).day().month().year().locale(Texte.locale))
    return day + " · " + start.formatted(.dateTime.hour().minute().locale(Texte.locale)) + Zeit.geraeteHinweis(event.startsAt)
}

/// Termin in der Liste: antippen öffnet das Detail mit allen Angaben und Antworten (IOS-04).
/// Fehlt die Rückmeldung noch, stehen „Zusagen“ und „Absagen“ gleich in der Zeile; Ergebnis
/// oder Fehler stehen darunter, an der Zeile (IOS-01, IOS-02).
struct TerminZeile: View {
    @EnvironmentObject private var model: AppModel
    let event: Occurrence

    private var status: String? {
        Rueckmeldung.abzeichen(abgesagt: event.isCancelled, rsvp: event.rsvpEnabled, antwort: event.myResponse)
    }

    private var statusSymbol: String? {
        guard !event.isCancelled else { return "xmark.octagon" }
        switch event.myResponse {
        case "yes": return "checkmark"
        case "no": return "xmark"
        case "maybe": return "questionmark"
        default: return event.rsvpEnabled ? "exclamationmark" : nil
        }
    }

    private var canRespond: Bool {
        event.responseMissing && model.offlineSince == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: event.key) {
                HStack(alignment: .top, spacing: 12) {
                    DatumKaestchen(iso: event.startsAt, allDay: event.allDay, gedaempft: event.isCancelled)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.hubi(.headline))
                            .strikethrough(event.isCancelled)
                        Text(terminWann(event)).font(.hubi(.subheadline))
                        if !event.location.isEmpty {
                            Text(event.location).font(.hubi(.subheadline)).foregroundStyle(.secondary)
                        }
                        if !event.owner.isEmpty {
                            Text(event.owner).font(.hubi(.footnote)).foregroundStyle(.secondary)
                        }
                        if let status {
                            Abzeichen(
                                status,
                                Design.zustand(abgesagt: event.isCancelled, antwort: event.myResponse),
                                symbol: statusSymbol
                            )
                        }
                        if event.nurVorstand && !event.isCancelled {
                            Abzeichen(tr("nur Vorstand"), .hinweis)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            // VoiceOver: Zusagen und Absagen als Aktionen der Terminzeile, ohne weitere Wischschritte
            // (UX-Audit 16.11., IOS-13)
            .accessibilityActions {
                if canRespond {
                    Button(tr("Zusagen")) { Task { await model.respond(event, status: "yes") } }
                    Button(tr("Absagen")) { Task { await model.respond(event, status: "no") } }
                }
            }
            // Ohne Netz (gespeicherter Stand) gehen keine Rückmeldungen
            if canRespond {
                KnopfReihe {
                    Button(tr("Zusagen")) { Task { await model.respond(event, status: "yes") } }
                        .buttonStyle(.hauptknopf)
                        .accessibilityLabel(tr("Zusagen: {title}", ["title": event.title]))
                    Button(tr("Absagen")) { Task { await model.respond(event, status: "no") } }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(tr("Absagen: {title}", ["title": event.title]))
                }
                .disabled(model.rsvpBusy.contains(event.eventId))
                .padding(.top, 2)
            }
            if let failure = model.rsvpErrors[event.eventId] {
                MeldungText(failure, .fehler).font(.hubi(.footnote))
            } else if let notice = model.rsvpNotices[event.eventId] {
                MeldungText(notice, .gut).font(.hubi(.footnote))
            }
        }
        .padding(.vertical, 4)
    }
}

/// Vereinsname im Kopf: Passt er nicht in eine Zeile, steht er erst etwas kleiner und, wenn das
/// nicht reicht, kleiner auf höchstens zwei Zeilen, statt mit „…“ abgeschnitten zu werden.
/// Kurze Namen bleiben unverändert (wie `KopfName` in der Android-App und im Browser).
struct KopfName: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1)
            Text(text).font(.hubi(.subheadline)).lineLimit(1)
            Text(text).font(.hubi(.footnote)).lineLimit(2).multilineTextAlignment(.leading)
        }
    }
}

/// Breite des Vereinsnamens in der Werkzeugleiste: so breit wie der Name in einer Zeile, höchstens
/// `hoechstens` Punkte, unabhängig davon, was die Leiste anbietet. Mit `.frame(maxWidth:)` bot
/// iOS 26 dem Namen nur wenige Punkte an („Verei / n z…“), und mit zwei Zugängen hing die App bei
/// einem langen Namen in einer Layout-Schleife (Prüfung im Simulator, 09.12.2026). Weil die Größe
/// hier nicht vom Angebot abhängt, wählt `KopfName` seine Stufe stabil: kurz normal, lang kleiner
/// und zweizeilig.
private struct KopfBreite: Layout {
    let hoechstens: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let inhalt = subviews.first else { return .zero }
        let breite = min(inhalt.sizeThatFits(.unspecified).width, hoechstens).rounded(.up)
        let hoehe = inhalt.sizeThatFits(ProposedViewSize(width: breite, height: nil)).height
        return CGSize(width: breite, height: hoehe)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private extension View {
    func kopfBreite(_ hoechstens: CGFloat = 260) -> some View {
        KopfBreite(hoechstens: hoechstens) { self }
    }
}

/// Zugang (Verein und Person) wählen, in jedem Reiter oben links (UX-Audit 16.11., IOS-07).
/// Wahl nur bei mehr als einem Zugang, sonst steht dort nur der Vereinsname; zwei Zugänge
/// desselben Vereins tragen den Namen der Person.
/// Oben rechts in jedem Reiter „Mein Konto“, wie in der Android-App und im Browser
/// (UX-Evaluation 04.12.2026).
private struct ZugangsWahl: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @State private var konto = false

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    konto = true
                } label: {
                    Label(tr("Mein Konto"), systemImage: "person.crop.circle")
                }
            }
            if model.accesses.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker(tr("Zugang"), selection: Binding(
                            get: { model.access?.id ?? 0 },
                            set: { id in Task { await model.choose(access: id) } }
                        )) {
                            ForEach(model.accesses) { access in
                                Text(access.label).tag(access.id)
                            }
                        }
                    } label: {
                        // Eigene Zeile statt Label: In der Werkzeugleiste zeigt iOS 26 bei
                        // einem Label nur das Symbol, der Vereinsname soll aber zu sehen sein.
                        HStack(spacing: 6) {
                            Image(systemName: "person.2.circle")
                            KopfName(text: model.access?.title ?? tr("Zugang"))
                        }
                        .kopfBreite()
                    }
                    .accessibilityLabel(tr("Zugang"))
                    .accessibilityValue(model.access?.label ?? "")
                    .accessibilityHint(tr("Wählt, für welchen Verein und welche Person die App Daten zeigt."))
                }
            } else if let access = model.access {
                // Ein Zugang: Vereinsname oben links wie in der Android-App
                ToolbarItem(placement: .topBarLeading) {
                    KopfName(text: access.title)
                        .kopfBreite()
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .sheet(isPresented: $konto) {
            NavigationStack {
                KontoView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(tr("Fertig")) { konto = false }
                        }
                    }
            }
        }
    }
}

extension View {
    func zugangsWahl() -> some View { modifier(ZugangsWahl()) }
}

/// „Mein Konto“: Konten, Trennen, Gerätekalender. Erreichbar oben rechts in jedem Reiter.
/// Unterseiten von „Mein Konto“ wie in der Android-App (UX-Audit 16.11., AND-25 und IOS-17):
/// jede Einstellung in zwei Tipps statt in einer langen Seite.
enum KontoSeite: String, CaseIterable, Identifiable {
    case konto, einstellungen, ueber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .konto: return tr("Konto")
        case .einstellungen: return tr("Einstellungen")
        case .ueber: return tr("Über und Rechtliches")
        }
    }

    var hint: String {
        switch self {
        case .konto: return tr("Weitere Konten, Abmelden, Konto und Daten löschen")
        case .einstellungen: return tr("Gerätekalender, Hinweise")
        case .ueber: return tr("Hilfe, Datenschutz, Impressum, Lizenzen, Version")
        }
    }

    var symbol: String {
        switch self {
        case .konto: return "person.crop.circle"
        case .einstellungen: return "gearshape"
        case .ueber: return "info.circle"
        }
    }
}

struct KontoView: View {
    @EnvironmentObject private var model: AppModel
    /// Vorführmodus: für das Bildschirmfoto gleich zum Gerätekalender
    @State private var showSettings = Demo.active && Demo.section == "kalender"

    var body: some View {
            HubiFormular {
                Section {
                    Text(model.account?.display ?? "")
                    Text(model.account?.email ?? "").foregroundStyle(.secondary)
                    Text(model.account?.server ?? "").foregroundStyle(.secondary)
                } header: {
                    Text(tr("Verbunden als"))
                } footer: {
                    if let access = model.access { Text(access.signedInAs) }
                }
                if !model.leading.isEmpty {
                    Section {
                        NavigationLink {
                            LeitungView()
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("Meine Leitung"))
                                    Text(tr("Trainings, Kurse, Mannschaften und Dienste, die du leitest"))
                                        .font(.hubi(.footnote)).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(uiImage: SymbolZeichner.bild(.mitglieder))
                            }
                        }
                    }
                }
                Section {
                    ForEach(KontoSeite.allCases) { seite in
                        NavigationLink {
                            KontoUnterseite(seite: seite)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(seite.title)
                                    Text(seite.hint).font(.hubi(.footnote)).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: seite.symbol)
                            }
                        }
                    }
                }
            }
            .tastaturFuehrung()
            .navigationTitle(tr("Mein Konto"))
            .lesebreite()
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showSettings) { KontoUnterseite(seite: .einstellungen) }
            .sheet(isPresented: $model.adding, onDismiss: {
                model.pending = nil
                model.linkError = nil
            }) {
                VerbindenView()
            }
    }
}

/// Eine Unterseite von „Mein Konto“.
private struct KontoUnterseite: View {
    let seite: KontoSeite
    @EnvironmentObject private var model: AppModel
    @State private var unsent = 0
    @State private var vorschauErlaubt = Sichtschutz.erlaubt()
    @State private var confirmDisconnect = false
    @State private var sendingFirst = false
    @State private var sendProblem: String?
    @State private var deleteInfo = false
    @Environment(\.openURL) private var openURL

    private var serverName: String { (model.account?.server ?? "").replacingOccurrences(of: "https://", with: "") }

    /// Immer nachfragen (UX-Audit 16.11., IOS-08); mit Entwürfen auch „Erst senden, dann abmelden“.
    private func askDisconnect() {
        unsent = model.draftBox?.count ?? 0
        sendProblem = nil
        confirmDisconnect = true
    }

    var body: some View {
            HubiFormular {
                switch seite {
                case .konto:
                    Section {
                    if let server = model.account?.server, let url = Rechtliches.myAccount(server: server) {
                        Button(tr("Mein Konto im Browser öffnen")) { openURL(url) }
                    }
                    }
                Section {
                    ForEach(model.accounts.accounts) { entry in
                        Button {
                            Task { await model.switchAccount(entry.id) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.accounts.label(entry)).foregroundStyle(Color.primary)
                                    Text(entry.email).font(.hubi(.footnote)).foregroundStyle(Color.secondary)
                                }
                                Spacer()
                                if entry.id == model.accounts.activeId {
                                    Image(systemName: "checkmark").accessibilityLabel(tr("Wird gezeigt"))
                                }
                            }
                        }
                    }
                    Button {
                        model.linkError = nil
                        model.adding = true
                    } label: {
                        Label(tr("Weiteres Konto verbinden"), systemImage: "plus")
                    }
                    .disabled(model.accounts.full)
                } header: {
                    Text(tr("Konten"))
                } footer: {
                    Text(tr("Für mehrere Vereine, jeder mit eigener HUBIplan-Adresse. Tippe ein Konto an, um es zu zeigen."))
                }
                Section {
                    Button(tr("Auf diesem Gerät abmelden …"), role: .destructive) { askDisconnect() }
                        .disabled(sendingFirst)
                        .confirmationDialog(
                            tr("Auf diesem Gerät von {server} abmelden?", ["server": serverName]),
                            isPresented: $confirmDisconnect,
                            titleVisibility: .visible
                        ) {
                            if unsent > 0 {
                                Button(tr("Erst senden, dann abmelden")) {
                                    Task {
                                        sendingFirst = true
                                        sendProblem = await model.sendDraftsBeforeDisconnect()
                                        sendingFirst = false
                                        if sendProblem == nil { await model.disconnect() }
                                    }
                                }
                                Button(tr("Verwerfen und abmelden"), role: .destructive) { Task { await model.disconnect() } }
                            } else {
                                Button(tr("Abmelden"), role: .destructive) { Task { await model.disconnect() } }
                            }
                            Button(tr("Abbrechen"), role: .cancel) {}
                        } message: {
                            if unsent > 0 {
                                Text(trn(
                                    "Auf diesem Gerät liegt noch 1 nicht gesendete Buchung oder Quittung. Beim Abmelden ohne Senden geht sie verloren.",
                                    "Auf diesem Gerät liegen noch {n} nicht gesendete Buchungen oder Quittungen. Beim Abmelden ohne Senden gehen sie verloren.",
                                    unsent
                                ))
                            } else {
                                Text(tr("Die App vergisst dieses Konto, den gespeicherten Ausweis und den Kalender. Im Browser bleibt alles, wie es ist."))
                            }
                        }
                    if sendingFirst { Laedt(text: tr("Wird gesendet …")) }
                    if let sendProblem { MeldungText(sendProblem, .fehler) }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Die App vergisst dieses Konto, den gespeicherten Ausweis und den Kalender. Im Browser bleibt alles, wie es ist."))
                        if model.softwareKey {
                            // Gesamtaudit 15.11., APP-03: Wechsel in die Secure Enclave beim nächsten Verbinden
                            Text(tr("Dieses Konto ist noch mit einem älteren Geräteschlüssel verbunden. Wenn du es auf diesem Gerät abmeldest und neu verbindest, liegt der Schlüssel sicher im Chip des Geräts."))
                        }
                    }
                    .task { await model.checkDeviceKey() }
                }
                    Section {
                        // App Store und Google Play verlangen einen Weg zum Löschen von Konto und Daten in der App
                        Button(tr("Konto und Daten löschen")) { deleteInfo = true }
                    }
                case .einstellungen:
                DarstellungWahl()
                GrosseAnsichtWahl()
                Section {
                    Toggle(tr("Termine in den Kalender des Geräts übernehmen"), isOn: Binding(
                        get: { model.calendarOn },
                        set: { on in Task { await model.setCalendar(on: on) } }
                    ))
                    if model.calendarOn {
                        Picker(tr("Erinnerung"), selection: Binding(
                            get: { model.reminder ?? -1 },
                            set: { minutes in Task { await model.setReminder(minutes >= 0 ? minutes : nil) } }
                        )) {
                            ForEach(Erinnerung.choices, id: \.self) { minutes in
                                Text(Erinnerung.label(minutes)).tag(minutes ?? -1)
                            }
                        }
                    }
                    if model.calendarDenied {
                        Text(tr("Ohne Zugriff auf den Kalender bleiben die Termine nur in der App. Du kannst ihn in den Einstellungen des Geräts unter HUBIplan erlauben."))
                            .foregroundStyle(Color.fehlerText)
                        EinstellungenKnopf()
                    }
                } header: {
                    Text(tr("Gerätekalender"))
                } footer: {
                    Text(tr("Je Verein ein eigener Kalender „HUBIplan“. Er liegt dort, wo dein Kalender neue Termine ablegt (zum Beispiel in iCloud), und wird aktualisiert, wenn du die App öffnest, und nach jeder Rückmeldung."))
                }
                Section {
                    Toggle(tr("Hinweis, wenn eine Rückmeldung fehlt"), isOn: Binding(
                        // Steht nur auf „an“, wenn das Gerät Mitteilungen auch erlaubt (IOS-16)
                        get: { model.hintsOn && !model.hintsDenied && !model.hintsUndecided },
                        set: { on in Task { await model.setHints(on: on) } }
                    ))
                    if model.hintsDenied {
                        Text(tr("Mitteilungen sind für HUBIplan ausgeschaltet. Du kannst sie in den Einstellungen des Geräts unter HUBIplan erlauben."))
                            .foregroundStyle(Color.fehlerText)
                        EinstellungenKnopf()
                    }
                } header: {
                    Text(tr("Hinweise"))
                } footer: {
                    Text(tr("Etwa einen Tag vor dem Anmeldeschluss, mit den Knöpfen Zusage und Absage."))
                }
                .task { await model.refreshHintPermission() }
                Section {
                    Toggle(tr("Vorschau in der App-Übersicht zeigen"), isOn: Binding(
                        get: { vorschauErlaubt },
                        set: { on in
                            Sichtschutz.setze(erlaubt: on)
                            vorschauErlaubt = on
                        }
                    ))
                } header: {
                    Text(tr("Sichtschutz"))
                } footer: {
                    Text(tr("Aus: Beim Wechseln zwischen Apps ist der Inhalt von HUBIplan verdeckt. Der Verwaltungsbereich ist immer verdeckt."))
                }
                case .ueber:
                    Section {
                    if let server = model.account?.server {
                        if let url = Rechtliches.help(server: server) {
                            Button(tr("Hilfe und Anleitungen im Browser")) { openURL(url) }
                        }
                        if let url = Rechtliches.privacy(server: server, key: model.access?.imprintKey) {
                            Button(tr("Datenschutzhinweise")) { openURL(url) }
                        }
                        if let url = Rechtliches.imprint(server: server, key: model.access?.imprintKey) {
                            Button(tr("Impressum")) { openURL(url) }
                        }
                    }
                    }
                    UeberDieApp()
                }
            }
            .tastaturFuehrung()
            .alert(tr("Konto und Daten löschen"), isPresented: $deleteInfo) {
                if let url = Rechtliches.privacy(server: model.account?.server ?? "", key: model.access?.imprintKey) {
                    Button(tr("Datenschutzhinweise öffnen")) { openURL(url) }
                }
                Button(tr("Jetzt abmelden …"), role: .destructive) {
                    // Erst die Erklärung schließen, dann die Rückfrage zeigen
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { askDisconnect() }
                }
                Button(tr("Abbrechen"), role: .cancel) {}
            } message: {
                Text(Rechtliches.deleteInfo(server: model.account?.server ?? ""))
            }
            .navigationTitle(seite.title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Datei zum Teilen (für `.sheet(item:)`)
struct ExportFile: Identifiable {
    let url: URL
    var id: String { url.path }
}


/// Abschnitt „Über die App“ (UX-Audit 16.11., IOS-27): Version, Lizenz, Lizenzen, Datenschutz
/// der App, Quellcode. Steht auch auf dem Verbinden-Bildschirm, also ohne Konto.
struct UeberDieApp: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            NavigationLink(tr("Lizenzen")) { LizenzenView() }
            if let url = URL(string: Rechtliches.appPrivacy) {
                Button(tr("Datenschutzerklärung der App")) { openURL(url) }
            }
            if let url = URL(string: Rechtliches.sourceUrl(version: AppModel.version)) {
                Button(tr("Quellcode")) { openURL(url) }
            }
        } header: {
            Text(tr("Über die App"))
        } footer: {
            Text(Rechtliches.licenseLine(version: AppModel.version))
        }
    }
}

/// Lizenz der App. Die iOS-App enthält keine fremden Bibliotheken; sie nutzt nur Apples
/// Systembibliotheken (swift-crypto braucht nur der Kern unter Linux für die Tests). Die Schrift
/// Inter liegt mit ihrem Lizenztext bei.
struct LizenzenView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HubiListe {
            Section {
                Text(tr("HUBIplan ist freie Software: Du kannst sie unter den Bedingungen der GNU Affero General Public License, Version 3 oder (nach deiner Wahl) jeder späteren Version, weitergeben und verändern."))
                Text(tr("Die App wird in der Hoffnung verbreitet, dass sie nützlich ist, aber ohne jede Gewährleistung."))
                if let url = URL(string: "https://www.gnu.org/licenses/agpl-3.0.html") {
                    Button(tr("Lizenztext (GNU AGPL 3.0)")) { openURL(url) }
                }
                if let url = URL(string: Rechtliches.sourceUrl(version: AppModel.version)) {
                    Button(tr("Quellcode")) { openURL(url) }
                }
            } header: {
                Text("HUBIplan")
            }
            Section {
                Text(tr("Die App enthält keine Bibliotheken anderer Anbieter. Sie nutzt nur die Bibliotheken des Betriebssystems von Apple."))
            } header: {
                Text(tr("Enthaltene Bibliotheken"))
            }
            Section {
                Text(tr("Die App verwendet die Schrift {name} (SIL Open Font License 1.1).", ["name": Design.schriftFamilie]))
                NavigationLink(tr("Lizenztext der Schrift anzeigen")) { SchriftLizenzView() }
            } header: {
                Text(tr("Schrift"))
            }
        }
        .navigationTitle(tr("Lizenzen"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Erinnerungen erst anbieten, wenn es einen Anlass gibt: ein Termin wartet auf deine Rückmeldung
/// (UX-Audit 16.11., IOS-16). Die Systemabfrage kommt erst nach „Erinnern lassen“.
struct HinweisAngebot: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label(tr("Soll die App dich erinnern, wenn eine Rückmeldung fehlt?"), systemImage: "bell")
                    .font(.hubi(.subheadline).weight(.semibold))
                Text(tr("Etwa einen Tag vor dem Anmeldeschluss, mit den Knöpfen Zusage und Absage. Das Gerät fragt dich danach einmal nach der Erlaubnis."))
                    .font(.hubi(.footnote))
                    .foregroundStyle(Color.secondary)
                HStack(spacing: 12) {
                    Button(tr("Erinnern lassen")) { Task { await model.setHints(on: true) } }
                        .buttonStyle(.hauptknopf)
                    Button(tr("Nicht jetzt")) { model.dismissHintOffer() }
                        .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Weg in die Einstellungen des Geräts, wenn eine Erlaubnis fehlt (IOS-16)
struct EinstellungenKnopf: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            Button(tr("Einstellungen öffnen")) { openURL(url) }
        }
    }
}
