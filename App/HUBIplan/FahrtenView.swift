import HubiplanKern
import SwiftUI

/// Fahrgemeinschaften am geöffneten Termin (Modul „rides“): anbieten, mitfahren, Mitfahrt
/// suchen. Antwortet der Server mit 404 (Modul aus), erscheint nichts. Wie `RidesSection`
/// in der Android-App.
struct FahrtenSection: View {
    @EnvironmentObject private var model: AppModel
    let eventId: Int
    let date: String

    @State private var day: RideDay?
    @State private var failure: String?
    @State private var busy = false
    @State private var form: Eingabe?

    enum Eingabe { case offer, search }

    var body: some View {
        if let d = day, d.open || !d.empty {
            Section {
                inhalt(d)
            } header: {
                Text(tr("Fahrgemeinschaften"))
            } footer: {
                Text(tr("Wer eine Fahrt anbietet, mitfährt oder sucht, ist für die anderen Mitglieder, die den Termin sehen, mit Namen sichtbar."))
            }
        } else {
            Color.clear.frame(height: 0)
                .listRowBackground(Color.clear)
                .task(id: "\(eventId)-\(date)") { await load() }
        }
    }

    @ViewBuilder
    private func inhalt(_ d: RideDay) -> some View {
        if d.empty { Text(tr("Noch bietet niemand eine Fahrt an.")).font(.footnote) }
        ForEach(d.offers) { o in
            VStack(alignment: .leading, spacing: 4) {
                Text(o.driverName).font(.headline)
                Text(o.summary)
                if !o.note.isEmpty { Text(o.note).font(.footnote) }
                if !o.passengers.isEmpty {
                    Text(tr("Es fahren mit: {names}", ["names": o.passengers.joined(separator: ", ")])).font(.footnote)
                }
            }
            if d.free && o.free > 0 {
                Button(tr("Mitfahren")) { run { api, a, ev, tag in try await api.joinRide(accessId: a, eventId: ev, rideId: o.id) } }
                    .disabled(busy)
            }
            if o.joined {
                Button(tr("Nicht mehr mitfahren")) { run { api, a, ev, tag in try await api.leaveRide(accessId: a, eventId: ev, date: tag) } }
                    .disabled(busy)
            }
            if o.mine && d.open && form == nil {
                Button(tr("Angebot ändern")) { form = .offer }.disabled(busy)
            }
            if o.mine {
                Button(tr("Angebot zurückziehen"), role: .destructive) {
                    run { api, a, ev, tag in try await api.withdrawRide(accessId: a, eventId: ev, date: tag) }
                }
                .disabled(busy)
            }
        }
        if !d.requests.isEmpty {
            Text(tr("Suchen eine Mitfahrt")).font(.headline)
            ForEach(d.requests) { q in
                VStack(alignment: .leading, spacing: 2) {
                    Text(q.place.isEmpty ? q.name : q.name + " · " + tr("ab {place}", ["place": q.place]))
                    if !q.note.isEmpty { Text(q.note).font(.footnote) }
                }
            }
        }
        if !d.open && !d.closedReason.isEmpty { Text(d.closedReason).font(.footnote) }
        if let failure { MeldungText(failure, .fehler) }
        switch form {
        case .offer:
            AngebotForm(initial: d.offers.first { $0.mine }, busy: busy) { form = nil } senden: { seats, place, time, note in
                run { api, a, ev, tag in
                    try await api.offerRide(accessId: a, eventId: ev, date: tag, seats: seats, meetingPoint: place, departsAt: time, note: note)
                }
            }
        case .search:
            GesuchForm(busy: busy) { form = nil } senden: { place, note in
                run { api, a, ev, tag in try await api.searchRide(accessId: a, eventId: ev, date: tag, place: place, note: note) }
            }
        case nil:
            if d.free { Button(tr("Fahrt anbieten")) { form = .offer }.disabled(busy) }
            if d.free && !d.searching { Button(tr("Mitfahrt suchen")) { form = .search }.disabled(busy) }
            if d.open && d.searching {
                Button(tr("Gesuch zurücknehmen")) {
                    run { api, a, ev, tag in try await api.stopRideSearch(accessId: a, eventId: ev, date: tag) }
                }
                .disabled(busy)
            }
        }
        if busy { Laedt(text: tr("Wird gesendet …")) }
    }

    private func load() async {
        let id = eventId
        let tag = date
        // 404 (Modul aus) und andere Fehler still: die Fahrgemeinschaften sind eine Ergänzung
        if case .success(let fresh) = await model.portalCall({ api, a in try await api.rideDay(accessId: a, eventId: id, date: tag) }) {
            day = fresh
        }
    }

    /// Termin und Tag gehen als Werte mit, damit die Arbeit die Ansicht nicht festhält
    private func run(_ work: @escaping @Sendable (Api, Int, Int, String) async throws -> RideDay) {
        guard !busy else { return }
        let ev = eventId
        let tag = date
        busy = true
        failure = nil
        Task {
            defer { busy = false }
            switch await model.portalCall({ api, a in try await work(api, a, ev, tag) }) {
            case .success(let fresh):
                day = fresh
                form = nil
            case .failure(let error):
                failure = error.text
            case nil:
                break
            }
        }
    }
}

/// Fahrt anbieten oder das eigene Angebot ändern.
private struct AngebotForm: View {
    let initial: RideOffer?
    let busy: Bool
    let abbrechen: () -> Void
    let senden: (Int, String, String?, String) -> Void

    @State private var seats = 3
    @State private var place = ""
    @State private var time = ""
    @State private var note = ""

    init(initial: RideOffer?, busy: Bool, abbrechen: @escaping () -> Void, senden: @escaping (Int, String, String?, String) -> Void) {
        self.initial = initial
        self.busy = busy
        self.abbrechen = abbrechen
        self.senden = senden
        _seats = State(initialValue: initial?.seats ?? 3)
        _place = State(initialValue: initial?.meetingPoint ?? "")
        _time = State(initialValue: initial?.departsAt ?? "")
        _note = State(initialValue: initial?.note ?? "")
    }

    private var zeit: String { time.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        Stepper(tr("Freie Plätze: {n}", ["n": seats]), value: $seats, in: 1...8).disabled(busy)
        TextField(tr("Abfahrt (z. B. 17:30)"), text: $time)
            .keyboardType(.numbersAndPunctuation)
            .weiterFeld()
            .disabled(busy)
        if !Fahrten.validTime(zeit) { MeldungText(tr("Abfahrt bitte als Uhrzeit angeben, z. B. 17:30."), .fehler) }
        TextField(tr("Treffpunkt"), text: $place).weiterFeld().disabled(busy)
        TextField(tr("Hinweis"), text: $note, axis: .vertical).disabled(busy)
        Button(initial != nil ? tr("Angebot ändern") : tr("Fahrt anbieten")) {
            senden(seats, place.trimmingCharacters(in: .whitespaces), zeit.isEmpty ? nil : zeit, note.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .disabled(busy || !Fahrten.validTime(zeit))
        Button(tr("Abbrechen"), action: abbrechen).disabled(busy)
    }
}

/// Mitfahrt suchen.
private struct GesuchForm: View {
    let busy: Bool
    let abbrechen: () -> Void
    let senden: (String, String) -> Void

    @State private var place = ""
    @State private var note = ""

    var body: some View {
        TextField(tr("Abfahrtsort"), text: $place).weiterFeld().disabled(busy)
        TextField(tr("Hinweis"), text: $note, axis: .vertical).disabled(busy)
        Button(tr("Gesuch eintragen")) {
            senden(place.trimmingCharacters(in: .whitespaces), note.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .disabled(busy)
        Button(tr("Abbrechen"), action: abbrechen).disabled(busy)
    }
}
