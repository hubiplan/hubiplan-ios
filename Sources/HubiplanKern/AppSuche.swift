import Foundation

/// Suche auf „Start“ ohne Oberfläche (V6): findet Bereiche der App, Termine und Mitteilungen in
/// dem, was auf dem Gerät liegt. StartView ruft nur `AppSuche.suche` auf. Dieselben Fälle prüft
/// die Android-App (`AppSucheTest`).
public enum AppSuche {
    /// Ab so vielen Buchstaben oder Ziffern sucht die App.
    public static let mindestens = 2

    /// Höchstens so viele Termine und Mitteilungen je Gruppe.
    public static let jeGruppe = 5

    /// Orte, die keine Bereiche von „Mein Bereich“ sind.
    public static let ausweis = "ausweis"
    public static let aufgaben = Vereinsreiter.aufgaben
    public static let noten = Vereinsreiter.noten

    /// Ob die Eingabe lang genug ist, dass die App sucht (sonst bleibt „Start“ stehen).
    public static func sucht(_ anfrage: String) -> Bool {
        NotenSuche.words(anfrage).reduce(0) { $0 + $1.count } >= mindestens
    }

    /// Rang eines Eintrags für die Anfrage, kleiner ist besser; `nil`: kein Treffer. Ohne Groß- und
    /// Kleinschreibung, Umlaute tolerant, Wortanfänge.
    /// 0 Titel beginnt so · 1 alle Wörter als Wortanfang im Titel · 2 alle Wörter als Wortanfang in
    /// Titel und `weitere` (Ort, Absender, Stichworte).
    public static func rang(_ anfrage: String, titel: String, weitere: [String] = []) -> Int? {
        guard sucht(anfrage) else { return nil }
        let tokens = NotenSuche.words(anfrage)
        let worte = NotenSuche.words(titel)
        if worte.joined(separator: " ").hasPrefix(tokens.joined(separator: " ")) { return 0 }
        if tokens.allSatisfy({ t in worte.contains { $0.hasPrefix(t) } }) { return 1 }
        let alle = worte + weitere.flatMap(NotenSuche.words)
        return tokens.allSatisfy({ t in alle.contains { $0.hasPrefix(t) } }) ? 2 : nil
    }

    /// Orte, die dieses Konto hat: Ausweis, die Bereiche von „Mein Bereich“ (Reihenfolge wie
    /// `IchGruppe.bereiche`), Aufgaben und Noten. „Helferdienste“ entfällt, wenn „Aufgaben“
    /// dasteht, wie unter „Verein“.
    public static func ziele(_ vorhanden: Set<String>, aufgaben zeigeAufgaben: Bool, noten zeigeNoten: Bool, ausweis zeigeAusweis: Bool) -> [String] {
        var ziele: [String] = zeigeAusweis ? [ausweis] : []
        ziele += IchGruppe.bereiche.filter { vorhanden.contains($0) && !(zeigeAufgaben && $0 == "helferdienste") }
        if zeigeAufgaben { ziele.append(aufgaben) }
        if zeigeNoten { ziele.append(noten) }
        return ziele
    }

    /// Name eines Ortes, wie er in der App steht.
    public static func titel(_ ziel: String) -> String {
        switch ziel {
        case ausweis: return tr("Ausweis")
        case aufgaben: return tr("Aufgaben")
        case noten: return tr("Noten")
        case "daten": return tr("Meine Daten")
        case "rechnungen": return tr("Rechnungen")
        case "nachweise": return tr("Beitragsnachweise")
        case "bestellungen": return tr("Bestellungen")
        case "verzehrkonto": return tr("Verzehrkonto")
        case "auslagen": return tr("Auslagen")
        case "training": return tr("Training")
        case "mannschaften": return tr("Mannschaften")
        case "ergebnisse": return tr("Wettbewerbe")
        case "abwesenheiten": return tr("Abwesenheiten")
        case "helferdienste": return tr("Helferdienste")
        case "belegung": return tr("Belegung")
        case "versammlungen": return tr("Versammlungen")
        case "dokumente": return tr("Dokumente")
        case "mitarbeiter": return tr("Mitarbeiter")
        default: return ""
        }
    }

    /// Wörter, unter denen man einen Ort auch sucht („Protokoll“ findet „Versammlungen“).
    public static func stichworte(_ ziel: String) -> [String] {
        switch ziel {
        case ausweis: return [tr("Mitgliedsausweis")]
        case aufgaben, "helferdienste": return [tr("Dienst"), tr("Schicht")]
        case noten: return [tr("Notenpult"), tr("Mappe")]
        case "versammlungen": return [tr("Protokoll"), tr("Sitzung"), tr("Abstimmung")]
        case "dokumente": return [tr("Satzung"), tr("Datei")]
        case "rechnungen": return [tr("Beitrag"), tr("Zahlung")]
        case "nachweise": return [tr("Ermäßigung"), tr("Bescheinigung")]
        case "training": return [tr("Anwesenheit"), tr("Schießbuch")]
        case "belegung": return [tr("Raum"), tr("Vereinsheim"), tr("Reservieren")]
        case "verzehrkonto": return [tr("Getränke"), tr("Strichliste")]
        case "auslagen": return [tr("Erstattung"), tr("Kassenbon")]
        case "daten": return [tr("Adresse"), tr("Bankverbindung"), tr("Telefon")]
        case "abwesenheiten": return [tr("Urlaub")]
        case "ergebnisse": return [tr("Rangliste")]
        case "mannschaften": return [tr("Spiel"), tr("Aufstellung")]
        case "bestellungen": return [tr("Kleidung")]
        default: return []
        }
    }

    /// Ergebnis der Suche, in dieser Reihenfolge gezeigt: Bereiche, Termine, Mitteilungen.
    public struct Ergebnis: Equatable, Sendable {
        public var ziele: [String] = []
        public var termine: [Occurrence] = []
        public var mitteilungen: [CircularItem] = []
        public var leer: Bool { ziele.isEmpty && termine.isEmpty && mitteilungen.isEmpty }
    }

    /// Sortiert nach Rang; bei gleichem Rang bleibt die Reihenfolge der Liste (Termine nach Datum).
    private static func treffer<T>(_ liste: [T], _ rang: (T) -> Int?) -> [T] {
        liste.enumerated()
            .compactMap { eintrag in rang(eintrag.element).map { (eintrag.offset, eintrag.element, $0) } }
            .sorted { ($0.2, $0.0) < ($1.2, $1.0) }
            .map(\.1)
    }

    private static func einmal<T, K: Hashable>(_ liste: [T], _ schluessel: (T) -> K) -> [T] {
        var gesehen: Set<K> = []
        return liste.filter { gesehen.insert(schluessel($0)).inserted }
    }

    /// Sucht `anfrage` in `ziele`, `termine` und `mitteilungen`. Termine und Mitteilungen höchstens
    /// `jeGruppe` je Gruppe, jeder Termin nur einmal.
    public static func suche(_ anfrage: String, ziele: [String], termine: [Occurrence], mitteilungen: [CircularItem]) -> Ergebnis {
        Ergebnis(
            ziele: treffer(ziele) { rang(anfrage, titel: titel($0), weitere: stichworte($0)) },
            termine: Array(treffer(einmal(termine, \.key)) {
                rang(anfrage, titel: $0.title, weitere: [$0.location, $0.category?.name ?? ""])
            }.prefix(jeGruppe)),
            mitteilungen: Array(treffer(einmal(mitteilungen, \.id)) {
                rang(anfrage, titel: $0.subject, weitere: [$0.sender, $0.kindLabel])
            }.prefix(jeGruppe))
        )
    }
}
