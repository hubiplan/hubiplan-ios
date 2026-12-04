import XCTest
@testable import HubiplanKern

/// UX-Evaluation 04.12.2026: Noten ohne Netz, wie Android `NotenStore`.
final class NotenAblageTests: XCTestCase {
    private let folders = #"{"folders":[{"id":1,"key":"folder-1","kind":"marchbook","name":"Marschbuch","items":[{"arrangement":11,"title":"Gruß an Musterstadt","number":"27","scores":[{"id":5,"version":2,"content_type":"application/pdf","url":"/api/portal/3/music/files/5/"},{"id":7,"version":1,"notation":"musicxml","content_type":"application/vnd.recordare.musicxml+xml","formats":["pdf"],"url":"/api/portal/3/music/files/7/"}]}]}],"events":[]}"#
    private let weniger = #"{"folders":[{"id":1,"key":"folder-1","kind":"marchbook","name":"Marschbuch","items":[{"arrangement":11,"title":"Gruß an Musterstadt","number":"27","scores":[{"id":5,"version":3,"content_type":"application/pdf","url":"/api/portal/3/music/files/5/"}]}]}],"events":[]}"#

    private func sheets(_ json: String) throws -> [ScoreFile] {
        try JSONDecoder().decode(ScoreFolders.self, from: Data(json.utf8)).mappen.flatMap { $0.items.flatMap(\.scores) }
    }

    func testMappenUndBlaetterVerschluesselt() throws {
        let files = MemoryFiles()
        let box = OfflineBox(files: files, secrets: MemoryStore())
        box.saveScores(accessId: 3, json: Data(folders.utf8))
        let raw = try XCTUnwrap(files.read("noten-3.bin"))
        XCTAssertNil(String(data: raw, encoding: .utf8)?.range(of: "Musterstadt"), "nur verschlüsselt ablegen")
        XCTAssertEqual(box.scores(accessId: 3)?.mappen.map(\.name), ["Marschbuch"])
        XCTAssertNil(box.scores(accessId: 4))

        let blatt = try sheets(folders)[0]
        box.saveSheet(accessId: 3, file: blatt, data: Data("%PDF-1.4 Musterstadt".utf8))
        XCTAssertTrue(box.hasSheet(accessId: 3, file: blatt))
        XCTAssertEqual(box.sheet(accessId: 3, file: blatt), Data("%PDF-1.4 Musterstadt".utf8))
        XCTAssertNil(box.sheet(accessId: 4, file: blatt))

        box.clear()
        XCTAssertNil(box.sheet(accessId: 3, file: blatt))
        XCTAssertTrue(files.names().isEmpty)
    }

    func testFormatGehoertZumNamen() throws {
        let all = try sheets(folders)
        XCTAssertEqual(NotenAblage.sheetName(3, all[0]), "blatt-3-5-v2-orig.bin")
        XCTAssertEqual(NotenAblage.sheetName(3, all[1]), "blatt-3-7-v1-pdf.bin")
    }

    func testAbgleichLoeschtAlteFassungenUndEntfernteStimmen() throws {
        let files = MemoryFiles()
        let box = OfflineBox(files: files, secrets: MemoryStore())
        for blatt in try sheets(folders) { box.saveSheet(accessId: 3, file: blatt, data: Data([1])) }
        box.saveSheet(accessId: 8, file: try sheets(folders)[0], data: Data([1]))
        box.saveScores(accessId: 3, json: Data(folders.utf8))

        let neu = try JSONDecoder().decode(ScoreFolders.self, from: Data(weniger.utf8))
        XCTAssertEqual(box.pruneSheets(accessId: 3, keeping: neu), 2)
        XCTAssertEqual(Set(files.names()), ["blatt-8-5-v2-orig.bin", "noten-3.bin"])

        box.forgetScores(accessId: 3)
        XCTAssertEqual(files.names(), ["blatt-8-5-v2-orig.bin"])
    }

    func testUnlesbareMappenWerdenNichtAbgelegt() {
        let files = MemoryFiles()
        OfflineBox(files: files, secrets: MemoryStore()).saveScores(accessId: 3, json: Data("kaputt".utf8))
        XCTAssertTrue(files.names().isEmpty)
    }

    func testTerminMappenAmVortagVorladen() throws {
        let json = #"{"events":[{"key":"rehearsal-9","type":"rehearsal","title":"Probe","starts_at":"2026-12-05T19:30:00+01:00","items":[]},{"key":"performance-4","type":"performance","title":"Konzert","starts_at":"2026-12-05T19:30:00+01:00","cancelled":true,"items":[]}],"folders":[{"id":1,"key":"folder-1","kind":"marchbook","name":"Marschbuch","items":[]}]}"#
        let mappen = try JSONDecoder().decode(ScoreFolders.self, from: Data(json.utf8)).mappen
        let probe = try XCTUnwrap(mappen.first { $0.key == "rehearsal-9" })
        let abgesagt = try XCTUnwrap(mappen.first { $0.key == "performance-4" })
        let buch = try XCTUnwrap(mappen.first { $0.key == "folder-1" })
        let start = try XCTUnwrap(Zeit.parse("2026-12-05T19:30:00+01:00"))
        XCTAssertTrue(NotenAblage.dueForPrefetch(probe, now: start.addingTimeInterval(-24 * 3600)))
        XCTAssertFalse(NotenAblage.dueForPrefetch(probe, now: start.addingTimeInterval(-48 * 3600)))
        XCTAssertTrue(NotenAblage.dueForPrefetch(probe, now: start.addingTimeInterval(5 * 3600)))
        XCTAssertFalse(NotenAblage.dueForPrefetch(probe, now: start.addingTimeInterval(7 * 3600)))
        XCTAssertFalse(NotenAblage.dueForPrefetch(abgesagt, now: start.addingTimeInterval(-3600)))
        XCTAssertFalse(NotenAblage.dueForPrefetch(buch, now: start))
    }
}
