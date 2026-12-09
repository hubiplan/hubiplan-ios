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

    /// Simulator-Prüfung 09.12.2026: weiße Schrift auf aufgehellten Hauptknöpfen im Dunkelmodus.
    func testKnopfSchriftAufVereinsfarbeLesbar() {
        // Hubi-Grün im Dunkeln: aufgehellte Fläche, Weiß darauf zu schwach, also dunkle Schrift
        XCTAssertLessThan(Design.kontrast("#ffffff", Vereinsfarbe.tint(nil, dunkel: true)) ?? 0, 4.5)
        XCTAssertEqual(Vereinsfarbe.knopfSchrift(nil, dunkel: true), "#1d2421")
        XCTAssertEqual(Vereinsfarbe.knopfSchrift(nil, dunkel: false), "#ffffff")
        // Gewünschte Schrift des Vereins gilt im Hellen, wenn sie reicht
        XCTAssertEqual(Vereinsfarbe.knopfSchrift(ClubTheme(primary: "1F3A93", onPrimary: "FFFF00"), dunkel: false), "#ffff00")
        for hex in ["0E7C66", "F2B33D", "#ffff00", "87CEEB", "ffffff", "000000", "C8102E", "1F3A93", "kaputt"] {
            for dunkel in [false, true] {
                let theme = ClubTheme(primary: hex, onPrimary: "FFFFFF")
                let flaeche = Vereinsfarbe.tint(theme, dunkel: dunkel)
                let schrift = Vereinsfarbe.knopfSchrift(theme, dunkel: dunkel)
                XCTAssertGreaterThanOrEqual(Design.kontrast(schrift, flaeche) ?? 0, 4.5, "\(schrift) auf \(flaeche), dunkel \(dunkel)")
            }
        }
    }

    /// `.borderedProminent` setzt immer weiße Schrift; außerhalb von `HauptknopfStil` daher `.hauptknopf`.
    func testHauptknoepfeNutzenLesbareSchrift() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("App/HUBIplan")
        var funde: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) where name.hasSuffix(".swift") && name != "Bausteine.swift" {
            let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            for (nummer, zeile) in text.components(separatedBy: "\n").enumerated() where zeile.contains(".buttonStyle(.borderedProminent)") {
                funde.append("\(name):\(nummer + 1)")
            }
        }
        XCTAssertEqual(funde, [], "Statt .borderedProminent: .buttonStyle(.hauptknopf)")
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
