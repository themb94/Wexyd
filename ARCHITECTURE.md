# Wexyd – Architektur

Wexyd überwacht Webseiten auf relevante Änderungen (v. a. „wieder verfügbar“)
und meldet sie per nativer Notification. Aktuell nur macOS; Windows/Linux sind
fest eingeplant, deshalb ist die Trennung Core/Shell das zentrale
Architekturprinzip.

## 1. Core/Shell-Trennung

### Entscheidung: separates Swift Package, nicht nur Ordnertrennung

```
Wexyd/
├── WexydCore/            ← Swift Package, plattformunabhängig
│   ├── Package.swift
│   ├── Sources/WexydCore/
│   │   ├── Models/       Watch, DetectionRule, WatchStatus, Events
│   │   ├── Persistence/  JSONDocumentStore (versionierte JSON-Dateien)
│   │   ├── Fetching/     Fetcher-Protokoll + URLSessionFetcher
│   │   ├── Detection/    ChangeDetector-Protokoll + RawHashDetector
│   │   └── Engine/       WexydEngine (Scheduling + Orchestrierung)
│   └── Tests/WexydCoreTests/
├── WexydApp/             ← macOS-Shell (SwiftUI/AppKit), bewusst dünn
├── Config/               ← Entitlements
├── Wexyd.xcodeproj       ← App-Target, bindet WexydCore als lokales Package ein
└── .github/workflows/core-linux.yml  ← CI: Core baut & testet auf Linux
```

**Warum ein Package statt Ordnern:** Ein Ordner ist eine Konvention, ein
Package ist eine erzwungene Grenze. Das App-Target kann `WexydCore`
importieren, aber `WexydCore` kann physisch nichts aus der App importieren —
der Compiler verhindert Schichtverletzungen, die bei reiner Ordnertrennung
schleichend passieren. Zusätzlich ist das Package eigenständig baubar und
testbar (`swift test --package-path WexydCore`), ganz ohne Xcode und ohne
macOS.

**Die Grenze wird von CI bewacht:** Der Workflow `core-linux.yml` baut und
testet den Core in einem `swift:6.1`-Linux-Container bei jedem Push. Importiert
jemand versehentlich AppKit/SwiftUI/UserNotifications in den Core, wird der
Job rot. Das ist der eigentliche Mechanismus, der „plattformunabhängig“ von
einer Absichtserklärung in eine geprüfte Eigenschaft verwandelt.

**Regeln für den Core:**
- Nur `Foundation` (+ `FoundationNetworking` auf Linux). Keine Apple-only-
  Frameworks, keine Pfad-Annahmen (das Storage-Verzeichnis wird von der Shell
  injiziert), keine UI-Begriffe im Vokabular.
- Die Schnittstelle zur Shell ist schmal und explizit:
  - **rein:** `EngineConfiguration` (Storage-Pfad, Intervall, Bootstrap-Watches)
    und Methodenaufrufe (`start`, `checkAllNow`, `addWatch`, …)
  - **raus:** ein `AsyncStream<WexydEvent>` (Check gestartet/fertig, Änderung
    erkannt, Watch-Liste geändert)

### Was bedeutet das für Sprache/Framework bei der Portierung?

Drei realistische Optionen wurden abgewogen:

1. **Swift-Core (gewählt).** Swift läuft offiziell auf Linux und Windows.
   Der Core kann also im besten Fall 1:1 mitgenommen werden, während die
   Shell nativ neu entsteht (z. B. C#/WinUI unter Windows, GTK/Qt unter
   Linux — Anbindung dann via kleiner Swift-Executable/IPC oder C-ABI).
   Kein Reibungsverlust heute: eine Sprache, ein Toolchain, Xcode-nativ.
2. **Rust-Core mit C-FFI.** Maximal portabel und leicht in jede UI-Sprache
   einzubinden — aber ab Tag 1 zwei Sprachen, Bridging-Code und ein
   komplizierteres Build-Setup für ein Projekt, das erstmal nur auf macOS
   leben soll. Zu viel Vorleistung für einen unsicheren Zukunftsgewinn.
3. **Electron/Tauri o. ä.** Vom Anforderungsprofil ausgeschlossen (native App).

Wichtig: Selbst im Worst Case (der Core wird für Windows doch neu
geschrieben) ist die Investition nicht verloren. Die Protokolle (`Fetcher`,
`ChangeDetector`), das Watch-Datenmodell, das JSON-Persistenzformat und der
Event-Katalog sind dann die Spezifikation der Portierung — und die
Core-Tests sind die übertragbare Testsuite dafür. Deshalb liegt so viel
Semantik wie möglich in diesen Typen und so wenig wie möglich in der Shell.

## 2. Zielplattform: macOS 14 (Sonoma), Apple Silicon

- **Warum 14 und nicht 13:** Alles Benötigte gibt es ab 13 (`SMAppService`,
  `MenuBarExtra`), aber macOS 14 bringt die ausgereifteren SwiftUI-APIs
  (u. a. `Settings`-Szenen und Menü-Verhalten), und es gibt keinen Apple-
  Silicon-Mac, der bei 13 enden würde — jeder M1 kann macOS 14/15/26.
  Die Mindestversion kostet also keine einzige Zielmaschine.
- **Warum nicht höher:** Nichts im aktuellen Funktionsumfang braucht 15+.
  Anheben ist jederzeit trivial, absenken nicht.
- Build-Settings: `MACOSX_DEPLOYMENT_TARGET = 14.0`, nur Apple Silicon
  relevant (Xcode baut standardmäßig arm64; ein Intel-Slice wird schlicht
  nicht benötigt).

## 3. Framework-Entscheidungen (Shell)

| Aufgabe | API | Begründung |
|---|---|---|
| Menüleisten-App | SwiftUI `MenuBarExtra` (`.menu`-Style) | Moderner Ersatz für handverdrahtetes `NSStatusItem`; deklarativ, minimaler Code. Sollte das Menü später komplexer werden (eigene Views, Popover), ist `.window`-Style oder ein Wechsel auf `NSStatusItem` lokal in der Shell möglich, ohne den Core zu berühren. |
| Kein Dock-Icon | `LSUIElement = YES` (via `INFOPLIST_KEY_LSUIElement`) | Standardweg für Agent-Apps; kein `Info.plist`-File nötig, Xcode generiert es. |
| Autostart | `SMAppService.mainApp` | Die moderne API (macOS 13+): registriert die App selbst als Login-Item, sichtbar und widerrufbar in Systemeinstellungen → Anmeldeobjekte. Kein LaunchAgent-Plist, kein Helper-Target, kein Script. |
| Notifications | `UserNotifications` (`UNUserNotificationCenter`) | Die einzige nicht-deprecatete Notification-API. Klick auf die Banner-Notification öffnet die überwachte URL (`userInfo` + Delegate). |
| Sandbox | App Sandbox + `network.client` | Nichts an der App braucht mehr Rechte; sauber für eine evtl. spätere Distribution. |

## 4. Framework-Entscheidungen (Core)

### Scheduling
Pro Watch eine eigene `Task`-Schleife (`check → Task.sleep(interval) → check`)
innerhalb des `WexydEngine`-Actors. Bewusst **kein** `Timer`/RunLoop (Apple-
lastig, braucht einen laufenden RunLoop) und kein `BGTaskScheduler` (iOS-
Konzept). Da die App als Login-Item dauerhaft läuft, ist In-Process-Scheduling
mit strukturierter Concurrency die einfachste portable Lösung — `Task.sleep`
funktioniert auf Linux identisch. Der Actor serialisiert alle Zustandszugriffe
(Watch-Liste, Snapshots) ohne Locks.

### Networking
`Fetcher`-Protokoll mit `URLSessionFetcher` als Standardimplementierung.
URLSession existiert auf Linux (swift-corelibs-foundation); weil die
async-Convenience-APIs dort lückenhaft sind, wrappt der Fetcher
`dataTask` selbst in eine Continuation. Ephemere Session ohne Cache
(`reloadIgnoringLocalCacheData`), damit Vergleiche immer gegen den echten
Serverstand laufen. Das Protokoll ist gleichzeitig die Test-Naht
(Stub-Fetcher in den Engine-Tests).

### Change-Detection: als Pipeline ausgelegt
Das Protokoll ist der Punkt, an dem die „smarte“ Erkennung später andockt:

```
Abruf ──▶ Extraktion („was ist der Inhalt?“) ──▶ Fingerprint ──▶ Vergleich ──▶ CheckOutcome
```

- **Baseline:** `RawHashDetector` — FNV-1a-Hash des rohen Bodys,
  jede Abweichung gilt als Änderung. HTTP-Fehlerstatus (4xx/5xx) wird als
  `failed` gewertet, nicht als Änderung — sonst löst jeder Serverausfall
  (und jede Rückkehr danach) eine falsche Benachrichtigung aus; verglichen
  wird immer gegen den letzten *guten* Stand.
- **Manuelle Kontrolle (umgesetzt):** `RuleBasedDetector` wertet `Watch.rule`
  aus. Für `.keywordDisappears`/`.keywordAppears` reduziert
  `HTMLTextExtractor` das HTML auf sichtbaren Text (Scripts/Styles/Head/
  Kommentare raus, Tags strippen, Entities dekodieren, Whitespace
  normalisieren) und der Fingerprint kodiert nur die *Präsenz* des Keywords.
  Alarm gibt es ausschließlich beim Wechsel in die abonnierte Richtung
  („ausverkauft“ verschwindet bzw. „verfügbar“ erscheint) — der Rückweg
  aktualisiert still die Baseline, damit der nächste Umschwung wieder
  meldet. Nach einem Regel- oder URL-Wechsel setzt die Engine den Snapshot
  zurück; zusätzlich behandelt der Detektor fremde Fingerprints defensiv
  als neue Baseline statt als Änderung.
- **Automatische Erkennung (umgesetzt):** `SmartContentDetector` — der
  Standard für neue Watches. `HTMLTextExtractor.visibleBlocks` zerlegt die
  Seite an Block-Level-Tags in sichtbare Textblöcke; `NoiseFilter` maskiert
  je Block das Rauschen (ISO-Zeitstempel, Datum, Uhrzeit, Prozente, Zähler/
  Zahlen, session-artige IDs) durch typisierte Platzhalter und verwirft
  Blöcke, die danach nur noch aus Platzhaltern/Satzzeichen bestehen. Der
  Fingerprint ist ein FNV über die **sortierte, deduplizierte Menge** der
  Block-Hashes — dadurch ist der Vergleich unempfindlich gegen bloße
  Umsortierung, und Alarm gibt es nur, wenn ein bedeutungstragender Block
  hinzukommt oder wegfällt (genau der „ausverkauft → verfügbar"-Fall).
  Bewusste Grenze für den ersten Wurf: Zahlen gelten als Rauschen, ein reiner
  Stückzahl-Wechsel (3 → 5 verfügbar) löst also nicht aus — dafür ist die
  Keyword-Regel gedacht.
- **CSS-Selektor (umgesetzt):** `CSSSelectorDetector` parst die Seite mit
  SwiftSoup, wählt die zum Selektor passenden Elemente und fingerprintet nur
  deren Textinhalt. Bewusst **ohne** Rauschfilter — wer einen Selektor angibt,
  will i. d. R. genau diesen Bereich inkl. Zahlen überwacht wissen. Da der
  Fingerprint auch den leeren Extrakt abbildet, ist ein Element, das erscheint
  oder verschwindet (z. B. ein „In den Warenkorb"-Button), selbst schon ein
  Signal. Ein ungültiger Selektor wird als `failed` gemeldet, nicht als
  Änderung. SwiftSoup ist die erste (und bislang einzige) externe
  Core-Dependency — pures Swift, Linux-fähig, von der CI mitgebaut, sodass die
  Portierbarkeit erhalten bleibt.

Das Datenmodell ist dafür schon vorbereitet: `Watch.rule` ist ein Codable-Enum
mit Associated Values — neue Regeln erweitern das Enum, alte JSON-Dateien
bleiben lesbar. `CheckOutcome`/`ChangeDescription` trennt heute schon
„es gibt eine Änderung“ von „so beschreiben wir sie dem User“.

### Persistenz: versionierte JSON-Dateien, bewusst keine Datenbank
`JSONDocumentStore<T>`: ein Codable-Wert pro Datei, verpackt in
`{"schemaVersion": 1, "payload": …}`.

- `watches.json` — die Watch-Konfiguration (das, was der User anlegt, inkl.
  optionalem Snooze-Ende)
- `state.json` — Laufzeitzustand pro Watch (letzter Fingerprint + kurzer
  Text-Auszug für die Diff-Anzeige, Zeitstempel, letzter Fehler)
- `settings.json` — globale Laufzeit-Einstellungen (Standard-Intervall)

Neue Felder sind dank Codable-Optionals abwärtskompatibel: Eine `watches.json`
aus einer Version vor dem Snooze-Feld lädt weiterhin (Feld wird `nil`) — ein
Test deckt genau das ab.

Konfiguration und Zustand sind getrennt, weil sie unterschiedlich oft
geschrieben werden und ein korrupter Zustand nie die Konfiguration gefährden
soll. Schreiben ist atomar (`.atomic` = temp-Datei + Rename), damit ein
Absturz mitten im Schreiben keine halbe Datei hinterlässt — das ist die
geforderte Neustart-Sicherheit. Der `schemaVersion`-Umschlag ist die
Miniatur-Migrationsstrategie: neue Felder sind dank Codable-Optionals ohnehin
kompatibel, echte Formatbrüche erhöhen die Version, und ältere App-Versionen
lehnen neuere Dateien sauber ab statt sie zu zerstören. Die Snapshots sind
klein (Hash statt Roh-HTML), die Dateien bleiben menschenlesbar und trivial
zu debuggen. Ablageort (von der Shell injiziert):
`~/Library/Application Support/Wexyd/`.

## 4b. Lokalisierung (Deutsch/Englisch)

Konsequenz aus der Core/Shell-Trennung: **Der Core ist sprachneutral.** Statt
fertige deutsche Sätze zu bauen, liefert er einen strukturierten `ChangeReason`
(„Keyword erschienen", „Bereich geändert" …). Erst die Shell übersetzt das in
die gewählte Anzeigesprache. Englisch ist die Basissprache — `ChangeReason`
hat einen `englishSummary` als Fallback für Nicht-macOS-Consumer.

In der Shell übernimmt ein `LocalizationManager` die Übersetzung. Bewusst als
**reine Swift-Tabellen** (kein `.lproj`/String-Catalog): Das umgeht jede
Ressourcen-/Projektverdrahtung, ist ohne Xcode-Build reviewbar, schaltet zur
Laufzeit **sofort** um (die Tabellen hängen an einem `@Published`-Wert) und ist
mit einem weiteren Dictionary trivial um eine Sprache erweiterbar.

Sprachwahl:
- **System (Standard):** erste unterstützte Sprache aus
  `Locale.preferredLanguages`; ist keine dabei, **Englisch als Fallback**.
- **English / Deutsch:** explizite Überschreibung, in `UserDefaults` persistiert.

Bei der späteren Portierung wird nur die Shell-Tabelle neu implementiert; der
sprachneutrale `ChangeReason` bleibt die gemeinsame Grundlage.

## 5. Datenfluss (ein Check)

```
Engine-Loop (Task pro Watch, Intervall konfigurierbar)
  └─▶ Fetcher.fetch(url)                        [Core]
        └─▶ ChangeDetector.assess(neu, letzter Snapshot, Regel)   [Core]
              └─▶ Status aktualisieren + state.json schreiben     [Core]
                    └─▶ Event .checkCompleted(watch, outcome)     [Core → Shell]
                          └─▶ AppController: Menü-Status aktualisieren;
                              bei .changed: UNNotification mit Link  [Shell]
```

Die Shell kennt keine HTTP-Details, der Core keine Notification-APIs.
Beim Portieren wird ausschließlich die rechte Seite ersetzt.

## 6. Roadmap

1. ✅ Grundgerüst: Menu-Bar-App, Autostart, fester Test-Watch, Roh-Hash-
   Vergleich, Notification bei Änderung, JSON-Persistenz
2. ✅ GUI: Verwaltungsfenster mit Watch-Liste/Editor (Name, URL, Intervall,
   Regel) und Allgemein-Tab (Standard-Intervall, Autostart,
   Benachrichtigungs-Status + Test)
3. ✅ Manuelle Regeln: Keyword erscheint/verschwindet (auf sichtbarem Text)
4. ✅ Automatische Erkennung: `SmartContentDetector` mit Rauschfilter +
   order-unabhängigen Block-Fingerprints (Standard für neue Watches)
5. ✅ CSS-Selektor-Regel (SwiftSoup) — gescopetes Fingerprinting, ohne Rauschfilter
6. ✅ Feinschliff: Fehlerzustand im Menü-Icon (rot eingefärbt), Snooze pro Watch
   (unterdrückt nur Benachrichtigungen, Checks laufen weiter), Diff-Auszug
   „vorher/nachher“ in Notification und Editor
7. ✅ Maskottchen „Wexy“: schwebendes Panel oben rechts bei erkannter Änderung
   (`MascotPresenter`, reine Shell — Pixelart-Sprite als Zeichen-Raster im
   Code, per `Canvas` gerendert, keine Bild-Assets); abschaltbar im
   Allgemein-Tab, respektiert Snooze
