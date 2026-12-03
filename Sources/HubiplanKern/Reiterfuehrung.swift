import Foundation

/// Welcher Reiter gilt, wenn sich Rechte oder Inhalte ändern, ohne Oberfläche (HauptView ruft
/// diese Funktionen nur auf). Dieselben Fälle prüft die Android-App (`ReiterfuehrungTest`).
/// Rückgabe: der Reiter, auf den gewechselt wird, oder nil, wenn er bleiben kann.
public enum Reiterfuehrung {
    /// Kennung eines Reiters der Verwaltung, wenn das Konto nur verwaltet („v:start“, „v:ich“ …)
    public static func verwaltungsReiter(_ key: String) -> String { "v:\(key)" }

    /// Nur Verwaltung: nicht auf einem Reiter bleiben, den es (in dieser Einheit) nicht gibt; sonst
    /// keiner der Verwaltungsreiter.
    public static func verwaltungKorrektur(tab: String, nurVerwaltung: Bool, reiter: [String]) -> String? {
        guard nurVerwaltung else { return tab.hasPrefix("v:") ? "start" : nil }
        let erlaubt = reiter.map(verwaltungsReiter) + [verwaltungsReiter(VerwaltungReiter.ich)]
        return erlaubt.contains(tab) ? nil : verwaltungsReiter(VerwaltungReiter.start)
    }

    /// Konto ohne Inhalt: nur „Start“ und „Mein Konto“; kommt Inhalt dazu, zurück zu „Start“.
    public static func leerKorrektur(tab: String, leer: Bool) -> String? {
        if leer { return tab == "konto" || tab == "start" ? nil : "start" }
        return tab == "konto" ? "start" : nil
    }

    /// Der fünfte Reiter wechselt (Rechte entzogen, andere Wahl): nicht auf einem Reiter bleiben,
    /// den es in der Leiste nicht mehr gibt.
    public static func leistenKorrektur(tab: String, nurVerwaltung: Bool, leiste: [String]) -> String? {
        if nurVerwaltung || leiste.contains(tab) { return nil }
        return "start"
    }
}
