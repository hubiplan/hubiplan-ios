import Foundation

// Eigenes Verzehrkonto im Mitgliederbereich (`/api/portal/<Zugang>/tabs/`), Beschreibung in
// hubiplan/docs/app.md: offener Betrag, Obergrenze, offene Striche aus Vereinsheim und Festen und
// die Rechnungen, mit denen abgerechnet wurde. Nur lesen; eintragen macht der Thekendienst.
// Verhalten wie in der Android-App (Ich › Verzehrkonto). Nichts davon wird gespeichert.

public struct TabEntry: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var day: String
    public var name: String
    public var price: String
    public var quantity: Int
    public var total: String
    /// Fest oder Veranstaltung, leer im Vereinsheim
    public var eventTitle: String

    enum CodingKeys: String, CodingKey {
        case id, day, name, price, quantity, total
        case eventTitle = "event_title"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        day = try c.decodeIfPresent(String.self, forKey: .day) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try c.decodeIfPresent(String.self, forKey: .price) ?? ""
        quantity = try c.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
        total = try c.decodeIfPresent(String.self, forKey: .total) ?? ""
        eventTitle = try c.decodeIfPresent(String.self, forKey: .eventTitle) ?? ""
    }

    /// Ein Strich als Zeile: „01.03.2030: 2 × Pils 0,3 l (4,40 €)“, dazu das Fest (wie Android).
    public var text: String {
        var line = "\(Zeit.plainDate(day)): \(quantity) × \(name) (\(Geld.format(total)))"
        if !eventTitle.trimmingCharacters(in: .whitespaces).isEmpty { line += " · " + eventTitle }
        return line
    }
}

public struct TabInvoice: Decodable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var number: String
    public var date: String
    public var subject: String
    public var total: String

    enum CodingKeys: String, CodingKey { case id, number, date, subject, total }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        number = try c.decodeIfPresent(String.self, forKey: .number) ?? ""
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        subject = try c.decodeIfPresent(String.self, forKey: .subject) ?? ""
        total = try c.decodeIfPresent(String.self, forKey: .total) ?? ""
    }

    public var text: String {
        "\(Zeit.plainDate(date)): \(number), \(subject) (\(Geld.format(total)))"
    }
}

public struct MyTab: Decodable, Equatable, Sendable {
    /// Offener Betrag als Text („4.40“)
    public var balance: String
    /// Obergrenze je Konto, nil ohne Grenze
    public var limit: String?
    public var open: [TabEntry]
    public var invoices: [TabInvoice]

    enum CodingKeys: String, CodingKey { case balance, limit, open, invoices }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        balance = try c.decodeIfPresent(String.self, forKey: .balance) ?? "0.00"
        limit = try c.decodeIfPresent(String.self, forKey: .limit)
        open = try c.decodeIfPresent([TabEntry].self, forKey: .open) ?? []
        invoices = try c.decodeIfPresent([TabInvoice].self, forKey: .invoices) ?? []
    }
}

/// Kurzstand rechts neben „Verzehrkonto“: der offene Betrag (wie Android `tabSummary`).
public func tabSummary(_ balance: String?) -> String {
    if let balance, let cents = Geld.cents(balance), cents > 0 {
        return tr("{x} offen", ["x": Geld.format(cents: cents)])
    }
    return tr("Nichts offen")
}

extension PortalAccess {
    /// „Verzehrkonto“ unter „Ich“ (ältere Server ohne Modul: aus)
    public var hasTab: Bool { kann("tabs", fallback: tabsEnabled) }
}

extension Api {
    public func myTab(accessId: Int) async throws -> MyTab {
        try await expect("GET", "/api/portal/\(accessId)/tabs/")
    }
}
