import Foundation
import HubiplanKern
import SwiftUI
import UIKit

/// Bereiche des Mitglieds: Versammlungen, Dokumente, Pinnwand, Bestellungen, Umfragen, Aufgaben, Noten.
extension AppModel {
    // MARK: Versammlungen und Dokumente

    /// Antrag zu einer Versammlung einreichen; `true`, wenn er angekommen ist.
    func submitMotion(_ meeting: UpcomingMeeting, title: String, text: String) async -> Bool {
        guard let access else { return false }
        var sent = false
        taskNotice = nil
        await run { api in
            let motions = try await api.submitMotion(accessId: access.id, meetingId: meeting.id, title: title, text: text)
            if let index = self.meetings?.upcoming.firstIndex(where: { $0.id == meeting.id }) {
                self.meetings?.upcoming[index].motions = motions
            }
            self.taskNotice = tr("Antrag eingereicht. Dein Verein entscheidet, ob er auf die Tagesordnung kommt.")
            sent = true
        }
        return sent
    }

    func withdraw(_ motion: OwnMotion) async {
        guard let session, let access else { return }
        taskNotice = nil
        await run { api in
            try await api.withdrawMotion(accessId: access.id, motionId: motion.id)
            self.taskNotice = tr("Antrag zurückgezogen.")
        }
        if let fresh = try? await session.api().myMeetings(accessId: access.id), self.access?.id == access.id {
            meetings = fresh
        }
    }

    // MARK: Versammlung live

    /// Aufruf im eigenen Mitgliederbereich ohne die Ladeanzeige der ganzen App (z. B. die
    /// laufende Versammlung, die alle paar Sekunden nachfragt). `nil`, wenn das Konto inzwischen
    /// gewechselt oder getrennt wurde.
    func portalCall<T: Sendable>(_ work: @escaping (Api, Int) async throws -> T) async -> Result<T, ApiError>? {
        guard let session, let access else { return nil }
        let epoch = self.epoch
        do {
            let value = try await work(session.api(), access.id)
            return epoch == self.epoch && self.access?.id == access.id ? .success(value) : nil
        } catch let failure as ApiError {
            guard epoch == self.epoch else { return nil }
            if failure.mustReconnect {
                await disconnect(revoked: true)
                linkError = failure.text
                return nil
            }
            return .failure(failure)
        } catch {
            return epoch == self.epoch ? .failure(ApiError(status: 0, code: "offline")) : nil
        }
    }

    /// Aufruf für Training, Kurse, Mannschaften und Dienste: mit `leitung` unter deren Adresse
    /// („Meine Leitung“, auch ohne Zugang zum Mitgliederbereich), sonst im Mitgliederbereich.
    func leitungCall<T: Sendable>(_ leitung: LeadingEntry?, _ work: @escaping (Api, String) async throws -> T) async -> Result<T, ApiError>? {
        guard let leitung else {
            return await portalCall { api, id in try await work(api, PortalAccess.base(id)) }
        }
        guard let session else { return nil }
        let epoch = self.epoch
        do {
            let value = try await work(session.api(), leitung.base)
            return epoch == self.epoch ? .success(value) : nil
        } catch let failure as ApiError {
            guard epoch == self.epoch else { return nil }
            if failure.mustReconnect {
                await disconnect(revoked: true)
                linkError = failure.text
                return nil
            }
            return .failure(failure)
        } catch {
            return epoch == self.epoch ? .failure(ApiError(status: 0, code: "offline")) : nil
        }
    }

    func liveCall(_ work: @escaping (Api, Int) async throws -> MeetingLive) async -> Result<MeetingLive, ApiError>? {
        await portalCall(work)
    }

    // MARK: Auslagen

    /// Auslagen neu laden (nach einer Aktion oder beim Öffnen).
    func reloadExpenses() async {
        guard let access, access.hasExpenses else { return }
        await run { api in
            let fresh = try await api.memberExpenses(accessId: access.id)
            if self.access?.id == access.id { self.expenses = fresh }
        }
    }

    // MARK: Beitragsnachweise

    /// Stand der Beitragsnachweise neu laden (nach dem Einreichen oder beim Öffnen).
    func reloadFeeProofs() async {
        guard let access, access.hasFeeProofs else { return }
        await run { api in
            let fresh = try await api.memberFeeProofs(accessId: access.id)
            if self.access?.id == access.id { self.feeProofs = fresh }
        }
    }

    // MARK: Pinnwand

    /// Pinnwand neu laden; gilt als gelesen (Zähler „neu“ geht auf 0).
    func reloadPinboard() async {
        guard let access, access.hasPinboard else { return }
        await run { api in
            let fresh = try await api.memberPinboard(accessId: access.id)
            if self.access?.id == access.id { self.pinboard = fresh }
        }
    }

    func pin(_ notice: PinNotice, pinned: Bool) async {
        guard let access else { return }
        await run { api in
            _ = try await api.pinPinNotice(accessId: access.id, notice: notice, pinned: pinned)
        }
        await reloadPinboard()
    }

    /// Beitrag löschen; `true`, wenn es geklappt hat.
    func removePin(_ notice: PinNotice) async -> Bool {
        guard let access else { return false }
        var done = false
        await run { api in
            try await api.deletePinNotice(accessId: access.id, id: notice.id)
            done = true
        }
        await reloadPinboard()
        return done
    }

    /// Bild aus dem eigenen Mitgliederbereich (mit Geräteschlüssel).
    func portalImage(_ path: String) async -> Data? {
        guard let session else { return nil }
        return await session.api().image(path)
    }

    // MARK: Bestellungen

    /// Sammelbestellungen neu laden (nach einer Aktion oder beim Öffnen).
    func reloadOrders() async {
        guard let access, access.hasOrders else { return }
        await run { api in
            let fresh = try await api.memberOrders(accessId: access.id)
            if self.access?.id == access.id { self.orders = fresh }
        }
    }

    /// Einzelansicht mit Artikeln zum Bestellen; `nil` bei Fehler (steht dann in `error`).
    func orderCampaign(_ id: Int) async -> OrderCampaign? {
        guard let access else { return nil }
        var found: OrderCampaign?
        await run { api in found = try await api.memberOrderCampaign(accessId: access.id, id: id) }
        return found
    }

    /// Eine Aktion zu einer Sammelbestellung; danach Liste neu. `true`, wenn sie geklappt hat.
    private func orderAction(_ notice: String, _ work: @escaping (Api, Int) async throws -> OrderCampaign) async -> Bool {
        guard let access else { return false }
        var done = false
        taskNotice = nil
        await run { api in
            _ = try await work(api, access.id)
            self.taskNotice = notice
            done = true
        }
        if done { await reloadOrders() }
        return done
    }

    func placeOrder(_ campaign: OrderCampaign, lines: [OrderInput], note: String) async -> Bool {
        await orderAction(tr("Danke, deine Bestellung ist gespeichert.")) { api, access in
            try await api.placeOrder(accessId: access, id: campaign.id, lines: lines, note: note)
        }
    }

    func withdrawOrder(_ campaign: OrderCampaign) async -> Bool {
        await orderAction(tr("Bestellung zurückgezogen.")) { api, access in
            try await api.withdrawOrder(accessId: access, id: campaign.id)
        }
    }

    // MARK: Umfragen

    /// Umfragen neu laden (nach einer Aktion oder beim Öffnen).
    func reloadSurveys() async {
        guard let access, access.hasSurveys else { return }
        await run { api in
            let fresh = try await api.memberSurveys(accessId: access.id)
            if self.access?.id == access.id { self.surveys = fresh }
        }
    }

    /// Eine Aktion zu einer Umfrage; danach Liste neu. `true`, wenn sie geklappt hat.
    private func surveyAction(_ notice: String, _ work: @escaping (Api, Int) async throws -> MemberSurvey) async -> Bool {
        guard let access else { return false }
        var done = false
        taskNotice = nil
        await run { api in
            _ = try await work(api, access.id)
            self.taskNotice = notice
            done = true
        }
        if done { await reloadSurveys() }
        return done
    }

    func answer(_ survey: MemberSurvey, draft: [Int: SurveyAnswerRow]) async -> Bool {
        await surveyAction(tr("Danke, deine Antwort ist gespeichert.")) { api, access in
            try await api.answerSurvey(accessId: access, surveyId: survey.id, payload: survey.answerPayload(draft))
        }
    }

    func withdraw(_ survey: MemberSurvey) async {
        _ = await surveyAction(tr("Antwort zurückgezogen.")) { api, access in
            try await api.withdrawSurvey(accessId: access, surveyId: survey.id)
        }
    }

    func follow(_ survey: MemberSurvey) async {
        _ = await surveyAction(tr("Zusage gespeichert.")) { api, access in
            try await api.followSurvey(accessId: access, surveyId: survey.id)
        }
    }

    /// Ordner für Dateien zum Ansehen; wird bei jedem Öffnen, beim Start und beim Trennen geleert.
    private static var viewDir: URL { FileManager.default.temporaryDirectory.appendingPathComponent("ansicht", isDirectory: true) }

    static func clearViews() { try? FileManager.default.removeItem(at: viewDir) }

    /// Datei laden und zum Ansehen öffnen. Die App behält sie nicht.
    func view(name: String, _ load: @escaping (Api) async throws -> Data) async {
        guard !previewBusy else { return }
        previewBusy = true
        defer { previewBusy = false }
        let epoch = self.epoch
        await run { api in
            let data = try await load(api)
            // Inzwischen anderes Konto oder abgemeldet: die Datei nicht mehr ablegen
            // (Sicherheitsprüfung 13.12.2026, M-15)
            guard epoch == self.epoch else { return }
            Self.clearViews()
            try? FileManager.default.createDirectory(at: Self.viewDir, withIntermediateDirectories: true)
            let file = Self.viewDir.appendingPathComponent(Ansicht.safeName(name))
            do {
                try data.write(to: file, options: [.atomic, .completeFileProtection])
            } catch {
                throw ApiError(status: 0, code: "format")
            }
            self.preview = file
        }
    }

    /// Quittung einer Barzahlung aus der Verwaltung laden und zum Ansehen öffnen (dort auch teilen).
    func openCashReceipt(_ unit: AdminUnit, payment: Int, name: String) async {
        guard !previewBusy else { return }
        previewBusy = true
        defer { previewBusy = false }
        let epoch = self.epoch
        guard let loaded = await verwaltung(unit, { await $0.cashReceipt(payment: payment) }) else { return }
        // Während des Ladens gesperrt oder Konto gewechselt: Die Quittung nicht wieder ablegen (M-15)
        guard epoch == self.epoch, adminUnlocked else { return }
        guard let data = loaded else {
            adminError = tr("Die Quittung ließ sich nicht laden.")
            return
        }
        Self.clearViews()
        try? FileManager.default.createDirectory(at: Self.viewDir, withIntermediateDirectories: true)
        let file = Self.viewDir.appendingPathComponent(Ansicht.safeName(name))
        guard (try? data.write(to: file, options: [.atomic, .completeFileProtection])) != nil else {
            adminError = tr("Die Quittung ließ sich nicht laden.")
            return
        }
        preview = file
    }

    func openMinutes(_ meeting: PastMeeting) async {
        guard let access else { return }
        await view(name: "protokoll-\(meeting.id).pdf") { api in
            try await api.minutesPdf(accessId: access.id, meetingId: meeting.id)
        }
    }

    func openDocument(_ document: MyDocument) async {
        guard let access, let version = document.current else { return }
        await view(name: version.name) { api in
            try await api.documentFile(accessId: access.id, path: version.url)
        }
    }

    /// Anhang einer Mitteilung in der App ansehen statt im Browser (IOS-22).
    func openCircularAttachment(_ item: CircularItem, _ file: CircularFile) async {
        guard let access else { return }
        await view(name: file.name) { api in
            try await api.circularAttachment(accessId: access.id, circularId: item.id, attachmentId: file.id)
        }
    }

    /// Rechnung oder Stornorechnung als PDF ansehen (nur online, wird nicht gespeichert).
    func openInvoice(_ invoice: MyInvoice, cancellation: Bool = false) async {
        guard let access else { return }
        let name = Ansicht.safeName((cancellation ? "storno-" : "rechnung-") + invoice.number + ".pdf", fallback: "rechnung.pdf")
        await view(name: name) { api in
            try await api.invoicePdf(accessId: access.id, invoiceId: invoice.id, cancellation: cancellation)
        }
    }

    /// Ob sich die Rechnung online bezahlen lässt (Anbieter des Vereins); nil ohne Angebot.
    func payInfo(_ invoice: MyInvoice) async -> PayInfo? {
        guard let session, let access, invoice.open, !Demo.active else { return nil }
        guard let info = try? await session.api().payInfo(accessId: access.id, invoiceId: invoice.id),
              info.available else { return nil }
        return info
    }

    /// Bezahlvorgang anlegen; Antwort ist die Bezahlseite des Anbieters (nur bekannte Anbieter).
    func startPayment(_ invoice: MyInvoice) async -> URL? {
        guard let session, let access else { return nil }
        payNotice = nil
        do {
            let info = try await session.api().startPayment(accessId: access.id, invoiceId: invoice.id)
            guard let url = Bezahlseite.url(info.url) else {
                payNotice = tr("Die Bezahlseite lässt sich nicht öffnen.")
                return nil
            }
            paying = (access.id, invoice.id)
            return url
        } catch let failure as ApiError {
            payNotice = failure.text
            return nil
        } catch {
            payNotice = ApiError(status: 0, code: "offline").text
            return nil
        }
    }

    /// Nach der Rückkehr in die App beim Verein nachfragen, ob die Zahlung angekommen ist.
    func checkPaymentAfterReturn() async {
        guard let session, let target = paying else { return }
        paying = nil
        guard let check = try? await session.api().checkPayment(accessId: target.access, invoiceId: target.invoice)
        else { return }
        guard access?.id == target.access else { return }
        payNotice = Bezahlseite.meldung(check.status)
        if let list = try? await session.api().myInvoices(accessId: target.access), access?.id == target.access {
            invoices = list
        }
    }

    /// Eintrittskarten einer Anmeldung ansehen (nur online, wird nicht gespeichert).
    func openTickets(eventId: Int, registration: MyRegistration) async {
        guard let access else { return }
        let name = Ansicht.safeName("eintrittskarten-" + registration.number + ".pdf", fallback: "eintrittskarten.pdf")
        await view(name: name) { api in
            try await api.registrationTickets(accessId: access.id, eventId: eventId, registrationId: registration.id)
        }
    }

    func choose(access id: Int) async {
        guard id != access?.id else { return }
        accessId = id
        if let account = accounts.activeId, !Demo.active { Zustand.merke(zugang: id, account: account) }
        merkeFarbe()
        events = []
        circulars = []
        unreadCirculars = []
        offlineSince = nil
        loadedAt = nil
        rsvpErrors = RueckmeldungsFehler()
        rsvpNotices = [:]
        card = nil
        profile = nil
        invoices = nil
        mandate = nil
        meetings = nil
        ichGeladen = false
        documents = nil
        surveys = nil
        pinboard = nil
        orders = nil
        expenses = nil
        feeProofs = nil
        startTodo = []
        scores = nil
        scoresOffline = false
        sheetCache = [:]
        todos = []
        helpers = nil
        taskNotice = nil
        await refresh()
    }

    /// Ausweis des gewählten Zugangs: erst aus der Ablage zeigen, dann frisch holen.
    func refreshCard() async {
        guard let session, let access else { return }
        let id = access.id
        let epoch = self.epoch
        if card == nil { card = cards.load(accessId: id) }
        do {
            let fresh = try await session.api().refreshCard(accessId: id, store: cards)
            guard epoch == self.epoch, self.access?.id == id else { return }
            card = fresh
            cardOffline = false
        } catch let failure as ApiError {
            guard epoch == self.epoch else { return }
            if failure.mustReconnect {
                await disconnect(revoked: true)
                linkError = failure.text
            } else {
                cardOffline = true
            }
        } catch {
            if epoch == self.epoch { cardOffline = true }
        }
    }

    // MARK: Aufgaben und Helferdienste

    func refreshTasks() async {
        guard let session, let access else { return }
        let id = access.id
        let epoch = self.epoch
        let api = session.api()
        var todos: [MemberTodo]?
        var helpers: HelperOverview?
        if access.hasTodos { todos = try? await api.memberTodos(accessId: id) }
        if access.hasHelpers { helpers = try? await api.helpers(accessId: id) }
        guard epoch == self.epoch, self.access?.id == id else { return }
        if let todos { self.todos = todos } else if !access.hasTodos { self.todos = [] }
        if let helpers { self.helpers = helpers } else if !access.hasHelpers { self.helpers = nil }
    }

    /// Aufgabe übernehmen ("claim"), freigeben ("release") oder erledigen/wieder öffnen ("status").
    func change(_ todo: MemberTodo, action: String) async {
        guard let access else { return }
        taskNotice = nil
        await run { api in
            let fresh: MemberTodo
            let notice: String
            switch action {
            case "claim":
                fresh = try await api.claimTodo(accessId: access.id, id: todo.id, version: todo.version, claim: true)
                notice = tr("Aufgabe übernommen.")
            case "release":
                fresh = try await api.claimTodo(accessId: access.id, id: todo.id, version: todo.version, claim: false)
                notice = tr("Übernahme freigegeben.")
            default:
                fresh = try await api.completeTodo(accessId: access.id, id: todo.id, version: todo.version, done: !todo.done)
                notice = fresh.done ? tr("Aufgabe erledigt.") : tr("Aufgabe wieder geöffnet.")
            }
            if let index = self.todos.firstIndex(where: { $0.id == fresh.id }) { self.todos[index] = fresh }
            self.taskNotice = notice
        }
        await refreshTasks()
    }

    func signup(_ shift: HelperShift) async {
        guard let access else { return }
        taskNotice = nil
        await run { api in
            try await api.signupShift(accessId: access.id, shiftId: shift.id)
            self.taskNotice = tr("Du bist eingetragen.")
        }
        await refreshTasks()
    }

    func cancelShift(_ shift: MyShift) async {
        guard let access else { return }
        taskNotice = nil
        await run { api in
            try await api.cancelShift(accessId: access.id, assignmentId: shift.id)
            self.taskNotice = tr("Dienst abgesagt.")
        }
        await refreshTasks()
    }

    // MARK: Noten

    /// Mappen holen. Ohne Netz zeigt die App den letzten Stand vom Gerät; Termin-Mappen kommen
    /// am Vortag von selbst aufs Gerät (UX-Evaluation 04.12.2026, wie Android).
    func refreshScores() async {
        guard let access, access.hasScores else {
            if let id = access?.id { offlineBox?.forgetScores(accessId: id) }
            scores = nil
            scoresOffline = false
            return
        }
        let id = access.id
        let epoch = self.epoch
        let box = offlineBox
        if scores == nil, let stored = box?.scores(accessId: id) {
            scores = stored
            scoresOffline = true
        }
        await run { api in
            let (folders, json) = try await api.scoreFoldersWithJson(accessId: id)
            guard epoch == self.epoch, self.access?.id == id else { return }
            self.scores = folders
            self.scoresOffline = false
            box?.saveScores(accessId: id, json: json)
            box?.pruneSheets(accessId: id, keeping: folders)
        }
        // Nur mit frischem Stand vom Server vorladen
        guard epoch == self.epoch, self.access?.id == id, !scoresOffline, let current = scores else { return }
        await prefetchScores(current, accessId: id)
    }

    /// Blätter der Termin-Mappen der nächsten 36 Stunden still aufs Gerät laden.
    private func prefetchScores(_ folders: ScoreFolders, accessId: Int) async {
        guard let session, let box = offlineBox else { return }
        let epoch = self.epoch
        let api = session.api()
        let files = folders.mappen.filter { NotenAblage.dueForPrefetch($0) }.flatMap { $0.playable.flatMap(\.sheets) }
        for file in files where !box.hasSheet(accessId: accessId, file: file) {
            guard let data = try? await api.scoreFile(accessId: accessId, file: file), epoch == self.epoch else { return }
            box.saveSheet(accessId: accessId, file: file, data: data)
        }
    }

    /// Notenblätter eines Stücks in Spielreihenfolge (PDF oder Bild); `nil`, wenn eines fehlt.
    /// Geöffnete Blätter bleiben verschlüsselt auf dem Gerät, damit das Pult auch ohne Netz geht.
    func sheets(of piece: FolderItem) async -> [Data]? {
        guard let session, let access else { return nil }
        let epoch = self.epoch
        let api = session.api()
        let box = offlineBox
        var result: [Data] = []
        for file in piece.sheets {
            let key = "\(access.id)-\(file.id)-\(file.version)"
            if let known = sheetCache[key] {
                result.append(known)
                continue
            }
            if let stored = box?.sheet(accessId: access.id, file: file) {
                if sheetCache.count >= 60 { sheetCache = [:] }
                sheetCache[key] = stored
                result.append(stored)
                continue
            }
            do {
                let data = try await api.scoreFile(accessId: access.id, file: file)
                guard epoch == self.epoch else { return nil }
                if sheetCache.count >= 60 { sheetCache = [:] }
                sheetCache[key] = data
                box?.saveSheet(accessId: access.id, file: file, data: data)
                result.append(data)
                error = nil
            } catch let failure as ApiError {
                // Inzwischen anderes Konto gewählt: dessen Abmeldung nicht auslösen (IOS-H01)
                guard epoch == self.epoch else { return nil }
                if failure.mustReconnect {
                    await disconnect(revoked: true)
                    linkError = failure.text
                } else {
                    error = failure.text
                }
                return nil
            } catch {
                self.error = ApiError(status: 0, code: "offline").text
                return nil
            }
        }
        return result
    }
}
