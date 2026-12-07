import XCTest
@testable import HubiplanKern

/// Verzehrkonto unter „Ich“, gleiche Fälle wie `VerzehrkontoTest` in Android. Alle Beträge erfunden.
final class VerzehrkontoTests: XCTestCase {
    func testAntwortLesen() throws {
        let json = #"""
        {"balance":"4.40","limit":null,
         "open":[{"id":1,"day":"2030-03-01","name":"Pils 0,3 l","price":"2.20","quantity":2,
                  "total":"4.40","event":3,"event_title":"Sommerfest","state":"open",
                  "invoice":null,"invoice_number":"","created_at":"2030-03-01T20:00:00Z"}],
         "invoices":[{"id":5,"number":"R-2030-0005","date":"2030-02-01","subject":"Verzehr","total":"8.80"}]}
        """#
        let tab = try JSONDecoder().decode(MyTab.self, from: Data(json.utf8))
        XCTAssertEqual(tab.balance, "4.40")
        XCTAssertNil(tab.limit)
        XCTAssertEqual(tab.open.first?.quantity, 2)
        XCTAssertEqual(tab.open.first?.eventTitle, "Sommerfest")
        XCTAssertEqual(tab.invoices.first?.number, "R-2030-0005")
        XCTAssertTrue(tab.open[0].text.contains("2 × Pils 0,3 l"))
        XCTAssertTrue(tab.open[0].text.hasSuffix("· Sommerfest"))
    }

    func testKurzstand() {
        XCTAssertEqual(tabSummary(nil), "Nichts offen")
        XCTAssertEqual(tabSummary("0.00"), "Nichts offen")
        XCTAssertTrue(tabSummary("4.40").hasSuffix("offen"))
    }

    func testNurMitModul() throws {
        let on = try JSONDecoder().decode(PortalAccess.self, from: Data(#"{"id":1,"club_name":"Musterverein","tabs_enabled":true,"tabs_balance":"4.40"}"#.utf8))
        XCTAssertTrue(on.hasTab)
        XCTAssertEqual(on.tabsBalance, "4.40")
        let off = try JSONDecoder().decode(PortalAccess.self, from: Data(#"{"id":1,"club_name":"Musterverein"}"#.utf8))
        XCTAssertFalse(off.hasTab)
        XCTAssertEqual(IchGruppe.gruppe("verzehrkonto"), .geld)
        XCTAssertEqual(IchGruppe.symbol("verzehrkonto"), .kassenbuch)
    }
}
