import Foundation
import HubiplanKern
import LocalAuthentication
import SwiftUI
import UIKit

/// Nicht gesendete Belege früherer Anmeldungen (Quarantäne): zurückholen, nachfragen, löschen.
extension AppModel {
    // MARK: Quarantäne (APP-04)

    private static func quarantineBox(_ id: String) -> DraftBox {
        DraftBox(files: EntwurfsOrdner(quarantine: id), secrets: KeychainStore(service: "de.hubiplan.app.quarantaene.\(id)"))
    }

    /// Unversandte Entwürfe eines vom Server abgemeldeten Kontos beiseitelegen.
    static func retire(_ drafts: DraftBox, server: String, email: String) {
        guard !email.isEmpty else { return }
        let id = DraftQuarantine.id(server: server, email: email)
        let box = quarantineBox(id)
        DraftQuarantine.retire(drafts, into: box, owner: .init(server: server, email: email, since: Date()))
    }

    /// Nach dem Verbinden: Entwürfe desselben Kontos auf derselben Instanz zurückholen.
    static func adopt(server: String, email: String, account: String) {
        let box = quarantineBox(DraftQuarantine.id(server: server, email: email))
        let drafts = DraftBox(files: EntwurfsOrdner(account: account), secrets: Konten.secrets(account))
        DraftQuarantine.adopt(box, into: drafts, server: server, email: email)
    }

    /// Beim Start: abgelaufene Quarantänen (älter als 120 Tage) löschen.
    static func purgeQuarantine() {
        for id in EntwurfsOrdner.quarantineIds() {
            let box = quarantineBox(id)
            if DraftQuarantine.expired(box) { box.clear() }
        }
    }

    private static var quarantineBoxes: [DraftBox] { EntwurfsOrdner.quarantineIds().map(quarantineBox) }

    /// Rückfrage zu alten Vorgängen: wie viele und wann sie endgültig gelöscht werden.
    var staleQuarantineText: String {
        let date = DraftQuarantine.finalDeletion(Self.quarantineBoxes).map {
            Zeit.datum($0)
        } ?? ""
        if !staleExportable {
            return tr(
                "{anzahl} nicht gesendete Vorgänge liegen seit über 90 Tagen auf diesem Gerät, weil die Verbindung beendet wurde. Sie werden am {datum} gelöscht. Verbindest du dasselbe Konto wieder, kommen sie zurück.",
                ["anzahl": "\(staleQuarantine)", "datum": date]
            )
        }
        return tr(
            "{anzahl} nicht gesendete Vorgänge liegen seit über 90 Tagen auf diesem Gerät, weil die Verbindung beendet wurde. Sie werden am {datum} gelöscht. Vorher exportieren?",
            ["anzahl": "\(staleQuarantine)", "datum": date]
        )
    }

    func checkStaleQuarantine() {
        staleQuarantine = Demo.active ? 0 : DraftQuarantine.staleCount(Self.quarantineBoxes)
    }

    /// Die gerade verbundenen Konten: Nur ihre alten Vorgänge lassen sich exportieren (SEC-02).
    private var signedIn: [DraftQuarantine.Konto] { accounts.accounts.map { (server: $0.server, email: $0.email) } }

    /// Lässt sich etwas exportieren? Vorgänge fremder oder nicht mehr verbundener Konten nie.
    var staleExportable: Bool {
        !Demo.active && DraftQuarantine.exportableStaleCount(Self.quarantineBoxes, accounts: signedIn) > 0
    }

    /// Vor dem Export im Klartext: Face ID, Touch ID oder Gerätecode (SEC-02). Ohne Gerätecode
    /// gibt es keinen Export.
    func unlockForExport() async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: tr("Alte Vorgänge exportieren"))) ?? false
    }

    /// Alte Vorgänge als Datei zum Teilen. Die Datei ist entschlüsselt: Sie wird gelöscht, wenn
    /// das Teilen geschlossen wird, spätestens beim nächsten Start (`clearExports`). Die
    /// Vorgänge selbst bleiben wie bei Android bis zum Löschen oder nach 120 Tagen.
    func exportStaleQuarantine() -> URL? {
        guard let export = DraftQuarantine.exportStale(Self.quarantineBoxes, accounts: signedIn) else { return nil }
        let data = export.0
        Self.clearExports()
        let url = DraftQuarantine.exportURL(in: FileManager.default.temporaryDirectory)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }

    /// Entschlüsselte Exportdatei löschen (Teilen geschlossen, App gestartet).
    static func clearExports() {
        DraftQuarantine.clearExports(in: FileManager.default.temporaryDirectory)
    }

    /// Nach Zustimmung: alte Vorgänge jetzt löschen.
    func deleteStaleQuarantine() {
        for box in Self.quarantineBoxes where DraftQuarantine.staleCount([box]) > 0 { box.clear() }
        staleQuarantine = 0
    }
}
