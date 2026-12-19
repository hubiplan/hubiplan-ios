import HubiplanKern
import SwiftUI

// Bereiche aus „Mein Bereich“, verteilt auf die Reiter „Ich“ und „Verein“ (Richtung „Heute und
// Verein“, Regeln in `Vereinsreiter`; wie Android `IchPane` und `VereinPane`).

extension AppModel {
    /// Bereiche, die dieser Zugang gerade hat (Schlüssel wie `IchGruppe.bereiche`).
    var ichVorhanden: Set<String> {
        var da: Set<String> = []
        if profile != nil { da.insert("daten") }
        if invoices != nil || mandate?.shown == true { da.insert("rechnungen") }
        if meetings != nil { da.insert("versammlungen") }
        if orders != nil { da.insert("bestellungen") }
        if expenses != nil { da.insert("auslagen") }
        if documents != nil { da.insert("dokumente") }
        if let access = access {
            if access.hasTab { da.insert("verzehrkonto") }
            if access.hasTraining { da.insert("training") }
            if access.hasTeams { da.insert("mannschaften") }
            if access.hasFeeProofs, feeProofs != nil { da.insert("nachweise") }
            if access.hasResults || access.hasEntries { da.insert("ergebnisse") }
            if access.hasAbsences { da.insert("abwesenheiten") }
            if access.hasHelpers { da.insert("helferdienste") }
            if access.hasBookings { da.insert("belegung") }
            if access.hasCompany { da.insert("mitarbeiter") }
        }
        return da
    }

    static func ichTitel(_ schluessel: String) -> String {
        switch schluessel {
        case "daten": return tr("Meine Daten")
        case "rechnungen": return tr("Rechnungen")
        case "nachweise": return tr("Beitragsnachweise")
        case "bestellungen": return tr("Bestellungen")
        case "verzehrkonto": return tr("Verzehrkonto")
        case "auslagen": return tr("Auslagen")
        case "training": return tr("Training")
        case "mannschaften": return tr("Mannschaften")
        case "ergebnisse": return tr("Wettbewerbe")
        case "abwesenheiten": return tr("Abwesenheiten")
        case "helferdienste": return tr("Helferdienste")
        case "belegung": return tr("Belegung")
        case "versammlungen": return tr("Versammlungen")
        case "dokumente": return tr("Dokumente")
        case "mitarbeiter": return tr("Mitarbeiter")
        default: return ""
        }
    }

    /// Kurzstand unter dem Namen und Zahl dessen, was offen ist (wie Android).
    func ichKurzstand(_ schluessel: String) -> (detail: String, anzahl: Int) {
        let access = self.access
        switch schluessel {
        case "daten":
            return (profile?.isOrganization == true ? tr("Anschrift, Kontakt, Mitgliedschaft") : tr("Anschrift, Telefonnummer, Mitgliedschaft"), 0)
        case "rechnungen":
            return (invoices?.summary ?? "", invoices?.openCount ?? 0)
        case "nachweise":
            return (feeProofSummary(due: access?.feeProofsDue ?? 0), access?.feeProofsDue ?? 0)
        case "bestellungen":
            return (orders?.summary ?? "", orders?.openCount ?? access?.ordersOpen ?? 0)
        case "verzehrkonto":
            return (tabSummary(access?.tabsBalance), 0)
        case "auslagen":
            return (expenses?.summary ?? "", expenses?.claims.filter(\.asksMe).count ?? access?.expensesQuestions ?? 0)
        case "mannschaften":
            return (teamsSummary(access?.teamsOpen ?? 0), access?.teamsOpen ?? 0)
        case "training":
            return (access?.trainingHint ?? "", access?.trainingCheckin ?? 0)
        case "ergebnisse":
            return (access?.hasEntries == true ? tr("Meldungen, Plätze, Werte und Titel") : tr("Meine Ergebnisse und Ranglisten"), 0)
        case "abwesenheiten":
            return (tr("Wann du nicht mitspielen kannst"), 0)
        case "helferdienste":
            return (tr("Dienste übernehmen und absagen"), 0)
        case "belegung":
            return (tr("Vereinsheim, Räume oder Material anfragen"), 0)
        case "versammlungen":
            return (meetings.map(versammlungenKurz) ?? "", meetings?.upcoming.count ?? 0)
        case "dokumente":
            return (trn("1 Dokument", "{n} Dokumente", documents?.count ?? 0), 0)
        case "mitarbeiter":
            return (tr("Für wen die Firma zahlt"), 0)
        default:
            return ("", 0)
        }
    }
}

/// Seite hinter einer Zeile unter „Ich“ oder „Verein“.
struct BereichSeite: View {
    @EnvironmentObject private var model: AppModel
    let schluessel: String

    var body: some View {
        switch schluessel {
        case "daten":
            IchSeite(titel: tr("Meine Daten")) {
                if let profile = model.profile { MeineDaten(profile: profile) }
                if let cancellation = model.profile?.cancellation, cancellation.shown { KuendigungAbschnitt(info: cancellation) }
            }
        case "rechnungen":
            IchSeite(titel: tr("Rechnungen"), dateien: true) {
                if let invoices = model.invoices { MeineRechnungen(list: invoices, ueberschrift: false) }
                if let mandate = model.mandate { MeinMandat(state: mandate) }
            }
        case "nachweise": BeitragsnachweiseView()
        case "bestellungen": BestellungenView()
        case "verzehrkonto": VerzehrkontoView()
        case "auslagen": AuslagenView()
        case "training": TrainingView()
        case "mannschaften": MannschaftenView()
        case "ergebnisse": ErgebnisseView()
        case "abwesenheiten": AbwesenheitenView()
        case "belegung": BelegungView()
        case "versammlungen": VersammlungenView()
        case "dokumente": DokumenteView()
        case "mitarbeiter": MitarbeiterView()
        default: EmptyView()
        }
    }
}

/// Zeile eines Bereichs mit Kurzstand und Zähler; „Helferdienste“ ruft [helfer] auf.
struct BereichZeile: View {
    @EnvironmentObject private var model: AppModel
    let schluessel: String
    let helfer: () -> Void

    var body: some View {
        let stand = model.ichKurzstand(schluessel)
        let titel = AppModel.ichTitel(schluessel)
        if schluessel == "helferdienste" {
            Zeile(titel: titel, detail: stand.detail, symbol: IchGruppe.symbol(schluessel), anzahl: stand.anzahl, aktion: helfer)
        } else {
            NavigationLink {
                BereichSeite(schluessel: schluessel)
            } label: {
                Zeile(titel: titel, detail: stand.detail, symbol: IchGruppe.symbol(schluessel), anzahl: stand.anzahl, verweis: true)
            }
            .buttonStyle(.plain)
            .id(schluessel)
        }
    }
}

/// Reiter „Verein“: was man im Verein mitmacht (Aufgaben, Training, Mannschaften, Wettbewerbe,
/// Belegung, Noten) und Versammlungen und Dokumente. Noten und Aufgaben bringen ihre eigene
/// Navigation mit und öffnen bildschirmfüllend.
struct VereinView: View {
    @EnvironmentObject private var model: AppModel
    /// Vorführmodus: Noten oder Aufgaben gleich geöffnet
    @State private var offen: Offen? = Demo.active ? Offen(rawValue: Demo.tab) : nil
    @State private var showHelpers = false

    enum Offen: String, Identifiable {
        case aufgaben, noten
        var id: String { rawValue }
    }

    private var gruppen: [(gruppe: IchGruppe, zeilen: [String])] {
        Vereinsreiter.vereinGruppen(
            model.ichVorhanden,
            aufgaben: model.accesses.contains { $0.hasTodos || $0.hasHelpers },
            noten: model.accesses.contains { $0.hasScores }
        )
    }

    @ViewBuilder
    private func zeile(_ schluessel: String) -> some View {
        switch schluessel {
        case Vereinsreiter.aufgaben:
            Zeile(
                titel: tr("Aufgaben"),
                detail: model.access?.hasHelpers == true ? tr("Aufgaben und Helferdienste") : nil,
                symbol: .aufgaben,
                aktion: { offen = .aufgaben }
            )
        case Vereinsreiter.noten:
            Zeile(titel: tr("Noten"), detail: tr("Notenmappen, auch ohne Netz"), symbol: .noten, aktion: { offen = .noten })
        default:
            BereichZeile(schluessel: schluessel) { showHelpers = true }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if gruppen.isEmpty {
                    Leerzustand(symbol: .mitglieder, text: tr("Für dich gibt es hier gerade nichts."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(gruppen, id: \.gruppe) { eintrag in
                                Abschnittstitel(Vereinsreiter.gruppenTitel(eintrag.gruppe)).padding(.top, Design.Abstand.mittel)
                                Karte {
                                    ForEach(Array(eintrag.zeilen.enumerated()), id: \.element) { nummer, schluessel in
                                        if nummer > 0 { Divider().overlay(Color.hubiLinie).padding(.leading, Design.Abstand.rand) }
                                        zeile(schluessel)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: 520, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding()
                    }
                }
            }
            .navigationTitle(tr("Verein"))
            .zugangsWahl()
            .refreshable { await model.refreshIch() }
            .task(id: model.accessId) { await model.refreshIch() }
            .sheet(isPresented: $showHelpers) { AufgabenView(helfer: true) }
            .fullScreenCover(item: $offen) { bereich in
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            offen = nil
                        } label: {
                            Label(tr("Verein"), systemImage: "chevron.left")
                        }
                        .padding(.horizontal)
                        .padding(.vertical, Design.Abstand.klein)
                        Spacer()
                    }
                    if bereich == .noten { NotenView() } else { AufgabenView() }
                }
                .environmentObject(model)
            }
        }
    }
}
