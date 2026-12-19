import Foundation

/*
 * Widgets auf dem Home-Bildschirm (V7): „Nächster Termin“ mit Zusagen und Absagen und „Ausweis“.
 * Hier stehen die Regeln ohne Oberfläche (WidgetTests; dieselben Fälle prüft die Android-App in
 * WidgetTest) und der kleine Stand, den die Widgets zeigen. Er liegt nur auf dem Gerät (in der
 * App-Gruppe, die App und Widgets teilen) und enthält keine Namen anderer Mitglieder.
 */

/// Ein Termin, wie ihn das Widget „Nächster Termin“ zeigt.
public struct WidgetTermin: Codable, Equatable, Sendable {
    public var konto: String
    public var zugang: Int
    public var key: String
    public var termin: Int
    public var titel: String
    public var beginn: String
    public var ende: String
    public var ganztags: Bool
    public var ort: String
    /// Rückmeldung erbeten (und nicht abgesagt)
    public var rueckmeldung: Bool
    public var frist: String?
    /// "yes", "no", "maybe" oder nil (noch keine Antwort)
    public var antwort: String?

    public init(
        konto: String, zugang: Int, key: String, termin: Int, titel: String, beginn: String, ende: String,
        ganztags: Bool = false, ort: String = "", rueckmeldung: Bool = false, frist: String? = nil, antwort: String? = nil
    ) {
        self.konto = konto
        self.zugang = zugang
        self.key = key
        self.termin = termin
        self.titel = titel
        self.beginn = beginn
        self.ende = ende
        self.ganztags = ganztags
        self.ort = ort
        self.rueckmeldung = rueckmeldung
        self.frist = frist
        self.antwort = antwort
    }
}

/// Stand beider Widgets: die nächsten Termine (für die Zeitleiste des Widgets) und der Name des Vereins.
public struct WidgetStand: Codable, Equatable, Sendable {
    public var termine: [WidgetTermin]
    public var verein: String

    public init(termine: [WidgetTermin] = [], verein: String = "") {
        self.termine = termine
        self.verein = verein
    }
}

public enum WidgetRegeln {
    /// So viele kommende Termine liegen im Stand, damit das Widget ohne App weiterblättern kann.
    public static let vorrat = 3

    private static func zeit(_ iso: String?) -> Date? { iso.flatMap(Zeit.parse) }

    /// Noch nicht zu Ende (unlesbare Zeit zählt als kommend).
    private static func offen(_ ende: String, _ jetzt: Date) -> Bool {
        guard let ende = zeit(ende) else { return true }
        return ende > jetzt
    }

    /// Nächster Termin fürs Widget: nicht abgesagt und noch nicht zu Ende; die Liste ist nach Beginn sortiert.
    public static func naechster(_ termine: [Occurrence], jetzt: Date) -> Occurrence? {
        termine.first { !$0.isCancelled && offen($0.endsAt, jetzt) }
    }

    /// Zusagen und Absagen direkt im Widget: Rückmeldung erbeten, noch keine Antwort, Frist offen.
    public static func antworten(_ termin: Occurrence, jetzt: Date) -> Bool {
        termin.rsvpEnabled && !termin.isCancelled && termin.myResponse == nil &&
            (zeit(termin.rsvpDeadline).map { $0 > jetzt } ?? true)
    }

    /// Dasselbe für einen Termin aus dem Stand (das Widget prüft es zu jedem Zeitpunkt seiner Zeitleiste).
    public static func antworten(_ termin: WidgetTermin, jetzt: Date) -> Bool {
        termin.rueckmeldung && termin.antwort == nil && (zeit(termin.frist).map { $0 > jetzt } ?? true)
    }

    /// Stand für einen Zugang: die nächsten Termine aus `termine` und der Name des Vereins.
    public static func stand(konto: String, zugang: Int, verein: String, termine: [Occurrence], jetzt: Date) -> WidgetStand {
        let kommend = termine.filter { !$0.isCancelled && offen($0.endsAt, jetzt) }.prefix(vorrat)
        return WidgetStand(
            termine: kommend.map { t in
                WidgetTermin(
                    konto: konto, zugang: zugang, key: t.key, termin: t.eventId, titel: t.title,
                    beginn: t.startsAt, ende: t.endsAt, ganztags: t.allDay, ort: t.location,
                    rueckmeldung: t.rsvpEnabled, frist: t.rsvpDeadline, antwort: t.myResponse
                )
            },
            verein: verein
        )
    }

    /// Termin, den das Widget zum Zeitpunkt `jetzt` zeigt (nil: keiner mehr im Stand).
    public static func aktuell(_ stand: WidgetStand, jetzt: Date) -> WidgetTermin? {
        stand.termine.first { offen($0.ende, jetzt) }
    }

    /// Zeitpunkte, zu denen sich das Widget ändert: Ende eines Termins und Ablauf einer Frist.
    public static func wechsel(_ stand: WidgetStand, jetzt: Date) -> [Date] {
        let zeiten = stand.termine.flatMap { t in [zeit(t.ende), t.rueckmeldung ? zeit(t.frist) : nil] }
        return Array(Set(zeiten.compactMap { $0 }.filter { $0 > jetzt })).sorted()
    }

    /// Nach einer Zu- oder Absage: Knöpfe weg, die Antwort steht da.
    public static func beantwortet(_ stand: WidgetStand, key: String, antwort: String) -> WidgetStand {
        var neu = stand
        for i in neu.termine.indices where neu.termine[i].key == key {
            neu.termine[i].antwort = antwort
        }
        return neu
    }
}

/// Links der Widgets in die App. Ein Knopf im Widget sendet nichts selbst: Die App fragt nach,
/// bevor sie eine Zu- oder Absage schickt (ein fremder Link darf nichts ohne Rückfrage auslösen).
public enum WidgetLink: Equatable, Sendable {
    /// Termin zeigen; mit `antwort` ("yes" oder "no") nach Rückfrage zu- oder absagen
    case termin(konto: String, key: String, antwort: String?)
    case ausweis

    /// App-Gruppe, über die App und Widgets den Stand teilen.
    public static let gruppe = "group.de.hubiplan.app"

    public var url: URL {
        var parts = URLComponents()
        parts.scheme = "hubiplan"
        parts.host = "widget"
        switch self {
        case let .termin(konto, key, antwort):
            parts.path = "/termin"
            parts.queryItems = [URLQueryItem(name: "konto", value: konto), URLQueryItem(name: "k", value: key)]
                + (antwort.map { [URLQueryItem(name: "a", value: $0)] } ?? [])
        case .ausweis:
            parts.path = "/ausweis"
        }
        return parts.url ?? URL(string: "hubiplan://widget")!
    }

    /// Link eines Widgets; nil bei allem anderen (auch bei unbekannten Antworten).
    public static func parse(_ url: URL) -> WidgetLink? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "hubiplan", parts.host == "widget"
        else { return nil }
        let wert = { (name: String) in parts.queryItems?.first(where: { $0.name == name })?.value }
        switch parts.path {
        case "/ausweis":
            return .ausweis
        case "/termin":
            guard let konto = wert("konto"), !konto.isEmpty, let key = wert("k"), !key.isEmpty else { return nil }
            let antwort = wert("a")
            if let antwort, !["yes", "no"].contains(antwort) { return nil }
            return .termin(konto: konto, key: key, antwort: antwort)
        default:
            return nil
        }
    }
}

/// Ablage des Stands (nur für die Widgets).
public enum WidgetSpeicher {
    static let schluessel = "widgetStand"

    public static func lesen(_ ablage: UserDefaults) -> WidgetStand {
        guard let daten = ablage.data(forKey: schluessel),
              let stand = try? JSONDecoder().decode(WidgetStand.self, from: daten)
        else { return WidgetStand() }
        return stand
    }

    /// Speichern; true, wenn sich etwas geändert hat (nur dann die Widgets neu zeichnen).
    @discardableResult
    public static func schreiben(_ stand: WidgetStand, in ablage: UserDefaults) -> Bool {
        guard lesen(ablage) != stand || ablage.data(forKey: schluessel) == nil,
              let daten = try? JSONEncoder().encode(stand)
        else { return false }
        ablage.set(daten, forKey: schluessel)
        return true
    }

    /// Beim Abmelden: nichts mehr von diesem Konto zeigen.
    @discardableResult
    public static func leeren(konto: String, in ablage: UserDefaults) -> Bool {
        guard lesen(ablage).termine.contains(where: { $0.konto == konto }) else { return false }
        return schreiben(WidgetStand(), in: ablage)
    }
}
