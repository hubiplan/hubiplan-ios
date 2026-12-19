import Foundation
import XCTest
@testable import HubiplanKern

/// Kassenmodus am Fest (V9). Dieselben Fälle prüft die Android-App in `KassenmodusTest`.
final class KassenmodusTests: XCTestCase {
    func testBleibtNurEntsperrtUndBeiDerAnsicht() {
        XCTAssertTrue(Kassenmodus.bleibtAn(.quittung, entsperrt: true, quittungOffen: true, einlassOffen: false))
        XCTAssertFalse(Kassenmodus.bleibtAn(.quittung, entsperrt: false, quittungOffen: true, einlassOffen: false))
        XCTAssertFalse(Kassenmodus.bleibtAn(.quittung, entsperrt: true, quittungOffen: false, einlassOffen: true))
        XCTAssertTrue(Kassenmodus.bleibtAn(.einlass, entsperrt: true, quittungOffen: false, einlassOffen: true))
        XCTAssertFalse(Kassenmodus.bleibtAn(.einlass, entsperrt: true, quittungOffen: true, einlassOffen: false))
        XCTAssertFalse(Kassenmodus.bleibtAn(nil, entsperrt: true, quittungOffen: true, einlassOffen: true))
    }

    func testOhneLeisteNurImKassenmodus() {
        XCTAssertTrue(Kassenmodus.zeigtLeiste(nil))
        XCTAssertFalse(Kassenmodus.zeigtLeiste(.quittung))
        XCTAssertFalse(Kassenmodus.zeigtLeiste(.einlass))
    }

    func testZurueckFuehrtNichtHinaus() {
        XCTAssertEqual(Kassenmodus.zurueck(nil), .verlassen)
        XCTAssertEqual(Kassenmodus.zurueck(.quittung), .naechste)
        XCTAssertEqual(Kassenmodus.zurueck(.einlass), .bleiben)
    }
}
