import Foundation
import XCTest
@testable import HubiplanKern

/// „Große Ansicht“ (V8): größere Schrift zusätzlich zum Gerät, Ziele 56 Punkte.
/// Dieselben Fälle prüft die Android-App in `GrosseAnsichtTest`.
final class GrosseAnsichtTests: XCTestCase {
    func testAusLaesstDasGeraet() {
        XCTAssertEqual(GrosseAnsicht.stufe(3, an: false), 3)
        XCTAssertEqual(GrosseAnsicht.stufe(5, an: false), 5)
    }

    func testAnGehtEineStufeHoeher() {
        XCTAssertEqual(GrosseAnsicht.stufe(3, an: true), 4)
        XCTAssertEqual(GrosseAnsicht.stufe(0, an: true), 1)
    }

    func testHoechstensBisXxxLargeAberNieKleinerAlsDasGeraet() {
        XCTAssertEqual(GrosseAnsicht.stufe(5, an: true), 6)
        XCTAssertEqual(GrosseAnsicht.stufe(6, an: true), 6)
        XCTAssertEqual(GrosseAnsicht.stufe(9, an: true), 9)
    }

    func testWerteWieInDerWerteDatei() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Sources/HubiplanKern/Gestaltung/werte.json"))
        let werte = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let schrift = try XCTUnwrap(werte["schrift"] as? [String: Any])
        let gross = try XCTUnwrap(schrift["grosseAnsicht"] as? [String: Any])
        XCTAssertEqual((gross["text"] as? NSNumber)?.intValue, GrosseAnsicht.text)
        XCTAssertEqual((gross["ziel"] as? NSNumber)?.doubleValue, GrosseAnsicht.ziel)
        let stufen = try XCTUnwrap(schrift["stufen"] as? [String: Any])
        let text = try XCTUnwrap(stufen["text"] as? [String: Any])
        XCTAssertEqual((text["groesse"] as? NSNumber)?.intValue, GrosseAnsicht.textGroesse)
    }
}
