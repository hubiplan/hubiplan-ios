import Foundation

/// Vereinsfarben einer Einheit, wie sie HUBIplan liefert (`#RRGGBB`).
public struct ClubTheme: Codable, Equatable, Sendable {
    public var primary: String
    public var onPrimary: String
    public var accent: String
    public var onAccent: String

    enum CodingKeys: String, CodingKey {
        case primary, accent
        case onPrimary = "on_primary"
        case onAccent = "on_accent"
    }

    public init(primary: String, onPrimary: String = "", accent: String = "", onAccent: String = "") {
        self.primary = primary
        self.onPrimary = onPrimary
        self.accent = accent
        self.onAccent = onAccent
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        primary = try c.decodeIfPresent(String.self, forKey: .primary) ?? ""
        onPrimary = try c.decodeIfPresent(String.self, forKey: .onPrimary) ?? ""
        accent = try c.decodeIfPresent(String.self, forKey: .accent) ?? ""
        onAccent = try c.decodeIfPresent(String.self, forKey: .onAccent) ?? ""
    }
}

/// Vereinsfarbe als Farbe für Knöpfe, Links und Hervorhebungen der App (UX-Evaluation 04.12.2026,
/// wie Android `colorSchemeFor`): auf allen Flächen mindestens 4,5 : 1. Helle Vereinsfarben werden
/// im hellen Modus abgedunkelt, im dunklen Modus gilt ein hellerer Ton derselben Farbe. Ohne
/// Vereinsfarbe gilt Hubi-Grün statt des Standardblaus von Apple (4,02 : 1 auf Weiß).
public enum Vereinsfarbe {
    /// Hubi-Grün wie in HUBIplan und der Android-App
    public static let standard = "#0e7c66"
    public static let mindestKontrast = 4.5

    /// Flächen, auf denen die Farbe als Schrift stehen kann: Grund und Karte der Gestaltung und
    /// die gruppierten Listen von iOS.
    public static func flaechen(dunkel: Bool, primaer: String? = nil) -> [String] {
        let n = Design.neutral(dunkel: dunkel, primaer: primaer)
        return dunkel
            ? [n.grund, n.karte, "#000000", "#1c1c1e", "#2c2c2e"]
            : [n.grund, n.karte, "#ffffff", "#f2f2f7"]
    }

    /// Farbe für die Oberfläche (`.tint`) als `#rrggbb`.
    public static func tint(_ theme: ClubTheme?, dunkel: Bool) -> String {
        let roh = normalisiert(theme?.primary) ?? standard
        // Auf dem mit der Vereinsfarbe getönten Grund (moderner Look) wie auf dem neutralen
        let flaechen = flaechen(dunkel: dunkel) + flaechen(dunkel: dunkel, primaer: roh)
        return dunkel
            ? mitKontrast(mischen(roh, "#ffffff", 0.45), flaechen, richtung: "#ffffff")
            : mitKontrast(roh, flaechen, richtung: "#000000")
    }

    /// Schrift auf Hauptknöpfen (`.borderedProminent`), deren Fläche die Farbe aus `tint` ist
    /// (wie Android `onPrimary`). Im hellen Modus die gewünschte Schrift des Vereins oder Weiß,
    /// sofern lesbar; im dunklen Modus ist die Fläche aufgehellt, dann gilt fast Schwarz
    /// (Simulator-Prüfung 09.12.2026: Weiß auf #8ac1b8 hatte nur 2,0 : 1).
    public static func knopfSchrift(_ theme: ClubTheme?, dunkel: Bool) -> String {
        let flaeche = tint(theme, dunkel: dunkel)
        if dunkel { return schrift(auf: flaeche, gewuenscht: nil) }
        return schrift(auf: flaeche, gewuenscht: normalisiert(theme?.onPrimary) ?? "#ffffff")
    }

    /// Schrift auf einer Fläche in Vereinsfarbe (Ausweis): die gewünschte Schriftfarbe, wenn sie
    /// mindestens 4,5 : 1 erreicht, sonst Weiß oder fast Schwarz (wie Android `readableOn`).
    public static func schrift(auf flaeche: String?, gewuenscht: String?) -> String {
        let grund = normalisiert(flaeche) ?? standard
        if let wunsch = normalisiert(gewuenscht), (Design.kontrast(wunsch, grund) ?? 0) >= mindestKontrast { return wunsch }
        let dunkel = (Design.kontrast(grund, "#1d2421") ?? 0) >= mindestKontrast ? "#1d2421" : "#000000"
        return (Design.kontrast(grund, "#ffffff") ?? 0) >= (Design.kontrast(grund, dunkel) ?? 0) ? "#ffffff" : dunkel
    }

    /// Fläche in Vereinsfarbe mit lesbarer Schrift (Karte „Als Nächstes“, wie Android `brandFor`):
    /// im Dunkelmodus helle Vereinsfarben so weit abgedunkelt, bis weiße Schrift lesbar ist; dann
    /// gilt immer Weiß. Sonst die gewünschte Schrift des Vereins, sofern sie 4,5 : 1 erreicht.
    public static func flaeche(_ theme: ClubTheme?, dunkel: Bool) -> (flaeche: String, schrift: String) {
        let roh = normalisiert(theme?.primary) ?? standard
        let flaeche = dunkel ? mitKontrast(roh, ["#ffffff"], richtung: "#000000") : roh
        if dunkel && flaeche != roh { return (flaeche, "#ffffff") }
        return (flaeche, schrift(auf: flaeche, gewuenscht: theme?.onPrimary))
    }

    /// `#RRGGBB` (auch ohne `#`) klein geschrieben mit `#`; nil bei ungültiger Angabe.
    static func normalisiert(_ hex: String?) -> String? {
        guard let rgb = Farbe.rgb(hex) else { return nil }
        return hexText(rgb.red, rgb.green, rgb.blue)
    }

    static func hexText(_ r: Double, _ g: Double, _ b: Double) -> String {
        func kanal(_ v: Double) -> String {
            let wert = Int((min(max(v, 0), 1) * 255).rounded(.down))
            return String(format: "%02x", wert)
        }
        return "#" + kanal(r) + kanal(g) + kanal(b)
    }

    /// Mischung wie Android `mix`: `anteil` 0 = `basis`, 1 = `andere`.
    static func mischen(_ basis: String, _ andere: String, _ anteil: Double) -> String {
        guard let a = Farbe.rgb(basis), let b = Farbe.rgb(andere) else { return basis }
        func m(_ x: Double, _ y: Double) -> Double {
            // ganzzahlig wie Android, damit beide Apps dieselben Töne treffen
            (x * 255 * (1 - anteil) + y * 255 * anteil).rounded(.down) / 255
        }
        return hexText(m(a.red, b.red), m(a.green, b.green), m(a.blue, b.blue))
    }

    /// In 5-%-Schritten zu `richtung` mischen, bis der Kontrast auf allen Flächen reicht.
    static func mitKontrast(_ farbe: String, _ flaechen: [String], richtung: String, ziel: Double = mindestKontrast) -> String {
        for schritt in 0...20 {
            let c = mischen(farbe, richtung, Double(schritt) * 0.05)
            if flaechen.allSatisfy({ (Design.kontrast(c, $0) ?? 0) >= ziel }) { return c }
        }
        return normalisiert(richtung) ?? richtung
    }
}
