import XCTest
@testable import HubiplanKern

/// Fahrgemeinschaften am Termin (wie Android `FahrtenTest`). Erfundene Daten.
final class FahrtenTests: XCTestCase {
    private let server = "https://verein.example.de"

    override func setUp() { Texte.language = "de" }
    override func tearDown() { Texte.language = "de" }

    private let tag = #"""
    {"date":"2026-12-12","open":true,"closed_reason":"","driving":false,"seat":null,"searching":false,
     "offers":[{"id":4,"driver_name":"Erika Muster","seats":3,"free":2,"meeting_point":"Vereinsheim",
                "departs_at":"17:30","note":"","passengers":["Max Beispiel"],"mine":false,"joined":false}],
     "requests":[{"id":9,"name":"Paul Probe","place":"Markt","note":"","mine":false}]}
    """#

    func testTagUndZusammenfassung() throws {
        let day = try JSONDecoder().decode(RideDay.self, from: Data(tag.utf8))
        XCTAssertTrue(day.free)
        XCTAssertFalse(day.empty)
        XCTAssertEqual(day.offers[0].summary, "2 von 3 Plätzen frei · Abfahrt 17:30 · Treffpunkt: Vereinsheim")
        Texte.language = "en"
        XCTAssertEqual(day.offers[0].summary, "2 of 3 seats free · Departs 17:30 · Meeting point: Vereinsheim")
    }

    func testWerFaehrtKannNichtNochmalAnbieten() throws {
        let json = tag.replacingOccurrences(of: #""seat":null"#, with: #""seat":4"#)
        let day = try JSONDecoder().decode(RideDay.self, from: Data(json.utf8))
        XCTAssertFalse(day.free)
    }

    func testTerminTagInOrtszeit() {
        // 23:30 UTC ist in Deutschland schon der nächste Tag
        XCTAssertEqual(rideDay("2026-12-11T23:30:00Z"), "2026-12-12")
        XCTAssertEqual(rideDay("2026-07-01T21:59:00.000Z"), "2026-07-01")
        XCTAssertEqual(rideDay("2026-07-01T22:00:00Z"), "2026-07-02")
    }

    func testUhrzeit() {
        XCTAssertTrue(Fahrten.validTime(""))
        XCTAssertTrue(Fahrten.validTime("7:05"))
        XCTAssertTrue(Fahrten.validTime("17:30"))
        XCTAssertFalse(Fahrten.validTime("24:00"))
        XCTAssertFalse(Fahrten.validTime("17.30"))
    }

    func testAdressen() async throws {
        let net = FakeTransport(Array(repeating: FakeTransport.json(200, tag), count: 7))
        let api = Api(server: server, transport: net, tokens: FakeTokens("hpd_a"))
        _ = try await api.rideDay(accessId: 3, eventId: 7, date: "2026-12-12")
        _ = try await api.offerRide(accessId: 3, eventId: 7, date: "2026-12-12", seats: 2, meetingPoint: "Markt", departsAt: nil, note: "")
        _ = try await api.withdrawRide(accessId: 3, eventId: 7, date: "2026-12-12")
        _ = try await api.joinRide(accessId: 3, eventId: 7, rideId: 4)
        _ = try await api.leaveRide(accessId: 3, eventId: 7, date: "2026-12-12")
        _ = try await api.searchRide(accessId: 3, eventId: 7, date: "2026-12-12", place: "Markt", note: "")
        _ = try await api.stopRideSearch(accessId: 3, eventId: 7, date: "2026-12-12")
        let base = "https://verein.example.de/api/portal/3/events/7/rides/"
        XCTAssertEqual(net.seen.map(\.method), ["GET", "POST", "DELETE", "POST", "DELETE", "POST", "DELETE"])
        XCTAssertEqual(net.seen.map(\.url), [
            base + "?date=2026-12-12", base, base + "?date=2026-12-12", base + "4/seat/",
            base + "seat/?date=2026-12-12", base + "search/", base + "search/?date=2026-12-12",
        ])
    }
}
