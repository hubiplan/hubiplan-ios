import Foundation
import XCTest
@testable import HubiplanKern

/// Suche auf „Start“ (V6): Bereiche, Termine und Mitteilungen auf dem Gerät. Dieselben Fälle prüft
/// die Android-App in `AppSucheTest`.
final class AppSucheTests: XCTestCase {
    private func termin(_ key: String, _ titel: String, ort: String = "") throws -> Occurrence {
        let json: [String: Any] = [
            "key": key, "event_id": 1, "title": titel, "location": ort,
            "starts_at": "2026-12-20T18:00:00+01:00", "ends_at": "2026-12-20T20:00:00+01:00",
        ]
        return try JSONDecoder().decode(Occurrence.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func mitteilung(_ id: Int, _ betreff: String, absender: String = "") throws -> CircularItem {
        let json: [String: Any] = ["id": id, "subject": betreff, "sender": absender]
        return try JSONDecoder().decode(CircularItem.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testRangTitelVorWortVorWeiteren() {
        XCTAssertEqual(AppSuche.rang("jahres", titel: "Jahreshauptversammlung"), 0)
        XCTAssertEqual(AppSuche.rang("fest", titel: "Großes Fest im Juni"), 1)
        XCTAssertEqual(AppSuche.rang("schützenhaus", titel: "Probe", weitere: ["Schützenhaus Musterstadt"]), 2)
        XCTAssertNil(AppSuche.rang("zelt", titel: "Probe", weitere: ["Schützenhaus"]))
    }

    func testUmlauteUndGrossschreibungEgal() {
        XCTAssertEqual(AppSuche.rang("SCHUETZENFEST", titel: "Schützenfest"), 0)
        XCTAssertEqual(AppSuche.rang("schützenfest", titel: "Schuetzenfest"), 0)
    }

    func testErstAbZweiZeichen() {
        XCTAssertNil(AppSuche.rang("j", titel: "Jahreshauptversammlung"))
        XCTAssertNil(AppSuche.rang("  ", titel: "Jahreshauptversammlung"))
        XCTAssertEqual(AppSuche.rang("ja", titel: "Jahreshauptversammlung"), 0)
        XCTAssertFalse(AppSuche.sucht("j "))
        XCTAssertTrue(AppSuche.sucht("ja"))
    }

    func testStichwortFindetBereich() {
        let ziele = AppSuche.ziele(["versammlungen", "rechnungen"], aufgaben: false, noten: false, ausweis: false)
        XCTAssertEqual(AppSuche.suche("protokoll", ziele: ziele, termine: [], mitteilungen: []).ziele, ["versammlungen"])
        XCTAssertEqual(AppSuche.suche("beitrag", ziele: ziele, termine: [], mitteilungen: []).ziele, ["rechnungen"])
    }

    func testZieleWieUnterVerein() {
        let ziele = AppSuche.ziele(["helferdienste", "training"], aufgaben: true, noten: true, ausweis: true)
        XCTAssertEqual(ziele, [AppSuche.ausweis, "training", AppSuche.aufgaben, AppSuche.noten])
        // Ohne Aufgaben bleibt „Helferdienste“
        XCTAssertTrue(AppSuche.ziele(["helferdienste"], aufgaben: false, noten: false, ausweis: false).contains("helferdienste"))
    }

    func testTermineNachRangDannDatumJedenNurEinmal() throws {
        let termine = [
            try termin("a", "Probe", ort: "Festzelt"),
            try termin("b", "Festumzug"),
            try termin("b", "Festumzug"),
            try termin("c", "Großes Fest"),
        ]
        XCTAssertEqual(AppSuche.suche("fest", ziele: [], termine: termine, mitteilungen: []).termine.map(\.key), ["b", "c", "a"])
    }

    func testHoechstensFuenfJeGruppe() throws {
        let termine = try (1...8).map { try termin("k\($0)", "Training \($0)") }
        let mitteilungen = try (1...8).map { try mitteilung($0, "Training fällt aus") }
        let ergebnis = AppSuche.suche("training", ziele: [], termine: termine, mitteilungen: mitteilungen)
        XCTAssertEqual(ergebnis.termine.count, AppSuche.jeGruppe)
        XCTAssertEqual(ergebnis.mitteilungen.count, AppSuche.jeGruppe)
        XCTAssertEqual(ergebnis.termine.first?.key, "k1")
    }

    func testMitteilungUeberAbsender() throws {
        let mitteilungen = [try mitteilung(1, "Einladung", absender: "Vorstand"), try mitteilung(2, "Kassenbericht")]
        XCTAssertEqual(AppSuche.suche("vorst", ziele: [], termine: [], mitteilungen: mitteilungen).mitteilungen.map(\.id), [1])
    }

    func testNichtsGefunden() throws {
        let ziele = AppSuche.ziele(Set(IchGruppe.bereiche), aufgaben: true, noten: true, ausweis: true)
        XCTAssertTrue(AppSuche.suche("xyz", ziele: ziele, termine: [try termin("a", "Probe")], mitteilungen: []).leer)
    }

    func testJederOrtHatEinenTitel() {
        for ziel in AppSuche.ziele(Set(IchGruppe.bereiche), aufgaben: true, noten: false, ausweis: true) + [AppSuche.noten] {
            XCTAssertFalse(AppSuche.titel(ziel).isEmpty, ziel)
        }
    }
}
