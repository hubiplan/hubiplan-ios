@testable import HubiplanKern
import XCTest

/// Mannschaften unter „Ich“ (HUBIplan Mannschaften), gleiche Fälle wie `MannschaftenTest` in
/// Android; alle Daten erfunden.
final class MannschaftenTests: XCTestCase {
    private let teams = """
    {"teams":[{"id":3,"name":"D-Jugend","short_name":"D1","sport":"Fußball","league":"Kreisliga",
      "age_group":"U13","can_manage":true,"coaches":["Erika Muster"],"version":2,
      "members":[{"id":1,"membership":11,"name":"Tom Muster","role":"player","role_label":"Spieler",
                  "number":"7","position":"Sturm","me":false}],
      "next_matches":[{"id":9,"team":{"id":3,"name":"D-Jugend"},"title":"D-Jugend – SV Beispiel",
        "opponent":"SV Beispiel","venue":"home","kind":"league","number":"","status":"scheduled",
        "starts_at":"2099-05-02T10:00:00+02:00","ends_at":"2099-05-02T12:00:00+02:00",
        "location":"Sportplatz","address":"Musterweg 1","meeting_at":"09:15","meeting_point":"Kabine",
        "note":"","event":40,"version":1,"open":true,
        "summary":{"yes":8,"maybe":1,"no":2,"open":3,"players":14,"min_players":9,"light":"yellow"},
        "my_reply":{"answer":"yes","note":"","by":"self"},
        "replies":[{"membership":11,"name":"Tom Muster","role":"player","answer":"no","note":"krank","by":"guardian"}],
        "squad":[{"membership":11,"name":"Tom Muster","status":"nominated","starting":true,"number":"7","position":"Sturm"}],
        "squad_sent_at":"2099-05-01T18:00:00+02:00","asked_at":"2099-04-22T08:00:00+02:00"}]}],
     "guardian":false,
     "answers":[{"value":"yes","label":"Zusage"},{"value":"no","label":"Absage"},{"value":"maybe","label":"Vielleicht"}],
     "statuses":[{"value":"scheduled","label":"geplant"},{"value":"cancelled","label":"abgesagt"}],
     "venues":[{"value":"home","label":"Heimspiel"}],"kinds":[{"value":"league","label":"Punktspiel"}],
     "squad_statuses":[{"value":"nominated","label":"nominiert"},{"value":"reserve","label":"Ersatz"}]}
    """

    override func setUp() {
        Texte.language = "de"
    }

    func testMannschaftenLesen() throws {
        let d = try JSONDecoder().decode(MyTeams.self, from: Data(teams.utf8))
        let m = d.teams[0].nextMatches[0]
        XCTAssertTrue(d.teams[0].canManage)
        XCTAssertEqual(d.teams[0].detail, "Kreisliga · U13")
        XCTAssertEqual(m.myReply?.answer, "yes")
        XCTAssertEqual(m.treffpunkt, "Treffpunkt 09:15 Uhr, Kabine")
        XCTAssertEqual(m.replies[0].by, "guardian")
        XCTAssertEqual(m.summary.text, "8 zugesagt, 1 vielleicht, 2 abgesagt, 3 offen · knapp")
        XCTAssertEqual(m.squad[0].text(d.squadStatuses), "7 Tom Muster, Sturm (Startaufstellung)")
        XCTAssertEqual(MatchSquadRow(membership: 11, name: "Tom Muster", status: "reserve").text(d.squadStatuses), "Tom Muster (Ersatz)")
        XCTAssertEqual(choiceLabel(d.answers, "no"), "Absage")
        XCTAssertEqual(choiceLabel(d.answers, "unbekannt"), "unbekannt")
    }

    func testAeltererServerOhneNeueFelder() throws {
        let m = try JSONDecoder().decode(TeamMatch.self, from: Data(#"{"id":1,"team":{"id":2}}"#.utf8))
        XCTAssertNil(m.myReply)
        XCTAssertFalse(m.open)
        XCTAssertEqual(m.treffpunkt, "")
        XCTAssertEqual(MatchSummary().text, "0 zugesagt, 0 vielleicht, 0 abgesagt, 0 offen")
    }

    func testErgebnisZeile() throws {
        let json = #"{"id":1,"team":{"id":2},"result":{"own":3,"opponent":1,"sets":[],"note":"","text":"3:1","outcome":"win"}}"#
        let m = try JSONDecoder().decode(TeamMatch.self, from: Data(json.utf8))
        XCTAssertEqual(resultLine(m.result), "Ergebnis 3:1 · Sieg")
        XCTAssertEqual(resultLine(MatchResult(text: "2:2")), "Ergebnis 2:2")
        XCTAssertEqual(resultLine(nil), "")
    }

    func testAmpelUndNominierung() {
        XCTAssertEqual(lightLabel("green"), "reicht")
        XCTAssertEqual(lightLabel("red"), "zu wenige")
        XCTAssertEqual(lightLabel(""), "")
        XCTAssertEqual(nextSquadStatus(nil), "nominated")
        XCTAssertEqual(nextSquadStatus("nominated"), "reserve")
        XCTAssertNil(nextSquadStatus("reserve"))
    }

    func testIchZeigtMannschaftenNurImKader() throws {
        let on = try JSONDecoder().decode(PortalAccess.self, from: Data(#"{"id":1,"club_name":"Musterverein","teams_enabled":true,"teams_open":2}"#.utf8))
        XCTAssertTrue(on.hasTeams)
        XCTAssertEqual(on.teamsOpen, 2)
        let off = try JSONDecoder().decode(PortalAccess.self, from: Data(#"{"id":1,"club_name":"Musterverein"}"#.utf8))
        XCTAssertFalse(off.hasTeams)
        XCTAssertEqual(teamsSummary(2), "2 Abfragen warten auf deine Antwort")
        XCTAssertEqual(teamsSummary(0), "Spiele, Zu- und Absagen")
        XCTAssertEqual(IchGruppe.gruppe("mannschaften"), .mitmachen)
        XCTAssertTrue(Startseite.bereiche.contains("teams"))
    }

    func testVerfuegbarkeitsabfrage() throws {
        let json = """
        {"teams":[{"id":3,"name":"D-Jugend","polls":[{"id":5,"title":"Hallenturnier","note":"",
          "deadline":"2099-01-10T20:00:00+01:00","closed":false,"open":true,"players":12,"unanswered":4,
          "options":[{"id":7,"starts_at":"2099-01-20T10:00:00+01:00","label":"","yes":6,"maybe":1,"no":1},
                     {"id":8,"starts_at":"2099-01-27T10:00:00+01:00","label":"Ausweichtermin","yes":2,"maybe":0,"no":5}],
          "my_answers":{"7":"yes"}}]}]}
        """
        let data = try JSONDecoder().decode(MyTeams.self, from: Data(json.utf8))
        let poll = try XCTUnwrap(data.teams.first?.polls.first)
        XCTAssertEqual(poll.myAnswers["7"], "yes")
        XCTAssertNil(poll.myAnswers["8"])
        XCTAssertEqual(poll.options.first?.zahlen, "6 können, 1 vielleicht, 1 können nicht")
        XCTAssertTrue(poll.options.last?.kopf.hasSuffix(" · Ausweichtermin") ?? false)
        XCTAssertFalse(poll.frist.isEmpty)
        XCTAssertEqual(nextPollAnswer("yes", "yes"), "")
        XCTAssertEqual(nextPollAnswer("yes", "no"), "no")
        XCTAssertEqual(nextPollAnswer(nil, "maybe"), "maybe")
    }

    func testLesebestaetigungImEingang() throws {
        let json = #"[{"id":4,"subject":"Sommerfest","read_at":"2099-01-02T10:00:00+01:00"},{"id":5,"subject":"Neu"}]"#
        let items = try JSONDecoder().decode([CircularItem].self, from: Data(json.utf8))
        XCTAssertNotNil(items[0].readAt)
        XCTAssertNil(items[1].readAt)
    }

    func testSpielerDesSpiels() throws {
        let json = """
        {"teams":[{"id":3,"name":"D-Jugend","next_matches":[],
          "vote_matches":[
            {"id":9,"team":{"id":3,"name":"D-Jugend"},"title":"D-Jugend – SV Beispiel","starts_at":"2099-05-02T10:00:00+02:00",
             "vote":{"open":true,"until":"2099-05-05T10:00:00+02:00","closed":false,"votes":3,
               "can_vote":true,"my_choice":12,"candidates":[{"membership":12,"name":"Mia Mitte"},
               {"membership":13,"name":"Ben Beispiel"}],"winners":[]}},
            {"id":8,"team":{"id":3,"name":"D-Jugend"},"title":"D-Jugend – TV Muster","starts_at":"2099-04-25T10:00:00+02:00",
             "vote":{"open":false,"until":"2099-04-28T10:00:00+02:00","closed":true,"votes":5,
               "can_vote":false,"my_choice":null,"candidates":[],
               "winners":[{"membership":12,"name":"Mia Mitte","votes":2},{"membership":13,"name":"Ben Beispiel","votes":2}]}},
            {"id":7,"team":{"id":3,"name":"D-Jugend"},"title":"D-Jugend – SC Probe","starts_at":"2099-04-18T10:00:00+02:00","vote":null}]}]}
        """
        let d = try JSONDecoder().decode(MyTeams.self, from: Data(json.utf8))
        let spiele = try XCTUnwrap(d.teams.first).voteMatches
        XCTAssertEqual(spiele.count, 3)
        let v = try XCTUnwrap(spiele[0].vote)
        XCTAssertTrue(v.sichtbar && v.canVote)
        XCTAssertEqual(v.myChoice, 12)
        XCTAssertEqual(v.candidates.map(\.name), ["Mia Mitte", "Ben Beispiel"])
        XCTAssertEqual(voteCount(v.votes), "3 Stimmen")
        XCTAssertEqual(voteCount(1), "1 Stimme")
        XCTAssertEqual(try XCTUnwrap(spiele[1].vote).gewinner, "Mia Mitte (2 Stimmen), Ben Beispiel (2 Stimmen)")
        var leer = v
        leer.winners = []
        XCTAssertEqual(leer.gewinner, "Keine Stimmen abgegeben.")
        XCTAssertNil(spiele[2].vote)
        XCTAssertTrue(d.teams[0].nextMatches.isEmpty)
    }
}
