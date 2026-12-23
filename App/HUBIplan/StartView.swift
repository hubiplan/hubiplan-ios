import HubiplanKern
import SwiftUI

/// Reiter der Leiste: Beschriftung und Symbol aus dem gemeinsamen Symbolsatz beider Apps.
enum Reiter {
    static func titel(_ reiter: String) -> String {
        switch reiter {
        case "start": return tr("Start")
        case "termine": return tr("Termine")
        case "mitteilungen": return tr("Neues")
        case "verein": return tr("Verein")
        case "ausweis": return tr("Ich")
        case "verwaltung": return tr("Verwaltung")
        case "noten": return tr("Noten")
        case "aufgaben": return tr("Aufgaben")
        default: return reiter
        }
    }

    static func symbol(_ reiter: String) -> Strichsymbol {
        switch reiter {
        case "start": return .start
        case "termine": return .termine
        case "mitteilungen": return .neues
        case "verein": return .mitglieder
        case "ausweis": return .ich
        case "verwaltung": return .verwaltung
        case "noten": return .noten
        case "aufgaben": return .aufgaben
        default: return .info
        }
    }

    /// Marke eines Reiters in der Leiste; „Verwaltung“ heißt dort kurz „Verwalten“ wie auf Android.
    static func marke(_ reiter: String) -> some View {
        Label {
            Text(reiter == "verwaltung" ? tr("Verwalten") : titel(reiter))
        } icon: {
            Image(uiImage: SymbolZeichner.bild(symbol(reiter)))
        }
    }
}

extension AppModel {
    /// Konto ohne Mitgliederbereich, aber mit etwas zu verwalten: Die Leiste zeigt die Verwaltung.
    var nurVerwaltung: Bool {
        VerwaltungReiter.nurVerwaltung(
            geladen: adminOverview != nil,
            zugaenge: accesses.count,
            verwaltet: !(adminOverview?.allUnits.isEmpty ?? true)
        )
    }

    /// Konto ohne Mitgliederbereich und ohne Verwaltung (z. B. Rolle entzogen): nur Start und Konto.
    var ohneInhalt: Bool {
        // Nach einem Rollenentzug liefert die Übersicht der Verwaltung nichts mehr: Es zählt, dass
        // sie abgefragt wurde und das Gerät Netz hat
        VerwaltungReiter.ohneInhalt(
            geladen: adminLoaded && offlineSince == nil,
            zugaenge: accesses.count,
            verwaltet: !(adminOverview?.allUnits.isEmpty ?? true)
        )
    }

    /// Reiter der Verwaltung für die Einheit mit diesem Schlüssel (sonst die erste).
    func verwaltungReiter(einheit: String?) -> [VerwaltungReiter] {
        guard let units = adminOverview?.allUnits, !units.isEmpty else { return [] }
        let unit = units.first { $0.key == einheit } ?? units[0]
        return VerwaltungReiter.reiter(unit.sections, unit.menuGroups)
    }

    /// „Bereich merken“: Ablage des zuletzt gewählten Reiters der Verwaltung je Konto und Einheit
    private func reiterAblage(einheit: String?) -> String? {
        guard let units = adminOverview?.allUnits, !units.isEmpty else { return nil }
        let unit = units.first { $0.key == einheit } ?? units[0]
        return "verwaltungReiter:\(account?.id ?? ""):\(account?.server ?? ""):\(unit.key)"
    }

    /// Reiter beim Öffnen der Verwaltung: der zuletzt gewählte, sonst „Zu tun“ (wie Android).
    func gemerkterReiter(einheit: String?) -> String {
        VerwaltungReiter.startReiter(gemerkt: reiterAblage(einheit: einheit).flatMap { UserDefaults.standard.string(forKey: $0) })
    }

    func reiterMerken(_ key: String, einheit: String?) {
        guard VerwaltungReiter.merkbar(key), let ablage = reiterAblage(einheit: einheit) else { return }
        UserDefaults.standard.set(key, forKey: ablage)
    }
}

/// Einstellung „Darstellung“: wie das Gerät, hell oder dunkel.
struct DarstellungWahl: View {
    static let schluessel = "darstellung"
    @AppStorage(DarstellungWahl.schluessel) private var wahl = ""

    var body: some View {
        Section {
            Picker(tr("Darstellung"), selection: $wahl) {
                ForEach(Darstellung.werte, id: \.self) { Text(Darstellung.name($0)).tag($0) }
            }
        }
    }
}

/// Einstellung „Große Ansicht“ (V8): größere Schrift und Knöpfe zusätzlich zum Gerät.
struct GrosseAnsichtWahl: View {
    @AppStorage(GrosseAnsicht.schluessel) private var an = false

    var body: some View {
        Section {
            Toggle(tr("Große Ansicht"), isOn: $an)
        } footer: {
            Text(tr("Größere Schrift und Knöpfe in der App, zusätzlich zur Schriftgröße des Geräts."))
        }
    }
}

/// Wendet „Große Ansicht“ an: liest die Stufe des Geräts und setzt eine darüber.
struct GrosseAnsichtAnwenden: ViewModifier {
    @AppStorage(GrosseAnsicht.schluessel) private var an = false
    @Environment(\.dynamicTypeSize) private var geraet

    func body(content: Content) -> some View {
        let stufen = DynamicTypeSize.allCases
        let jetzt = stufen.firstIndex(of: geraet) ?? 3
        let neu = stufen[min(GrosseAnsicht.stufe(jetzt, an: an), stufen.count - 1)]
        content
            .dynamicTypeSize(neu)
            .transformEnvironment(\.defaultMinListRowHeight) { hoehe in
                if an { hoehe = max(hoehe, GrosseAnsicht.ziel) }
            }
    }
}

/// Reiter „Start“ (Gestaltung „Frisch mobil“): der nächste Termin mit Zusage und Absage, was
/// gerade auf dich wartet, die Kacheln der Startseite und der Ausweis.
struct StartView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var tab: String
    @State private var path: [String] = []
    /// Stand der Einführung, den dieses Gerät schon geschlossen hat
    @AppStorage("einfuehrung_gesehen") private var einfuehrungGesehen = 0
    /// Suche oben (V6); ab zwei Zeichen ersetzen die Treffer den Inhalt von „Start“
    @State private var anfrage = ""

    var body: some View {
        NavigationStack(path: $path) {
            HubiListe {
                if AppSuche.sucht(anfrage) {
                    StartSuche(anfrage: anfrage, tab: $tab)
                } else if model.ohneInhalt && !model.leading.isEmpty {
                    // Mitarbeitende ohne Mitgliedschaft und ohne Rolle: „Start“ zeigt, was sie leiten
                    LeitungAbschnitte()
                } else {
                    if model.offlineSince != nil {
                        OfflineStand()
                    } else if let message = model.error {
                        Section {
                            MeldungText(message, .fehler)
                            Button(tr("Erneut versuchen")) { Task { await model.refresh() } }
                        }
                    }
                    if Einfuehrung.zeigt(gesehen: einfuehrungGesehen) {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(tr("So findest du dich zurecht"))
                                    .font(.hubi(.headline))
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(Einfuehrung.zeilen(), id: \.text) { zeile in
                                    HStack(spacing: 12) {
                                        SymbolKopf(zeile.symbol)
                                        Text(zeile.text).font(.hubi(.subheadline))
                                    }
                                }
                                Button(tr("Verstanden")) { einfuehrungGesehen = Einfuehrung.stand }
                                    .buttonStyle(.bordered)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    let naechster = Startseite.naechsterTermin(model.events)
                    // Moderner Look: Datum klein über dem Gruß (der Gruß ist der große Titel), darunter
                    // der nächste Termin als Hauptkarte in Vereinsfarbe
                    Section {
                        if model.ohneInhalt && !model.loading && model.error == nil {
                            Text(tr("Für dieses Konto gibt es in der App nichts: Es hat weder Zugang zum Mitgliederbereich noch etwas zu verwalten. Bitte wende dich an deinen Verein."))
                                .foregroundStyle(.secondary)
                        } else if let naechster {
                            AlsNaechstesKarte(event: naechster)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets())
                        } else if model.loading {
                            Platzhalter(zeilen: 1)
                        } else {
                            Leerzustand(symbol: .termine, text: tr("Keine Termine in den nächsten Monaten."))
                        }
                        Button(tr("Alle Termine")) { tab = "termine" }
                    } header: {
                        AbschnittKopf(Startseite.datum(Date()))
                    }
                    let zeilen = Startseite.zeilen(server: model.startTodo, termine: model.events, ohne: naechster)
                    let ungelesen = model.unreadCirculars.count
                    if !zeilen.isEmpty || ungelesen > 0 {
                        Section {
                            ForEach(zeilen) { zeile in
                                if zeile.target == "events" {
                                    StartZeile(titel: zeile.title, symbol: Startseite.symbol(zeile.target), anzahl: zeile.count) {
                                        tab = "termine"
                                    }
                                } else {
                                    NavigationLink {
                                        StartBereich(target: zeile.target)
                                    } label: {
                                        StartMarke(titel: zeile.title, symbol: Startseite.symbol(zeile.target), anzahl: zeile.count)
                                    }
                                }
                            }
                            if ungelesen > 0 {
                                StartZeile(
                                    titel: trn("{n} neue Mitteilung", "{n} neue Mitteilungen", ungelesen),
                                    symbol: .mitteilung, anzahl: ungelesen
                                ) { tab = "mitteilungen" }
                            }
                        } header: {
                            AbschnittKopf(tr("Für dich zu tun"))
                        }
                    }
                    // Kacheln wie auf der Startseite im Browser: mit Anlass von selbst
                    if let access = model.access {
                        KachelnUebersicht(
                            reloadKey: "p\(access.id)",
                            load: { await model.memberTiles() },
                            save: { await model.setMemberTile($0, $1) }
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    Section {
                        StartZeile(titel: tr("Ausweis zeigen"), symbol: .ausweis) { tab = "ausweis" }
                    } header: {
                        AbschnittKopf(tr("Schnell erreichbar"))
                    }
                }
            }
            // Zeilen als eigene Flächen mit kleiner Fuge statt Trennlinien (moderner Look)
            .listRowSpacing(Design.gruppeFuge)
            .searchable(text: $anfrage, prompt: tr("In der App suchen"))
            .navigationTitle(Startseite.gruss(vorname: model.access?.firstName ?? ""))
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: String.self) { key in
                if let event = model.events.first(where: { $0.key == key }) {
                    TerminDetailView(event: event, series: model.events.filter { $0.eventId == event.eventId }.count > 1)
                } else {
                    Text(tr("Diesen Termin gibt es nicht mehr.")).foregroundStyle(.secondary)
                }
            }
            .zugangsWahl()
            .refreshable { await model.refresh() }
            .lesebreite()
        }
    }
}

/// Treffer der Suche (V6) in den Daten auf dem Gerät: Bereiche, Termine und Mitteilungen (Regeln
/// in `AppSuche`, wie Android `StartSuche`).
private struct StartSuche: View {
    @EnvironmentObject private var model: AppModel
    let anfrage: String
    @Binding var tab: String

    private var ergebnis: AppSuche.Ergebnis {
        let ziele = AppSuche.ziele(
            model.ichVorhanden,
            aufgaben: model.accesses.contains { $0.hasTodos || $0.hasHelpers },
            noten: model.accesses.contains { $0.hasScores },
            ausweis: model.access != nil
        )
        return AppSuche.suche(anfrage, ziele: ziele, termine: model.events, mitteilungen: model.circulars)
    }

    var body: some View {
        let ergebnis = self.ergebnis
        if ergebnis.leer {
            Leerzustand(symbol: .suche, text: tr("Nichts gefunden."))
        }
        if !ergebnis.ziele.isEmpty {
            Section {
                ForEach(ergebnis.ziele, id: \.self) { ziel in
                    switch ziel {
                    case AppSuche.ausweis:
                        StartZeile(titel: AppSuche.titel(ziel), symbol: .ausweis) { tab = "ausweis" }
                    case AppSuche.aufgaben, AppSuche.noten:
                        StartZeile(titel: AppSuche.titel(ziel), symbol: ziel == AppSuche.noten ? .noten : .aufgaben) { tab = "verein" }
                    default:
                        NavigationLink {
                            BereichSeite(schluessel: ziel)
                        } label: {
                            StartMarke(titel: AppSuche.titel(ziel), symbol: IchGruppe.symbol(ziel), anzahl: 0)
                        }
                    }
                }
            } header: {
                Text(tr("Bereiche"))
            }
        }
        if !ergebnis.termine.isEmpty {
            Section {
                ForEach(ergebnis.termine) { TerminZeile(event: $0) }
            } header: {
                Text(tr("Termine"))
            }
        }
        if !ergebnis.mitteilungen.isEmpty {
            Section {
                ForEach(ergebnis.mitteilungen) { item in
                    NavigationLink {
                        MitteilungView(item: item)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.subject).font(.hubi(.headline))
                            if !item.sender.isEmpty {
                                Text(item.sender).font(.hubi(.footnote)).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                Text(tr("Mitteilungen"))
            }
        }
    }
}

/// Bereich, in den eine Zeile „Für dich zu tun“ führt (Ziele wie in `Startseite.bereiche`).
private struct StartBereich: View {
    let target: String

    var body: some View {
        switch target {
        case "surveys": UmfragenView()
        case "orders": BestellungenView()
        case "fee_proofs": BeitragsnachweiseView()
        case "expenses": AuslagenView()
        case "training": TrainingView()
        case "teams": MannschaftenView()
        default: PinnwandView()
        }
    }
}

/// Symbolkopf und Titel einer Zeile auf „Start“.
private struct StartMarke: View {
    let titel: String
    let symbol: Strichsymbol
    var anzahl = 0

    var body: some View {
        HStack(spacing: Design.Abstand.mittel) {
            SymbolKopf(symbol)
            Text(titel).font(.hubi(.body)).foregroundStyle(Color.primary)
            Spacer(minLength: Design.Abstand.klein)
            Zaehler(anzahl)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Zeile auf „Start“, die zu einem Reiter oder Bereich führt.
private struct StartZeile: View {
    let titel: String
    let symbol: Strichsymbol
    var anzahl = 0
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            HStack(spacing: Design.Abstand.klein) {
                StartMarke(titel: titel, symbol: symbol, anzahl: anzahl)
                SymbolBild(.weiter, groesse: 16).foregroundStyle(Color.secondary)
            }
        }
    }
}

/// Überschrift eines Abschnitts im modernen Look: normale Schreibung statt Großbuchstaben,
/// fett und in voller Schriftfarbe (wie Android `Abschnittstitel`).
struct AbschnittKopf: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.hubi(.headline))
            .foregroundStyle(Color.primary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Der nächste Termin als Hauptkarte in Vereinsfarbe (moderner Look, wie Android
/// `NaechsterTermin`): Zeit, Titel, Ort und, solange die Rückmeldung offen ist, Zusagen und
/// Absagen als verbundene Knopfgruppe. Ein Tipp auf den Text öffnet den Termin.
private struct AlsNaechstesKarte: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var schema
    let event: Occurrence

    private var farben: (flaeche: Color, schrift: Color) {
        let f = Vereinsfarbe.flaeche(model.vereinsTheme, dunkel: schema == .dark)
        func farbe(_ hex: String, _ sonst: Color) -> Color {
            guard let rgb = Farbe.rgb(hex) else { return sonst }
            return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
        }
        return (farbe(f.flaeche, .accentColor), farbe(f.schrift, .white))
    }

    private var kannAntworten: Bool { event.responseMissing && model.offlineSince == nil }

    var body: some View {
        let farben = self.farben
        VStack(alignment: .leading, spacing: Design.Abstand.klein) {
            NavigationLink(value: event.key) {
                VStack(alignment: .leading, spacing: Design.Abstand.klein) {
                    Text(terminWann(event)).font(.hubi(.subheadline))
                    Text(event.title)
                        .font(.hubi(.title2).weight(.heavy))
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    let ort = [event.location, event.owner].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !ort.isEmpty { Text(ort).font(.hubi(.subheadline)) }
                    if let status = Rueckmeldung.abzeichen(abgesagt: event.isCancelled, rsvp: event.rsvpEnabled, antwort: event.myResponse),
                       !event.responseMissing {
                        Abzeichen(status, Design.zustand(abgesagt: event.isCancelled, antwort: event.myResponse))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            if kannAntworten {
                HStack(spacing: Design.Abstand.eng) {
                    Button { Task { await model.respond(event, status: "yes") } } label: {
                        Text(tr("Zusagen")).fontWeight(.bold).frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(farben.flaeche)
                    .background(UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 26, bottomTrailingRadius: Design.radiusKlein, topTrailingRadius: Design.radiusKlein).fill(farben.schrift))
                    .accessibilityLabel(tr("Zusagen: {title}", ["title": event.title]))
                    Button { Task { await model.respond(event, status: "no") } } label: {
                        Text(tr("Absagen")).frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(farben.schrift)
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: Design.radiusKlein, bottomLeadingRadius: Design.radiusKlein, bottomTrailingRadius: 26, topTrailingRadius: 26).stroke(farben.schrift, lineWidth: 1))
                    .accessibilityLabel(tr("Absagen: {title}", ["title": event.title]))
                }
                .disabled(model.rsvpBusy.contains(event.eventId))
                .padding(.top, Design.Abstand.eng)
            }
            if let failure = model.rsvpErrors[event.eventId] {
                Text(failure).font(.hubi(.footnote))
            } else if let notice = model.rsvpNotices[event.eventId] {
                Text(notice).font(.hubi(.footnote))
            }
        }
        .foregroundStyle(farben.schrift)
        .padding(Design.Abstand.gross)
        .background(UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: Design.radius, bottomTrailingRadius: 32, topTrailingRadius: 32).fill(farben.flaeche))
    }
}
