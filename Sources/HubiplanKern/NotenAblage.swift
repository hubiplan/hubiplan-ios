import Foundation

// Noten ohne Netz (UX-Evaluation 04.12.2026, wie Android NotenStore): Mappen und geöffnete
// Notenblätter liegen verschlüsselt in der Ablage des Kontos (`OfflineBox`), ohne Sicherung, und
// gehen beim Abmelden mit allem anderen. Was der Server nicht mehr liefert (Stimme entfernt,
// Freigabe entzogen, neue Fassung), löscht der nächste Abgleich.

public enum NotenAblage {
    /// Termin-Mappen so lange vorher von selbst laden (wie Android: am Vortag).
    public static let prefetchHours: Double = 36

    static func foldersName(_ accessId: Int) -> String { "noten-\(accessId).bin" }

    static func sheetPrefix(_ accessId: Int, _ file: ScoreFile) -> String {
        "blatt-\(accessId)-\(file.id)-v\(file.version)-"
    }

    /// Dateiname eines Notenblatts: Zugang, Datei, Fassung und Format.
    static func sheetName(_ accessId: Int, _ file: ScoreFile) -> String {
        sheetPrefix(accessId, file) + (file.sheetFormat.isEmpty ? "orig" : file.sheetFormat) + ".bin"
    }

    /// Soll diese Termin-Mappe jetzt aufs Gerät? Ab 36 Stunden vorher bis 6 Stunden nach Beginn.
    public static func dueForPrefetch(_ mappe: Mappe, now: Date = Date()) -> Bool {
        guard mappe.isEvent, !mappe.cancelled, let start = Zeit.parse(mappe.startsAt) else { return false }
        return start > now.addingTimeInterval(-6 * 3600) && start < now.addingTimeInterval(prefetchHours * 3600)
    }
}

extension OfflineBox {
    /// Mappen wie vom Server geliefert ablegen (nur, was sich wieder lesen lässt).
    public func saveScores(accessId: Int, json: Data) {
        guard (try? JSONDecoder().decode(ScoreFolders.self, from: json)) != nil else { return }
        seal(json, NotenAblage.foldersName(accessId))
    }

    /// Zuletzt abgeglichene Mappen eines Zugangs.
    public func scores(accessId: Int) -> ScoreFolders? {
        guard let plain = unseal(NotenAblage.foldersName(accessId)) else { return nil }
        return try? JSONDecoder().decode(ScoreFolders.self, from: plain)
    }

    public func saveSheet(accessId: Int, file: ScoreFile, data: Data) {
        seal(data, NotenAblage.sheetName(accessId, file))
    }

    public func sheet(accessId: Int, file: ScoreFile) -> Data? {
        unseal(NotenAblage.sheetName(accessId, file))
    }

    public func hasSheet(accessId: Int, file: ScoreFile) -> Bool {
        files.names().contains(NotenAblage.sheetName(accessId, file))
    }

    /// Nach einem Abgleich: Blätter entfernen, die in `scores` nicht mehr vorkommen oder deren
    /// Fassung sich geändert hat. Liefert die Zahl gelöschter Dateien.
    @discardableResult
    public func pruneSheets(accessId: Int, keeping scores: ScoreFolders) -> Int {
        let keep = Set(scores.mappen.flatMap { $0.items.flatMap(\.scores) }.map { NotenAblage.sheetPrefix(accessId, $0) })
        var removed = 0
        for name in files.names() where name.hasPrefix("blatt-\(accessId)-") {
            guard !keep.contains(where: { name.hasPrefix($0) }) else { continue }
            files.delete(name)
            removed += 1
        }
        return removed
    }

    /// Alle Noten eines Zugangs, der keine Noten mehr hat.
    public func forgetScores(accessId: Int) {
        for name in files.names() where name.hasPrefix("blatt-\(accessId)-") || name == NotenAblage.foldersName(accessId) {
            files.delete(name)
        }
    }
}

extension Api {
    /// Mappen wie `scoreFolders`, dazu die unveränderte Antwort für die Ablage auf dem Gerät.
    public func scoreFoldersWithJson(accessId: Int) async throws -> (ScoreFolders, Data) {
        let response = try await checked("GET", "/api/portal/\(accessId)/music/folders/")
        guard let folders = try? JSONDecoder().decode(ScoreFolders.self, from: response.body) else {
            throw ApiError(status: response.status, code: "format")
        }
        return (folders, response.body)
    }
}
