import Foundation

// Gestaltung „Frisch mobil“, Etappe U5 (wie `AdminStart` der Android-App): Die Verwaltung beginnt
// als Arbeitsplatz. Oben „Ausweis prüfen“ und „Neu“, darunter „Zu erledigen“ mit Zähler, die
// Kacheln und die Bereiche in den Gruppen des Hauptmenüs im Browser; eine Suche schränkt ein.

/// Gruppen der Startliste, wie die Bereiche im Browser (Planung, Verein, Vereinsleben, Finanzen).
/// Nur Rückfall: Liefert der Server die Hauptmenüpunkte der Einheit, gelten diese.
public enum VerwaltungGruppe: String, CaseIterable, Sendable {
    case planung, verein, vereinsleben, finanzen

    /// Name wie der Menüpunkt im Browser, die Handlung steht im Hinweis (UI-/UX-Audit 17.12.2026, M-03).
    public var titel: String {
        switch self {
        case .planung: return tr("Planung")
        case .verein: return tr("Verein")
        case .vereinsleben: return tr("Vereinsleben")
        case .finanzen: return tr("Finanzen")
        }
    }

    /// Bereiche in ihren Gruppen, Reihenfolge wie in `AdminUnit.sections`; leere Gruppen fallen weg.
    public static func gruppen(_ bereiche: [AdminSection]) -> [(gruppe: VerwaltungGruppe, bereiche: [AdminSection])] {
        var gruppen: [(gruppe: VerwaltungGruppe, bereiche: [AdminSection])] = []
        for gruppe in allCases {
            let liste = bereiche.filter { $0.gruppe == gruppe }
            if !liste.isEmpty { gruppen.append((gruppe: gruppe, bereiche: liste)) }
        }
        return gruppen
    }

    /// Gruppen der Startliste nach den Hauptmenüpunkten der Einheit (`menuGroups` vom Server,
    /// Menü frei anordnen); ohne sie (älterer Server) die festen Gruppen. Bereiche ohne Platz in
    /// den Hauptmenüpunkten stehen in „Weitere“. Wie `sectionGroupsFor` der Android-App.
    public static func gruppen(_ bereiche: [AdminSection], _ menuGroups: [MenuGroup]) -> [BereichsGruppe] {
        if menuGroups.isEmpty {
            return gruppen(bereiche).map {
                BereichsGruppe(key: $0.gruppe.rawValue, titel: $0.gruppe.titel, bereiche: $0.bereiche)
            }
        }
        var rest = bereiche.filter { $0 != .tasks }
        var ergebnis: [BereichsGruppe] = []
        for gruppe in menuGroups {
            let liste = rest.filter { bereich in bereich.modul.map { gruppe.items.contains($0) } ?? false }
            rest.removeAll { liste.contains($0) }
            if !liste.isEmpty {
                let titel = gruppe.label.isEmpty ? gruppe.id : gruppe.label
                ergebnis.append(BereichsGruppe(key: "m:\(gruppe.id)", titel: titel, bereiche: liste))
            }
        }
        if !rest.isEmpty { ergebnis.append(BereichsGruppe(key: "weitere", titel: tr("Weitere"), bereiche: rest)) }
        return ergebnis
    }

    /// Suche auf der Startliste: Bereiche, deren Name oder Beschreibung alle Wörter enthält.
    public static func suche(_ bereiche: [AdminSection], _ text: String) -> [AdminSection] {
        let woerter = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        if woerter.isEmpty { return bereiche }
        return bereiche.filter { bereich in
            let heu = "\(bereich.titel) \(bereich.hinweis)".lowercased()
            return woerter.allSatisfy { heu.contains($0) }
        }
    }
}

/// Gruppe der Startliste: Name und Bereiche.
public struct BereichsGruppe: Equatable, Sendable {
    public var key: String
    public var titel: String
    public var bereiche: [AdminSection]
}

extension AdminSection {
    /// Menüpunkt der Web-Oberfläche, zu dem der Bereich gehört (Menü frei anordnen).
    public var modul: String? {
        switch self {
        case .tasks: return nil
        case .todos: return "aufgaben"
        case .members, .applications, .occasions, .qualifications, .staff: return "mitglieder"
        case .bookings: return "belegung"
        case .meetings: return "versammlungen"
        case .events: return "termine"
        case .finance, .billing: return "finanzen"
        case .competitions: return "wettbewerbe"
        case .partners: return "geschaeftspartner"
        case .obligations: return "fristenkalender"
        }
    }


    /// Gruppe eines Bereichs; nil: „Zu erledigen“ steht für sich über den Gruppen.
    public var gruppe: VerwaltungGruppe? {
        switch self {
        case .tasks: return nil
        case .events, .todos, .obligations: return .planung
        case .members, .applications, .occasions, .qualifications, .staff: return .verein
        case .meetings, .bookings, .competitions: return .vereinsleben
        case .finance, .billing, .partners: return .finanzen
        }
    }

    public var titel: String {
        switch self {
        case .tasks: return tr("Zu erledigen")
        case .events: return tr("Termine")
        case .todos: return tr("Aufgaben verteilen")
        case .obligations: return tr("Fristenkalender")
        case .members: return tr("Mitglieder")
        case .applications: return tr("Mitgliedsanträge")
        case .meetings: return tr("Versammlungen")
        case .bookings: return tr("Belegung")
        case .occasions: return tr("Jubiläen und Geburtstage")
        case .qualifications: return tr("Qualifikationen")
        case .competitions: return tr("Wettbewerbe")
        case .finance: return tr("Kassenbuch")
        case .billing: return tr("Rechnungen")
        case .partners: return tr("Geschäftspartner")
        case .staff: return tr("Mitarbeitende")
        }
    }

    /// Untertitel von „Zu erledigen“: Datenänderungen, Fotos und Termine nennt er nur, wenn die
    /// Einheit Mitglieder oder Termine verwaltet (nicht im reinen Kassenbuch; wie Android `tasksHint`).
    public static func tasksHinweis(_ bereiche: [AdminSection]) -> String {
        bereiche.contains(.members) || bereiche.contains(.events)
            ? AdminSection.tasks.hinweis : tr("Was in der Verwaltung auf dich wartet")
    }

    /// Ein Satz dazu, was man in dem Bereich tut.
    public var hinweis: String {
        switch self {
        case .tasks: return tr("Datenänderungen, Fotos und Termine, die auf dich warten")
        case .events: return tr("Absagen, Rückmeldungen eintragen, neuer Termin")
        case .todos: return tr("Aufgaben anlegen, erledigen und wieder öffnen")
        case .obligations: return tr("Vereinspflichten mit Frist und Zuständigkeit")
        case .members: return tr("Suchen, anrufen, Mitgliedsakte öffnen")
        case .applications: return tr("Anträge prüfen, zustimmen, aufnehmen oder ablehnen")
        case .meetings: return tr("Versammlung leiten: Anwesenheit, Einlass per Ausweis, QR-Code, Abstimmungen")
        case .bookings: return tr("Anfragen für Räume und Plätze freigeben oder ablehnen")
        case .occasions: return tr("Geburtstage und Jubiläen der nächsten Wochen")
        case .qualifications: return tr("Nachweise, die bald ablaufen")
        case .competitions: return tr("Ergebnisse am Stand erfassen, auch ohne Empfang")
        case .finance: return tr("Kontostände, Buchungen, Beleg fotografieren")
        case .billing: return tr("Offene und bezahlte Rechnungen, bar kassieren")
        case .partners: return tr("Lieferanten, Sponsoren und Ansprechpartner nachschlagen")
        case .staff: return tr("Tätigkeit, Rufnummer und E-Mail nachschlagen")
        }
    }

    /// Strichsymbol eines Bereichs (gemeinsamer Symbolsatz beider Apps).
    public var symbol: Strichsymbol {
        switch self {
        case .tasks: return .zuErledigen
        case .todos: return .aufgaben
        case .members: return .mitglieder
        case .applications: return .antrag
        case .bookings: return .belegung
        case .meetings: return .versammlung
        case .events: return .termine
        case .finance: return .kassenbuch
        case .billing: return .rechnung
        case .occasions: return .jubilaeum
        case .competitions: return .wettbewerb
        case .partners: return .partner
        case .staff: return .ausweis
        case .qualifications: return .qualifikation
        case .obligations: return .frist
        }
    }
}

/// Was der Knopf „Neu“ auf der Startliste der Verwaltung anlegen kann.
public enum NeuAktion: String, CaseIterable, Identifiable, Sendable {
    case quittung, buchung, termin, aufgabe

    public var id: String { rawValue }

    public var titel: String {
        switch self {
        case .quittung: return tr("Neue Quittung")
        case .buchung: return tr("Neue Buchung")
        case .termin: return tr("Neuer Termin")
        case .aufgabe: return tr("Neue Aufgabe")
        }
    }

    public var symbol: Strichsymbol {
        switch self {
        case .quittung: return .rechnung
        case .buchung: return .kassenbuch
        case .termin: return .termine
        case .aufgabe: return .aufgaben
        }
    }
}

extension AdminUnit {
    /// Aktionen unter „Neu“ je nach Rechten. Ob Termine angelegt werden dürfen, weiß erst der
    /// Server; der Bereich „Termine“ öffnet das Formular nur dann.
    public var neuAktionen: [NeuAktion] {
        var liste: [NeuAktion] = []
        if !isDepartment, canEditFinance { liste += [.quittung, .buchung] }
        if showsEvents { liste.append(.termin) }
        if showsTodos { liste.append(.aufgabe) }
        return liste
    }
}

/// Was die oberste Ebene der Verwaltung zeigt, ohne Oberfläche prüfbar (`VerwaltungView`).
/// Gleiche Regel wie `verwaltungOberste` der Android-App, gleiche Fälle in den Tests.
public struct VerwaltungOberste: Equatable, Sendable {
    /// Reiter mit genau einem Bereich, den die Einheit hat: dieser Bereich statt der Startliste
    public var einzelBereich: AdminSection?
    /// Startliste mit „Neu“, „Zu erledigen“ und Kacheln: ohne Reiter oder im Reiter „Start“
    public var istStart: Bool
    /// Bereiche der Liste: alle der Einheit oder nur die des Reiters
    public var bereiche: [AdminSection]

    public init(sections: [AdminSection], reiter: VerwaltungReiter?) {
        if let reiter, reiter.einzeln, let bereich = reiter.bereiche.first, sections.contains(bereich) {
            einzelBereich = bereich
        } else {
            einzelBereich = nil
        }
        istStart = reiter == nil || reiter?.key == VerwaltungReiter.start
        bereiche = reiter.map { r in sections.filter { r.bereiche.contains($0) } } ?? sections
    }

    /// Gewählte Einheit; unbekannter oder fehlender Schlüssel: die erste
    public static func einheit(_ units: [AdminUnit], key: String?) -> AdminUnit {
        units.first { $0.key == key } ?? units[0]
    }

    /// Zeilen über den Bereichen, die die Startliste der Einheit zeigt
    public struct Kopf: Equatable, Sendable {
        /// „Ausweis prüfen“ und „Neu“
        public var arbeitsplatz: Bool
        /// „Zu erledigen“ mit Zähler (nicht während einer Suche)
        public var offenePunkte: Bool
        /// Kacheln der Startseite (nur Verein, nicht während einer Suche)
        public var kacheln: Bool
        /// Hinweis „Alles Weitere im Browser“ unter der Liste
        public var browserHinweis: Bool
    }

    public func kopf(_ unit: AdminUnit, suche: String) -> Kopf {
        Kopf(
            arbeitsplatz: istStart && (unit.canCheckCards || !unit.neuAktionen.isEmpty),
            offenePunkte: istStart && unit.sections.contains(.tasks) && suche.isEmpty,
            kacheln: istStart && !unit.isDepartment && suche.isEmpty,
            browserHinweis: !unit.sections.isEmpty && suche.isEmpty
        )
    }
}
