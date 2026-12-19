import HubiplanKern
import SwiftUI

@main
struct HubiplanApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage(DarstellungWahl.schluessel) private var darstellung = ""

    init() {
        // Früh zuständig sein: Zusage/Absage aus einer Mitteilung kann die App erst starten
        Hinweise.shared.start()
        Schrift.anwenden()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                // Grund und Flächen in Tönen der Vereinsfarbe (moderner Look)
                let _ = Flaechenton.setzen(model.vereinsTheme?.primary)
                if model.account == nil {
                    VerbindenView()
                } else {
                    HauptView()
                }
            }
            // Schrift der Gestaltung „Frisch mobil“ auch dort, wo keine Stufe gesetzt ist
            .font(.hubi(.body))
            // Vereinsfarbe statt Apple-Blau für Knöpfe, Links und Hervorhebungen
            .tint(Color.verein(model.vereinsTheme))
            .environment(\.knopfSchrift, Color.vereinKnopfSchrift(model.vereinsTheme))
            // Eigene Wahl unter „Mein Konto“; nil folgt dem Gerät
            .preferredColorScheme(darstellung == Darstellung.hell ? .light : darstellung == Darstellung.dunkel ? .dark : nil)
            // „Große Ansicht“ (V8): eine Stufe größer als das Gerät, Zeilen mindestens 56 Punkte
            .modifier(GrosseAnsichtAnwenden())
            .environmentObject(model)
            .task { Hinweise.shared.attach(model) }
            .onOpenURL { url in
                if url.isFileURL {
                    model.open(calendarFile: url)
                } else {
                    model.offer(link: url.absoluteString)
                }
            }
            // Nicht vorn: Inhalt verdecken, auch vor der Anmeldung und über allen Blättern
            .onChange(of: phase) { _, now in
                SichtschutzFenster.shared.aktualisieren(aktiv: now == .active, verwaltung: model.adminOpen || model.standOffen)
            }
        }
    }
}
