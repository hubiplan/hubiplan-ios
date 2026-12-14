import Foundation

// Mannschaften im Mitgliederbereich (`/api/portal/<Zugang>/teams/`), Beschreibung in
// hubiplan/docs/app.md: eigene Mannschaften mit den nächsten Spielen. Spieler und Eltern sagen zu
// oder ab; Trainer sehen alle Antworten und stellen die Aufstellung auf. Verhalten wie in der
// Android-App (Ich › Mannschaften). Nichts davon wird gespeichert.

/// Eintrag einer Auswahlliste des Servers (Wert und Beschriftung).
public struct TeamChoice: Decodable, Equatable, Sendable {
    public var value: String
    public var label: String

    enum CodingKeys: String, CodingKey { case value, label }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        value = try c.decodeIfPresent(String.self, forKey: .value) ?? ""
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
    }
}

/// Beschriftung aus einer Auswahlliste; ohne Treffer der Wert selbst (wie Android `choiceLabel`).
public func choiceLabel(_ choices: [TeamChoice], _ value: String) -> String {
    choices.first { $0.value == value }?.label ?? value
}

public struct MatchSummary: Decodable, Equatable, Sendable {
    public var yes = 0
    public var maybe = 0
    public var no = 0
    public var open = 0
    public var players = 0
    public var minPlayers = 0
    /// green, yellow, red
    public var light = ""

    enum CodingKeys: String, CodingKey {
        case yes, maybe, no, open, players, light
        case minPlayers = "min_players"
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        yes = try c.decodeIfPresent(Int.self, forKey: .yes) ?? 0
        maybe = try c.decodeIfPresent(Int.self, forKey: .maybe) ?? 0
        no = try c.decodeIfPresent(Int.self, forKey: .no) ?? 0
        open = try c.decodeIfPresent(Int.self, forKey: .open) ?? 0
        players = try c.decodeIfPresent(Int.self, forKey: .players) ?? 0
        minPlayers = try c.decodeIfPresent(Int.self, forKey: .minPlayers) ?? 0
        light = try c.decodeIfPresent(String.self, forKey: .light) ?? ""
    }

    /// „8 zugesagt, 1 vielleicht, 2 abgesagt, 3 offen · knapp“ (wie Android `summaryText`).
    public var text: String {
        let counts = tr(
            "{yes} zugesagt, {maybe} vielleicht, {no} abgesagt, {open} offen",
            ["yes": yes, "maybe": maybe, "no": no, "open": open]
        )
        let ampel = lightLabel(light)
        return ampel.isEmpty ? counts : "\(counts) · \(ampel)"
    }
}

/// Ergebnis eines Spiels; die Zählweise (Tore, Sätze, Endstand) steckt schon im Text.
public struct MatchResult: Decodable, Equatable, Sendable {
    public var text: String
    /// win, draw, loss
    public var outcome: String?

    public init(text: String, outcome: String? = nil) {
        self.text = text
        self.outcome = outcome
    }

    enum CodingKeys: String, CodingKey { case text, outcome }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        outcome = try c.decodeIfPresent(String.self, forKey: .outcome)
    }
}

/// „Ergebnis 3:1 · Sieg“, leer ohne Ergebnis (wie Android).
public func resultLine(_ r: MatchResult?) -> String {
    guard let r, !r.text.isEmpty else { return "" }
    let how: String
    switch r.outcome {
    case "win": how = tr("Sieg")
    case "draw": how = tr("Unentschieden")
    case "loss": how = tr("Niederlage")
    default: how = ""
    }
    let line = tr("Ergebnis {ergebnis}", ["ergebnis": r.text])
    return how.isEmpty ? line : "\(line) · \(how)"
}

/// Ampel wie im Browser: reicht, knapp, zu wenige.
public func lightLabel(_ light: String) -> String {
    switch light {
    case "green": return tr("reicht")
    case "yellow": return tr("knapp")
    case "red": return tr("zu wenige")
    default: return ""
    }
}

public struct MyMatchReply: Decodable, Equatable, Sendable {
    public var answer: String
    public var note: String
    public var by: String

    enum CodingKeys: String, CodingKey { case answer, note, by }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        answer = try c.decodeIfPresent(String.self, forKey: .answer) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        by = try c.decodeIfPresent(String.self, forKey: .by) ?? ""
    }
}

public struct MatchReplyRow: Decodable, Equatable, Identifiable, Sendable {
    public var membership: Int
    public var name: String
    public var role: String
    /// yes, no, maybe; leer: noch keine Antwort
    public var answer: String
    public var note: String
    public var by: String
    public var id: Int { membership }

    enum CodingKeys: String, CodingKey { case membership, name, role, answer, note, by }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        membership = try c.decode(Int.self, forKey: .membership)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? ""
        answer = try c.decodeIfPresent(String.self, forKey: .answer) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        by = try c.decodeIfPresent(String.self, forKey: .by) ?? ""
    }
}

public struct MatchSquadRow: Decodable, Equatable, Identifiable, Sendable {
    public var membership: Int
    public var name: String
    /// nominated, reserve
    public var status: String
    public var starting: Bool
    public var number: String
    public var position: String
    public var id: Int { membership }

    enum CodingKeys: String, CodingKey { case membership, name, status, starting, number, position }

    public init(membership: Int, name: String = "", status: String = "nominated", starting: Bool = false, number: String = "", position: String = "") {
        self.membership = membership
        self.name = name
        self.status = status
        self.starting = starting
        self.number = number
        self.position = position
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        membership = try c.decode(Int.self, forKey: .membership)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "nominated"
        starting = try c.decodeIfPresent(Bool.self, forKey: .starting) ?? false
        number = try c.decodeIfPresent(String.self, forKey: .number) ?? ""
        position = try c.decodeIfPresent(String.self, forKey: .position) ?? ""
    }

    /// „7 Max Muster, Sturm (Startaufstellung)“ bzw. „… (Ersatz)“ (wie Android `squadLine`).
    public func text(_ statuses: [TeamChoice]) -> String {
        var line = [number, name].filter { !$0.isEmpty }.joined(separator: " ")
        if !position.isEmpty { line += ", " + position }
        if status == "reserve" {
            line += " (\(choiceLabel(statuses, "reserve")))"
        } else if starting {
            line += " (\(tr("Startaufstellung")))"
        }
        return line
    }

    var json: [String: Any] {
        ["membership": membership, "status": status, "starting": starting, "number": number, "position": position]
    }
}

/// Nächster Zustand beim Antippen: nicht dabei → nominiert → Ersatz → nicht dabei (wie Android).
public func nextSquadStatus(_ current: String?) -> String? {
    switch current {
    case nil: return "nominated"
    case "nominated": return "reserve"
    default: return nil
    }
}

public struct TeamMatch: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var teamId: Int
    public var teamName: String
    public var title: String
    public var opponent: String
    /// scheduled, postponed, cancelled, played
    public var status: String
    public var startsAt: String
    public var endsAt: String
    public var location: String
    public var address: String
    /// Treffpunkt-Uhrzeit „HH:MM“, leer ohne
    public var meetingAt: String
    public var meetingPoint: String
    public var note: String
    public var version: Int
    public var summary: MatchSummary
    /// Noch Zu- oder Absage möglich (vor Anpfiff, nicht abgesagt)
    public var open: Bool
    public var myReply: MyMatchReply?
    public var replies: [MatchReplyRow]
    public var squad: [MatchSquadRow]
    public var squadSentAt: String?
    /// Kader-Mitglieder ohne gültigen Spielerpass (nur Trainer)
    public var passMissing: [Int]
    /// Ergebnis, sobald eingetragen (Heim zuerst, etwa „3:1 (25:20, …)“)
    public var result: MatchResult?
    /// Spieler des Spiels; nil, wenn die Mannschaft nicht abstimmt
    public var vote: MatchVote?

    struct TeamRef: Decodable {
        var id: Int
        var name: String?
    }

    enum CodingKeys: String, CodingKey {
        case id, team, title, opponent, status, location, address, note, version, summary, open, replies, squad
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case meetingAt = "meeting_at"
        case meetingPoint = "meeting_point"
        case myReply = "my_reply"
        case squadSentAt = "squad_sent_at"
        case passMissing = "pass_missing"
        case result, vote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        let team = try c.decodeIfPresent(TeamRef.self, forKey: .team)
        teamId = team?.id ?? 0
        teamName = team?.name ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        opponent = try c.decodeIfPresent(String.self, forKey: .opponent) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        startsAt = try c.decodeIfPresent(String.self, forKey: .startsAt) ?? ""
        endsAt = try c.decodeIfPresent(String.self, forKey: .endsAt) ?? ""
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        meetingAt = try c.decodeIfPresent(String.self, forKey: .meetingAt) ?? ""
        meetingPoint = try c.decodeIfPresent(String.self, forKey: .meetingPoint) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 0
        summary = try c.decodeIfPresent(MatchSummary.self, forKey: .summary) ?? MatchSummary()
        open = try c.decodeIfPresent(Bool.self, forKey: .open) ?? false
        myReply = try c.decodeIfPresent(MyMatchReply.self, forKey: .myReply)
        replies = try c.decodeIfPresent([MatchReplyRow].self, forKey: .replies) ?? []
        squad = try c.decodeIfPresent([MatchSquadRow].self, forKey: .squad) ?? []
        squadSentAt = try c.decodeIfPresent(String.self, forKey: .squadSentAt)
        passMissing = try c.decodeIfPresent([Int].self, forKey: .passMissing) ?? []
        result = try c.decodeIfPresent(MatchResult.self, forKey: .result)
        vote = try c.decodeIfPresent(MatchVote.self, forKey: .vote)
    }

    /// Anpfiff als Text in Ortszeit, leer ohne lesbares Datum.
    public var anpfiff: String {
        guard let date = Zeit.parse(startsAt) else { return "" }
        return Zeit.datumUhrzeit(date)
    }

    /// „Treffpunkt 09:15 Uhr, Kabine“, leer ohne Treffpunkt.
    public var treffpunkt: String {
        guard !meetingAt.isEmpty else { return "" }
        let zeit = tr("Treffpunkt {zeit} Uhr", ["zeit": meetingAt])
        return meetingPoint.isEmpty ? zeit : "\(zeit), \(meetingPoint)"
    }
}

/// Wählbare Person bei „Spieler des Spiels“.
public struct VoteCandidate: Decodable, Equatable, Identifiable, Sendable {
    public var membership: Int
    public var name: String
    public var id: Int { membership }

    enum CodingKeys: String, CodingKey { case membership, name }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        membership = try c.decode(Int.self, forKey: .membership)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

/// Gewinner nach dem Ende der Wahl (bei Gleichstand mehrere).
public struct VoteWinner: Decodable, Equatable, Identifiable, Sendable {
    public var membership: Int
    public var name: String
    public var votes: Int
    public var id: Int { membership }

    enum CodingKeys: String, CodingKey { case membership, name, votes }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        membership = try c.decode(Int.self, forKey: .membership)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        votes = try c.decodeIfPresent(Int.self, forKey: .votes) ?? 0
    }
}

/// Abstimmung „Spieler des Spiels“: ab Anpfiff drei Tage, danach das Ergebnis (wie Android).
public struct MatchVote: Decodable, Equatable, Sendable {
    public var open: Bool
    public var until: String
    public var closed: Bool
    /// abgegebene Stimmen
    public var votes: Int
    public var canVote: Bool
    public var myChoice: Int?
    /// wählbar, ohne die Person selbst
    public var candidates: [VoteCandidate]
    public var winners: [VoteWinner]

    enum CodingKeys: String, CodingKey {
        case open, until, closed, votes, candidates, winners
        case canVote = "can_vote"
        case myChoice = "my_choice"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        open = try c.decodeIfPresent(Bool.self, forKey: .open) ?? false
        until = try c.decodeIfPresent(String.self, forKey: .until) ?? ""
        closed = try c.decodeIfPresent(Bool.self, forKey: .closed) ?? false
        votes = try c.decodeIfPresent(Int.self, forKey: .votes) ?? 0
        canVote = try c.decodeIfPresent(Bool.self, forKey: .canVote) ?? false
        myChoice = try c.decodeIfPresent(Int.self, forKey: .myChoice)
        candidates = try c.decodeIfPresent([VoteCandidate].self, forKey: .candidates) ?? []
        winners = try c.decodeIfPresent([VoteWinner].self, forKey: .winners) ?? []
    }

    /// Was die App zeigt: Wahl, Stand oder Ergebnis; nichts vor dem Anpfiff.
    public var sichtbar: Bool { open || closed }

    /// „Wahl bis Di., 05.05.2099, 10:00 · 3 Stimmen“
    public var stand: String {
        let datum = Zeit.parse(until).map { Zeit.datumUhrzeit($0) } ?? until
        return tr("Wahl bis {datum} · {stimmen}", ["datum": datum, "stimmen": voteCount(votes)])
    }

    /// „Mia Mitte (2 Stimmen), Ben Beispiel (2 Stimmen)“
    public var gewinner: String {
        winners.isEmpty
            ? tr("Keine Stimmen abgegeben.")
            : winners.map { "\($0.name) (\(voteCount($0.votes)))" }.joined(separator: ", ")
    }
}

/// „1 Stimme“ bzw. „3 Stimmen“ (wie Android `voteCount`).
public func voteCount(_ n: Int) -> String {
    trn("1 Stimme", "{n} Stimmen", n)
}

/// Termin einer Verfügbarkeitsabfrage mit den Zahlen der Antworten.
public struct TeamPollOption: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var startsAt: String
    public var label: String
    public var yes: Int
    public var maybe: Int
    public var no: Int

    enum CodingKeys: String, CodingKey {
        case id, label, yes, maybe, no
        case startsAt = "starts_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        startsAt = try c.decodeIfPresent(String.self, forKey: .startsAt) ?? ""
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        yes = try c.decodeIfPresent(Int.self, forKey: .yes) ?? 0
        maybe = try c.decodeIfPresent(Int.self, forKey: .maybe) ?? 0
        no = try c.decodeIfPresent(Int.self, forKey: .no) ?? 0
    }

    /// „Sa., 20.01.2099, 10:00 · Ausweichtermin“
    public var kopf: String {
        let zeit = Zeit.parse(startsAt).map { Zeit.datumUhrzeit($0) } ?? startsAt
        return label.isEmpty ? zeit : "\(zeit) · \(label)"
    }

    /// „6 können, 1 vielleicht, 1 können nicht“ (wie Android `pollOptionCounts`).
    public var zahlen: String {
        tr("{ja} können, {vielleicht} vielleicht, {nein} können nicht", ["ja": yes, "vielleicht": maybe, "nein": no])
    }
}

/// Verfügbarkeitsabfrage: der Trainer fragt mögliche Termine ab, jede Kaderperson antwortet je
/// Termin mit yes („kann“), maybe oder no. Anlegen und Auswerten geht im Browser.
public struct TeamPoll: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var note: String
    public var deadline: String?
    /// Antworten noch möglich (nicht abgeschlossen, Frist nicht vorbei)
    public var open: Bool
    public var options: [TeamPollOption]
    /// Termin-ID (als Text) → eigene Antwort
    public var myAnswers: [String: String]

    enum CodingKeys: String, CodingKey {
        case id, title, note, deadline, open, options
        case myAnswers = "my_answers"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        deadline = try c.decodeIfPresent(String.self, forKey: .deadline)
        open = try c.decodeIfPresent(Bool.self, forKey: .open) ?? false
        options = try c.decodeIfPresent([TeamPollOption].self, forKey: .options) ?? []
        myAnswers = try c.decodeIfPresent([String: String].self, forKey: .myAnswers) ?? [:]
    }

    /// „Antworten bis …“, leer ohne Frist.
    public var frist: String {
        guard let deadline, let date = Zeit.parse(deadline) else { return "" }
        return tr("Antworten bis {datum}", ["datum": Zeit.datumUhrzeit(date)])
    }
}

/// Antippen der gewählten Antwort nimmt sie zurück, sonst gilt die neue (wie Android).
public func nextPollAnswer(_ current: String?, _ tapped: String) -> String {
    current == tapped ? "" : tapped
}

public struct PortalTeam: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var league: String
    public var ageGroup: String
    public var canManage: Bool
    public var nextMatches: [TeamMatch]
    /// Beendete Spiele mit laufender oder eben beendeter Wahl „Spieler des Spiels“
    public var voteMatches: [TeamMatch]
    /// Laufende Verfügbarkeitsabfragen (höchstens fünf)
    public var polls: [TeamPoll]

    enum CodingKeys: String, CodingKey {
        case id, name, league, polls
        case ageGroup = "age_group"
        case canManage = "can_manage"
        case nextMatches = "next_matches"
        case voteMatches = "vote_matches"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        league = try c.decodeIfPresent(String.self, forKey: .league) ?? ""
        ageGroup = try c.decodeIfPresent(String.self, forKey: .ageGroup) ?? ""
        canManage = try c.decodeIfPresent(Bool.self, forKey: .canManage) ?? false
        nextMatches = try c.decodeIfPresent([TeamMatch].self, forKey: .nextMatches) ?? []
        voteMatches = try c.decodeIfPresent([TeamMatch].self, forKey: .voteMatches) ?? []
        polls = try c.decodeIfPresent([TeamPoll].self, forKey: .polls) ?? []
    }

    /// „Kreisliga · U13“, leer ohne Angaben.
    public var detail: String {
        [league, ageGroup].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

public struct MyTeams: Decodable, Equatable, Sendable {
    public var teams: [PortalTeam]
    /// Zugang eines Ansprechpartners (Eltern): antwortet für das Kind
    public var guardian: Bool
    public var answers: [TeamChoice]
    public var statuses: [TeamChoice]
    public var squadStatuses: [TeamChoice]

    enum CodingKeys: String, CodingKey {
        case teams, guardian, answers, statuses
        case squadStatuses = "squad_statuses"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teams = try c.decodeIfPresent([PortalTeam].self, forKey: .teams) ?? []
        guardian = try c.decodeIfPresent(Bool.self, forKey: .guardian) ?? false
        answers = try c.decodeIfPresent([TeamChoice].self, forKey: .answers) ?? []
        statuses = try c.decodeIfPresent([TeamChoice].self, forKey: .statuses) ?? []
        squadStatuses = try c.decodeIfPresent([TeamChoice].self, forKey: .squadStatuses) ?? []
    }
}

/// Kurzstand rechts neben „Mannschaften“: offene Zusagen und Abfragen (wie Android `teamsSummary`).
public func teamsSummary(_ open: Int) -> String {
    open > 0
        ? trn("{n} Abfrage wartet auf deine Antwort", "{n} Abfragen warten auf deine Antwort", open)
        : tr("Spiele, Zu- und Absagen")
}

extension PortalAccess {
    /// „Mannschaften“ unter „Ich“ (ältere Server ohne Modul: aus)
    public var hasTeams: Bool { kann("teams", fallback: teamsEnabled) }
}

extension Api {
    public func myTeams(accessId: Int) async throws -> MyTeams {
        try await expect("GET", "/api/portal/\(accessId)/teams/")
    }

    public func teamMatch(accessId: Int, id: Int) async throws -> TeamMatch {
        try await expect("GET", "/api/portal/\(accessId)/teams/matches/\(id)/")
    }

    /// Zu- oder Absage (`answer` yes, no, maybe; leer nimmt die Antwort zurück).
    public func replyMatch(accessId: Int, id: Int, answer: String, note: String) async throws -> TeamMatch {
        try await expect("POST", "/api/portal/\(accessId)/teams/matches/\(id)/reply/", json: ["answer": answer, "note": note])
    }

    /// Antwort zu einem Termin einer Verfügbarkeitsabfrage (`answer` yes, maybe, no; leer nimmt zurück).
    public func answerPoll(accessId: Int, pollId: Int, optionId: Int, answer: String) async throws -> TeamPoll {
        try await expect(
            "POST", "/api/portal/\(accessId)/teams/polls/\(pollId)/answers/",
            json: ["answers": [String(optionId): answer]]
        )
    }

    /// Spieler des Spiels wählen (`player` nil nimmt die eigene Stimme zurück).
    public func voteMatch(accessId: Int, id: Int, player: Int?) async throws -> TeamMatch {
        let wahl: Any = player.map { $0 as Any } ?? ""
        return try await expect("POST", "/api/portal/\(accessId)/teams/matches/\(id)/vote/", json: ["player": wahl])
    }

    /// Spieltagskader ersetzen (nur Trainer).
    public func saveSquad(accessId: Int, id: Int, squad: [MatchSquadRow]) async throws -> TeamMatch {
        try await expect("PUT", "/api/portal/\(accessId)/teams/matches/\(id)/squad/", json: ["squad": squad.map(\.json)])
    }

    /// Aufstellung bekanntgeben (nur Trainer).
    public func publishSquad(accessId: Int, id: Int) async throws -> TeamMatch {
        try await expect("POST", "/api/portal/\(accessId)/teams/matches/\(id)/squad/publish/", json: [:])
    }
}
