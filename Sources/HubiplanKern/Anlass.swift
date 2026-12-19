import Foundation

// Anlasskarten oben in „Zu tun“ (Teile aus Konzept C, 19.12.2026), wie die Android-App
// (`logik/Anlass.kt`): Statt fester Arbeitsplätze je Amt zeigt die Verwaltung, was heute ansteht,
// und den Schritt dazu. Ein Tipp auf die Karte öffnet den Termin bzw. die Versammlung; Einlass
// und Kasse stehen als Knöpfe darunter. Dieselben Fälle prüft die Android-App in `AnlassTest`.

/// Ein Termin der Einheit, der heute noch läuft oder beginnt (`admin/u/<Einheit>/today/`).
public struct AnlassItem: Decodable, Equatable, Sendable, Identifiable {
    public var kind: String
    public var title: String
    public var eventId: Int
    public var startsAt: String
    public var endsAt: String
    /// Serien: Beginn laut Regel, sonst nil
    public var originalStart: String?
    public var allDay: Bool
    public var running: Bool
    public var meetingId: Int?
    public var checkin: Bool
    public var till: Bool

    public var id: String { "\(eventId)-\(originalStart ?? startsAt)" }

    enum CodingKeys: String, CodingKey {
        case kind, title, running, checkin, till
        case eventId = "event_id"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case originalStart = "original_start"
        case allDay = "all_day"
        case meetingId = "meeting_id"
    }

    public init(
        kind: String = "event", title: String = "", eventId: Int = 0, startsAt: String = "", endsAt: String = "",
        originalStart: String? = nil, allDay: Bool = false, running: Bool = false, meetingId: Int? = nil,
        checkin: Bool = false, till: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.eventId = eventId
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.originalStart = originalStart
        self.allDay = allDay
        self.running = running
        self.meetingId = meetingId
        self.checkin = checkin
        self.till = till
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "event"
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        eventId = try c.decodeIfPresent(Int.self, forKey: .eventId) ?? 0
        startsAt = try c.decodeIfPresent(String.self, forKey: .startsAt) ?? ""
        endsAt = try c.decodeIfPresent(String.self, forKey: .endsAt) ?? ""
        originalStart = try c.decodeIfPresent(String.self, forKey: .originalStart)
        allDay = try c.decodeIfPresent(Bool.self, forKey: .allDay) ?? false
        running = try c.decodeIfPresent(Bool.self, forKey: .running) ?? false
        meetingId = try c.decodeIfPresent(Int.self, forKey: .meetingId)
        checkin = try c.decodeIfPresent(Bool.self, forKey: .checkin) ?? false
        till = try c.decodeIfPresent(Bool.self, forKey: .till) ?? false
    }
}

public struct AnlassListe: Decodable, Sendable {
    public var items: [AnlassItem]

    enum CodingKeys: String, CodingKey { case items }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([AnlassItem].self, forKey: .items) ?? []
    }
}

/// Schritte einer Anlasskarte.
public enum AnlassSchritt: String, Sendable {
    case termin
    case versammlung
    case einlass
    case kasse
}

public enum Anlass {
    /// Was ein Tipp auf die Karte öffnet: die Versammlung zum Leiten, sonst den Termin.
    public static func ziel(_ item: AnlassItem) -> AnlassSchritt {
        item.meetingId != nil ? .versammlung : .termin
    }

    /// Knöpfe unter der Karte, in dieser Reihenfolge: Einlass vor Kasse.
    public static func knoepfe(_ item: AnlassItem) -> [AnlassSchritt] {
        (item.checkin ? [.einlass] : []) + (item.till ? [.kasse] : [])
    }

    public static func label(_ schritt: AnlassSchritt) -> String {
        switch schritt {
        case .termin: tr("Termin öffnen")
        case .versammlung: tr("Versammlung leiten")
        case .einlass: tr("Einlass")
        case .kasse: tr("Kasse öffnen")
        }
    }

    /// Zeile über dem Titel: „Läuft gerade“, „Heute ganztägig“ oder „Heute 18:00 Uhr“
    /// (englisch „Today 18:00“). Uhrzeit in der Zone des Geräts wie in der Terminliste.
    public static func wann(_ item: AnlassItem, timeZone: TimeZone = .current) -> String {
        if item.running { return tr("Läuft gerade") }
        if item.allDay { return tr("Heute ganztägig") }
        guard let beginn = isoDatum(item.startsAt) else { return tr("Heute") }
        let format = DateFormatter()
        format.locale = Locale(identifier: "de_DE")
        format.timeZone = timeZone
        format.dateFormat = "HH:mm"
        return tr("Heute {zeit} Uhr", ["zeit": format.string(from: beginn)])
    }

    static func isoDatum(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime]
        if let d = format.date(from: text) { return d }
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format.date(from: text)
    }
}

extension VerwaltungReiter {
    /// „Bereich merken“ (Teile aus Konzept C): Die Verwaltung öffnet im zuletzt in der Leiste
    /// gewählten Reiter. „Ich“ und „Mitglied“ zählen nicht, das sind keine Bereiche der
    /// Verwaltung. Gibt es den gemerkten Reiter nicht mehr, gilt wie sonst „Zu tun“.
    public static func merkbar(_ key: String) -> Bool { key != ich && key != mitglied }

    /// Reiter beim Öffnen der Verwaltung: der gemerkte, sonst „Zu tun“.
    public static func startReiter(gemerkt: String?) -> String {
        guard let gemerkt, merkbar(gemerkt) else { return start }
        return gemerkt
    }
}
