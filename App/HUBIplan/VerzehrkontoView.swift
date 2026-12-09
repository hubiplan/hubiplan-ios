import HubiplanKern
import SwiftUI

/// „Ich“ › Verzehrkonto: offener Betrag, Obergrenze, offene Striche und Rechnungen, wie unter
/// „Mein Bereich › Verzehrkonto“ im Browser. Nur lesen; wie `VerzehrkontoSection` in Android.
struct VerzehrkontoView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: MyTab?
    @State private var failure: String?

    var body: some View {
        HubiListe {
            if let failure {
                Section {
                    MeldungText(failure, .fehler)
                    Button(tr("Erneut versuchen")) { Task { await load() } }
                }
            }
            if let t = tab {
                Section {
                    Text(tr("Offen: {sum}", ["sum": Geld.format(t.balance)]))
                        .font(.hubi(.headline)).accessibilityAddTraits(.isHeader)
                    if let limit = t.limit {
                        Text(tr("Obergrenze: {sum}", ["sum": Geld.format(limit)]))
                            .font(.hubi(.footnote)).foregroundStyle(.secondary)
                    }
                    if t.open.isEmpty {
                        Text(tr("Auf deinem Verzehrkonto steht gerade nichts."))
                    } else {
                        ForEach(t.open) { Text($0.text) }
                    }
                } footer: {
                    Text(tr("Der Verein rechnet das Offene gesammelt per Rechnung ab. Fehlt ein Strich oder ist einer zu viel, sag dem Thekendienst Bescheid."))
                }
                if !t.invoices.isEmpty {
                    Section {
                        ForEach(t.invoices) { Text($0.text) }
                    } header: {
                        Text(tr("Abgerechnet"))
                    } footer: {
                        Text(tr("Die Rechnungen findest du unter Rechnungen."))
                    }
                }
            } else if failure == nil {
                Laedt()
            }
        }
        .navigationTitle(tr("Verzehrkonto"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        switch await model.portalCall({ api, a in try await api.myTab(accessId: a) }) {
        case .success(let fresh):
            tab = fresh
            failure = nil
        case .failure(let error):
            failure = error.text
        case nil:
            break
        }
    }
}
