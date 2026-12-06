import Foundation

/// Online-Bezahlung einer Rechnung (`portal/<Zugang>/invoices/<Rechnung>/pay/`): ob und bei
/// welchem Anbieter des Vereins. Bezahlt wird auf der Seite des Anbieters im Browser (wie Android).
public struct PayInfo: Decodable, Equatable, Sendable {
    public var available: Bool
    public var providerLabel: String
    public var testMode: Bool
    public var amount: String
    /// Nur nach dem Anlegen: Adresse der Bezahlseite
    public var url: String

    enum CodingKeys: String, CodingKey {
        case available, amount, url
        case providerLabel = "provider_label"
        case testMode = "test_mode"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        available = try c.decodeIfPresent(Bool.self, forKey: .available) ?? false
        providerLabel = try c.decodeIfPresent(String.self, forKey: .providerLabel) ?? ""
        testMode = try c.decodeIfPresent(Bool.self, forKey: .testMode) ?? false
        amount = try c.decodeIfPresent(String.self, forKey: .amount) ?? "0"
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
    }

    /// „über Mollie · Testbetrieb“
    public var hinweis: String {
        var parts = [tr("über {x1}", ["x1": providerLabel])]
        if testMode { parts.append(tr("Testbetrieb")) }
        return parts.joined(separator: " · ")
    }
}

/// Stand nach der Rückkehr von der Bezahlseite (`…/pay/check/`).
public struct PayCheck: Decodable, Equatable, Sendable {
    public var status: String
    public var invoiceStatus: String

    enum CodingKeys: String, CodingKey {
        case status
        case invoiceStatus = "invoice_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        invoiceStatus = try c.decodeIfPresent(String.self, forKey: .invoiceStatus) ?? ""
    }
}

public enum Bezahlseite {
    /// Anbieter, deren Bezahlseiten die App öffnet
    static let domains = ["mollie.com", "stripe.com", "paypal.com"]

    /// Adresse der Bezahlseite, nur https bei einem bekannten Anbieter, sonst nil.
    public static func url(_ text: String?) -> URL? {
        guard let text, let parts = URLComponents(string: text), parts.scheme == "https",
              parts.user == nil, parts.password == nil,
              let host = parts.host?.lowercased(), !host.isEmpty,
              domains.contains(where: { host == $0 || host.hasSuffix("." + $0) })
        else { return nil }
        return parts.url
    }

    /// Meldung nach der Rückkehr von der Bezahlseite.
    public static func meldung(_ status: String?) -> String? {
        switch status {
        case "paid": return tr("Danke, die Zahlung ist angekommen.")
        case "open": return tr("Die Zahlung ist noch nicht bestätigt. Das kann ein paar Minuten dauern.")
        case "cancelled": return tr("Die Zahlung wurde abgebrochen.")
        case "failed", "expired": return tr("Die Zahlung hat nicht geklappt.")
        default: return nil
        }
    }
}

extension Api {
    public func payInfo(accessId: Int, invoiceId: Int) async throws -> PayInfo {
        try await expect("GET", "/api/portal/\(accessId)/invoices/\(invoiceId)/pay/")
    }

    /// Bezahlvorgang beim Anbieter des Vereins anlegen; Antwort mit der Bezahlseite.
    public func startPayment(accessId: Int, invoiceId: Int) async throws -> PayInfo {
        try await expect("POST", "/api/portal/\(accessId)/invoices/\(invoiceId)/pay/", json: [:])
    }

    public func checkPayment(accessId: Int, invoiceId: Int) async throws -> PayCheck {
        try await expect("POST", "/api/portal/\(accessId)/invoices/\(invoiceId)/pay/check/", json: [:])
    }
}
