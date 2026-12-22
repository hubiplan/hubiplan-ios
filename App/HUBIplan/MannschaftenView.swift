import HubiplanKern
import SwiftUI

/// „Ich“ › Mannschaften: die nächsten Spiele der eigenen Mannschaften, Zu- oder Absage (Eltern für
/// ihr Kind), die Ampel der Zusagen und die bekanntgegebene Aufstellung. Trainer sehen alle
/// Antworten und stellen die Aufstellung auf. Wie `MannschaftenSection` in Android; Spiele anlegen
/// und den Kader pflegen geht im Browser.
struct MannschaftenView: View {
    @EnvironmentObject private var model: AppModel
    /// „Meine Leitung“; nil im Mitgliederbereich
    var leitung: LeadingEntry?
    @State private var data: MyTeams?
    @State private var failure: String?
    @State private var notice: String?
    @State private var busy = false
    @State private var notes: [Int: String] = [:]

    /// Mitarbeitende leiten die Mannschaft, stehen aber nicht im Kader und antworten nicht
    private var mitarbeitend: Bool { leitung?.isStaff == true }

    var body: some View {
        HubiListe {
            if let failure {
                Section {
                    MeldungText(failure, .fehler)
                    Button(tr("Erneut versuchen")) { Task { await load() } }
                }
            }
            if let notice {
                Section { MeldungText(notice, .gut) }
            }
            if let d = data {
                if d.guardian {
                    Text(tr("Du antwortest für dein Kind.")).font(.hubi(.footnote)).foregroundStyle(.secondary)
                }
                if d.teams.isEmpty {
                    Text(mitarbeitend ? tr("Du leitest gerade keine Mannschaft.") : tr("Du stehst gerade in keinem Kader.")).foregroundStyle(.secondary)
                }
                ForEach(d.teams) { team in
                    Section {
                        // Mitarbeitende werten Abfragen im Browser aus
                        ForEach(mitarbeitend ? [] : team.polls) { poll in abfrage(poll) }
                        if team.nextMatches.isEmpty {
                            Text(tr("Keine kommenden Spiele.")).foregroundStyle(.secondary)
                        }
                        ForEach(team.nextMatches) { match in karte(match, team: team, d: d) }
                        ForEach(team.voteMatches) { match in karte(match, team: team, d: d) }
                    } header: {
                        Text(team.name)
                    } footer: {
                        if !team.detail.isEmpty { Text(team.detail) }
                    }
                }
            } else if failure == nil {
                Laedt()
            }
        }
        .navigationTitle(tr("Mannschaften"))
        .task { await load() }
        .refreshable { await load() }
    }

    /// Verfügbarkeitsabfrage: je Termin „kann“, „vielleicht“ oder „kann nicht“ (wie Android `PollCard`).
    @ViewBuilder
    private func abfrage(_ p: TeamPoll) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Verfügbarkeit: {titel}", ["titel": p.title])).font(.hubi(.headline)).accessibilityAddTraits(.isHeader)
            if !p.note.isEmpty { Text(p.note).font(.hubi(.footnote)) }
            if !p.frist.isEmpty { Text(p.frist).font(.hubi(.footnote)).foregroundStyle(.secondary) }
            ForEach(p.options) { o in
                let mine = p.myAnswers[String(o.id)]
                Text(o.kopf).font(.hubi(.subheadline).weight(.semibold))
                Text(o.zahlen).font(.hubi(.footnote)).foregroundStyle(.secondary)
                if p.open {
                    KnopfReihe {
                        ForEach([("yes", tr("kann")), ("maybe", tr("vielleicht")), ("no", tr("kann nicht"))], id: \.0) { option in
                            if mine == option.0 {
                                Button(option.1) { Task { await answer(p, o, nextPollAnswer(mine, option.0)) } }
                                    .buttonStyle(.hauptknopf)
                                    .accessibilityLabel("\(o.kopf): \(option.1)")
                            } else {
                                Button(option.1) { Task { await answer(p, o, nextPollAnswer(mine, option.0)) } }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("\(o.kopf): \(option.1)")
                            }
                        }
                    }
                    .disabled(busy)
                }
            }
        }
        .buttonStyle(.borderless)
    }

    private func answer(_ p: TeamPoll, _ o: TeamPollOption, _ value: String) async {
        busy = true
        defer { busy = false }
        let pollId = p.id
        let optionId = o.id
        switch await model.leitungCall(leitung, { api, base in try await api.answerPoll(base: base, pollId: pollId, optionId: optionId, answer: value) }) {
        case .success:
            notice = value.isEmpty ? tr("Antwort zurückgenommen.") : tr("Danke für deine Antwort.")
            await load()
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }

    @ViewBuilder
    private func karte(_ m: TeamMatch, team: PortalTeam, d: MyTeams) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(m.title).font(.hubi(.headline)).accessibilityAddTraits(.isHeader)
            if !m.anpfiff.isEmpty { Text(m.anpfiff) }
            if !resultLine(m.result).isEmpty {
                Text(resultLine(m.result)).font(.hubi(.headline))
            }
            if m.status != "scheduled" && m.status != "played" {
                Text(choiceLabel(d.statuses, m.status)).foregroundStyle(Color.fehlerText)
            }
            let ort = [m.location, m.address].filter { !$0.isEmpty }.joined(separator: ", ")
            if !ort.isEmpty { Text(ort).font(.hubi(.footnote)).foregroundStyle(.secondary) }
            if !m.treffpunkt.isEmpty { Text(m.treffpunkt).font(.hubi(.footnote)).foregroundStyle(.secondary) }
            if !m.note.isEmpty { Text(m.note).font(.hubi(.footnote)) }
            Text(m.summary.text).font(.hubi(.footnote)).foregroundStyle(.secondary)
            if m.open && !mitarbeitend {
                Text(tr("Zu- oder Absage")).font(.hubi(.subheadline).weight(.semibold))
                KnopfReihe {
                    ForEach([("yes", tr("Zusage")), ("maybe", tr("Vielleicht")), ("no", tr("Absage"))], id: \.0) { option in
                        if m.myReply?.answer == option.0 {
                            Button(option.1) { Task { await reply(m, option.0) } }.buttonStyle(.hauptknopf)
                        } else {
                            Button(option.1) { Task { await reply(m, option.0) } }.buttonStyle(.bordered)
                        }
                    }
                }
                .disabled(busy)
                let bemerkung = Binding(get: { notes[m.id] ?? m.myReply?.note ?? "" }, set: { notes[m.id] = String($0.prefix(200)) })
                TextField(tr("Bemerkung (freiwillig)"), text: bemerkung, axis: .vertical)
                .lineLimit(1...3)
                Text(tr("z. B. komme später")).font(.hubi(.footnote)).foregroundStyle(.secondary)
                if m.myReply != nil {
                    Button(tr("Antwort zurücknehmen")) { Task { await reply(m, "") } }.disabled(busy)
                }
            } else if let mine = m.myReply {
                Text(tr("Deine Antwort: {antwort}", ["antwort": choiceLabel(d.answers, mine.answer)]))
            }
            if !m.squad.isEmpty {
                Text(tr("Aufstellung")).font(.hubi(.subheadline).weight(.semibold))
                ForEach(m.squad) { Text($0.text(d.squadStatuses)) }
            }
            if let v = m.vote, v.sichtbar { wahl(m, v) }
            if team.canManage {
                NavigationLink(tr("Zu- und Absagen")) { AufstellungView(leitung: leitung, matchId: m.id, statuses: d) }
            }
        }
        .buttonStyle(.borderless)
    }

    /// Spieler des Spiels: Wahl bis zum Ende, danach das Ergebnis (wie Android `VoteBlock`).
    /// Erneut tippen nimmt die Stimme zurück.
    @ViewBuilder
    private func wahl(_ m: TeamMatch, _ v: MatchVote) -> some View {
        Text(tr("Spieler des Spiels")).font(.hubi(.subheadline).weight(.semibold))
        if v.closed {
            Text(v.gewinner)
        } else {
            Text(v.stand).font(.hubi(.footnote)).foregroundStyle(.secondary)
            if v.canVote {
                KnopfReihe {
                    ForEach(v.candidates) { c in
                        if v.myChoice == c.membership {
                            Button(c.name) { Task { await vote(m, nil) } }
                                .buttonStyle(.hauptknopf)
                                .accessibilityLabel(tr("Stimme für {name} zurücknehmen", ["name": c.name]))
                        } else {
                            Button(c.name) { Task { await vote(m, c.membership) } }
                                .buttonStyle(.bordered)
                                .accessibilityLabel(tr("{name} wählen", ["name": c.name]))
                        }
                    }
                }
                .disabled(busy)
            }
        }
    }

    private func vote(_ m: TeamMatch, _ player: Int?) async {
        busy = true
        defer { busy = false }
        let id = m.id
        switch await model.leitungCall(leitung, { api, base in try await api.voteMatch(base: base, id: id, player: player) }) {
        case .success:
            notice = player == nil ? tr("Stimme zurückgenommen.") : tr("Danke für deine Stimme.")
            await load()
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }

    private func reply(_ m: TeamMatch, _ answer: String) async {
        busy = true
        defer { busy = false }
        let id = m.id
        let note = answer.isEmpty ? "" : (notes[m.id] ?? m.myReply?.note ?? "")
        switch await model.leitungCall(leitung, { api, base in try await api.replyMatch(base: base, id: id, answer: answer, note: note) }) {
        case .success:
            notice = answer.isEmpty ? tr("Antwort zurückgenommen.") : tr("Danke für deine Antwort.")
            notes[m.id] = nil
            await load()
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }

    private func load() async {
        switch await model.leitungCall(leitung, { api, base in try await api.myTeams(base: base) }) {
        case .success(let fresh):
            data = fresh
            failure = nil
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }
}

/// Trainer: alle Antworten, Nominierung antippen (nominiert, Ersatz, nicht dabei), bekanntgeben.
private struct AufstellungView: View {
    @EnvironmentObject private var model: AppModel
    var leitung: LeadingEntry?
    let matchId: Int
    let statuses: MyTeams
    @State private var match: TeamMatch?
    @State private var state: [Int: String] = [:]
    @State private var failure: String?
    @State private var notice: String?
    @State private var busy = false

    var body: some View {
        HubiListe {
            if let failure { Section { MeldungText(failure, .fehler) } }
            if let notice { Section { MeldungText(notice, .gut) } }
            if let m = match {
                Section {
                    Text(m.title).font(.hubi(.headline)).accessibilityAddTraits(.isHeader)
                    if !m.anpfiff.isEmpty { Text(m.anpfiff) }
                    Text(m.summary.text).font(.hubi(.footnote)).foregroundStyle(.secondary)
                }
                Section {
                    ForEach(m.replies) { r in
                        let mark = state[r.membership].map { choiceLabel(statuses.squadStatuses, $0) } ?? tr("nicht dabei")
                        Button {
                            if let next = nextSquadStatus(state[r.membership]) { state[r.membership] = next } else { state[r.membership] = nil }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(r.name): \(r.answer.isEmpty ? tr("offen") : choiceLabel(statuses.answers, r.answer)) · \(mark)")
                                let extra = [
                                    r.note,
                                    r.by == "guardian" ? tr("von Erziehungsberechtigten") : "",
                                    m.passMissing.contains(r.membership) ? tr("ohne Spielberechtigung") : "",
                                ].filter { !$0.isEmpty }.joined(separator: ", ")
                                if !extra.isEmpty { Text(extra).font(.hubi(.footnote)).foregroundStyle(.secondary) }
                            }
                        }
                        .accessibilityLabel(tr("Nominierung von {name}", ["name": r.name]) + ": " + mark)
                        .disabled(busy)
                    }
                } header: {
                    Text(tr("Nominierung und Aufstellung"))
                } footer: {
                    Text(tr("Antippen wechselt: nominiert, Ersatz, nicht dabei."))
                }
                Section {
                    Button(tr("Aufstellung übernehmen")) { Task { await save(m) } }
                        .buttonStyle(.hauptknopf).disabled(busy)
                    Button(tr("Aufstellung bekanntgeben")) { Task { await publish(m) } }
                        .buttonStyle(.bordered).disabled(busy || m.squad.isEmpty)
                } footer: {
                    if let sent = m.squadSentAt, let date = Zeit.parse(sent) {
                        Text(tr("Bekanntgegeben am {datum}", ["datum": Zeit.datumUhrzeit(date)]))
                    } else {
                        Text(tr("Noch nicht bekanntgegeben."))
                    }
                }
            } else if failure == nil {
                Laedt()
            }
        }
        .navigationTitle(tr("Aufstellung"))
        .task { await load() }
    }

    private func take(_ m: TeamMatch) {
        match = m
        state = Dictionary(uniqueKeysWithValues: m.squad.map { ($0.membership, $0.status) })
    }

    private func load() async {
        let id = matchId
        await run(nil) { api, base in try await api.teamMatch(base: base, id: id) }
    }

    private func save(_ m: TeamMatch) async {
        let old = Dictionary(uniqueKeysWithValues: m.squad.map { ($0.membership, $0) })
        let rows = state.map { membership, status in
            MatchSquadRow(
                membership: membership,
                status: status,
                starting: status == "nominated" && old[membership]?.starting == true,
                number: old[membership]?.number ?? "",
                position: old[membership]?.position ?? ""
            )
        }
        let id = matchId
        await run(tr("Aufstellung gespeichert.")) { api, base in try await api.saveSquad(base: base, id: id, squad: rows) }
    }

    private func publish(_ m: TeamMatch) async {
        let id = matchId
        await run(tr("Aufstellung bekanntgegeben.")) { api, base in try await api.publishSquad(base: base, id: id) }
    }

    private func run(_ done: String?, _ work: @escaping @Sendable (Api, String) async throws -> TeamMatch) async {
        busy = true
        defer { busy = false }
        switch await model.leitungCall(leitung, work) {
        case .success(let fresh):
            take(fresh)
            failure = nil
            notice = done
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }
}
