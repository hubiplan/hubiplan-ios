import XCTest
@testable import HubiplanKern

/// Die Typen des Kerns passen zu echten Antworten des Servers.
///
/// HUBIplan zeichnet die Antworten auf, die die Apps im Mitgliederbereich und in der Verwaltung
/// lesen, abgerufen mit dem Geräteschlüssel und dem Vorstandsschlüssel für den Demoverein (dort `backend/config/app_antworten.json`, dazu die
/// Form jeder Antwort in `app_schnittstelle.json`). Die Kopien liegen unter
/// `Tests/HubiplanKernTests/Schnittstelle/`; `scripts/schnittstelle.sh` zieht sie nach.
/// Gleicher Fall wie `AntwortenTest` in der Android-App. Nur erfundene Daten.
final class AntwortenTests: XCTestCase {
    private static let p = "/api/portal/<zugang>/"
    private static let l = "/api/leading/<beschaeftigung>/"
    private static let v = "/api/app/v1/admin/"
    private static let u = "/api/app/v1/admin/u/<einheit>/"
    private static let d = "/api/app/v1/admin/d/<untereinheit>/"

    /// Adresse (wie in der Aufzeichnung) und das Lesen mit dem Typ, den `Api` dafür benutzt.
    private let typen: [String: (Data) throws -> Void] = [
        "/api/app/v1/instance/": lesen(Instance.self),
        "/api/app/v1/me/": lesen(Me.self),
        "/api/app/v1/send/": lesen(Senders.self),
        p: lesen(Profile.self),
        p + "bookings/": lesen(BookingWeek.self),
        p + "card/": lesen(CardState.self),
        p + "circulars/": lesen([CircularItem].self),
        p + "documents/": lesen(MyDocuments.self),
        p + "entries/": lesen([MyEntry].self),
        p + "events/": lesen(EventList.self),
        p + "events/<id>/": lesen(EventDetail.self),
        p + "events/<id>/registration/": lesen(MemberRegistration.self),
        p + "events/<id>/rides/": lesen(RideDay.self),
        p + "expenses/": lesen(ExpenseOverview.self),
        p + "expenses/<id>/": lesen(ExpenseClaim.self),
        p + "fee-proofs/": lesen(FeeProofOverview.self),
        p + "helpers/": lesen(HelperOverview.self),
        p + "home-tiles/": lesen(HomeTiles.self),
        p + "invoices/": lesen(MyInvoices.self),
        p + "mandate/": lesen(MandateState.self),
        p + "meetings/": lesen(MyMeetings.self),
        p + "meetings/<id>/live/": lesen(MeetingLive.self),
        p + "music/absences/": lesen(OwnAbsences.self),
        p + "music/folders/": lesen(ScoreFolders.self),
        p + "music/live/<ziel>/": lesen(LiveState.self),
        p + "orders/": lesen(OrderCampaignList.self),
        p + "orders/<id>/": lesen(OrderCampaign.self),
        p + "tabs/": lesen(MyTab.self),
        p + "teams/": lesen(MyTeams.self),
        p + "teams/matches/<id>/": lesen(TeamMatch.self),
        p + "teams/polls/<id>/": lesen(TeamPoll.self),
        p + "pinboard/": lesen(PinboardList.self),
        p + "rankings/": lesen(Rankings.self),
        p + "rankings/<id>/": lesen(RankingDetail.self),
        p + "results/": lesen(MyResults.self),
        p + "start/": lesen(StartSeite.self),
        p + "surveys/": lesen(SurveyList.self),
        p + "todos/": lesen(MemberTodoList.self),
        p + "todos/<id>/": lesen(MemberTodo.self),
        p + "training/": lesen(MemberTraining.self),
        p + "training/manage/": lesen(ManageTrainings.self),
        p + "training/manage/<id>/": lesen(TrainingDetail.self),
        // „Meine Leitung“ von Mitarbeitenden: dieselben Typen wie im Mitgliederbereich
        l + "training/manage/": lesen(ManageTrainings.self),
        l + "training/manage/<id>/": lesen(TrainingDetail.self),
        l + "courses/": lesen(LedCourses.self),
        l + "courses/<id>/": lesen(LedCourse.self),
        l + "teams/": lesen(MyTeams.self),
        l + "teams/matches/<id>/": lesen(TeamMatch.self),
        l + "helpers/": lesen(LedDuties.self),
        // Verwaltung (Vorstandsschlüssel): Typen, mit denen `Verwaltung` und `Api` lesen
        v: lesen(AdminOverview.self),
        u + "admission/": lesen(ApplicationList.self),
        u + "admission/<id>/": lesen(ApplicationDetail.self),
        u + "bookings/": lesen(BookingRequests.self),
        u + "billing/invoices/": lesen(InvoicePage.self),
        u + "billing/invoices/<id>/": lesen(InvoiceItem.self),
        u + "billing/mandates/": lesen(Listed<MandateItem>.self),
        u + "billing/partners/": lesen(Listed<PartnerItem>.self),
        u + "billing/settings/": lesen(BillingInfo.self),
        u + "birthdays/": lesen(Rows<BirthdayRow>.self),
        u + "change-requests/": lesen([AdminChangeRequest].self),
        u + "competitions/": lesen(Listed<AdminCompetition>.self),
        u + "competitions/<id>/stand-access/": lesen(Listed<StandAccess>.self),
        u + "departments/": lesen([DepartmentItem].self),
        u + "events/": lesen(AdminEventList.self),
        u + "events/<id>/": lesen(AdminEvent.self),
        u + "events/<id>/responses/": lesen(AdminResponses.self),
        u + "finance/accounts/": lesen(Listed<FinanceAccount>.self),
        u + "finance/bookings/": lesen(BookingPage.self),
        u + "finance/bookings/<id>/": lesen(BookingItem.self),
        u + "finance/categories/": lesen(Listed<FinanceCategory>.self),
        u + "home-tiles/": lesen(HomeTiles.self),
        u + "honorary-titles/": lesen([HonoraryTitle].self),
        u + "jubilees/": lesen(Rows<JubileeRow>.self),
        u + "meetings/": lesen([LeadMeeting].self),
        u + "meetings/<id>/": lesen(LeadMeeting.self),
        u + "meetings/<id>/attendance/": lesen(AttendanceList.self),
        u + "meetings/<id>/live/": lesen(LeadLive.self),
        u + "member-types/": lesen([MemberTypeItem].self),
        u + "members/": lesen(MemberPage.self),
        u + "members/<id>/": lesen(MemberDetail.self),
        u + "members/duplicates/": lesen([DuplicateItem].self),
        u + "members/<id>/fields/": lesen([FieldEntry].self),
        u + "members/<id>/honorary-titles/": lesen([AwardItem].self),
        u + "obligations/": lesen(ObligationList.self),
        u + "qualifications/": lesen(Listed<QualificationRow>.self),
        u + "staff/": lesen(StaffList.self),
        u + "tasks/": lesen(AdminTasks.self),
        u + "todos/": lesen(AdminTodoList.self),
        u + "todos/<id>/": lesen(AdminTodo.self),
        // Verwaltung einer Untereinheit (Rolle nur dort, z. B. Zugführung): dieselben Typen
        d + "bookings/": lesen(BookingRequests.self),
        d + "events/": lesen(AdminEventList.self),
        d + "events/<id>/": lesen(AdminEvent.self),
        d + "events/<id>/responses/": lesen(AdminResponses.self),
        d + "meetings/": lesen([LeadMeeting].self),
        d + "meetings/<id>/": lesen(LeadMeeting.self),
        d + "meetings/<id>/attendance/": lesen(AttendanceList.self),
        d + "meetings/<id>/live/": lesen(LeadLive.self),
        d + "members/": lesen(MemberPage.self),
        d + "members/<id>/": lesen(MemberDetail.self),
        d + "todos/": lesen(AdminTodoList.self),
        d + "todos/<id>/": lesen(AdminTodo.self),
    ]

    /// Aufgezeichnete Adressen, die der Kern nicht einzeln liest (die Android-App schon).
    private let liestDerKernNicht: Set<String> = [
        "/api/app/v1/me/language/",
        p + "circulars/<id>/",
        p + "photo/",
        // Spiele einer Mannschaft samt vergangener: nur im Browser
        p + "teams/<id>/matches/",
        // Abfragen einer Mannschaft samt abgeschlossener: nur im Browser (laufende stehen in teams/)
        p + "teams/<id>/polls/",
        l + "teams/<id>/matches/",
        l + "teams/<id>/polls/",
        v + "send/",
        u + "competitions/<id>/",
        u + "finance/cash-receipts/",
        u + "members/<id>/qualifications/",
    ]

    private static func lesen<T: Decodable>(_ typ: T.Type) -> (Data) throws -> Void {
        { daten in _ = try JSONDecoder().decode(typ, from: daten) }
    }

    private func datei(_ name: String) throws -> Any {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Schnittstelle"))
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.fragmentsAllowed])
    }

    func testJedeAufgezeichneteAdresseIstEingeordnet() throws {
        let formen = try XCTUnwrap(datei("app_schnittstelle") as? [String: Any])
        let offen = formen.keys.filter { typen[$0] == nil && !liestDerKernNicht.contains($0) }.sorted()
        XCTAssertEqual(offen, [])
        // Was als „liest der Kern nicht“ gilt, darf keinen Typ haben
        XCTAssertEqual(liestDerKernNicht.filter { typen[$0] != nil }.sorted(), [])
    }

    /// Fehlt ein Pflichtfeld oder hat ein Feld eine andere Art, scheitert schon das Lesen.
    func testJedeAntwortLaesstSichLesen() throws {
        let aufzeichnung = try XCTUnwrap(datei("app_antworten") as? [String: Any])
        let antworten = try XCTUnwrap(aufzeichnung["antworten"] as? [[String: Any]])
        XCTAssertFalse(antworten.isEmpty)
        var fehler: [String] = []
        for fall in antworten {
            guard let adresse = fall["adresse"] as? String, let lies = typen[adresse], let antwort = fall["antwort"] else { continue }
            let daten = try JSONSerialization.data(withJSONObject: antwort, options: [.fragmentsAllowed])
            do {
                try lies(daten)
            } catch {
                fehler.append("\(fall["beispiel"] as? String ?? "?") \(adresse): \(error)")
            }
        }
        XCTAssertEqual(fehler, [])
    }
}
