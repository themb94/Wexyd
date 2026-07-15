# Wexyd

Menüleisten-App für macOS, die Webseiten auf Änderungen überwacht —
insbesondere „wieder verfügbar“-Zustände (Tickets, Lagerbestand, Termine) —
und bei einer erkannten Änderung eine native Notification mit Link zur Seite
zeigt.

Die Architektur und alle Entscheidungen sind in [ARCHITECTURE.md](ARCHITECTURE.md)
beschrieben. Kurzfassung: plattformunabhängiger Core als Swift Package
(`WexydCore/`, baut auch unter Linux — von CI erzwungen), dünne macOS-Shell
(`WexydApp/`).

## Anforderungen

- macOS 14 (Sonoma) oder neuer, Apple Silicon
- Xcode 16 oder neuer

## Bauen & Starten

1. `Wexyd.xcodeproj` in Xcode öffnen.
2. Im Target *Wexyd* unter *Signing & Capabilities* das eigene Team wählen
   (automatisches Signieren).
3. Starten (⌘R). Es erscheint ein Fernglas-Symbol in der Menüleiste —
   kein Dock-Icon, kein Fenster.

Beim ersten Start:
- fragt die App nach der Berechtigung für Mitteilungen (erlauben),
- registriert sie sich einmalig als Login-Item (sichtbar und abschaltbar in
  Systemeinstellungen → Allgemein → Anmeldeobjekte, oder über den Toggle im
  Menü). Hinweis: Solange die App aus dem Xcode-Build-Ordner (DerivedData)
  läuft, zeigt das Login-Item dorthin. Für den Dauerbetrieb die gebaute App
  nach `/Programme` kopieren und einmal von dort starten.

## Aktueller Stand (Grundgerüst)

- Fest angelegter Test-Watch auf `https://example.com/`, Prüfintervall 60 s,
  Vergleich per Hash der rohen Antwort.
- Ändert sich die Antwort, kommt eine Notification; Klick darauf öffnet die
  Seite im Browser.
- „Jetzt prüfen“ im Menü stößt einen sofortigen Check an.

Noch ohne UI zum Verwalten von Watches — bis dahin kann die Watch-Liste direkt
bearbeitet werden (App vorher beenden):

```
~/Library/Application Support/Wexyd/watches.json   ← Watch-Konfiguration
~/Library/Application Support/Wexyd/state.json     ← letzter bekannter Stand
```

Zum schnellen Ausprobieren der Änderungserkennung die URL in `watches.json`
auf eine Seite mit dynamischem Inhalt setzen — dann feuert der Roh-Hash-
Vergleich bei jedem Check.

## Core-Tests (ohne Xcode, auch unter Linux)

```sh
swift test --package-path WexydCore
```

CI führt genau das bei jedem Push in einem Linux-Container aus
(`.github/workflows/core-linux.yml`) und stellt damit sicher, dass der Core
frei von Apple-only-Abhängigkeiten bleibt.
