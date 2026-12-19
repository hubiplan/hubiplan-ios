# HUBIplan-App für iPhone und iPad

**Die iOS-App zu [HUBIplan](https://github.com/hubiplan/hubiplan), der freien Vereinsverwaltung.**

Die App ist im Aufbau. Sie soll dasselbe können wie die
[Android-App](https://github.com/hubiplan/hubiplan-android): Termine mit Zu- und Absage,
Mitteilungen, Mitgliedsausweis, „Ich“ und die wichtigsten Verwaltungsaufgaben. Sie spricht nur
mit der HUBIplan-Instanz des eigenen Vereins, nie mit einem fremden Dienst.

> **English:** The iOS companion app for [HUBIplan](https://github.com/hubiplan/hubiplan),
> free membership management for clubs. Work in progress. It talks only to the member's own
> HUBIplan instance. The developer documentation is in German. Issues and security reports in
> English are welcome.

## Stand

| Stufe | Inhalt | Stand |
|---|---|---|
| I1 | Kern `HubiplanKern`: Schnittstelle, Verbinden, Formate, Push-Entschlüsselung | fertig |
| I2 | Oberfläche: Verbinden (QR-Code, E-Mail und Passwort, Passkey, Browser mit Prüfwert), Prüfung von Instanz und Mindestversion vor dem Verbinden, Termine mit Detail, Vielleicht, Begleitung und Bemerkung, Kennzeichen „nur Vorstand“, Videoraum (Nextcloud Talk) am Termin, Termin aus einer Kalenderdatei (`.ics`) vorausgefüllt anlegen, Anmeldung mit Teilnahmegebühr (Tarif, Zusatzleistungen und -fragen, Warteliste, Abmelden mit Gebührenvorschau, Ersatzperson) und Eintrittskarte mit QR-Code, Mitteilungen, mehrere Konten und Zugänge, Geräteschlüssel in der Secure Enclave, „Mein Konto“ mit Hilfe der Instanz, „Über die App“ mit Lizenzen und „Konto und Daten löschen“ | fertig |
| I3 | Push über Apple (APNs) als verschlüsseltes Wecksignal | in Arbeit (Kern: Anmelden und Entschlüsseln; App-Teil braucht das Apple-Entwicklerkonto) |
| I4 | „Ich“: Ausweis, Daten, Rechnungen, Versammlungen, Umfragen, Auslagen, Dokumente, Foto | weitgehend fertig (Ausweis mit QR-Code, auch ohne Netz, und als Wallet-Pass; eigene Daten, Rechnungen als PDF, Lastschriftmandat; Versammlungen mit Anträgen und Protokollen, live per QR-Code anmelden, online teilnehmen und abstimmen; Umfragen beantworten mit Ergebnis; Wettbewerbe mit Ergebnissen und Ranglisten; Auslagen mit Belegfoto melden; Pinnwand lesen und mit Fotos schreiben; Sammelbestellungen mit Größen bis zur Frist; Beitragsnachweise einreichen; Training mit Einchecken per QR-Code, Anwesenheit, Schießbuch nach § 14 WaffG und Trainings leiten; Belegung anfragen, Kündigung, Meldungen, Abwesenheiten; Mitarbeiter für Ansprechpartner einer Firma; Dokumente) |
| I5 | Kalender, Aufgaben, Helferdienste, Noten | in Arbeit (Gerätekalender, Aufgaben, Helferdienste, Noten mit Notenmappen, Suche und Notenpult, das live der Vorgabe der Leitung folgt; Noten verschlüsselt auf dem Gerät für die Nutzung ohne Netz, Nachtmodus; noch ohne Hörbeispiele) |
| I6 | Verwaltung | in Arbeit (Freischalten mit Passwort und Zwei-Faktor-Code oder Passkey, Vorstandsschlüssel im Schlüsselbund hinter Face ID, Touch ID oder Gerätecode, offene Punkte, Bereiche in der Reihenfolge des Hauptmenüs, Kurzmitteilung an die Mitglieder einer Einheit, Mitglieder zum Nachschlagen, Änderungsmeldungen und Fotos entscheiden mit „Rückgängig“, Ausweis prüfen, Stammdaten und Kontakt ändern, Geburtstage und Jubiläen, Termine mit Absagen, Rückmeldungen und „Neuer Termin“, Einlass mit Kamera, von Hand und Abendkasse, Kassenbuch mit Belegfoto und Quittung mit Unterschrift, Rechnungen mit „Bar kassiert“ und Quittung, Aufgaben verteilen, Geschäftspartner, Qualifikationen und Fristenkalender zum Nachschlagen, Wettbewerbe mit Standmodus, Mitgliedsart und Untereinheit wechseln, Austritt und Wiedereintritt mit Vorschau der Folgen, Ehrungen, Zusatzfelder, Bankverbindung, Aufnahme neuer Mitglieder mit Dublettenprüfung, Mitgliedsanträge prüfen, zustimmen, aufnehmen oder ablehnen, Belegungsanfragen freigeben, Versammlung leiten mit Anwesenheit, Einlass per Ausweis, QR-Code zur Anmeldung per App und Abstimmungen, Buchungen und unterschriebene Quittungen ohne Netz als verschlüsselter Entwurf, der bei Abmeldung durch den Server in eine Quarantäne geht statt verloren) |
| I7 | TestFlight und App Store | offen |

## Technik

- Swift und SwiftUI, ab iOS 17, für iPhone und iPad, Deutsch und Englisch.
- **`HubiplanKern`** (Swift-Paket in diesem Repo) enthält alles ohne Oberfläche: die
  Schnittstelle zu HUBIplan (`/api/app/v1/`, beschrieben in
  [docs/app.md](https://github.com/hubiplan/hubiplan/blob/main/docs/app.md)), das Verbinden per
  QR-Code, die unterschriebenen Formate und das Entschlüsseln von Web-Push (RFC 8291). Der Kern
  baut auch unter Linux; dort ersetzt [swift-crypto](https://github.com/apple/swift-crypto)
  (Apache-2.0) das CryptoKit von Apple.
- Formate und Verhalten folgen der Android-App; gleiche Fälle haben gleiche Tests.
- **Gestaltung „Frisch mobil“:** Werte (`Sources/HubiplanKern/Gestaltung/werte.json`) und
  Symbolsatz (`symbole.json`, Raster 24, Strich 1,75) sind dieselben Dateien wie in der
  Android-App; `GestaltungTests` hält ihre Prüfsummen fest und vergleicht die Werte im Code
  (`Design`, `Symbolsatz`). Wer einen Wert oder ein Symbol ändert, ändert die Datei in beiden
  Apps. Die Schrift Inter (SIL Open Font License 1.1, `App/HUBIplan/Schrift/`) liegt bei;
  `Font.hubi(.body)` liefert sie in den Stufen des Systems. Seiten setzen sich aus den
  Bausteinen in `App/HUBIplan/Bausteine.swift` zusammen (`Karte`, `Abschnittstitel`, `Zeile`,
  `Zaehler`, `Leerzustand`, `Platzhalter`, `SymbolBild`).
- **Reiter wie in der Android-App, für alle gleich:** Start, Termine, Neues, Verein (Mitmachen,
  Noten, Aufgaben, Versammlungen, Dokumente) und Ich (Ausweis, Verwaltung, Geld, Meine Daten);
  Regeln in `Vereinsreiter`, dieselben Fälle wie Android `VereinsreiterTest`. „Verwaltung“ unter
  „Ich“ wechselt in den Arbeitsbereich Verwaltung mit eigener Leiste („Zu tun“, Bereiche der
  Rechte, „Mitglied“ zurück; `VerwaltungReiter.modus`).
- **Konten ohne Mitgliederbereich** (Rolle ohne eigene Mitgliedschaft, Einheit nur mit
  Kassenbuch): Die Leiste zeigt die Verwaltung, nämlich Start, bis zu drei Reiter aus den Rechten
  und Ich (`VerwaltungReiter`, gleiche Regel wie in der Android-App). Braucht am Server die
  Funktion `app-nur-verwaltung`.
- **iPad:** Termine, Neues (Mitteilungen), Aufgaben und Noten zeigen Liste und Detail
  nebeneinander, auch im Hochformat (`ListeDetail` in `Bausteine.swift`, Regel in
  `Zweispaltig`), wie `ListDetail` der Android-App; auf dem iPhone bleibt es beim Nacheinander.
  Termin, Mitteilung, Pinnwand, Umfragen und Konto stehen auf breiten Bildschirmen mittig in
  einer Lesebreite (`lesebreite()`, wie `Lesebreite` in Android).
- **Einführung:** „Start“ zeigt nach dem Umbau einmal die Karte „So findest du dich zurecht“
  (`Einfuehrung.zeigt`; der Stand steht in den Einstellungen des Geräts, eine höhere Zahl zeigt
  sie allen noch einmal).
- **Suche auf „Start“:** „In der App suchen“ findet ab zwei Zeichen Bereiche (auch über
  Stichworte wie „Protokoll“), Termine und Mitteilungen auf dem Gerät, höchstens fünf je Gruppe
  (`AppSuche`, wie Android `AppSuche.kt`).
- **Details als Blatt:** Termin und Mitteilung öffnen auf dem iPhone als Blatt mit Rastpunkten
  über der Liste (`ListeDetail(blatt: true)`, `Zweispaltig.alsBlatt`); auf dem iPad bleibt die
  Liste links stehen.
- **Widgets:** „Nächster Termin“ (mittel) mit „Zusagen“ und „Absagen“ und „Ausweis“ (klein, ohne
  Name und Nummer). Die App legt einen kleinen Stand in der App-Gruppe `group.de.hubiplan.app` ab
  (`WidgetSpeicher`, `WidgetRegeln`, wie Android `WidgetStand.kt`); das Widget blättert beim Ende
  eines Termins und beim Ablauf der Frist selbst weiter. Ein Knopf im Widget öffnet die App
  (`WidgetLink`), die vor dem Senden nachfragt. Zum Veröffentlichen braucht das Apple-Konto die
  App-Gruppe und die Bundle-ID `de.hubiplan.app.widgets`.
- **„Neues“** fasst Mitteilungen, Pinnwand und Umfragen zusammen (`Neues.teile`); **„Ich“** zeigt
  den Ausweis und „Mein Bereich“ in vier Gruppen: Geld, Mitmachen, Verein, Meine Daten
  (`IchGruppe.gruppen`). Unter „Mein Konto › Einstellungen“ lässt sich die Darstellung wählen: wie
  das Gerät, hell oder dunkel. „Große Ansicht“ stellt „Dynamischer Text“ eine Stufe über das Gerät
  (höchstens xxxLarge) und Zeilen auf mindestens 56 Punkte (`GrosseAnsicht`, wie Android).
- **Verwaltung als Arbeitsplatz** (`VerwaltungStart.swift`): oben „Ausweis prüfen“ und „Neu“
  (Quittung, Buchung, Termin, Aufgabe je nach Rechten), darunter „Zu erledigen“ mit Zähler, die
  Kacheln und die Bereiche in denselben Gruppen und derselben Reihenfolge wie die
  Hauptmenüpunkte der Einheit im Browser (auch bei frei angeordnetem Menü); die Suche schränkt
  ein. Stammdaten gehen mit ihrer Fassung an den Server: Hat jemand anderes inzwischen geändert,
  lehnt er ab, statt zu überschreiben.
- **Kassenmodus am Fest** (`Kassenmodus`, wie Android): In „Quittung“ und „Einlass“ schaltet
  „Kassenmodus“ ein Vollbild ein, ohne Reiterleiste und Zurück, der Bildschirm bleibt an. Nach
  „Fertig“ beginnt gleich die nächste Quittung; „Kassenmodus beenden“ beendet ihn mit einem Tipp.
  Die Sperre nach 5 Minuten Pause bleibt und beendet auch den Kassenmodus.
- **Formulare schützen angefangene Eingaben:** Eingabeblätter mit `eingabeschutz` („Abbrechen“ fragt
  nach, Herunterwischen ruht), Formulare auf einer Seite melden mit `entwurf`, und die Seite fragt
  bei „Zurück“ nach (`zurueckSchutz`); `FormulareTests` prüft, dass keines fehlt.
- **„Für dich zu tun“ auf „Start“** kommt aus `portal/<Zugang>/start/` (`Start.swift`); ältere
  HUBIplan-Stände ohne diesen Abruf zeigen, was die App aus der Terminliste weiß. Die Terminliste
  ist nach Monaten gegliedert und lässt sich auf Termine ohne Rückmeldung einschränken.

## Bauen und testen

Voraussetzungen: Swift-Werkzeug ab 5.9 (Linux, WSL oder macOS; auch im offiziellen Docker-Abbild `swift`) und `testplatz` aus
[hubiplan](https://github.com/hubiplan/hubiplan/blob/main/docs/testserver.md).

```bash
scripts/test.sh
```

`AntwortenTests` liest echte Antworten des Servers mit den Typen des Kerns: HUBIplan zeichnet für
den Demoverein auf, was die Apps im Mitgliederbereich und in der Verwaltung (Verein und
Untereinheit) abrufen. Die Kopien liegen unter
`Tests/HubiplanKernTests/Schnittstelle/`; ändert der Server eine dieser Antworten, zieht
`scripts/schnittstelle.sh` sie aus einem lokalen Klon von `hubiplan` nach.

Die Oberfläche (`App/`) lässt sich nur unter macOS mit Xcode bauen. Das Xcode-Projekt wird mit
[XcodeGen](https://github.com/yonaskolb/XcodeGen) erzeugt und nicht eingecheckt:

```bash
xcodegen generate --spec App/project.yml
open App/HUBIplan.xcodeproj
```

Ohne Mac baut der Lauf „iOS bauen“ auf GitHub Actions die App für den Simulator. Er startet
nur von Hand (`workflow_dispatch`); automatische Auslöser gibt es nicht.

## Mitwirken

Fehlermeldungen, Ideen und Pull Requests sind willkommen: [CONTRIBUTING.md](CONTRIBUTING.md).
Bitte nur erfundene Daten in Code, Tests und Bildschirmfotos, und keine Analyse-, Werbe- oder
anderen Fremddienste.

## Sicherheit

Sicherheitslücken bitte **nicht** als öffentliches Issue melden, sondern vertraulich über
[GitHub](https://github.com/hubiplan/hubiplan-ios/security/advisories/new). Einzelheiten:
[SECURITY.md](SECURITY.md).

## Lizenz

Copyright © 2026 Ralf Philipsen (Philipsen EDV)

Die HUBIplan-App ist freie Software: Sie dürfen sie unter den Bedingungen der **GNU Affero
General Public License**, wie von der Free Software Foundation veröffentlicht, weitergeben
und/oder ändern, entweder gemäß Version 3 der Lizenz oder (nach Ihrer Wahl) jeder späteren
Version (`AGPL-3.0-or-later`), wie HUBIplan selbst.

Die App wird in der Hoffnung verbreitet, dass sie nützlich ist, aber **ohne jede
Gewährleistung**, sogar ohne die implizite Gewährleistung der Marktreife oder der Eignung
für einen bestimmten Zweck. Einzelheiten stehen in der Lizenz. Den vollständigen
Lizenztext (englisch, maßgeblich) enthält die Datei [LICENSE](LICENSE).

Einzige Abhängigkeit ist [swift-crypto](https://github.com/apple/swift-crypto) (Apache-2.0),
und nur unter Linux.

### Haftung und Verantwortung

Die App wird unentgeltlich und nicht kommerziell bereitgestellt. Sie verbindet sich nur mit der
HUBIplan-Instanz eines Vereins; der Herausgeber betreibt keinen Server, über den Vereinsdaten
laufen, und hat keinen Zugriff darauf. Für die Instanz und ihre Daten sind ihr Betreiber und der
jeweilige Verein verantwortlich. Der Herausgeber haftet nur, soweit das Gesetz es zwingend
vorschreibt, etwa bei Vorsatz und grober Fahrlässigkeit oder nach dem Produkthaftungsgesetz.
Für die Nutzung gelten die [Nutzungsbedingungen](https://hubiplan.de/nutzungsbedingungen/).
Das ist keine Rechtsberatung.

> **English:** The app is provided free of charge and non-commercially. It only connects to a
> club's HUBIplan instance; the publisher runs no server for club data and has no access to it.
> The instance's operator and the club are responsible for it. The publisher is liable only
> where the law makes it mandatory.
