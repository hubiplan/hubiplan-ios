import Foundation
import XCTest

/// Testdateien heißen nach Bereich oder Ablauf (`AuslagenTests`), nicht nach der Prüfung, aus der
/// sie stammen (`UxAudit0811Tests`): Wer die Tests eines Bereichs sucht, findet sie sonst nicht,
/// und die Testlisten von iOS und Android (`<Thema>Test.kt`) lassen sich nicht vergleichen.
/// Die Prüfkennung steht als Kommentar im Test.
final class TestnamenTests: XCTestCase {
    func testDateienHeissenNachIhremThema() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pruefname = try NSRegularExpression(
            pattern: "audit|fachfrage|(?<![0-9])[0-9]{4}(?![0-9])", options: [.caseInsensitive])
        var gefunden: [String] = []
        let dateien = FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil)
        while let datei = dateien?.nextObject() as? URL {
            let name = datei.lastPathComponent
            guard name.hasSuffix(".swift") else { continue }
            let bereich = NSRange(name.startIndex..., in: name)
            if pruefname.firstMatch(in: name, range: bereich) != nil { gefunden.append(name) }
        }
        XCTAssertEqual(gefunden.sorted(), [], "Nach dem Thema benennen, nicht nach Prüfung oder Datum")
    }
}
