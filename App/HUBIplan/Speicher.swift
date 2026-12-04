import Foundation
import HubiplanKern
import Security

/// Geheimnisse eines Kontos im Schlüsselbund: nur auf diesem Gerät, nicht in Sicherungen
/// auf andere Geräte, lesbar nach dem ersten Entsperren (für Abgleich im Hintergrund).
struct KeychainStore: SecretStore {
    let service: String

    private func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }

    func read(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Vorhandenen Eintrag ändern statt löschen und neu anlegen: Scheitert das Anlegen, wäre
    /// sonst z. B. ein gerade erneuerter Geräteschlüssel weg (Sicherheitsprüfung 29.11.2026, IOS-M07).
    func write(_ key: String, _ value: String?) {
        guard let value else {
            SecItemDelete(query(key) as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query(key) as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return }
        var q = query(key)
        q.merge(attributes) { _, new in new }
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Netz der App: nur HTTPS zur Instanz, ohne Cookies, ohne Zwischenspeicher und ohne
/// Weiterleitungen (eine Weiterleitung könnte den Geräteschlüssel an eine fremde Adresse tragen).
final class UrlSessionTransport: NSObject, Transport, URLSessionTaskDelegate, @unchecked Sendable {
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    func send(_ request: HttpRequest) async throws -> HttpResponse {
        guard let url = URL(string: request.url), url.scheme == "https" else {
            throw ApiError(status: 0, code: "address")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw ApiError(status: 0, code: "offline") }
        var headers: [String: String] = [:]
        for (name, value) in http.allHeaderFields {
            if let name = name as? String, let value = value as? String { headers[name] = value }
        }
        return HttpResponse(status: http.statusCode, body: data, headers: headers)
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Die verbundenen Konten (ohne Geheimnisse; die liegen je Konto im Schlüsselbund). In einer
/// Datei im App-Speicher ohne Sicherung, nicht mehr in den Einstellungen der App, die in
/// Sicherungen gehen (Sicherheitsprüfung 29.11.2026, IOS-M07). Lesbar nach dem ersten
/// Entsperren, weil Mitteilungen auch bei gesperrtem Gerät das Konto brauchen.
enum Konten {
    private static let key = "konten"
    /// Ablage aus der Zeit mit nur einem Konto
    private static let oldKey = "konto"

    private static var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("konten.json")
    }

    static func load() -> AccountList {
        if let data = try? Data(contentsOf: file), let list = try? JSONDecoder().decode(AccountList.self, from: data) {
            return list
        }
        // Bisherige Ablage in den Einstellungen einmal umziehen
        let defaults = UserDefaults.standard
        var list: AccountList?
        if let data = defaults.data(forKey: key) {
            list = try? JSONDecoder().decode(AccountList.self, from: data)
        } else if let data = defaults.data(forKey: oldKey) {
            list = AccountList.migrate(single: data)
        }
        guard let list else { return AccountList() }
        if save(list) {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: oldKey)
        }
        return list
    }

    @discardableResult
    static func save(_ list: AccountList) -> Bool {
        guard let data = try? JSONEncoder().encode(list) else { return false }
        var url = file
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }

    /// Schlüsselbund eines Kontos; das Konto aus der Zeit vor mehreren Konten behält seinen Platz.
    static func secrets(_ id: String) -> KeychainStore {
        KeychainStore(service: id.isEmpty ? "de.hubiplan.app.konto" : "de.hubiplan.app.konto.\(id)")
    }
}

/// Ordner eines Kontos für verschlüsselte Buchungsentwürfe: im App-Speicher, ohne Sicherung,
/// nur bei entsperrtem iPhone lesbar. Den Inhalt verschlüsselt `DraftBox` zusätzlich selbst.
final class EntwurfsOrdner: DraftFiles, @unchecked Sendable {
    private let dir: URL

    init(account: String, folder: String = "entwuerfe") {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let safe = account.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        dir = base.appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent(safe.isEmpty ? "konto" : "konto-\(safe)", isDirectory: true)
    }

    /// Ordner für den Offline-Stand und die gelesenen Mitteilungen eines Kontos (UX-Audit 16.11., IOS-24)
    static func offline(account: String) -> EntwurfsOrdner { EntwurfsOrdner(account: account, folder: "offline") }

    /// Ordner einer Quarantäne (Gesamtaudit 15.11., APP-04), benannt nach Instanz und Konto
    init(quarantine id: String) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let safe = id.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        dir = Self.quarantineRoot(base).appendingPathComponent(safe, isDirectory: true)
    }

    static func quarantineRoot(_ base: URL) -> URL {
        base.appendingPathComponent("quarantaene", isDirectory: true)
    }

    /// Kennungen aller vorhandenen Quarantänen.
    static func quarantineIds() -> [String] {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let items = (try? FileManager.default.contentsOfDirectory(atPath: quarantineRoot(base).path)) ?? []
        return items.filter { !$0.hasPrefix(".") }
    }

    func names() -> [String] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)) ?? []
        var dated: [(name: String, date: Date)] = []
        for file in files {
            let date: Date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            dated.append((name: file.lastPathComponent, date: date))
        }
        dated.sort { (a: (name: String, date: Date), b: (name: String, date: Date)) -> Bool in
            if a.date == b.date { return a.name < b.name }
            return a.date < b.date
        }
        return dated.map { $0.name }
    }

    /// Datei im Ordner; nur einfache Namen, nie ein Pfad nach außen (Sicherheitsprüfung 04.12.2026, MOB-L1)
    private func datei(_ name: String) -> URL? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\\") else { return nil }
        return dir.appendingPathComponent(name)
    }

    func read(_ name: String) -> Data? {
        guard let url = datei(name) else { return nil }
        return try? Data(contentsOf: url)
    }

    func write(_ name: String, _ data: Data) -> Bool {
        guard let url = datei(name) else { return false }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var folder = dir
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return true
        } catch {
            return false
        }
    }

    func delete(_ name: String) {
        guard let url = datei(name) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Änderungsdatum des Ordners (Alter einer Quarantäne ohne lesbares `konto.json`)
    func lastChange() -> Date? {
        let values = try? dir.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
        return values?.contentModificationDate ?? values?.creationDate
    }
}
