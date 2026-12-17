import XCTest
@testable import HubiplanKern

final class VerwaltungTests: XCTestCase {
    private let server = "https://verein.example.de"

    private func decode<T: Decodable>(_ text: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    func testUebersichtMitEinheitenUndUntereinheiten() async throws {
        let net = FakeTransport([FakeTransport.json(200, #"{"units":[{"id":1,"name":"Schützenverein Musterstadt","type":"club","permissions":["members.view","events.view","events.edit"],"modules":["events"],"neu":1}],"departments":[{"id":9,"name":"1. Zug","club_name":"Schützenverein Musterstadt","permissions":["members.view","events.view"]}],"two_factor":true,"unlocked":false}"#)])
        let overview = try await Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).adminOverview()
        XCTAssertEqual(net.seen.first?.url, "https://verein.example.de/api/app/v1/admin/")
        XCTAssertEqual(net.seen.first?.headers["Authorization"], "Bearer hpd_a")
        XCTAssertTrue(overview.twoFactor)
        XCTAssertFalse(overview.unlocked)
        XCTAssertEqual(overview.allUnits.map(\.key), ["u:1", "d:9"])
        XCTAssertEqual(overview.allUnits[0].sections, [.tasks, .events, .members, .occasions])
        XCTAssertEqual(overview.allUnits[1].sections, [.events, .members])
        XCTAssertTrue(overview.allUnits[1].isDepartment)
    }

    func testAeltereUebersichtOhneFelder() throws {
        let overview: AdminOverview = try decode("{}")
        XCTAssertTrue(overview.allUnits.isEmpty)
        XCTAssertFalse(overview.twoFactor)
        XCTAssertNil(overview.until)
        XCTAssertFalse(overview.rightsPaused)
        XCTAssertFalse(overview.zeigtVerwaltung)
    }

    /// UI-/UX-Prüfung 17.12. S4: Ruhen alle Verwaltungsrechte (zweiter Faktor fehlt), bleibt der
    /// Reiter und nennt den Grund.
    func testRuhendeRechteZeigenDenReiter() throws {
        let ruhend: AdminOverview = try decode(#"{"units":[],"departments":[],"two_factor":false,"rights_paused":true}"#)
        XCTAssertTrue(ruhend.zeigtVerwaltung)
        XCTAssertTrue(ruhend.nurRuhend)
        let teils: AdminOverview = try decode(#"{"units":[{"id":1,"name":"Verein","type":"club","permissions":["events.edit"]}],"rights_paused":true}"#)
        XCTAssertTrue(teils.zeigtVerwaltung)
        XCTAssertFalse(teils.nurRuhend)
    }

    func testMitgliederRechte() {
        XCTAssertFalse(AdminUnit(id: 1, name: "A", permissions: ["finance.view"]).showsMembers)
        XCTAssertTrue(AdminUnit(id: 1, name: "A", permissions: ["members.edit"]).showsMembers)
        XCTAssertTrue(AdminUnit(id: 2, name: "Zug", permissions: ["members.view"], scope: "d").showsMembers)
        XCTAssertFalse(AdminUnit(id: 2, name: "Zug", permissions: ["events.view"], scope: "d").showsMembers)
        XCTAssertEqual(AdminUnit(id: 3, name: "B", permissions: ["finance.view"]).sections, [.tasks, .finance])
        XCTAssertEqual(AdminUnit(id: 3, name: "B", permissions: ["events.view"]).sections, [.tasks, .events])
    }

    func testFreischaltenSchicktSchluesselpaar() async throws {
        let net = FakeTransport([FakeTransport.json(201, #"{"token":"hpa_erfunden","until":"2026-12-14T10:00:00+01:00","signed":true}"#)])
        let unlock = try await Api(server: server, transport: net, tokens: FakeTokens("hpd_a"))
            .unlockAdmin(password: "erfunden", code: "123456", adminKey: "BEcc")
        XCTAssertEqual(unlock.token, "hpa_erfunden")
        XCTAssertTrue(unlock.signed)
        let request = try XCTUnwrap(net.seen.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.url, "https://verein.example.de/api/app/v1/admin/unlock/")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.body)) as? [String: String])
        XCTAssertEqual(body, ["password": "erfunden", "code": "123456", "admin_key": "BEcc"])
        // Freischalten selbst läuft mit dem Geräteschlüssel, ohne Unterschrift
        XCTAssertEqual(request.headers["Authorization"], "Bearer hpd_a")
        XCTAssertNil(request.headers[SignedFormat.signatureHeader])
    }

    func testSperren() async throws {
        let net = FakeTransport([.success(HttpResponse(status: 204, body: Data()))])
        try await Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).lockAdmin()
        XCTAssertEqual(net.seen.first?.method, "DELETE")
        XCTAssertEqual(net.seen.first?.url, "https://verein.example.de/api/app/v1/admin/unlock/")
    }

    func testVerwaltungsanfrageTraegtBeideSchluesselUndUnterschrift() async throws {
        let key = P256.Signing.PrivateKey()
        let access = AdminAccess(token: "hpa_erfunden", key: key, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        let other = "https://alt.example.de"
        let net = FakeTransport([FakeTransport.json(200, #"{"items":[{"kind":"change_request","kind_label":"Datenänderung","title":"Erika Musterfrau","detail":"Neue Anschrift"}]}"#)])
        let api = Api(server: other, transport: net, tokens: FakeTokens("hpd_a")).verwaltung(access)
        let tasks = try await AdminClient(api: api, unit: AdminUnit(id: 4, name: "Verein")).tasks()
        XCTAssertEqual(tasks.map(\.kindLabel), ["Datenänderung"])
        let request = try XCTUnwrap(net.seen.first)
        XCTAssertEqual(request.url, "https://alt.example.de/api/app/v1/admin/u/4/tasks/")
        XCTAssertEqual(request.headers["Authorization"], "Bearer hpa_erfunden")
        XCTAssertEqual(request.headers[Api.deviceHeader], "hpd_a")
        XCTAssertEqual(request.headers[SignedFormat.timeHeader], "1800000000")
        // Instanz ohne Ankündigung: Format 1, ohne Zufallskennung
        XCTAssertNil(request.headers[SignedFormat.nonceHeader])
        let message = SignedFormat.adminMessage(method: "GET", path: "/api/app/v1/admin/u/4/tasks/", timestamp: "1800000000", body: Data())
        let der = try XCTUnwrap(Base64Url.decode(try XCTUnwrap(request.headers[SignedFormat.signatureHeader])))
        XCTAssertTrue(key.publicKey.isValidSignature(try P256.Signing.ECDSASignature(derRepresentation: der), for: message))
    }

    func testFormat2NachAnkuendigungDerInstanz() async throws {
        let key = P256.Signing.PrivateKey()
        let access = AdminAccess(token: "hpa_erfunden", key: key, now: { Date(timeIntervalSince1970: 1_800_000_000) }, nonce: { "kennung" })
        let neu = "https://neu.example.de"
        let net = FakeTransport([
            .success(HttpResponse(status: 200, body: Data(#"{"items":[]}"#.utf8), headers: ["x-hubiplan-signature-format": "2"])),
            FakeTransport.json(200, #"{"count":0,"results":[]}"#),
        ])
        let client = AdminClient(api: Api(server: neu, transport: net, tokens: FakeTokens("hpd_a")).verwaltung(access), unit: AdminUnit(id: 4, name: "Verein"))
        _ = try await client.tasks()
        _ = try await client.members(search: " Müller & Söhne ")
        let request = net.seen[1]
        let path = "/api/app/v1/admin/u/4/members/?suche=M%C3%BCller%20%26%20S%C3%B6hne&status=aktiv&page=1&page_size=50"
        XCTAssertEqual(request.url, neu + path)
        XCTAssertEqual(request.headers[SignedFormat.nonceHeader], "kennung")
        let message = SignedFormat.adminMessage(method: "GET", path: path, timestamp: "1800000000", body: Data(), nonce: "kennung")
        let der = try XCTUnwrap(Base64Url.decode(try XCTUnwrap(request.headers[SignedFormat.signatureHeader])))
        XCTAssertTrue(key.publicKey.isValidSignature(try P256.Signing.ECDSASignature(derRepresentation: der), for: message))
    }

    func testOhneGeraeteschluesselKeineVerwaltungsanfrage() async throws {
        let net = FakeTransport([])
        let api = Api(server: server, transport: net, tokens: FakeTokens(nil)).verwaltung(AdminAccess(token: "hpa_erfunden", key: nil))
        do {
            _ = try await AdminClient(api: api, unit: AdminUnit(id: 4, name: "Verein")).tasks()
            XCTFail("Fehler erwartet")
        } catch let error as ApiError {
            XCTAssertEqual(error.status, 401)
        }
        XCTAssertTrue(net.seen.isEmpty)
    }

    func testUntereinheitNutztEigenenPfadUndHatKeineOffenenPunkte() async throws {
        let net = FakeTransport([FakeTransport.json(200, #"{"id":5,"kind":"person","first_name":"Erika","last_name":"Musterfrau","title":"Dr.","status":"active","club_number":"17","current_type":{"member_type":1,"member_type_name":"Aktiv"},"contact":{"email":"erika@example.org","phone":"01234 56789","city":"Musterstadt"},"periods":[{"id":2,"entry_date":"2015-03-01"},{"id":1,"entry_date":"2001-01-01","exit_date":"2010-12-31"}],"departments":[{"id":1,"department":9,"department_name":"1. Zug","valid_from":"2015-03-01"},{"id":2,"department":8,"department_name":"2. Zug","valid_from":"2001-01-01","valid_until":"2010-12-31"}]}"#)])
        let unit = AdminUnit(id: 9, name: "1. Zug", scope: "d")
        let client = AdminClient(api: Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).verwaltung(AdminAccess(token: "hpa_erfunden", key: nil)), unit: unit)
        let tasks = try await client.tasks()
        XCTAssertTrue(tasks.isEmpty)
        XCTAssertTrue(net.seen.isEmpty)
        let member = try await client.member(5)
        XCTAssertEqual(net.seen.first?.url, "https://verein.example.de/api/app/v1/admin/d/9/members/5/")
        // Ohne Schlüsselpaar keine Unterschrift
        XCTAssertNil(net.seen.first?.headers[SignedFormat.signatureHeader])
        XCTAssertEqual(member.name, "Dr. Erika Musterfrau")
        XCTAssertEqual(member.typeName, "Aktiv")
        XCTAssertEqual(member.entryDate, "2001-01-01")
        XCTAssertEqual(member.contact?.phone, "01234 56789")
        XCTAssertEqual(member.currentDepartments(today: "2026-11-14").map(\.name), ["1. Zug"])
        XCTAssertFalse(member.isFormer)
    }

    func testMitgliederlisteMitOrganisation() throws {
        let page: MemberPage = try decode(#"{"count":2,"next":"x","results":[{"id":1,"last_name":"Musterfrau","first_name":"Erika","member_type":"Aktiv","departments":["1. Zug"],"city":"Musterstadt"},{"id":2,"kind":"organization","last_name":"Musterbau GmbH","name_suffix":"Niederlassung","status":"active"}]}"#)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.results[0].listName, "Musterfrau, Erika")
        XCTAssertEqual(page.results[0].listDetail, "Aktiv · 1. Zug · Musterstadt")
        XCTAssertEqual(page.results[1].listName, "Musterbau GmbH – Niederlassung")
        XCTAssertEqual(page.results[1].listDetail, "")
        let detail: MemberDetail = try decode(#"{"id":2,"kind":"organization","last_name":"Musterbau GmbH","organization":{"name_suffix":""},"status":"former"}"#)
        XCTAssertEqual(detail.name, "Musterbau GmbH")
        XCTAssertTrue(detail.isFormer)
    }

    override func setUp() {
        Texte.language = "de"
    }

    private func verwaltung(_ net: FakeTransport, unit: AdminUnit = AdminUnit(id: 4, name: "Verein")) -> AdminClient {
        AdminClient(api: Api(server: server, transport: net, tokens: FakeTokens("hpd_a")).verwaltung(AdminAccess(token: "hpa_erfunden", key: nil)), unit: unit)
    }

    func testOffenePunkteFuehrenInDieApp() throws {
        let tasks: [AdminTask] = try decode(#"[{"kind":"change_request","ref":3},{"kind":"photo","membership":5},{"kind":"photo"},{"kind":"event","ref":"x"},{"kind":"event","ref":7}]"#)
        XCTAssertEqual(tasks.map(\.target), [.changeRequests, .member(5), nil, nil, .event(7)])
    }

    func testAenderungsmeldungenInFesterReihenfolge() async throws {
        let net = FakeTransport([FakeTransport.json(200, #"[{"id":3,"member_id":5,"member_name":"Erika Musterfrau","data":{"phone":"01234 99999","zusatz":7,"birth_date":"1984-03-08","gender":"weiblich","city":null},"previous":{"phone":"01234 56789","birth_date":"1984-03-07","city":"Musterstadt"},"message":"Neue Nummer","created_at":"2026-11-10T09:00:00+01:00"}]"#)])
        let list = try await verwaltung(net).changeRequests()
        XCTAssertEqual(net.seen.first?.url, "https://verein.example.de/api/app/v1/admin/u/4/change-requests/")
        XCTAssertEqual(list.first?.memberName, "Erika Musterfrau")
        XCTAssertEqual(list.first?.lines.map(\.key), ["birth_date", "gender", "phone", "city", "zusatz"])
        XCTAssertEqual(list.first?.lines.map(\.text), [
            "Geburtsdatum: 07.03.1984 → 08.03.1984", "Geschlecht: – → weiblich", "Telefon: 01234 56789 → 01234 99999",
            "Ort: Musterstadt → –", "zusatz: – → 7",
        ])
        let ohne: AdminChangeRequest = try decode(#"{"id":1,"member_id":2}"#)
        XCTAssertTrue(ohne.lines.isEmpty)
    }

    func testEntscheidenMitRueckgaengigUndKonflikt() async throws {
        let net = FakeTransport([
            .success(HttpResponse(status: 200, body: Data("{}".utf8), headers: ["X-Change-Set": "ab12-cd", "X-Change-Undoable": "1", "X-Change-Label": "Stammdaten%20ge%C3%A4ndert"])),
            FakeTransport.json(409, #"{"detail":"Die Anschrift wurde inzwischen geändert."}"#),
            .success(HttpResponse(status: 200, body: Data("{}".utf8), headers: ["X-Change-Set": "ef34"])),
            .success(HttpResponse(status: 204, body: Data())),
        ])
        let client = verwaltung(net)
        let change = try await client.decide(3, accept: true)
        XCTAssertEqual(change.changeSet, "ab12-cd")
        XCTAssertEqual(change.label, "Stammdaten geändert")
        let first = net.seen[0]
        XCTAssertEqual(first.method, "POST")
        XCTAssertEqual(first.url, "https://verein.example.de/api/app/v1/admin/u/4/change-requests/3/decide/")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(first.body)) as? [String: Any])
        XCTAssertEqual(body["accept"] as? Bool, true)
        XCTAssertEqual(body["overwrite"] as? Bool, false)
        XCTAssertEqual(body["response"] as? String, "")
        do {
            _ = try await client.decide(3, accept: true)
            XCTFail("Fehler erwartet")
        } catch let error as ApiError {
            XCTAssertEqual(error.status, 409)
            XCTAssertEqual(error.message, "Die Anschrift wurde inzwischen geändert.")
        }
        // Ohne Ankündigung „rückgängig möglich“ kein Paket
        let photo = try await client.decidePhoto(member: 5, approve: false)
        XCTAssertNil(photo.changeSet)
        XCTAssertEqual(net.seen[2].url, "https://verein.example.de/api/app/v1/admin/u/4/members/5/photo/approve/")
        XCTAssertEqual(try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(net.seen[2].body)) as? [String: String]), ["decision": "reject"])
        try await client.undo("ab12-cd")
        XCTAssertEqual(net.seen[3].url, "https://verein.example.de/api/app/v1/admin/u/4/changes/ab12-cd/undo/")
        do {
            try await client.undo("../x")
            XCTFail("Fehler erwartet")
        } catch let error as ApiError {
            XCTAssertEqual(error.code, "format")
        }
        XCTAssertEqual(net.seen.count, 4)
    }

    func testAusweisPruefen() async throws {
        let net = FakeTransport([FakeTransport.json(200, #"{"status":"active","status_label":"Gültig","first_name":"Erika","last_name":"Musterfrau","member_type":"Vollmitglied","club":"Schützenverein Musterstadt","departments":["1. Zug"],"photo_url":"/api/public/cards/abc/photo/","membership":5}"#)])
        let check = try await verwaltung(net).checkCard(code: "https://verein.example.de/ausweis/pruefen/abc")
        XCTAssertEqual(net.seen.first?.url, "https://verein.example.de/api/app/v1/admin/u/4/cards/check/")
        XCTAssertEqual(try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(net.seen.first?.body)) as? [String: String]), ["code": "https://verein.example.de/ausweis/pruefen/abc"])
        XCTAssertTrue(check.valid)
        XCTAssertEqual(check.name, "Erika Musterfrau")
        XCTAssertEqual(check.detail, "Vollmitglied · Schützenverein Musterstadt")
        XCTAssertEqual(check.membership, 5)
        let gesperrt: CardCheck = try decode(#"{"status":"revoked","status_label":"Gesperrt","kind":"organization"}"#)
        XCTAssertFalse(gesperrt.valid)
        XCTAssertTrue(gesperrt.isOrganization)
        XCTAssertEqual(gesperrt.name, "")
    }

    func testFotosUndBildpfade() async throws {
        let detail: MemberDetail = try decode(#"{"id":5,"photo":{"approved":{"url":"/api/orgs/4/members/5/photo/"},"pending":{"url":"/api/orgs/4/members/5/photo/pending/"}}}"#)
        XCTAssertEqual(detail.photo, "/api/orgs/4/members/5/photo/")
        XCTAssertEqual(detail.pendingPhoto, "/api/orgs/4/members/5/photo/pending/")
        let ohne: MemberDetail = try decode(#"{"id":5,"photo":{"approved":null}}"#)
        XCTAssertNil(ohne.photo)
        let net = FakeTransport([.success(HttpResponse(status: 200, body: Data([1, 2])))])
        let client = verwaltung(net)
        XCTAssertEqual(client.imagePath("/api/orgs/4/members/5/photo/"), "/api/app/v1/admin/u/4/members/5/photo/")
        XCTAssertNil(client.imagePath("/api/orgs/9/members/5/photo/"))
        XCTAssertNil(client.imagePath("https://fremd.example.org/bild"))
        let data = await client.image("/api/orgs/4/members/5/photo/")
        XCTAssertEqual(data, Data([1, 2]))
        XCTAssertEqual(net.seen.first?.headers["Authorization"], "Bearer hpa_erfunden")
        let fremd = await client.image("/api/orgs/9/members/5/photo/")
        XCTAssertNil(fremd)
        XCTAssertEqual(net.seen.count, 1)
    }

    func testRechteFuerFotosUndAusweise() {
        XCTAssertTrue(AdminUnit(id: 1, name: "A", permissions: ["photos.edit"]).canEditPhotos)
        XCTAssertFalse(AdminUnit(id: 1, name: "A", permissions: ["members.view"]).canEditPhotos)
        XCTAssertTrue(AdminUnit(id: 1, name: "A", permissions: ["members.view"]).canCheckCards)
        XCTAssertFalse(AdminUnit(id: 1, name: "Zug", permissions: ["members.view"], scope: "d").canCheckCards)
    }

    func testAkteDerZugfuehrungHatAndereFelder() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"count":0,"results":[]}"#),
            FakeTransport.json(200, #"{"id":5,"kind":"organization","display_name":"Musterbau GmbH – Niederlassung","last_name":"Musterbau GmbH","member_type":"Fördermitglied","entry_date":"2012-05-01","departments":["1. Zug"],"contact":{"phone":"01234 56789"}}"#),
        ])
        let unit = AdminUnit(id: 9, name: "1. Zug", permissions: ["members.view", "members.edit", "events.view"], scope: "d")
        let client = verwaltung(net, unit: unit)
        _ = try await client.members(search: "", status: "ehemalig")
        XCTAssertEqual(net.seen[0].url, "https://verein.example.de/api/app/v1/admin/d/9/members/?suche=&page=1&page_size=50")
        let member = try await client.member(5)
        XCTAssertEqual(member.name, "Musterbau GmbH – Niederlassung")
        XCTAssertEqual(member.typeName, "Fördermitglied")
        XCTAssertEqual(member.entryDate, "2012-05-01")
        XCTAssertEqual(member.departmentLabels(today: "2026-11-14"), ["1. Zug"])
        XCTAssertTrue(unit.canEditMembers)
        XCTAssertEqual(MasterData.keys(organization: true, department: true), ["phone", "email", "street", "postal_code", "city"])
        XCTAssertEqual(MasterData.values(member, department: true)["phone"], "01234 56789")
        XCTAssertNil(MasterData.values(member, department: true)["last_name"])
        XCTAssertFalse(AdminUnit(id: 1, name: "A", permissions: ["members.view"]).canEditMembers)
        XCTAssertTrue(AdminUnit(id: 1, name: "A", permissions: ["members.edit"]).canEditMembers)
        XCTAssertEqual(AdminUnit(id: 1, name: "A", permissions: ["members.view", "events.view"]).sections, [.tasks, .events, .members, .occasions])
        XCTAssertEqual(unit.sections, [.events, .members])
    }

    func testStammdatenNurGeaenderteFelder() throws {
        let member: MemberDetail = try decode(#"{"id":5,"first_name":"Erika","last_name":"Musterfrau","birth_date":"1984-03-07","gender":"weiblich","contact":{"phone":"01234 56789","city":"Musterstadt"}}"#)
        let before = MasterData.values(member, department: false)
        XCTAssertEqual(before["birth_date"], "07.03.1984")
        XCTAssertEqual(MasterData.keys(organization: false, department: false).count, 12)
        XCTAssertFalse(MasterData.keys(organization: true, department: false).contains("first_name"))
        XCTAssertEqual(MasterData.changes(before: before, after: before), [:])
        var after = before
        after["phone"] = " 01234 99999 "
        after["birth_date"] = "8.3.1984"
        after["city"] = ""
        XCTAssertEqual(MasterData.changes(before: before, after: after), ["phone": "01234 99999", "birth_date": "1984-03-08", "city": ""])
        after["birth_date"] = ""
        XCTAssertEqual(MasterData.changes(before: before, after: after)?["birth_date"], "")
        after["birth_date"] = "31.02.1984"
        XCTAssertNil(MasterData.changes(before: before, after: after))
        XCTAssertEqual(MasterData.parseDate("2000-02-29"), "2000-02-29")
        XCTAssertNil(MasterData.parseDate("29.02.1900"))
        XCTAssertNil(MasterData.parseDate("1.13.2000"))
        XCTAssertNil(MasterData.parseDate("heute"))
        XCTAssertEqual(MasterData.parseDate("7/3/2008"), "2008-03-07")
        XCTAssertEqual(MasterData.parseDate("07/03/2008"), "2008-03-07")
        XCTAssertNil(MasterData.parseDate("07/03.2008"))
        XCTAssertEqual(MasterData.label("last_name", organization: true), "Name der Organisation")
        XCTAssertEqual(MasterData.label("last_name", organization: false), "Nachname")
    }

    /// Gleichzeitiges Bearbeiten: Die Fassung der geladenen Akte geht mit; 409 bleibt ein Fehler.
    func testStammdatenSendenDieGeladeneFassung() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"id":5,"version":3,"last_name":"Muster"}"#),
            FakeTransport.json(200, #"{"id":5,"version":4,"last_name":"Muster"}"#),
            FakeTransport.json(409, #"{"detail":"Die Mitgliedsdaten wurden inzwischen geändert. Bitte neu laden."}"#),
            FakeTransport.json(200, #"{"id":5,"last_name":"Muster"}"#),
        ])
        let client = verwaltung(net)
        let geladen = try await client.member(5)
        XCTAssertEqual(geladen.version, 3)
        let result = try await client.update(member: 5, values: ["city": "Musterdorf"], version: geladen.version)
        XCTAssertEqual(result.member.version, 4)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(net.seen[1].body)) as? [String: Any])
        XCTAssertEqual(body["version"] as? Int, 3)
        XCTAssertEqual(body["city"] as? String, "Musterdorf")
        do {
            _ = try await client.update(member: 5, values: ["phone": "01234 5678"], version: 3)
            XCTFail("409 erwartet")
        } catch let error as ApiError {
            XCTAssertEqual(error.status, 409)
            XCTAssertEqual(error.message, "Die Mitgliedsdaten wurden inzwischen geändert. Bitte neu laden.")
        }
        // Ältere Server kennen keine Fassung: dann geht auch keine mit
        let alt = try await client.member(5)
        XCTAssertEqual(alt.version, 0)
    }

    func testStammdatenSpeichern() async throws {
        let net = FakeTransport([
            .success(HttpResponse(status: 200, body: Data(#"{"id":5,"first_name":"Erika","last_name":"Musterfrau","contact":{"phone":"01234 99999"}}"#.utf8), headers: ["X-Change-Set": "ab12", "X-Change-Undoable": "1"])),
            FakeTransport.json(400, #"{"detail":"Bitte eine gültige E-Mail-Adresse angeben."}"#),
        ])
        let client = verwaltung(net)
        let result = try await client.update(member: 5, values: ["phone": "01234 99999"])
        XCTAssertEqual(net.seen[0].method, "PATCH")
        XCTAssertEqual(net.seen[0].url, "https://verein.example.de/api/app/v1/admin/u/4/members/5/")
        XCTAssertEqual(try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(net.seen[0].body)) as? [String: String]), ["phone": "01234 99999"])
        XCTAssertEqual(result.member.contact?.phone, "01234 99999")
        XCTAssertEqual(result.change.changeSet, "ab12")
        do {
            _ = try await client.update(member: 5, values: ["email": "x"])
            XCTFail("Fehler erwartet")
        } catch let error as ApiError {
            XCTAssertEqual(error.status, 400)
            XCTAssertEqual(error.message, "Bitte eine gültige E-Mail-Adresse angeben.")
        }
    }

    func testGeburtstageUndJubilaeen() async throws {
        let net = FakeTransport([
            FakeTransport.json(200, #"{"results":[{"member_id":5,"first_name":"Erika","last_name":"Musterfrau","date":"2026-11-20","age":43}]}"#),
            FakeTransport.json(200, #"{"results":[{"member_id":6,"first_name":"Max","last_name":"Mustermann","kind":"membership","years":25,"date":"2026-12-01","organization_short":"SVM"}]}"#),
        ])
        let client = verwaltung(net)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let range = MasterData.upcoming(today: Date(timeIntervalSince1970: 1_794_650_400), days: 30, calendar: calendar)
        XCTAssertEqual(range.from, "2026-11-14")
        XCTAssertEqual(range.to, "2026-12-14")
        let birthdays = try await client.birthdays(from: range.from, to: range.to)
        XCTAssertEqual(net.seen[0].url, "https://verein.example.de/api/app/v1/admin/u/4/birthdays/?von=2026-11-14&bis=2026-12-14")
        XCTAssertEqual(birthdays.first?.name, "Erika Musterfrau")
        XCTAssertEqual(birthdays.first?.age, 43)
        let jubilees = try await client.jubilees(from: range.from, to: range.to)
        XCTAssertEqual(net.seen[1].url, "https://verein.example.de/api/app/v1/admin/u/4/jubilees/?von=2026-11-14&bis=2026-12-14")
        XCTAssertEqual(jubilees.first?.years, 25)
        XCTAssertEqual(jubilees.first?.organization, "SVM")
    }

    func testSchluesselAblage() throws {
        let key = P256.Signing.PrivateKey()
        let stored = AdminAccess(token: "hpa_erfunden", key: key).stored
        let back = try XCTUnwrap(AdminAccess(stored: stored))
        XCTAssertEqual(back.token, "hpa_erfunden")
        XCTAssertEqual(back.publicKey, SignedFormat.publicKey(key.publicKey))
        XCTAssertFalse(back.inHardware)
        XCTAssertNil(AdminAccess(stored: "hpa_erfunden")?.publicKey)
        XCTAssertNil(AdminAccess(stored: "hpd_falsch"))
        XCTAssertNil(AdminAccess(stored: "hpa_erfunden kaputt"))
        XCTAssertNil(AdminAccess(stored: ""))
    }

    /// Prüfung 13.12., Nr. 20: Der Vorstandsschlüssel kann aus einer Schlüsselquelle kommen
    /// (in der App die Secure Enclave); abgelegt wird nur ihr Verweis.
    func testSchluesselAusQuelle() throws {
        let (signer, keyStored) = try SoftwareDeviceKeys().create()
        let access = AdminAccess(token: "hpa_erfunden", signer: signer, keyStored: keyStored)
        XCTAssertEqual(access.stored, "hpa_erfunden " + keyStored)
        let back = try XCTUnwrap(AdminAccess(stored: access.stored, keys: SoftwareDeviceKeys()))
        XCTAssertEqual(back.publicKey, signer.publicKey)
        // Ohne Ablage keine Unterschrift (sonst wäre der Schlüssel nach dem Neustart weg)
        XCTAssertNil(AdminAccess(token: "hpa_erfunden", signer: signer, keyStored: nil).publicKey)
    }

    func testPausen() {
        XCTAssertFalse(AdminPause.locked(sinceUse: 300))
        XCTAssertTrue(AdminPause.locked(sinceUse: 301))
        XCTAssertFalse(AdminPause.lockedAfterBackground(60))
        XCTAssertTrue(AdminPause.lockedAfterBackground(61))
    }

    // Verwaltung über den Browser freischalten (Passkey, docs/app.md in hubiplan)
    func testBrowserFreischaltenSeiteUndRueckruf() throws {
        let start = try JSONDecoder().decode(BrowserUnlockStart.self, from: Data(#"{"ticket":"T1ck-et_9","path":"/app/freischalten","expires_in":600}"#.utf8))
        XCTAssertEqual(start.url(server: "https://verein.example.de")?.absoluteString, "https://verein.example.de/app/freischalten#t=T1ck-et_9")
        XCTAssertTrue(start.matches(callback: URL(string: "hubiplan://freischalten?ticket=T1ck-et_9")!))
        // Fremdes Ticket oder anderer Link: nicht übernehmen
        XCTAssertFalse(start.matches(callback: URL(string: "hubiplan://freischalten?ticket=anderes")!))
        XCTAssertFalse(start.matches(callback: URL(string: "hubiplan://verbinden?ticket=T1ck-et_9")!))
        let fremd = try JSONDecoder().decode(BrowserUnlockStart.self, from: Data(#"{"ticket":"x","path":"https://boese.example/"}"#.utf8))
        XCTAssertNil(fremd.url(server: "https://verein.example.de"))
    }

    func testGeschlosseneVerwaltungMerktRollenentzugUndZweitenFaktor() throws {
        func lesen(_ json: String) throws -> AdminOverview {
            try JSONDecoder().decode(AdminOverview.self, from: Data(json.utf8))
        }
        let einheit = #"{"id":1,"name":"Musterverein","permissions":["finance.view"]}"#
        let vorher = try lesen(#"{"units":[\#(einheit)],"two_factor":false}"#)
        // Unverändert (auch mit neuer Ablaufzeit): nichts neu aufbauen
        XCTAssertFalse(AdminOverview.geaendert(vorher, try lesen(#"{"units":[\#(einheit)],"two_factor":false,"until":"2026-12-28T10:00:00Z"}"#)))
        // Rolle entzogen, zweiter Faktor eingerichtet: neu aufbauen
        XCTAssertTrue(AdminOverview.geaendert(vorher, try lesen(#"{"units":[],"two_factor":false}"#)))
        XCTAssertTrue(AdminOverview.geaendert(vorher, try lesen(#"{"units":[\#(einheit)],"two_factor":true}"#)))
        XCTAssertTrue(AdminOverview.geaendert(nil, vorher))
    }

    func testZurueckInDerAppLaedtNurBeiAltemStandNeu() {
        XCTAssertTrue(Rueckkehr.standAlt(sekundenSeitStand: 120))
        XCTAssertFalse(Rueckkehr.standAlt(sekundenSeitStand: 30))
        XCTAssertFalse(Rueckkehr.standAlt(sekundenSeitStand: 60))
    }

    func testUebersichtMitPasskey() throws {
        let o = try JSONDecoder().decode(AdminOverview.self, from: Data(#"{"two_factor":false,"passkey":true}"#.utf8))
        XCTAssertTrue(o.passkey)
        XCTAssertFalse(o.twoFactor)
        XCTAssertFalse(try JSONDecoder().decode(AdminOverview.self, from: Data(#"{"two_factor":true}"#.utf8)).passkey)
    }
}
