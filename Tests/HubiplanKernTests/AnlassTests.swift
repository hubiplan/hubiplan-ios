import XCTest
@testable import HubiplanKern

/// Teile aus Konzept C: Anlasskarten in „Zu tun“ und „Bereich merken“. Dieselben Fälle prüft die
/// Android-App in `AnlassTest`.
final class AnlassTests: XCTestCase {
    func testLiestDieAntwortDesServers() throws {
        let text = """
        {"items": [{"kind": "meeting", "title": "Jahreshauptversammlung", "event_id": 7,
          "starts_at": "2026-12-19T19:00:00+01:00", "ends_at": "2026-12-19T21:00:00+01:00",
          "original_start": null, "all_day": false, "running": false, "meeting_id": 3,
          "checkin": false, "till": false, "neu": 1}]}
        """
        let liste = try JSONDecoder().decode(AnlassListe.self, from: Data(text.utf8))
        XCTAssertEqual(liste.items.count, 1)
        XCTAssertEqual(liste.items[0].eventId, 7)
        XCTAssertEqual(liste.items[0].meetingId, 3)
        XCTAssertNil(liste.items[0].originalStart)
    }

    func testKarteOeffnetVersammlungSonstTermin() {
        XCTAssertEqual(Anlass.ziel(AnlassItem(meetingId: 3)), .versammlung)
        XCTAssertEqual(Anlass.ziel(AnlassItem()), .termin)
    }

    func testKnoepfeNachRechtenEinlassVorKasse() {
        XCTAssertEqual(Anlass.knoepfe(AnlassItem()), [])
        XCTAssertEqual(Anlass.knoepfe(AnlassItem(till: true)), [.kasse])
        XCTAssertEqual(Anlass.knoepfe(AnlassItem(checkin: true, till: true)), [.einlass, .kasse])
    }

    func testWannLaeuftGanztaegigOderUhrzeit() {
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        XCTAssertEqual(Anlass.wann(AnlassItem(allDay: true, running: true), timeZone: berlin), "Läuft gerade")
        XCTAssertEqual(Anlass.wann(AnlassItem(allDay: true), timeZone: berlin), "Heute ganztägig")
        XCTAssertEqual(Anlass.wann(AnlassItem(startsAt: "2026-12-19T17:00:00Z"), timeZone: berlin), "Heute 18:00 Uhr")
        XCTAssertEqual(Anlass.wann(AnlassItem(startsAt: "kaputt"), timeZone: berlin), "Heute")
    }

    func testBereichMerkenOhneIch() {
        XCTAssertEqual(VerwaltungReiter.startReiter(gemerkt: nil), VerwaltungReiter.start)
        XCTAssertEqual(VerwaltungReiter.startReiter(gemerkt: "s:finance"), "s:finance")
        XCTAssertEqual(VerwaltungReiter.startReiter(gemerkt: VerwaltungReiter.ich), VerwaltungReiter.start)
        XCTAssertTrue(VerwaltungReiter.merkbar("g:finanzen"))
        XCTAssertFalse(VerwaltungReiter.merkbar(VerwaltungReiter.ich))
        XCTAssertFalse(VerwaltungReiter.merkbar(VerwaltungReiter.mitglied))
    }
}
