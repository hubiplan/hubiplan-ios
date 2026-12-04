import XCTest
@testable import HubiplanKern

/// UX-Evaluation 04.12.2026: Vereinsfarbe statt Apple-Blau, immer lesbar (wie Android).
final class VereinsfarbeTests: XCTestCase {
    private func lesbar(_ farbe: String, dunkel: Bool, file: StaticString = #filePath, line: UInt = #line) {
        for flaeche in Vereinsfarbe.flaechen(dunkel: dunkel) {
            XCTAssertGreaterThanOrEqual(Design.kontrast(farbe, flaeche) ?? 0, 4.5, "\(farbe) auf \(flaeche)", file: file, line: line)
        }
    }

    func testOhneVereinsfarbeHubiGruen() {
        XCTAssertEqual(Vereinsfarbe.tint(nil, dunkel: false), "#0e7c66")
        lesbar(Vereinsfarbe.tint(nil, dunkel: false), dunkel: false)
        lesbar(Vereinsfarbe.tint(nil, dunkel: true), dunkel: true)
    }

    func testDunkleVereinsfarbeBleibtImHellenModus() {
        let theme = ClubTheme(primary: "1F3A93")
        XCTAssertEqual(Vereinsfarbe.tint(theme, dunkel: false), "#1f3a93")
        lesbar(Vereinsfarbe.tint(theme, dunkel: true), dunkel: true)
    }

    func testHelleVereinsfarbeWirdAbgedunkelt() {
        for hex in ["F2B33D", "#ffff00", "87CEEB", "ffffff", "000000", "C8102E"] {
            let theme = ClubTheme(primary: hex)
            lesbar(Vereinsfarbe.tint(theme, dunkel: false), dunkel: false)
            lesbar(Vereinsfarbe.tint(theme, dunkel: true), dunkel: true)
        }
        XCTAssertNotEqual(Vereinsfarbe.tint(ClubTheme(primary: "F2B33D"), dunkel: false), "#f2b33d")
    }

    func testSchriftAufDemAusweisBleibtLesbar() {
        XCTAssertEqual(Vereinsfarbe.schrift(auf: "0E7C66", gewuenscht: "FFFFFF"), "#ffffff")
        // Weiß auf Gold ist zu schwach: dunkle Schrift
        XCTAssertEqual(Vereinsfarbe.schrift(auf: "F2B33D", gewuenscht: "FFFFFF"), "#1d2421")
        XCTAssertEqual(Vereinsfarbe.schrift(auf: "1F3A93", gewuenscht: nil), "#ffffff")
        XCTAssertEqual(Vereinsfarbe.schrift(auf: nil, gewuenscht: "kaputt"), "#ffffff")
    }

    func testUngueltigeFarbeGiltAlsStandard() {
        XCTAssertEqual(Vereinsfarbe.tint(ClubTheme(primary: "grün"), dunkel: false), "#0e7c66")
    }

    func testZugangLiestVereinsfarben() throws {
        let json = #"{"id":3,"club_name":"Schützenverein Musterstadt","theme":{"primary":"0E7C66","on_primary":"FFFFFF","accent":"F2B33D","on_accent":"000000"}}"#
        let access = try JSONDecoder().decode(PortalAccess.self, from: Data(json.utf8))
        XCTAssertEqual(access.theme?.primary, "0E7C66")
        XCTAssertEqual(access.theme?.onAccent, "000000")
        let alt = try JSONDecoder().decode(PortalAccess.self, from: Data(#"{"id":3,"club_name":"Musterstadt"}"#.utf8))
        XCTAssertNil(alt.theme)
    }
}
