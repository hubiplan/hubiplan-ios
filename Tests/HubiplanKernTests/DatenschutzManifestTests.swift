import Foundation
import XCTest

/// Datenschutz-Manifest der App (Gesamtaudit 15.11., APP-12): gültige Property-Liste, kein
/// Tracking, Gründe für die genutzten Required-Reason-APIs. Ob Xcode es beim Archivieren
/// übernimmt, prüft nur ein Lauf auf macOS.
final class DatenschutzManifestTests: XCTestCase {
    private func manifest(_ pfad: String = "App/HUBIplan/PrivacyInfo.xcprivacy") throws -> [String: Any] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent(pfad))
        let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        return try XCTUnwrap(plist as? [String: Any])
    }

    func testKeinTrackingUndGruende() throws {
        let m = try manifest()
        XCTAssertEqual(m["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((m["NSPrivacyTrackingDomains"] as? [String])?.count, 0)
        let apis = try XCTUnwrap(m["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        var reasons: [String: [String]] = [:]
        for api in apis {
            reasons[api["NSPrivacyAccessedAPIType"] as? String ?? ""] =
                api["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? []
        }
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryUserDefaults"], ["CA92.1", "1C8F.1"])
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryFileTimestamp"], ["C617.1"])
        let collected = try XCTUnwrap(m["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertFalse(collected.isEmpty)
        for item in collected {
            XCTAssertEqual(item["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
        }
    }

    /// Widgets (V7): lesen nur den Stand aus der App-Gruppe und sammeln nichts.
    func testWidgetsNurAppGruppe() throws {
        let m = try manifest("App/Widgets/PrivacyInfo.xcprivacy")
        XCTAssertEqual(m["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((m["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
        let apis = try XCTUnwrap(m["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        XCTAssertEqual(apis.count, 1)
        XCTAssertEqual(apis.first?["NSPrivacyAccessedAPIType"] as? String, "NSPrivacyAccessedAPICategoryUserDefaults")
        XCTAssertEqual(apis.first?["NSPrivacyAccessedAPITypeReasons"] as? [String], ["1C8F.1"])
    }
}
