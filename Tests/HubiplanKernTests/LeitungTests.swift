import XCTest
@testable import HubiplanKern

/// „Meine Leitung“ und Mitarbeitende nachsehen; dieselben Fälle in der Android-App (LeitungTest).
/// Erfundene Personen.
final class LeitungTests: XCTestCase {
    private func me(_ rest: String) throws -> Me {
        let json = """
        {"user": {"email": "petra.beispiel@example.org", "display": "Petra Beispiel"},
         "device": {"id": 1, "name": "Telefon", "platform": "ios"}, "portal": []\(rest)}
        """
        return try JSONDecoder().decode(Me.self, from: Data(json.utf8))
    }

    func testMitarbeitendeOhneMitgliederbereich() throws {
        let e = try XCTUnwrap(me("""
        , "leading": [{"kind": "staff", "id": 7, "org_id": 1, "org_name": "SV Musterstadt", "activity": "Übungsleiterin",
          "base": "/api/leading/7/", "areas": ["helpers", "training", "unbekannt"]}]
        """).leading.first)
        XCTAssertTrue(e.isStaff)
        XCTAssertEqual(e.base, "/api/leading/7/")
        XCTAssertEqual(e.title, "SV Musterstadt · Übungsleiterin")
        // Feste Reihenfolge; was die App nicht kennt, fällt weg
        XCTAssertEqual(e.bereiche, [.training, .dienste])
    }

    func testMitgliedLeitetUeberSeinenZugang() {
        let e = LeadingEntry(kind: "member", id: 3, orgName: "SV Musterstadt", areas: ["courses"])
        XCTAssertFalse(e.isStaff)
        XCTAssertEqual(e.base, "/api/portal/3/")
        XCTAssertEqual(e.title, "SV Musterstadt")
        XCTAssertEqual(e.bereiche, [.kurse])
    }

    func testAeltererServerSendetKeineLeitung() throws {
        XCTAssertEqual(try me("").leading, [])
    }

    func testAnwesenheitErsetztDenKurstag() {
        var kurs = LedCourse(
            event: 1,
            days: ["2027-01-05", "2027-01-12"],
            today: "2027-01-05",
            dateToday: "2027-01-06",
            participants: [
                CourseParticipant(id: 1, name: "Gerd Gast", attended: ["2027-01-05"]),
                CourseParticipant(id: 2, name: "Mia Muster"),
            ]
        )
        XCTAssertEqual(kurs.startDay, "2027-01-05")
        XCTAssertEqual(kurs.presentOn("2027-01-05", id: 2, present: true), [1, 2])
        XCTAssertEqual(kurs.presentOn("2027-01-05", id: 1, present: false), [])
        XCTAssertFalse(kurs.isFuture("2027-01-05"))
        XCTAssertTrue(kurs.isFuture("2027-01-12"))
        kurs.today = nil
        XCTAssertEqual(kurs.startDay, "2027-01-05")
        XCTAssertEqual(LedCourse(event: 1).startDay, "")
    }

    func testKurszeile() {
        XCTAssertEqual(LedCourseRow(event: 1, title: "Yoga", location: "Vereinsheim", nextDay: "2027-01-05").line,
                       "nächster Kurstag 05.01.2027 · Vereinsheim")
        XCTAssertEqual(LedCourseRow(event: 1, title: "Yoga").line, "alle Kurstage vorbei")
    }

    func testMitarbeitendeNachsehen() {
        var petra = StaffItem(id: 1, name: "Petra Beispiel", activity: "Übungsleiterin", validFrom: "2026-03-01")
        XCTAssertTrue(petra.matches(""))
        XCTAssertTrue(petra.matches("übungs petra"))
        XCTAssertFalse(petra.matches("Hausmeister"))
        XCTAssertEqual(petra.period, "seit 01.03.2026")
        XCTAssertEqual(petra.line, "Übungsleiterin")
        petra.validUntil = "2027-12-31"
        XCTAssertEqual(petra.period, "bis 31.12.2027")
        petra.validUntil = "2025-12-31"
        petra.ended = true
        XCTAssertEqual(petra.line, "Übungsleiterin · beendet am 31.12.2025")
    }

    func testBereichMitarbeitendeNurMitModulUndRecht() {
        XCTAssertTrue(AdminUnit(id: 1, name: "Verein", permissions: ["roles.view"], modules: ["staff"]).showsStaff)
        XCTAssertFalse(AdminUnit(id: 1, name: "Verein", permissions: ["roles.view"]).showsStaff)
        XCTAssertFalse(AdminUnit(id: 1, name: "Verein", permissions: ["members.view"], modules: ["staff"]).showsStaff)
        XCTAssertFalse(AdminUnit(id: 1, name: "Zug", permissions: ["roles.view"], scope: "d", modules: ["staff"]).showsStaff)
    }
}
