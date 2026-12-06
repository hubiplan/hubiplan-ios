import XCTest
@testable import HubiplanKern

/// Online-Bezahlung einer Rechnung (wie Android `OnlineBezahlenTest`). Erfundene Daten.
final class OnlineBezahlenTests: XCTestCase {
    private let server = "https://verein.example.de"

    override func setUp() { Texte.language = "de" }
    override func tearDown() { Texte.language = "de" }

    func testAntwortenUndAdressen() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"available":true,"provider":"mollie","provider_label":"Mollie","test_mode":true,"amount":"60.00","open":false}"#),
            FakeTransport.json(201, #"{"available":true,"provider_label":"Mollie","test_mode":true,"amount":"60.00","url":"https://www.mollie.com/checkout/test1"}"#),
            FakeTransport.json(200, #"{"status":"paid","status_label":"bezahlt","invoice_status":"paid","outstanding":"0.00","available":false}"#),
        ])
        let api = Api(server: server, transport: net, tokens: FakeTokens("hpd_a"))
        let info = try await api.payInfo(accessId: 3, invoiceId: 7)
        XCTAssertEqual(net.seen[0].url, "https://verein.example.de/api/portal/3/invoices/7/pay/")
        XCTAssertTrue(info.available)
        XCTAssertEqual(info.hinweis, "über Mollie · Testbetrieb")
        let started = try await api.startPayment(accessId: 3, invoiceId: 7)
        XCTAssertEqual(net.seen[1].method, "POST")
        XCTAssertEqual(Bezahlseite.url(started.url)?.absoluteString, "https://www.mollie.com/checkout/test1")
        let check = try await api.checkPayment(accessId: 3, invoiceId: 7)
        XCTAssertEqual(net.seen[2].url, "https://verein.example.de/api/portal/3/invoices/7/pay/check/")
        XCTAssertEqual(Bezahlseite.meldung(check.status), "Danke, die Zahlung ist angekommen.")
        Texte.language = "en"
        XCTAssertEqual(info.hinweis, "via Mollie · Test mode")
    }

    func testNurBezahlseitenBekannterAnbieter() {
        XCTAssertNotNil(Bezahlseite.url("https://checkout.stripe.com/c/pay/1"))
        XCTAssertNotNil(Bezahlseite.url("https://www.sandbox.paypal.com/checkoutnow?token=1"))
        XCTAssertNil(Bezahlseite.url("http://www.mollie.com/checkout/test1"))
        XCTAssertNil(Bezahlseite.url("https://mollie.com.example.org/checkout"))
        XCTAssertNil(Bezahlseite.url("https://evilpaypal.com/x"))
        XCTAssertNil(Bezahlseite.url(""))
        XCTAssertNil(Bezahlseite.url(nil))
        XCTAssertNil(Bezahlseite.meldung(""))
        XCTAssertEqual(Bezahlseite.meldung("expired"), "Die Zahlung hat nicht geklappt.")
    }
}
