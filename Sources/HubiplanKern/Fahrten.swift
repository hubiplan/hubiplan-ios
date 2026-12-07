import Foundation

// Fahrgemeinschaften zu einem Termin (Modul „rides“, hubiplan docs/fahrgemeinschaften.md):
// `GET/POST/DELETE /api/portal/<Zugang>/events/<Termin>/rides/?date=`. Jede Antwort ist die
// Übersicht eines Termintags. Ohne Modul antwortet der Server mit 404; dann zeigt die App nichts.
// Verhalten wie in der Android-App (`RidesSection`).

public struct RideOffer: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var driverName: String
    public var seats: Int
    public var free: Int
    public var meetingPoint: String
    public var departsAt: String?
    public var note: String
    public var passengers: [String]
    public var mine: Bool
    public var joined: Bool

    enum CodingKeys: String, CodingKey {
        case id, seats, free, note, passengers, mine, joined
        case driverName = "driver_name"
        case meetingPoint = "meeting_point"
        case departsAt = "departs_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        driverName = try c.decodeIfPresent(String.self, forKey: .driverName) ?? ""
        seats = try c.decodeIfPresent(Int.self, forKey: .seats) ?? 0
        free = try c.decodeIfPresent(Int.self, forKey: .free) ?? 0
        meetingPoint = try c.decodeIfPresent(String.self, forKey: .meetingPoint) ?? ""
        departsAt = try c.decodeIfPresent(String.self, forKey: .departsAt)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        passengers = try c.decodeIfPresent([String].self, forKey: .passengers) ?? []
        mine = try c.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        joined = try c.decodeIfPresent(Bool.self, forKey: .joined) ?? false
    }

    /// „2 von 3 Plätzen frei · Abfahrt 17:30 · Treffpunkt: Vereinsheim“, wie Android.
    public var summary: String {
        var parts = [free > 0 ? tr("{n} von {seats} Plätzen frei", ["n": free, "seats": seats]) : tr("voll")]
        if let departsAt { parts.append(tr("Abfahrt {time}", ["time": departsAt])) }
        if !meetingPoint.isEmpty { parts.append(tr("Treffpunkt: {place}", ["place": meetingPoint])) }
        return parts.joined(separator: " · ")
    }
}

public struct RideSearch: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var place: String
    public var note: String
    public var mine: Bool

    enum CodingKeys: String, CodingKey { case id, name, place, note, mine }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        place = try c.decodeIfPresent(String.self, forKey: .place) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        mine = try c.decodeIfPresent(Bool.self, forKey: .mine) ?? false
    }
}

public struct RideDay: Decodable, Equatable, Sendable {
    public var date: String
    public var offers: [RideOffer]
    public var requests: [RideSearch]
    public var driving: Bool
    public var seat: Int?
    public var searching: Bool
    public var open: Bool
    public var closedReason: String

    enum CodingKeys: String, CodingKey {
        case date, offers, requests, driving, seat, searching, open
        case closedReason = "closed_reason"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        offers = try c.decodeIfPresent([RideOffer].self, forKey: .offers) ?? []
        requests = try c.decodeIfPresent([RideSearch].self, forKey: .requests) ?? []
        driving = try c.decodeIfPresent(Bool.self, forKey: .driving) ?? false
        seat = try c.decodeIfPresent(Int.self, forKey: .seat)
        searching = try c.decodeIfPresent(Bool.self, forKey: .searching) ?? false
        open = try c.decodeIfPresent(Bool.self, forKey: .open) ?? false
        closedReason = try c.decodeIfPresent(String.self, forKey: .closedReason) ?? ""
    }

    /// Anbieten, Mitfahren und Suchen: nur wer weder fährt noch mitfährt
    public var free: Bool { open && !driving && seat == nil }
    public var empty: Bool { offers.isEmpty && requests.isEmpty }
}

/// Tag eines Termins in deutscher Ortszeit (JJJJ-MM-TT), wie ihn der Server erwartet.
public func rideDay(_ startsAt: String) -> String {
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    guard let date = iso.date(from: startsAt) ?? plain.date(from: startsAt),
          let zone = TimeZone(identifier: "Europe/Berlin") else { return String(startsAt.prefix(10)) }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let d = cal.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
}

extension Api {
    private func ridesPath(_ accessId: Int, _ eventId: Int) -> String {
        "/api/portal/\(accessId)/events/\(eventId)/rides/"
    }

    public func rideDay(accessId: Int, eventId: Int, date: String) async throws -> RideDay {
        try await expect("GET", ridesPath(accessId, eventId) + "?date=\(date)")
    }

    public func offerRide(accessId: Int, eventId: Int, date: String, seats: Int, meetingPoint: String, departsAt: String?, note: String) async throws -> RideDay {
        var body: [String: Any] = ["date": date, "seats": seats, "meeting_point": meetingPoint, "note": note]
        body["departs_at"] = departsAt ?? NSNull()
        return try await expect("POST", ridesPath(accessId, eventId), json: body)
    }

    public func withdrawRide(accessId: Int, eventId: Int, date: String) async throws -> RideDay {
        try await expect("DELETE", ridesPath(accessId, eventId) + "?date=\(date)")
    }

    public func joinRide(accessId: Int, eventId: Int, rideId: Int) async throws -> RideDay {
        try await expect("POST", ridesPath(accessId, eventId) + "\(rideId)/seat/", json: [:])
    }

    public func leaveRide(accessId: Int, eventId: Int, date: String) async throws -> RideDay {
        try await expect("DELETE", ridesPath(accessId, eventId) + "seat/?date=\(date)")
    }

    public func searchRide(accessId: Int, eventId: Int, date: String, place: String, note: String) async throws -> RideDay {
        try await expect("POST", ridesPath(accessId, eventId) + "search/", json: ["date": date, "place": place, "note": note])
    }

    public func stopRideSearch(accessId: Int, eventId: Int, date: String) async throws -> RideDay {
        try await expect("DELETE", ridesPath(accessId, eventId) + "search/?date=\(date)")
    }
}

public enum Fahrten {
    /// Abfahrt leer oder als Uhrzeit „17:30“ bzw. „7:05“ (wie Android `UHRZEIT`).
    public static func validTime(_ text: String) -> Bool {
        text.isEmpty || text.range(of: #"^([01]?\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil
    }
}
