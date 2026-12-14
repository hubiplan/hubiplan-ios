import XCTest
@testable import HubiplanKern

/// Post-Quanten-Anteil der Schlüsselpaare (ML-DSA-65 ab iOS 26). Der Kern kennt nur die Form;
/// hier unterschreibt ein erfundener Ersatz, der die Nachricht zurückgibt.
final class PostQuantenTests: XCTestCase {
    private let server = "https://verein.example.de"
    private let device = #"{"id":7,"name":"iPhone von Erika","platform":"ios","current":true,"key":true}"#

    private static func fakePq(_ name: String) -> PqKey {
        PqKey(publicKey: "pq-" + name, stored: "fake:" + name) { message in "pqsig:" + Base64Url.encode(message) }
    }

    private struct FakePqKeys: PqKeyStore {
        func create(forAdmin: Bool) -> PqKey? { PostQuantenTests.fakePq(forAdmin ? "vorstand" : "geraet") }
        func load(_ stored: String) -> PqKey? {
            stored.hasPrefix("fake:") ? PostQuantenTests.fakePq(String(stored.dropFirst(5))) : nil
        }
    }

    private struct PqSigner: DeviceKeySigner {
        let inner = SoftwareSigner(key: P256.Signing.PrivateKey())
        var publicKey: String { inner.publicKey }
        var inHardware: Bool { false }
        func sign(_ message: Data) throws -> String { try inner.sign(message) }
        var pqPublicKey: String { "pq-geraet" }
        func signPq(_ message: Data) throws -> String { "pqsig:" + Base64Url.encode(message) }
    }

    private func json(_ request: HttpRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.body)) as? [String: Any])
    }

    func testVerbindenMeldetDenMlDsaSchluesselMit() async throws {
        let net = FakeTransport([FakeTransport.json(201, #"{"token":"hpd_neu","device":\#(device),"user":{"display":"Erika","email":"erika@example.de"}}"#)])
        _ = try? await Api(server: server, transport: net).pair(code: "C", deviceName: "iPhone", appVersion: "1", deviceKey: "p256", devicePqKey: "pq-geraet")
        let sent = try json(try XCTUnwrap(net.seen.first))
        XCTAssertEqual(sent["device_pq_key"] as? String, "pq-geraet")
    }

    func testOhneMlDsaBleibtDieAnfrageWieBisher() async throws {
        let net = FakeTransport([FakeTransport.json(201, #"{"token":"hpd_neu","device":\#(device),"user":{"display":"Erika","email":"erika@example.de"}}"#)])
        _ = try? await Api(server: server, transport: net).pair(code: "C", deviceName: "iPhone", appVersion: "1", deviceKey: "p256")
        let sent = try json(try XCTUnwrap(net.seen.first))
        XCTAssertNil(sent["device_pq_key"])
    }

    func testErneuernUnterschreibtMitBeidenTeilen() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"challenge":"aufgabe-1"}"#),
            FakeTransport.json(201, #"{"token":"hpd_neu","device":\#(device)}"#),
        ])
        _ = try await Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).renew(deviceId: 7, signer: PqSigner())
        let sent = try json(net.seen[1])
        XCTAssertEqual(sent["signature_pq"] as? String, "pqsig:" + Base64Url.encode(Data("hubiplan-renew\n7\naufgabe-1".utf8)))
        XCTAssertNotNil(sent["signature"])
    }

    func testErneuernOhneMlDsaOhneZweiteUnterschrift() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"challenge":"aufgabe-1"}"#),
            FakeTransport.json(201, #"{"token":"hpd_neu","device":\#(device)}"#),
        ])
        _ = try await Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).renew(deviceId: 7, key: P256.Signing.PrivateKey())
        XCTAssertNil(try json(net.seen[1])["signature_pq"])
    }

    func testVorstandsanfrageTraegtDieMlDsaKopfzeile() async throws {
        let access = AdminAccess(
            token: "hpa_erfunden", key: P256.Signing.PrivateKey(), pq: Self.fakePq("vorstand"),
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        let net = FakeTransport([FakeTransport.json(200, #"{"items":[]}"#)])
        let api = Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).verwaltung(access)
        _ = try await AdminClient(api: api, unit: AdminUnit(id: 4, name: "Verein")).tasks()
        let request = try XCTUnwrap(net.seen.first)
        let message = SignedFormat.adminMessage(method: "GET", path: "/api/app/v1/admin/u/4/tasks/", timestamp: "1800000000", body: Data())
        XCTAssertEqual(request.headers[SignedFormat.pqSignatureHeader], "pqsig:" + Base64Url.encode(message))
        XCTAssertNotNil(request.headers[SignedFormat.signatureHeader])
    }

    func testFreischaltenMeldetDenMlDsaSchluessel() async throws {
        let net = FakeTransport([FakeTransport.json(200, #"{"token":"hpa_neu","signed":true}"#)])
        _ = try? await Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).unlockAdmin(password: "x", code: "1", adminKey: "p256", adminPqKey: "pq-vorstand")
        XCTAssertEqual(try json(try XCTUnwrap(net.seen.first))["admin_pq_key"] as? String, "pq-vorstand")
    }

    func testAblageMitMlDsaTeil() throws {
        let key = P256.Signing.PrivateKey()
        let stored = AdminAccess(token: "hpa_erfunden", key: key, pq: Self.fakePq("vorstand")).stored
        XCTAssertEqual(stored.split(separator: " ").count, 3)
        let back = try XCTUnwrap(AdminAccess(stored: stored, pqKeys: FakePqKeys()))
        XCTAssertEqual(back.pq?.publicKey, "pq-vorstand")
        XCTAssertEqual(back.publicKey, SignedFormat.publicKey(key.publicKey))
        // Lässt sich der ML-DSA-Teil nicht laden, schaltet die App lieber neu frei
        XCTAssertNil(AdminAccess(stored: stored))
        // Ohne P-256-Schlüssel kein ML-DSA-Teil
        XCTAssertNil(AdminAccess(token: "hpa_erfunden", key: nil, pq: Self.fakePq("vorstand")).pq)
    }
}
