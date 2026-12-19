import Foundation

/// Kassenmodus am Fest (V9, UI-/UX-Audit M-05), wie in der Android-App (`logik/Kassenmodus.kt`):
/// Quittung oder Einlass im Vollbild, ohne Reiterleiste und Zurück, der Bildschirm bleibt an. Ende
/// mit einem Tipp; die Sperre nach 5 Minuten Pause bleibt unverändert und beendet den Modus.
/// Dieselben Fälle prüft die Android-App in `KassenmodusTest`.
public enum KassenOrt: String, Sendable {
    case quittung
    case einlass
}

public enum KassenZurueck: Sendable {
    /// Kein Kassenmodus: Zurück verlässt die Ansicht wie sonst
    case verlassen
    /// Quittung: gleich die nächste Quittung
    case naechste
    /// Einlass: in der Liste bleiben
    case bleiben
}

public enum Kassenmodus {
    /// Bleibt der Kassenmodus an? Nur entsperrt und solange Quittung bzw. Einlass offen sind.
    public static func bleibtAn(_ ort: KassenOrt?, entsperrt: Bool, quittungOffen: Bool, einlassOffen: Bool) -> Bool {
        switch ort {
        case nil: false
        case .quittung: entsperrt && quittungOffen
        case .einlass: entsperrt && einlassOffen
        }
    }

    /// Reiterleiste und Kopf nur außerhalb des Kassenmodus
    public static func zeigtLeiste(_ ort: KassenOrt?) -> Bool { ort == nil }

    public static func zurueck(_ ort: KassenOrt?) -> KassenZurueck {
        switch ort {
        case nil: .verlassen
        case .quittung: .naechste
        case .einlass: .bleiben
        }
    }
}
