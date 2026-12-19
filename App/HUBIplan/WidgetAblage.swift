import Foundation
import HubiplanKern
import WidgetKit

/// Ziel aus einem Widget: Termin zeigen, mit `antwort` ("yes"/"no") erst nach Rückfrage senden.
struct WidgetZiel: Equatable {
    let key: String
    let antwort: String?
    /// Zweimal derselbe Tipp öffnet den Termin auch zweimal
    let nr = UUID()
}

/// Stand der Widgets in der App-Gruppe, die App und Widgets teilen (V7). Ohne eingerichtete
/// App-Gruppe bleibt er in der App, und die Widgets zeigen „Keine anstehenden Termine.“
enum WidgetAblage {
    static var ablage: UserDefaults { UserDefaults(suiteName: WidgetLink.gruppe) ?? .standard }

    static func schreiben(_ stand: WidgetStand) {
        // Der Vorführmodus zeigt erfundene Daten; die gehören nicht auf den Home-Bildschirm
        guard !Demo.active else { return }
        if WidgetSpeicher.schreiben(stand, in: ablage) { WidgetCenter.shared.reloadAllTimelines() }
    }

    static func leeren(konto: String) {
        guard !Demo.active else { return }
        if WidgetSpeicher.leeren(konto: konto, in: ablage) { WidgetCenter.shared.reloadAllTimelines() }
    }
}
