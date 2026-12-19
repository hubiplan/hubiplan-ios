import Foundation

/// Einstellung „Große Ansicht“ (V8), wie in der Android-App: Text 17 statt 15 Punkte zusätzlich zu
/// „Dynamischer Text“ des Geräts, Zeilen und Tippziele mindestens 56 Punkte. Werte aus `werte.json`
/// (`schrift.grosseAnsicht`). Dieselben Fälle prüft die Android-App in `GrosseAnsichtTest`.
public enum GrosseAnsicht {
    /// Schlüssel der Einstellung auf dem Gerät
    public static let schluessel = "grosse_ansicht"
    /// Textgröße ohne und mit großer Ansicht (Stufe „text“ der Werte-Datei)
    public static let textGroesse = 15
    public static let text = 17
    /// Mindesthöhe von Zeilen und Tippzielen
    public static let ziel = 56.0

    /// Stufe „Dynamischer Text“, gezählt wie `DynamicTypeSize.allCases` (0 = xSmall, 3 = large,
    /// 6 = xxxLarge, 7–11 = Bedienungshilfen). Die große Ansicht geht eine Stufe höher (large → xLarge:
    /// Text 17 → 19 Punkte, etwa der Faktor 17/15), höchstens bis xxxLarge; steht das Gerät schon
    /// darüber, gilt das Gerät. Kleiner als das Gerät wird die Schrift nie.
    public static let hoechsteStufe = 6

    public static func stufe(_ geraet: Int, an: Bool) -> Int {
        guard an else { return geraet }
        return max(geraet, min(geraet + 1, hoechsteStufe))
    }
}
