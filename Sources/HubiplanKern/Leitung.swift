import Foundation

// „Meine Leitung“ (`leading` in /api/app/v1/me/, Beschreibung in hubiplan/docs/app.md): was das Konto
// selbst leitet. Mitarbeitende ohne Mitgliedschaft haben keinen Mitgliederbereich und erreichen ihre
// Trainings, Kurse, Mannschaften und Dienste nur hierüber; Mitglieder sehen Trainings und Kurse.
// Wie `Leitung.kt` in der Android-App.

extension PortalAccess {
    /// Anfang der Adressen im Mitgliederbereich
    public static func base(_ id: Int) -> String { "/api/portal/\(id)/" }
}

public struct LeadingEntry: Decodable, Equatable, Hashable, Sendable {
    /// staff: Beschäftigung, member: Zugang zum Mitgliederbereich
    public var kind: String
    public var id: Int
    public var orgName: String
    public var activity: String
    /// training, courses, teams, helpers; unbekannte Bereiche übergeht die App
    public var areas: [String]

    enum CodingKeys: String, CodingKey {
        case kind, id, activity, areas
        case orgName = "org_name"
    }

    public init(kind: String, id: Int, orgName: String = "", activity: String = "", areas: [String] = []) {
        self.kind = kind
        self.id = id
        self.orgName = orgName
        self.activity = activity
        self.areas = areas
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? ""
        id = try c.decode(Int.self, forKey: .id)
        orgName = try c.decodeIfPresent(String.self, forKey: .orgName) ?? ""
        activity = try c.decodeIfPresent(String.self, forKey: .activity) ?? ""
        areas = try c.decodeIfPresent([String].self, forKey: .areas) ?? []
    }

    public var isStaff: Bool { kind == "staff" }
    public var key: String { "\(kind):\(id)" }

    /// Anfang der Adressen; selbst gebildet, damit die App nur bekannte Pfade abruft.
    public var base: String { isStaff ? "/api/leading/\(id)/" : PortalAccess.base(id) }

    /// „Schützenverein Musterstadt · Übungsleiterin“
    public var title: String { [orgName, activity].filter { !$0.isEmpty }.joined(separator: " · ") }

    /// Bereiche in fester Reihenfolge; was die App nicht kennt (neuerer Server), fällt weg.
    public var bereiche: [LeitungBereich] { LeitungBereich.allCases.filter { areas.contains($0.rawValue) } }
}

/// Bereiche von „Meine Leitung“; der Rohwert ist der Name in der Schnittstelle.
public enum LeitungBereich: String, CaseIterable, Hashable, Sendable {
    case training
    case kurse = "courses"
    case mannschaften = "teams"
    case dienste = "helpers"

    public var titel: String {
        switch self {
        case .training: return tr("Training")
        case .kurse: return tr("Kurse")
        case .mannschaften: return tr("Mannschaften")
        case .dienste: return tr("Meine Dienste")
        }
    }

    public var hinweis: String {
        switch self {
        case .training: return tr("Anwesenheit abhaken und Einchecken per QR-Code")
        case .kurse: return tr("Anwesenheit je Kurstag")
        case .mannschaften: return tr("Zu- und Absagen, Aufstellung")
        case .dienste: return tr("Deine Schichten bei Veranstaltungen")
        }
    }

    public var symbol: Strichsymbol {
        switch self {
        case .training: return .training
        case .kurse: return .termine
        case .mannschaften: return .mitglieder
        case .dienste: return .helfer
        }
    }
}

// MARK: Kurse und Dienste

/// Kurse, die das Konto leitet (GET …/courses/).
public struct LedCourses: Decodable, Equatable, Sendable {
    public var courses: [LedCourseRow]
}

public struct LedCourseRow: Decodable, Equatable, Identifiable, Sendable {
    public var event: Int
    public var title: String
    public var location: String
    public var nextDay: String?

    public var id: Int { event }

    enum CodingKeys: String, CodingKey {
        case event, title, location
        case nextDay = "next_day"
    }

    public init(event: Int, title: String, location: String = "", nextDay: String? = nil) {
        self.event = event
        self.title = title
        self.location = location
        self.nextDay = nextDay
    }

    /// „nächster Kurstag 05.01.2027 · Vereinsheim“
    public var line: String {
        let day = nextDay.map { tr("nächster Kurstag {date}", ["date": Zeit.plainDate($0)]) } ?? tr("alle Kurstage vorbei")
        return [day, location].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Teilnehmende eines Kurses mit Anwesenheit je Kurstag (GET, PUT …/courses/<Termin>/).
public struct LedCourse: Decodable, Equatable, Sendable {
    public var event: Int
    public var title: String
    public var canEdit: Bool
    /// Kurstage als ISO-Daten, aufsteigend
    public var days: [String]
    /// laufender oder letzter Kurstag; nil, solange keiner war
    public var today: String?
    public var dateToday: String
    public var participants: [CourseParticipant]

    enum CodingKeys: String, CodingKey {
        case event, title, days, today, participants
        case canEdit = "can_edit"
        case dateToday = "date_today"
    }

    public init(
        event: Int, title: String = "", canEdit: Bool = true, days: [String] = [], today: String? = nil,
        dateToday: String = "", participants: [CourseParticipant] = []
    ) {
        self.event = event
        self.title = title
        self.canEdit = canEdit
        self.days = days
        self.today = today
        self.dateToday = dateToday
        self.participants = participants
    }

    /// Kurstag, mit dem die Ansicht beginnt
    public var startDay: String { today ?? days.first ?? "" }

    /// Anwesende am `day`, wenn sich `id` auf `present` ändert (der Server ersetzt den ganzen Tag)
    public func presentOn(_ day: String, id: Int, present: Bool) -> [Int] {
        participants.filter { $0.id == id ? present : $0.attended.contains(day) }.map(\.id)
    }

    /// Anwesenheit gibt es erst am Kurstag
    public func isFuture(_ day: String) -> Bool { day > dateToday }
}

public struct CourseParticipant: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var attended: [String]
    /// Zahl der Kurstage, an denen die Person da war
    public var count: Int

    public init(id: Int, name: String, attended: [String] = []) {
        self.id = id
        self.name = name
        self.attended = attended
        self.count = attended.count
    }
}

/// Eigene Dienste einer Beschäftigung (GET /api/leading/<Beschäftigung>/helpers/).
public struct LedDuties: Decodable, Equatable, Sendable {
    public var mine: [MyShift]
}

extension Api {
    public func ledCourses(base: String) async throws -> LedCourses {
        try await expect("GET", "\(base)courses/")
    }

    public func ledCourse(base: String, event: Int) async throws -> LedCourse {
        try await expect("GET", "\(base)courses/\(event)/")
    }

    /// Anwesende eines Kurstags ersetzen; nur am Kurstag und danach.
    public func setCourseDay(base: String, event: Int, day: String, present: [Int]) async throws -> LedCourse {
        try await expect("PUT", "\(base)courses/\(event)/", json: ["day": day, "present": present])
    }

    public func ledDuties(base: String) async throws -> LedDuties {
        try await expect("GET", "\(base)helpers/")
    }
}

// MARK: Mitarbeitende nachsehen (Verwaltung)

struct StaffList: Decodable {
    var employments: [StaffItem]
}

public struct StaffItem: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var activity: String
    public var kindLabel: String
    public var email: String
    public var phone: String
    public var validFrom: String?
    public var validUntil: String?
    public var ended: Bool
    public var roles: [StaffRole]

    enum CodingKeys: String, CodingKey {
        case id, name, activity, email, phone, ended, roles
        case kindLabel = "kind_label"
        case validFrom = "valid_from"
        case validUntil = "valid_until"
    }

    public init(
        id: Int, name: String, activity: String = "", kindLabel: String = "", email: String = "", phone: String = "",
        validFrom: String? = nil, validUntil: String? = nil, ended: Bool = false, roles: [StaffRole] = []
    ) {
        self.id = id
        self.name = name
        self.activity = activity
        self.kindLabel = kindLabel
        self.email = email
        self.phone = phone
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.ended = ended
        self.roles = roles
    }

    /// Suche nach Name und Tätigkeit: alle Wörter müssen vorkommen
    public func matches(_ search: String) -> Bool {
        let hay = "\(name) \(activity)".lowercased()
        return search.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { hay.contains($0) }
    }

    /// „seit 01.03.2026“, „bis 31.12.2026“ (befristet) oder „beendet am 31.12.2025“
    public var period: String {
        if let end = validUntil {
            let date = Zeit.plainDate(end)
            return ended ? tr("beendet am {date}", ["date": date]) : tr("bis {date}", ["date": date])
        }
        return validFrom.map { tr("seit {date}", ["date": Zeit.plainDate($0)]) } ?? ""
    }

    /// Zweite Zeile der Liste: Tätigkeit, bei Ehemaligen mit Ende
    public var line: String { [activity, ended ? period : ""].filter { !$0.isEmpty }.joined(separator: " · ") }
}

public struct StaffRole: Decodable, Equatable, Sendable {
    public var name: String
}
