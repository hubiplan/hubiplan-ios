import XCTest
@testable import HubiplanKern

/// Welcher Reiter gilt, wenn sich Rechte oder Inhalte ändern; dieselben Fälle wie in der
/// Android-App (`ReiterfuehrungTest`).
final class ReiterfuehrungTests: XCTestCase {
    private let leiste = Zustand.festeReiter + ["verwaltung"]

    func testReiterBleibtWennEsIhnGibt() {
        XCTAssertNil(Reiterfuehrung.leistenKorrektur(tab: "start", nurVerwaltung: false, leiste: leiste))
        XCTAssertNil(Reiterfuehrung.leistenKorrektur(tab: "verwaltung", nurVerwaltung: false, leiste: leiste))
        XCTAssertNil(Reiterfuehrung.verwaltungKorrektur(tab: "termine", nurVerwaltung: false, reiter: []))
        XCTAssertNil(Reiterfuehrung.leerKorrektur(tab: "konto", leer: true))
    }

    func testNurVerwaltungFolgtDenReiternDerEinheit() {
        let reiter = ["start", "kasse"]
        XCTAssertEqual(Reiterfuehrung.verwaltungKorrektur(tab: "start", nurVerwaltung: true, reiter: reiter), "v:start")
        XCTAssertNil(Reiterfuehrung.verwaltungKorrektur(tab: "v:kasse", nurVerwaltung: true, reiter: reiter))
        XCTAssertNil(Reiterfuehrung.verwaltungKorrektur(tab: "v:ich", nurVerwaltung: true, reiter: reiter))
        XCTAssertEqual(Reiterfuehrung.verwaltungKorrektur(tab: "v:mitglieder", nurVerwaltung: true, reiter: reiter), "v:start")
        // Nicht mehr nur Verwaltung: zurück zu den gewohnten Reitern
        XCTAssertEqual(Reiterfuehrung.verwaltungKorrektur(tab: "v:kasse", nurVerwaltung: false, reiter: reiter), "start")
        XCTAssertNil(Reiterfuehrung.leistenKorrektur(tab: "v:kasse", nurVerwaltung: true, leiste: leiste))
    }

    func testEntzogeneReiterFuehrenZuStart() {
        XCTAssertEqual(Reiterfuehrung.leerKorrektur(tab: "termine", leer: true), "start")
        XCTAssertEqual(Reiterfuehrung.leerKorrektur(tab: "konto", leer: false), "start")
        XCTAssertNil(Reiterfuehrung.leerKorrektur(tab: "termine", leer: false))
        XCTAssertEqual(Reiterfuehrung.leistenKorrektur(tab: "verwaltung", nurVerwaltung: false, leiste: Zustand.festeReiter), "start")
        XCTAssertEqual(Reiterfuehrung.leistenKorrektur(tab: "noten", nurVerwaltung: false, leiste: leiste), "start")
        XCTAssertNil(Reiterfuehrung.leistenKorrektur(tab: "termine", nurVerwaltung: false, leiste: Zustand.festeReiter))
    }
}
