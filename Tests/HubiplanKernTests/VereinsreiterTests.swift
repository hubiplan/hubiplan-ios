import XCTest
@testable import HubiplanKern

/// Leiste „Heute und Verein“: dieselben fünf Reiter für alle, „Ich“ kurz, „Verein“ mit Mitmachen,
/// Noten und Aufgaben. Dieselben Fälle prüft die Android-App in `VereinsreiterTest`.
final class VereinsreiterTests: XCTestCase {
    private let alle = Set(IchGruppe.bereiche)

    func testFuenfReiterFuerAlle() {
        XCTAssertEqual(Vereinsreiter.leiste, ["start", "termine", "mitteilungen", "verein", "ausweis"])
    }

    func testJederBereichHatGenauEinenOrt() {
        XCTAssertEqual(Vereinsreiter.bereichsReiter("pinnwand"), "mitteilungen")
        XCTAssertEqual(Vereinsreiter.bereichsReiter("umfragen"), "mitteilungen")
        for bereich in ["rechnungen", "nachweise", "auslagen", "bestellungen", "verzehrkonto", "daten", "mitarbeiter"] {
            XCTAssertEqual(Vereinsreiter.bereichsReiter(bereich), "ausweis", bereich)
        }
        for bereich in ["training", "mannschaften", "ergebnisse", "helferdienste", "abwesenheiten", "belegung", "versammlungen", "dokumente"] {
            XCTAssertEqual(Vereinsreiter.bereichsReiter(bereich), "verein", bereich)
        }
    }

    func testIchNurGeldUndDaten() {
        XCTAssertEqual(Vereinsreiter.ichGruppen(alle).map(\.gruppe), [.geld, .daten])
        XCTAssertEqual(Vereinsreiter.ichGruppen(["training", "daten"]).map(\.gruppe), [.daten])
    }

    func testVereinMitAufgabenVornUndNotenHinten() {
        let gruppen = Vereinsreiter.vereinGruppen(alle, aufgaben: true, noten: true)
        XCTAssertEqual(gruppen.map(\.gruppe), [.mitmachen, .verein])
        let mitmachen = gruppen[0].zeilen
        XCTAssertEqual(mitmachen.first, Vereinsreiter.aufgaben)
        XCTAssertEqual(mitmachen.last, Vereinsreiter.noten)
        // Helferdienste führen in „Aufgaben“: nicht doppelt
        XCTAssertFalse(mitmachen.contains("helferdienste"))
        XCTAssertEqual(gruppen[1].zeilen, ["versammlungen", "dokumente"])
    }

    func testVereinOhneAufgabenZeigtHelferdienste() {
        let gruppen = Vereinsreiter.vereinGruppen(["helferdienste", "daten"], aufgaben: false, noten: false)
        XCTAssertEqual(gruppen.map(\.gruppe), [.mitmachen])
        XCTAssertEqual(gruppen[0].zeilen, ["helferdienste"])
    }

    func testVereinNurNotenOhneMitgliederbereich() {
        let gruppen = Vereinsreiter.vereinGruppen([], aufgaben: false, noten: true)
        XCTAssertEqual(gruppen.map(\.gruppe), [.mitmachen])
        XCTAssertEqual(gruppen[0].zeilen, [Vereinsreiter.noten])
        XCTAssertTrue(Vereinsreiter.vereinGruppen(["daten"], aufgaben: false, noten: false).isEmpty)
    }

    func testGruppenTitelOhneDoppeltesVerein() {
        XCTAssertEqual(Vereinsreiter.gruppenTitel(.verein), "Versammlungen und Dokumente")
        XCTAssertEqual(Vereinsreiter.gruppenTitel(.mitmachen), "Mitmachen")
    }

    func testFruehereReiterGehoerenZuVereinOderIch() {
        XCTAssertEqual(Vereinsreiter.leistenReiter("noten"), "verein")
        XCTAssertEqual(Vereinsreiter.leistenReiter("aufgaben"), "verein")
        XCTAssertEqual(Vereinsreiter.leistenReiter("verwaltung"), "ausweis")
        XCTAssertEqual(Vereinsreiter.leistenReiter("termine"), "termine")
    }

    /// N3: Verwaltung als eigener Arbeitsbereich mit eigener Leiste (wie Android `verwaltungsModus`).
    func testVerwaltungAlsArbeitsbereich() {
        XCTAssertTrue(VerwaltungReiter.modus(nurVerwaltung: true, gewaehlt: false, verwaltet: true))
        XCTAssertTrue(VerwaltungReiter.modus(nurVerwaltung: false, gewaehlt: true, verwaltet: true))
        XCTAssertFalse(VerwaltungReiter.modus(nurVerwaltung: false, gewaehlt: true, verwaltet: false))
        XCTAssertFalse(VerwaltungReiter.modus(nurVerwaltung: false, gewaehlt: false, verwaltet: true))
    }
}
