import Foundation

/// Leiste „Heute und Verein“ ohne Oberfläche: welche Reiter unten stehen und welcher Bereich unter
/// „Ich“ und welcher unter „Verein“ steht. HauptView, AusweisView und VereinView rufen diese
/// Funktionen nur auf. Dieselben Fälle prüft die Android-App (`VereinsreiterTest`).
public enum Vereinsreiter {
    /// Die fünf Reiter der Leiste, für alle gleich: Start, Termine, Neues, Verein, Ich. Kein Reiter
    /// je Rolle mehr; Noten und Aufgaben stehen unter „Verein“, die Verwaltung unter „Ich“.
    public static let leiste = ["start", "termine", "mitteilungen", "verein", "ausweis"]

    /// Zeile unter „Verein“, die einen eigenen Bereich mit eigener Navigation öffnet.
    public static let aufgaben = "aufgaben"
    public static let noten = "noten"

    /// Reiter, in dem eine Gruppe steht: Geld und Meine Daten unter „Ich“, der Rest unter „Verein“.
    public static func gruppenReiter(_ gruppe: IchGruppe) -> String {
        switch gruppe {
        case .geld, .daten: return "ausweis"
        case .mitmachen, .verein: return "verein"
        }
    }

    /// Reiter, in dem ein Bereich steht; Pinnwand und Umfragen stehen im Reiter „Neues“.
    public static func bereichsReiter(_ bereich: String) -> String {
        IchGruppe.gruppe(bereich).map(gruppenReiter) ?? "mitteilungen"
    }

    /// Reiter der Leiste für einen früher eigenen Reiter (gemerkter Reiter, Vorführmodus): Noten
    /// und Aufgaben gehören zu „Verein“, die Verwaltung zu „Ich“.
    public static func leistenReiter(_ reiter: String) -> String {
        switch reiter {
        case noten, aufgaben: return "verein"
        case "verwaltung": return "ausweis"
        default: return reiter
        }
    }

    /// Gruppen unter „Ich“: Geld und Meine Daten; leere Gruppen fallen weg.
    public static func ichGruppen(_ vorhanden: Set<String>) -> [(gruppe: IchGruppe, bereiche: [String])] {
        IchGruppe.gruppen(vorhanden).filter { gruppenReiter($0.gruppe) == "ausweis" }
    }

    /// Gruppen unter „Verein“: „Mitmachen“ mit Aufgaben vorn und Noten hinten, dann Versammlungen
    /// und Dokumente. „Helferdienste“ entfällt, wenn „Aufgaben“ dasteht: Sie führen dorthin.
    public static func vereinGruppen(_ vorhanden: Set<String>, aufgaben zeigeAufgaben: Bool, noten zeigeNoten: Bool) -> [(gruppe: IchGruppe, zeilen: [String])] {
        let gruppen = IchGruppe.gruppen(vorhanden).filter { gruppenReiter($0.gruppe) == "verein" }
        var ergebnis: [(gruppe: IchGruppe, zeilen: [String])] = []
        for gruppe in [IchGruppe.mitmachen, .verein] {
            var zeilen = gruppen.first { $0.gruppe == gruppe }?.bereiche ?? []
            if gruppe == .mitmachen {
                if zeigeAufgaben { zeilen = [aufgaben] + zeilen.filter { $0 != "helferdienste" } }
                if zeigeNoten { zeilen.append(noten) }
            }
            if !zeilen.isEmpty { ergebnis.append((gruppe: gruppe, zeilen: zeilen)) }
        }
        return ergebnis
    }

    /// Überschrift einer Gruppe im Reiter „Verein“: dort nicht noch einmal „Verein“.
    public static func gruppenTitel(_ gruppe: IchGruppe) -> String {
        gruppe == .verein ? tr("Versammlungen und Dokumente") : gruppe.titel
    }
}
