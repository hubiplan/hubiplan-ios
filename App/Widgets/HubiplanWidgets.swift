import HubiplanKern
import SwiftUI
import WidgetKit

/*
 * Widgets auf dem Home-Bildschirm (V7), wie in der Android-App: „Nächster Termin“ mit Zusagen und
 * Absagen und „Ausweis“. Sie lesen nur den kleinen Stand, den die App in der App-Gruppe ablegt
 * (WidgetSpeicher im Kern), und senden selbst nichts: Jeder Tipp öffnet die App, die vor einer
 * Zu- oder Absage nachfragt. Der Ausweis zeigt weder Namen noch Nummer.
 */

@main
struct HubiplanWidgets: WidgetBundle {
    var body: some Widget {
        TerminWidget()
        AusweisWidget()
    }
}

private var ablage: UserDefaults { UserDefaults(suiteName: WidgetLink.gruppe) ?? .standard }

struct StandEintrag: TimelineEntry {
    let date: Date
    let stand: WidgetStand
}

/// Eine Zeitleiste aus dem Stand: Das Widget blättert beim Ende eines Termins und beim Ablauf
/// einer Frist selbst weiter (WidgetRegeln.wechsel); neue Termine bringt die App.
struct StandQuelle: TimelineProvider {
    func placeholder(in context: Context) -> StandEintrag { StandEintrag(date: Date(), stand: WidgetStand()) }

    func getSnapshot(in context: Context, completion: @escaping (StandEintrag) -> Void) {
        completion(StandEintrag(date: Date(), stand: WidgetSpeicher.lesen(ablage)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StandEintrag>) -> Void) {
        let jetzt = Date()
        let stand = WidgetSpeicher.lesen(ablage)
        let zeiten = [jetzt] + WidgetRegeln.wechsel(stand, jetzt: jetzt)
        completion(Timeline(entries: zeiten.map { StandEintrag(date: $0, stand: stand) }, policy: .never))
    }
}

struct TerminWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "naechsterTermin", provider: StandQuelle()) { eintrag in
            TerminAnsicht(eintrag: eintrag)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(tr("Nächster Termin"))
        .description(tr("Dein nächster Termin mit Zusagen und Absagen"))
        .supportedFamilies([.systemMedium])
    }
}

struct TerminAnsicht: View {
    let eintrag: StandEintrag

    private var termin: WidgetTermin? { WidgetRegeln.aktuell(eintrag.stand, jetzt: eintrag.date) }

    private func antwortText(_ antwort: String?) -> String? {
        switch antwort {
        case "yes": return tr("Zugesagt")
        case "no": return tr("Abgesagt")
        case "maybe": return tr("Vielleicht")
        default: return nil
        }
    }

    private func wann(_ t: WidgetTermin) -> String {
        guard let beginn = Zeit.parse(t.beginn) else { return t.beginn }
        let tag = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Texte.locale)
        if t.ganztags {
            // Ganztägig: Kalendertag der Verwaltung, in jeder Zeitzone derselbe
            var kalender = Calendar(identifier: .gregorian)
            kalender.timeZone = Zeit.kalenderZone
            let teile = kalender.dateComponents([.year, .month, .day], from: beginn)
            let datum = Calendar.current.date(from: teile) ?? beginn
            return datum.formatted(tag) + " · " + tr("Ganztägig")
        }
        return beginn.formatted(tag) + " · " + beginn.formatted(.dateTime.hour().minute().locale(Texte.locale))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(([tr("Nächster Termin")] + [antwortText(termin?.antwort)].compactMap { $0 }).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let t = termin {
                Text(t.titel).font(.headline).lineLimit(2)
                Text(wann(t)).font(.subheadline)
                if !t.ort.isEmpty {
                    Text(t.ort).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if WidgetRegeln.antworten(t, jetzt: eintrag.date) {
                    HStack {
                        Link(destination: WidgetLink.termin(konto: t.konto, key: t.key, antwort: "yes").url) {
                            Text(tr("Zusagen")).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(.white)
                        }
                        Link(destination: WidgetLink.termin(konto: t.konto, key: t.key, antwort: "no").url) {
                            Text(tr("Absagen")).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(.fill.secondary, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            } else {
                Text(tr("Keine anstehenden Termine.")).font(.headline)
                if !eintrag.stand.verein.isEmpty {
                    Text(eintrag.stand.verein).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(termin.map { WidgetLink.termin(konto: $0.konto, key: $0.key, antwort: nil).url })
    }
}

struct AusweisWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ausweis", provider: StandQuelle()) { eintrag in
            AusweisAnsicht(verein: eintrag.stand.verein)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(tr("Ausweis"))
        .description(tr("Öffnet deinen Mitgliedsausweis"))
        .supportedFamilies([.systemSmall])
    }
}

/// Nur „Ausweis zeigen“ und der Verein: Name und Nummer stehen erst in der App.
struct AusweisAnsicht: View {
    let verein: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "person.text.rectangle").font(.title2).foregroundStyle(Color.accentColor)
            Spacer(minLength: 0)
            Text(tr("Ausweis zeigen")).font(.headline)
            if !verein.isEmpty {
                Text(verein).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(WidgetLink.ausweis.url)
    }
}
