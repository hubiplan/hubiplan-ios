import Foundation
import XCTest
@testable import HubiplanKern

/// Widgets (V7): welcher Termin im Widget steht und wann es Zusagen und Absagen anbietet.
/// Dieselben Fälle prüft die Android-App in `WidgetTest`.
final class WidgetTests: XCTestCase {
    private let jetzt = Zeit.parse("2026-12-20T12:00:00+01:00")!

    private func termin(
        _ key: String, _ beginn: String, _ ende: String,
        abgesagt: Bool = false, rsvp: Bool = false, antwort: String? = nil, frist: String? = nil
    ) throws -> Occurrence {
        var json: [String: Any] = [
            "key": key, "event_id": 7, "title": "Termin \(key)", "starts_at": beginn, "ends_at": ende,
            "is_cancelled": abgesagt, "rsvp_enabled": rsvp,
        ]
        if let antwort { json["my_response"] = antwort }
        if let frist { json["rsvp_deadline"] = frist }
        return try JSONDecoder().decode(Occurrence.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testNaechsterLaufendOderKommend() throws {
        let termine = [
            try termin("vorbei", "2026-12-20T08:00:00+01:00", "2026-12-20T10:00:00+01:00"),
            try termin("laeuft", "2026-12-20T11:00:00+01:00", "2026-12-20T13:00:00+01:00"),
            try termin("spaeter", "2026-12-21T18:00:00+01:00", "2026-12-21T20:00:00+01:00"),
        ]
        XCTAssertEqual(WidgetRegeln.naechster(termine, jetzt: jetzt)?.key, "laeuft")
    }

    func testAbgesagteZaehlenNicht() throws {
        let termine = [
            try termin("abgesagt", "2026-12-21T18:00:00+01:00", "2026-12-21T20:00:00+01:00", abgesagt: true),
            try termin("danach", "2026-12-22T18:00:00+01:00", "2026-12-22T20:00:00+01:00"),
        ]
        XCTAssertEqual(WidgetRegeln.naechster(termine, jetzt: jetzt)?.key, "danach")
        XCTAssertNil(WidgetRegeln.naechster([], jetzt: jetzt))
    }

    func testAntwortenNurMitOffenerFrist() throws {
        let b = "2026-12-21T18:00:00+01:00"
        let e = "2026-12-21T20:00:00+01:00"
        XCTAssertTrue(WidgetRegeln.antworten(try termin("a", b, e, rsvp: true), jetzt: jetzt))
        XCTAssertTrue(WidgetRegeln.antworten(try termin("a", b, e, rsvp: true, frist: "2026-12-21T12:00:00+01:00"), jetzt: jetzt))
        XCTAssertFalse(WidgetRegeln.antworten(try termin("a", b, e, rsvp: true, frist: "2026-12-20T11:00:00+01:00"), jetzt: jetzt))
        XCTAssertFalse(WidgetRegeln.antworten(try termin("a", b, e, rsvp: true, antwort: "yes"), jetzt: jetzt))
        XCTAssertFalse(WidgetRegeln.antworten(try termin("a", b, e, rsvp: false), jetzt: jetzt))
    }

    func testNachDerAntwortKeineKnoepfe() throws {
        let t = try termin("a", "2026-12-21T18:00:00+01:00", "2026-12-21T20:00:00+01:00", rsvp: true)
        let stand = WidgetRegeln.stand(konto: "konto", zugang: 3, verein: "SV Musterstadt", termine: [t], jetzt: jetzt)
        XCTAssertTrue(WidgetRegeln.antworten(stand.termine[0], jetzt: jetzt))
        let danach = WidgetRegeln.beantwortet(stand, key: "a", antwort: "no")
        XCTAssertFalse(WidgetRegeln.antworten(danach.termine[0], jetzt: jetzt))
        XCTAssertEqual(danach.termine[0].antwort, "no")
        // Ein anderer Termin ändert nichts
        XCTAssertEqual(WidgetRegeln.beantwortet(stand, key: "b", antwort: "yes"), stand)
    }

    func testOhneTerminBleibtDerVerein() {
        let stand = WidgetRegeln.stand(konto: "konto", zugang: 3, verein: "SV Musterstadt", termine: [], jetzt: jetzt)
        XCTAssertNil(WidgetRegeln.aktuell(stand, jetzt: jetzt))
        XCTAssertEqual(stand.verein, "SV Musterstadt")
    }

    /// Nur iOS: Das Widget blättert ohne App weiter und schließt die Knöpfe mit der Frist.
    func testZeitleisteBlaettertWeiter() throws {
        let termine = [
            try termin("vorbei", "2026-12-20T08:00:00+01:00", "2026-12-20T10:00:00+01:00"),
            try termin("eins", "2026-12-20T18:00:00+01:00", "2026-12-20T20:00:00+01:00", rsvp: true, frist: "2026-12-20T16:00:00+01:00"),
            try termin("zwei", "2026-12-21T18:00:00+01:00", "2026-12-21T20:00:00+01:00"),
            try termin("drei", "2026-12-22T18:00:00+01:00", "2026-12-22T20:00:00+01:00"),
            try termin("vier", "2026-12-23T18:00:00+01:00", "2026-12-23T20:00:00+01:00"),
        ]
        let stand = WidgetRegeln.stand(konto: "k", zugang: 1, verein: "", termine: termine, jetzt: jetzt)
        XCTAssertEqual(stand.termine.map(\.key), ["eins", "zwei", "drei"])
        let wechsel = WidgetRegeln.wechsel(stand, jetzt: jetzt)
        XCTAssertEqual(wechsel.first, Zeit.parse("2026-12-20T16:00:00+01:00"))
        XCTAssertFalse(WidgetRegeln.antworten(stand.termine[0], jetzt: wechsel[0]))
        XCTAssertEqual(WidgetRegeln.aktuell(stand, jetzt: wechsel[1])?.key, "zwei")
    }

    func testLinksHinUndZurueck() {
        let links: [WidgetLink] = [
            .termin(konto: "a1", key: "7:2026-12-21", antwort: nil),
            .termin(konto: "a1", key: "7:2026-12-21", antwort: "yes"),
            .termin(konto: "a1", key: "7:2026-12-21", antwort: "no"),
            .ausweis,
        ]
        for link in links {
            XCTAssertEqual(WidgetLink.parse(link.url), link)
        }
    }

    func testFremdeLinksNicht() {
        for text in [
            "hubiplan://widget/termin?konto=a1&k=7&a=maybe",
            "hubiplan://widget/termin?k=7",
            "hubiplan://widget/loeschen",
            "hubiplan://termin?k=7&f=x",
            "https://widget/termin?konto=a1&k=7",
        ] {
            XCTAssertNil(WidgetLink.parse(URL(string: text)!), text)
        }
    }

    func testSpeicherUndAbmelden() throws {
        let ablage = try XCTUnwrap(UserDefaults(suiteName: "widget-tests-\(UUID().uuidString)"))
        XCTAssertEqual(WidgetSpeicher.lesen(ablage), WidgetStand())
        let t = try termin("a", "2026-12-21T18:00:00+01:00", "2026-12-21T20:00:00+01:00")
        let stand = WidgetRegeln.stand(konto: "eins", zugang: 1, verein: "SV Musterstadt", termine: [t], jetzt: jetzt)
        XCTAssertTrue(WidgetSpeicher.schreiben(stand, in: ablage))
        XCTAssertFalse(WidgetSpeicher.schreiben(stand, in: ablage))
        XCTAssertEqual(WidgetSpeicher.lesen(ablage), stand)
        XCTAssertFalse(WidgetSpeicher.leeren(konto: "zwei", in: ablage))
        XCTAssertTrue(WidgetSpeicher.leeren(konto: "eins", in: ablage))
        XCTAssertEqual(WidgetSpeicher.lesen(ablage).termine, [])
    }
}
