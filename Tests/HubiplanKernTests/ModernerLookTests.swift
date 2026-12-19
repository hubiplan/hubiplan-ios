import XCTest
@testable import HubiplanKern

/// Moderner Look: Grund und Flächen in Tönen der Vereinsfarbe, lesbar bei jeder Vereinsfarbe
/// (gleiche Fälle wie `ModernerLookTest` der Android-App).
final class ModernerLookTests: XCTestCase {
    private let farben = ["#0e7c66", "#ffd700", "#e0a526", "#7fb3d5", "#4caf50", "#00a0e0", "#1f4e79", "#560000", "#8c1f2f", "#7b2cbf", "#000000", "#ffffff"]

    private func werte() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/HubiplanKern/Gestaltung/werte.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    func testTonStimmtMitDerWerteDatei() throws {
        let w = try werte()
        let flaeche = try XCTUnwrap((w["marke"] as? [String: Any])?["flaeche"] as? [String: NSNumber])
        XCTAssertEqual(flaeche["hell"]?.doubleValue, Design.flaecheTonHell)
        XCTAssertEqual(flaeche["dunkel"]?.doubleValue, Design.flaecheTonDunkel)
        XCTAssertEqual(((w["leiste"] as? [String: NSNumber])?["rand"])?.doubleValue, Design.leisteRand)
        let anzeige = try XCTUnwrap(((w["schrift"] as? [String: Any])?["stufen"] as? [String: Any])?["anzeige"] as? [String: NSNumber])
        XCTAssertEqual(anzeige["groesse"]?.doubleValue, Design.anzeigeGroesse)
        XCTAssertEqual(anzeige["zeile"]?.doubleValue, Design.anzeigeZeile)
    }

    func testGetoenteFlaechenBleibenLesbar() {
        for hex in farben {
            for dunkel in [false, true] {
                let n = Design.neutral(dunkel: dunkel, primaer: hex)
                for f in [n.grund, n.karte, n.platzhalter] {
                    XCTAssertGreaterThanOrEqual(Design.kontrast(n.schrift, f) ?? 0, 4.5, "\(hex) \(dunkel) Schrift")
                    XCTAssertGreaterThanOrEqual(Design.kontrast(n.gedaempft, f) ?? 0, 4.5, "\(hex) \(dunkel) gedämpft")
                    XCTAssertGreaterThanOrEqual(Design.kontrast(n.rand, f) ?? 0, 3.0, "\(hex) \(dunkel) Rand")
                }
                // Vereinsfarbe als Schrift bleibt auf dem getönten Grund und der Karte lesbar
                // (der Platzhalter beim Laden trägt keine Schrift)
                let tint = Vereinsfarbe.tint(ClubTheme(primary: hex), dunkel: dunkel)
                for f in [n.grund, n.karte] {
                    XCTAssertGreaterThanOrEqual(Design.kontrast(tint, f) ?? 0, 4.5, "\(hex) \(dunkel) Vereinsfarbe")
                }
            }
        }
    }

    func testHellBleibenKartenWeissDunkelNieSchwarz() {
        let hell = Design.neutral(dunkel: false, primaer: "#0e7c66")
        XCTAssertEqual(hell.karte, "#ffffff")
        XCTAssertNotEqual(hell.grund, Design.neutral(dunkel: false).grund)
        let dunkel = Design.neutral(dunkel: true, primaer: "#0e7c66")
        for f in [dunkel.grund, dunkel.karte, dunkel.platzhalter] { XCTAssertNotEqual(f, "#000000") }
        // Ohne Vereinsfarbe bleibt alles neutral
        XCTAssertEqual(Design.neutral(dunkel: true, primaer: nil), Design.neutral(dunkel: true))
    }

    func testStartGruesstMitVornamenUndDatum() throws {
        XCTAssertEqual(Startseite.gruss(vorname: " Anna "), "Hallo Anna")
        XCTAssertEqual(Startseite.gruss(vorname: ""), "Hallo")
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 19; c.hour = 12
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let tag = try XCTUnwrap(kalender.date(from: c))
        let zone = TimeZone(identifier: "Europe/Berlin")!
        XCTAssertEqual(Startseite.datum(tag, englisch: false, timeZone: zone), "Samstag, 19. Dezember")
        XCTAssertEqual(Startseite.datum(tag, englisch: true, timeZone: zone), "Saturday, 19 December")
    }

    func testFlaecheInVereinsfarbeLesbar() {
        for hex in farben {
            for dunkel in [false, true] {
                let f = Vereinsfarbe.flaeche(ClubTheme(primary: hex), dunkel: dunkel)
                XCTAssertGreaterThanOrEqual(Design.kontrast(f.flaeche, f.schrift) ?? 0, 4.5, "\(hex) \(dunkel)")
            }
        }
        // Dunkel: helles Gelb abgedunkelt, Schrift weiß
        let gelb = Vereinsfarbe.flaeche(ClubTheme(primary: "#ffd700"), dunkel: true)
        XCTAssertEqual(gelb.schrift, "#ffffff")
        XCTAssertNotEqual(gelb.flaeche, "#ffd700")
    }
}
