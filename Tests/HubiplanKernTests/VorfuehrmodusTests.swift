import XCTest
@testable import HubiplanKern

final class VorfuehrmodusTests: XCTestCase {
    func testNurStartargument() {
        XCTAssertTrue(Vorfuehrmodus.verlangt(["HUBIplan", "-demo", "1", "-reiter", "noten"]))
        XCTAssertTrue(Vorfuehrmodus.verlangt(["HUBIplan", "-demo", "YES"]))
        XCTAssertFalse(Vorfuehrmodus.verlangt(["HUBIplan", "-demo", "0"]))
        XCTAssertFalse(Vorfuehrmodus.verlangt(["HUBIplan", "-demo"]))
        XCTAssertFalse(Vorfuehrmodus.verlangt(["HUBIplan"]))
    }
}
