import CoreImage.CIFilterBuiltins
import HubiplanKern
import SwiftUI
import UIKit

/// Ausweise auf dem Gerät: Dateien im App-Bereich, verschlüsselt mit einem Schlüssel aus dem
/// Schlüsselbund des Kontos und nur bei entsperrtem Gerät lesbar, nicht in Sicherungen. Beim
/// Trennen der Verbindung gelöscht (Sicherheitsprüfung 13.12.2026, M-16; wie Android).
struct FileCardStore: CardStore {
    /// Kennung des Kontos; jedes Konto hat seinen eigenen Ordner
    let account: String

    private var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(account.isEmpty ? "ausweise" : "ausweise-\(account)", isDirectory: true)
    }

    private var seal: CardSeal { CardSeal(secrets: Konten.secrets(account)) }

    private func file(_ accessId: Int) -> URL { dir.appendingPathComponent("ausweis-\(accessId).bin") }

    func load(accessId: Int) -> StoredCard? {
        guard let data = try? Data(contentsOf: file(accessId)), let opened = seal.open(data) else { return nil }
        // Vor dieser Fassung unverschlüsselt abgelegt: gleich verschlüsselt neu schreiben
        if opened.legacy { save(accessId: accessId, card: opened.card) }
        return opened.card
    }

    func save(accessId: Int, card: StoredCard) {
        guard let data = seal.seal(card) else { return }
        var folder = dir
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try? data.write(to: file(accessId), options: [.atomic, .completeFileProtection])
    }

    func delete(accessId: Int) { try? FileManager.default.removeItem(at: file(accessId)) }

    func clear() {
        try? FileManager.default.removeItem(at: dir)
        seal.forget()
    }
}

/// QR-Code als scharfes Bild (ohne Glättung vergrößern).
func qrImage(_ text: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
          let image = CIContext().createCGImage(output, from: output.extent)
    else { return nil }
    return UIImage(cgImage: image)
}

private func farbe(_ hex: String?, sonst: Color) -> Color {
    guard let rgb = Farbe.rgb(hex) else { return sonst }
    return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
}

/// Reiter „Ich“: eigener Mitgliedsausweis wie die gedruckte Karte, mit QR-Code zur Prüfung,
/// darunter die eigenen Daten und Rechnungen.
/// Die App zeigt ihn auch ohne Netz; die Prüfseite zeigt immer den aktuellen Stand.
struct AusweisView: View {
    @EnvironmentObject private var model: AppModel
    @State private var big = false
    @State private var onTop = true
    /// Vorführmodus: für das Bildschirmfoto gleich in Versammlungen oder Dokumente
    @State private var showMeetings = Demo.active && ["versammlungen", "live"].contains(Demo.section)
    @State private var showDocuments = Demo.active && Demo.section == "dokumente"
    @State private var showResults = Demo.active && Demo.section == "ergebnisse"
    @State private var showBookings = Demo.active && Demo.section == "belegung"
    @State private var showAbsences = Demo.active && Demo.section == "abwesenheiten"
    @State private var showAccount = Demo.active && Demo.tab == "konto"
    @State private var showInvoices = false
    @AppStorage(Reiter.wahlSchluessel) private var wahl = ""
    /// Vorführmodus: Verwaltungsabschnitte unter „Ich“, außer der Reiter „Verwalten“ ist gewählt
    @State private var showAdmin = Demo.active && Demo.tab != "verwaltung" && ["verwaltung", "freischalten", "offen", "meldungen", "mitglieder", "mitglied", "stammdaten", "austritt", "folgen", "akte", "ehrung", "zusatzfelder", "bank", "aufnahme", "dubletten", "anlaesse", "ausweispruefung", "vtermine", "vtermin", "neuertermin", "kasse", "buchung", "neuebuchung", "quittung", "entwuerfe", "vrechnungen", "vrechnung", "vaufgaben", "vaufgabe", "neueaufgabe", "partner", "qualifikationen", "fristen", "frist", "wettbewerbe", "standcode"].contains(Demo.section)

    /// Helferdienste: Blatt mit dem Reiter „Aufgaben“ auf der Seite der Dienste
    @State private var showHelpers = false

    /// Bereiche, die dieser Zugang gerade hat (Schlüssel wie `IchGruppe.bereiche`).
    private var vorhanden: Set<String> {
        var da: Set<String> = []
        if model.profile != nil { da.insert("daten") }
        if model.invoices != nil || model.mandate?.shown == true { da.insert("rechnungen") }
        if model.meetings != nil { da.insert("versammlungen") }
        if model.orders != nil { da.insert("bestellungen") }
        if model.expenses != nil { da.insert("auslagen") }
        if model.documents != nil { da.insert("dokumente") }
        if let access = model.access {
            if access.hasTab { da.insert("verzehrkonto") }
            if access.hasTraining { da.insert("training") }
            if access.hasTeams { da.insert("mannschaften") }
            if access.hasFeeProofs, model.feeProofs != nil { da.insert("nachweise") }
            if access.hasResults || access.hasEntries { da.insert("ergebnisse") }
            if access.hasAbsences { da.insert("abwesenheiten") }
            if access.hasHelpers { da.insert("helferdienste") }
            if access.hasBookings { da.insert("belegung") }
            if access.hasCompany { da.insert("mitarbeiter") }
        }
        return da
    }

    private func titel(_ schluessel: String) -> String {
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
    private func kurzstand(_ schluessel: String) -> (detail: String, anzahl: Int) {
        let access = model.access
        switch schluessel {
        case "daten":
            return (model.profile?.isOrganization == true ? tr("Anschrift, Kontakt, Mitgliedschaft") : tr("Anschrift, Telefonnummer, Mitgliedschaft"), 0)
        case "rechnungen":
            return (model.invoices?.summary ?? "", model.invoices?.openCount ?? 0)
        case "nachweise":
            return (feeProofSummary(due: access?.feeProofsDue ?? 0), access?.feeProofsDue ?? 0)
        case "bestellungen":
            return (model.orders?.summary ?? "", model.orders?.openCount ?? access?.ordersOpen ?? 0)
        case "verzehrkonto":
            return (tabSummary(access?.tabsBalance), 0)
        case "auslagen":
            return (model.expenses?.summary ?? "", model.expenses?.claims.filter(\.asksMe).count ?? access?.expensesQuestions ?? 0)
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
            return (model.meetings.map(versammlungenKurz) ?? "", model.meetings?.upcoming.count ?? 0)
        case "dokumente":
            return (trn("1 Dokument", "{n} Dokumente", model.documents?.count ?? 0), 0)
        case "mitarbeiter":
            return (tr("Für wen die Firma zahlt"), 0)
        default:
            return ("", 0)
        }
    }

    /// Seite hinter einer Zeile.
    @ViewBuilder
    private func ziel(_ schluessel: String) -> some View {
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

    @ViewBuilder
    private func zeile(_ schluessel: String) -> some View {
        let stand = kurzstand(schluessel)
        if schluessel == "helferdienste" {
            Zeile(titel: titel(schluessel), detail: stand.detail, symbol: IchGruppe.symbol(schluessel), anzahl: stand.anzahl, aktion: { showHelpers = true })
        } else {
            NavigationLink {
                ziel(schluessel)
            } label: {
                Zeile(titel: titel(schluessel), detail: stand.detail, symbol: IchGruppe.symbol(schluessel), anzahl: stand.anzahl, verweis: true)
            }
            .buttonStyle(.plain)
            .id(schluessel)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { _ in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch CardAnzeige.from(stored: model.card, offline: model.cardOffline) {
                    case .loading:
                        Laedt(text: tr("Ausweis wird geladen …"))
                    case .offlineEmpty:
                        Text(tr("Ohne Netz ist noch kein Ausweis gespeichert. Er erscheint, sobald die App einmal online war."))
                            .foregroundStyle(.secondary)
                    case .revoked:
                        ZustandText(tr("Dein Ausweis ist gesperrt. Bitte wende dich an deinen Verein."), .fehler)
                    case .none:
                        Text(tr("Für dich gibt es zurzeit keinen gültigen Ausweis, z. B. weil die Mitgliedschaft noch nicht begonnen hat oder beendet ist."))
                            .foregroundStyle(.secondary)
                    case let .card(stored, note):
                        Button { big = true } label: { AusweisKarte(stored: stored) }
                            .buttonStyle(.plain)
                            .accessibilityHint(tr("QR-Code groß zeigen"))
                        if note {
                            Text(tr(
                                "Ohne Netz angezeigt, Stand {stand}. Wer den QR-Code prüft, sieht immer den aktuellen Stand.",
                                ["stand": Zeit.datumUhrzeit(stored.savedAt)]
                            ))
                            .font(.hubi(.footnote))
                            .foregroundStyle(.secondary)
                        } else {
                            Text(tr("Der QR-Code führt zur Prüfseite deines Vereins. Sie zeigt immer den aktuellen Stand."))
                                .font(.hubi(.footnote))
                                .foregroundStyle(.secondary)
                        }
                        Button(tr("QR-Code groß zeigen")) { big = true }
                            .buttonStyle(.bordered)
                        if !note, stored.card.wallet?.apple == true {
                            WalletKnopf()
                        }
                    }
                    // Die Kacheln der Startseite stehen im Reiter „Start“. Die Verwaltung steht hier nur,
                    // wenn sie nicht selbst Reiter ist (dann gleich unter dem Ausweis, IOS-17).
                    if let units = model.adminOverview?.allUnits, !units.isEmpty,
                       Zustand.fuenfterReiter(model.fuenfteReiter, wahl: Demo.active ? Demo.tab : wahl) != "verwaltung" {
                        Karte {
                            NavigationLink { VerwaltungView() } label: {
                                Zeile(titel: tr("Verwaltung"), detail: units.map(\.name).joined(separator: ", "), symbol: .verwaltung, verweis: true)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, Design.Abstand.klein)
                    }
                    // „Mein Bereich“ in vier Gruppen als Karten mit Zeilen wie in der Android-App
                    // (UX-Evaluation 04.12.2026); Pinnwand und Umfragen stehen im Reiter „Neues“
                    ForEach(IchGruppe.gruppen(vorhanden), id: \.gruppe) { eintrag in
                        Abschnittstitel(eintrag.gruppe.titel).padding(.top, Design.Abstand.mittel)
                        Karte {
                            ForEach(Array(eintrag.bereiche.enumerated()), id: \.element) { nummer, schluessel in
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
            .onChange(of: model.invoices) {
                // Vorführmodus: für das Bildschirmfoto gleich zu den Rechnungen
                if Demo.active && Demo.section == "rechnungen" { showInvoices = true }
            }
            }
            .navigationTitle(tr("Ich"))
            .zugangsWahl()
            .navigationDestination(isPresented: $showMeetings) { VersammlungenView() }
            .navigationDestination(isPresented: $showDocuments) { DokumenteView() }
            .navigationDestination(isPresented: $showResults) { ErgebnisseView() }
            .navigationDestination(isPresented: $showBookings) { BelegungView() }
            .navigationDestination(isPresented: $showAbsences) { AbwesenheitenView() }
            .navigationDestination(isPresented: $showAccount) { KontoView() }
            .navigationDestination(isPresented: $showInvoices) { ziel("rechnungen") }
            .navigationDestination(isPresented: $showAdmin) { VerwaltungView() }
            .sheet(isPresented: $showHelpers) { AufgabenView(helfer: true) }
            .refreshable { await model.refreshIch() }
            .task(id: model.accessId) { await model.refreshIch() }
            // Rechnungen als PDF; nur solange diese Ansicht oben liegt (die anderen haben ihre eigene)
            .onAppear { onTop = true }
            .onDisappear { onTop = false }
            .quickLookPreview(onTop ? $model.preview : .constant(nil))
            .fullScreenCover(isPresented: $big) {
                if let stored = model.card, let url = stored.card.url, let display = stored.card.display {
                    GrosserQrCode(url: url, name: display.name, club: display.club) { big = false }
                }
            }
        }
    }
}

struct AusweisKarte: View {
    let stored: StoredCard
    @Environment(\.dynamicTypeSize) private var schrift

    /// Bei Bedienungshilfen-Größen steht der QR-Code unter den Angaben, damit der Name Platz
    /// hat (UX-Audit 16.11., IOS-14, wie Android AND-13).
    private var gestapelt: Bool { schrift.isAccessibilitySize }

    @ViewBuilder
    private func zeile(_ label: String, _ value: String) -> some View {
        if !label.isEmpty && !value.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.hubi(.caption2)).foregroundStyle(Color(white: 0.33))
                Text(value).font(.hubi(.footnote))
            }
        }
    }

    var body: some View {
        if let display = stored.card.display {
            let primary = farbe(display.theme?.primary, sonst: Color(red: 14 / 255, green: 124 / 255, blue: 102 / 255))
            // Schrift immer lesbar, auch wenn die Vereinsfarben schlecht zusammenpassen
            let onPrimary = farbe(Vereinsfarbe.schrift(auf: display.theme?.primary, gewuenscht: display.theme?.onPrimary), sonst: .white)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    if let data = stored.logo, let logo = UIImage(data: data) {
                        Image(uiImage: logo).resizable().scaledToFit().frame(width: 36, height: 36)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(display.club).font(.hubi(.subheadline).bold())
                        Text(tr("Mitgliedsausweis")).font(.hubi(.caption2))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(onPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(primary)
                let anordnung = gestapelt
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                anordnung {
                    if let data = stored.photo, let photo = UIImage(data: data) {
                        if display.isOrganization {
                            // Logo der Organisation: ganz zeigen, nicht beschneiden
                            Image(uiImage: photo).resizable().scaledToFit()
                                .frame(width: 88, height: 66)
                                .accessibilityLabel(tr("Logo"))
                        } else {
                            Image(uiImage: photo).resizable().scaledToFill()
                                .frame(width: 72, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .accessibilityLabel(tr("Foto"))
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(display.firstLine).font(.hubi(.subheadline))
                        Text(display.lastName).font(.hubi(.headline))
                        zeile(display.departmentLabel, display.departments.joined(separator: ", "))
                        zeile(tr("Mitgliedsnummer"), display.clubNumber)
                        zeile(tr("Mitgliedsart"), display.memberType ?? "")
                        Text(display.statusText)
                            .font(.hubi(.caption).bold())
                            .foregroundStyle(display.status == "active"
                                ? Color(red: 27 / 255, green: 94 / 255, blue: 32 / 255)
                                : Color(red: 183 / 255, green: 28 / 255, blue: 28 / 255))
                    }
                    Spacer(minLength: 0)
                    if let qr = qrImage(stored.card.url ?? "") {
                        Image(uiImage: qr).interpolation(.none).resizable()
                            .frame(width: gestapelt ? 160 : 96, height: gestapelt ? 160 : 96)
                            .accessibilityLabel(tr("QR-Code zur Prüfung"))
                    }
                }
                .padding(12)
            }
            // Wie die gedruckte Karte immer hell, auch im Dunkelmodus
            .foregroundStyle(.black)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
    }
}

/// Vorzeigen: QR-Code bildschirmfüllend auf Weiß, Bildschirm so hell wie möglich.
struct GrosserQrCode: View {
    let url: String
    let name: String
    let club: String
    let close: () -> Void
    @State private var before: CGFloat?

    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(club).font(.hubi(.headline))
            Text(name).font(.hubi(.title2).bold())
            if let qr = qrImage(url) {
                Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                    .frame(maxWidth: 420)
                    .accessibilityLabel(tr("QR-Code zur Prüfung"))
            }
            Button(tr("Schließen"), action: close)
                .buttonStyle(.hauptknopf)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.black)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .onAppear {
            before = screen?.brightness
            screen?.brightness = 1
        }
        .onDisappear {
            if let before { screen?.brightness = before }
        }
    }
}

/// Abschnitt mit Überschrift auf einer Karte.
struct IchAbschnitt<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Ohne Titel, wenn die Überschrift der Gruppe schon dasselbe sagt
            if !title.isEmpty { Text(title).font(.hubi(.headline)).accessibilityAddTraits(.isHeader) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        // Wie der Baustein `Karte`: helle Fläche mit feinem Rand
        .background(RoundedRectangle(cornerRadius: Design.radiusGross).fill(Color.hubiKarte))
        .overlay(RoundedRectangle(cornerRadius: Design.radiusGross).stroke(Color.hubiLinie, lineWidth: 1))
        .padding(.top, 8)
    }
}

/// Zeile, die zu einem eigenen Bildschirm führt (Versammlungen, Dokumente).
struct IchVerweis<Ziel: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let ziel: () -> Ziel

    var body: some View {
        NavigationLink {
            ziel()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.hubi(.headline)).foregroundStyle(Color.primary)
                    if !detail.isEmpty { Text(detail).font(.hubi(.footnote)).foregroundStyle(Color.secondary) }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
    }
}

/// Eigene Seite eines Bereichs unter „Ich“ (Meine Daten, Rechnungen), mit Neuladen.
struct IchSeite<Inhalt: View>: View {
    @EnvironmentObject private var model: AppModel
    let titel: String
    /// Zeigt Dateien (Rechnungen als PDF) selbst an
    var dateien = false
    @ViewBuilder var inhalt: () -> Inhalt

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { inhalt() }
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding()
        }
        .background(Color.hubiGrund)
        .navigationTitle(titel)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshIch() }
        .quickLookPreview(dateien ? $model.preview : .constant(nil))
    }
}

struct MeineDaten: View {
    let profile: Profile

    @ViewBuilder
    private func zeile(_ label: String, _ value: String) -> some View {
        if !value.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.hubi(.caption)).foregroundStyle(.secondary)
                Text(value)
            }
        }
    }

    var body: some View {
        IchAbschnitt(title: "") {
            Text(profile.name).font(.hubi(.body).weight(.semibold))
            zeile(tr("Mitgliedsnummer"), profile.clubNumber)
            zeile(tr("Mitgliedsart"), profile.memberType ?? "")
            if !profile.isOrganization {
                zeile(tr("Geburtsdatum"), Zeit.plainDate(profile.birthDate))
            }
            zeile(tr("Mitglied seit"), Zeit.plainDate(profile.entryDate))
            if let contact = profile.contact {
                zeile(tr("Anschrift"), contact.addressLines.joined(separator: "\n"))
                zeile(tr("E-Mail"), contact.email)
                zeile(tr("Telefon"), contact.phone)
            }
            Text(tr("Stimmt etwas nicht? Ändern kannst du deine Daten im Mitgliederbereich im Browser."))
                .font(.hubi(.footnote))
                .foregroundStyle(.secondary)
        }
    }
}

struct MeineRechnungen: View {
    @EnvironmentObject private var model: AppModel
    let list: MyInvoices
    /// Auf „Ich“ nur offene (IOS-17); alle auf der eigenen Seite
    var kurz = false
    /// Ohne eigene Überschrift, wenn die Seite schon „Rechnungen“ heißt
    var ueberschrift = true

    var body: some View {
        IchAbschnitt(title: ueberschrift ? tr("Rechnungen") : "") {
            if list.invoices.isEmpty && list.collective.isEmpty {
                Text(tr("Keine Rechnungen")).foregroundStyle(.secondary)
            }
            if let sum = list.openSum {
                Text(tr("Offen insgesamt: {betrag}", ["betrag": sum])).font(.hubi(.body).weight(.semibold))
            }
            if let notice = model.payNotice {
                MeldungText(notice, .hinweis).font(.hubi(.footnote))
            }
            if model.previewBusy {
                Laedt(text: tr("Datei wird geladen …")).font(.hubi(.footnote))
            } else if let message = model.error {
                MeldungText(message, .fehler).font(.hubi(.footnote))
            }
            ForEach(kurz ? list.preview : list.sorted) { invoice in
                VStack(alignment: .leading, spacing: 2) {
                    Text(invoice.subject.isEmpty ? invoice.number : invoice.subject)
                    Text(invoice.headline).font(.hubi(.footnote)).foregroundStyle(.secondary)
                    HStack {
                        // Überfällig, offen, bezahlt auch ohne Farbe unterscheidbar (IOS-12)
                        ZustandText(invoice.stateText, invoice.overdue ? .fehler : invoice.open ? .warnung : .gut)
                            .font(.hubi(.footnote).weight(invoice.open ? .semibold : .regular))
                        Spacer(minLength: 8)
                        Text(Geld.format(invoice.total)).font(.hubi(.footnote))
                    }
                    KnopfReihe(spacing: 12) {
                        Button(tr("PDF ansehen")) { Task { await model.openInvoice(invoice) } }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(tr("PDF ansehen: {title}", ["title": invoice.subject.isEmpty ? invoice.number : invoice.subject]))
                        if invoice.hasCancellationPdf {
                            Button(tr("Stornorechnung")) { Task { await model.openInvoice(invoice, cancellation: true) } }
                                .buttonStyle(.borderless)
                        }
                    }
                    // Standardgröße: verkleinerte Knöpfe lagen unter 44 pt (IOS-15)
                    .disabled(model.previewBusy)
                    if invoice.open { OnlineBezahlen(invoice: invoice) }
                }
                .padding(.vertical, 4)
            }
            if !list.collective.isEmpty {
                Text(tr("Über eine Sammelrechnung")).font(.hubi(.subheadline).weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(tr("Diese Beiträge zahlt deine Einheit gesammelt; die Rechnung bekommt sie."))
                    .font(.hubi(.footnote)).foregroundStyle(.secondary)
                ForEach(list.collective) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.title)
                        Text(line.line).font(.hubi(.footnote)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if kurz, list.invoices.count > list.preview.count {
                IchVerweis(title: tr("Alle Rechnungen"), detail: trn("1 Rechnung", "{n} Rechnungen", list.invoices.count)) {
                    AlleRechnungen()
                }
            } else if !list.invoices.isEmpty {
                Text(tr("Rechnungen öffnet die App nur online und speichert sie nicht."))
                    .font(.hubi(.footnote)).foregroundStyle(.secondary)
            }
        }
    }
}

/// „Jetzt online bezahlen“ bei offenen Rechnungen, wenn der Verein einen Anbieter eingerichtet hat.
/// Bezahlt wird im Browser auf der Seite des Anbieters; nach der Rückkehr fragt die App nach.
struct OnlineBezahlen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    let invoice: MyInvoice
    @State private var info: PayInfo?
    @State private var busy = false

    var body: some View {
        Group {
            if let info {
                VStack(alignment: .leading, spacing: 2) {
                    Button(tr("Jetzt online bezahlen")) {
                        busy = true
                        Task {
                            if let url = await model.startPayment(invoice) { openURL(url) }
                            busy = false
                        }
                    }
                    .buttonStyle(.hauptknopf)
                    .disabled(busy)
                    Text(info.hinweis).font(.hubi(.footnote)).foregroundStyle(.secondary)
                }
            }
        }
        .task(id: invoice.id) { info = await model.payInfo(invoice) }
    }
}

/// Alle Rechnungen auf einer eigenen Seite (IOS-17)
struct AlleRechnungen: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            if let invoices = model.invoices {
                MeineRechnungen(list: invoices)
                    .frame(maxWidth: 520, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding()
            }
        }
        .navigationTitle(tr("Rechnungen"))
        .quickLookPreview($model.preview)
    }
}
