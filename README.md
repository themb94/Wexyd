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

## Aktueller Stand

- **Verwaltungs-GUI:** Menü → „Watches verwalten …“ öffnet ein Fenster mit
  Watch-Liste und Editor (Name, URL, Aktiv-Schalter, Intervall pro Watch)
  sowie einem Allgemein-Tab (Standard-Intervall, Autostart,
  Benachrichtigungs-Berechtigung inkl. Testbenachrichtigung).
- **Regeln pro Watch:**
  - *Automatisch (empfohlen)* — Wexyd erkennt selbst den relevanten
    Textinhalt und ignoriert Rauschen (Datum, Uhrzeit, Zähler, Session-IDs).
    Kein Selektor, kein Keyword nötig; meldet, wenn ein bedeutungstragender
    Textblock hinzukommt oder wegfällt. Standard für neue Watches.
  - *Jede Änderung* — Hash-Vergleich der rohen Antwort (streng; kann auf
    dynamischen Seiten häufig auslösen)
  - *Keyword verschwindet* — z. B. „ausverkauft“: benachrichtigt, sobald das
    Wort nicht mehr im sichtbaren Text steht
  - *Keyword erscheint* — z. B. „verfügbar“: benachrichtigt, sobald das Wort
    auftaucht
  - *CSS-Selektor* — überwacht gezielt den Textinhalt der Elemente, die auf
    einen Selektor passen (z. B. `#stock`, `.availability`). Für Fälle, in
    denen du genau weißt, welcher Bereich zählt; Zahlen werden hier nicht als
    Rauschen behandelt.
  Die Text-Regeln (Automatik, Keyword) arbeiten auf dem sichtbaren Text
  (Scripts, Styles, Meta-Tags und Kommentare zählen nicht) und melden nur den
  Wechsel in die abonnierte Richtung. Hinweis: Die Automatik wertet reine
  Zahlen als Rauschen — für „genau dann, wenn die Stückzahl wechselt“ die
  Keyword- oder CSS-Selektor-Regel nutzen.
- Bei einem Treffer kommt eine Notification (mit Auszug des neuen Inhalts);
  Klick darauf öffnet die Seite im Browser. „Jetzt prüfen“ im Menü stößt einen
  sofortigen Check an.
- **Snooze pro Watch:** Benachrichtigungen lassen sich im Editor für 1/4/24 h
  pausieren — die Checks laufen weiter, es wird nur nicht benachrichtigt.
- **Fehlersichtbarkeit:** Schlägt ein Check fehl, färbt sich das Menüleisten-
  Icon rot; in der Watch-Liste markieren Symbole Fehler (⚠️) und Snooze (🌙).
- **„Was hat sich geändert“:** Der Editor und die Notification zeigen einen
  Vorher/Nachher-Auszug des überwachten Inhalts.
- **Maskottchen „Wexy“:** Erscheint bei einer erkannten Änderung am Bildschirm
  (Pixelart-Look) — mit Sprechblase, was sich geändert hat; Klick auf die
  Sprechblase oder auf Wexy selbst öffnet die Seite. Bleibt standardmäßig
  stehen, bis er weggeklickt wird; alternativ ist im Allgemein-Tab eine
  Anzeigedauer (10 s / 30 s / 1 min) wählbar. Die Figur lässt sich frei auf
  dem Bildschirm verschieben — die Position wird gemerkt und beim nächsten
  Mal wiederverwendet („Position zurücksetzen“ im Allgemein-Tab). Solange das Maskottchen aktiv ist, ersetzt
  es die macOS-Benachrichtigung; ausgeschaltet kommt stattdessen wieder die
  normale Notification. Per Vorschau-Button ausprobierbar; Snooze unterdrückt
  auch das Maskottchen.
- **Sprache:** Deutsch und Englisch, umschaltbar im Allgemein-Tab und sofort
  wirksam. Standard ist „System (automatisch)“ — Wexyd folgt der macOS-Sprache
  und fällt auf Englisch zurück, wenn die Systemsprache nicht unterstützt wird.

Alle Daten liegen als JSON unter:

```
~/Library/Application Support/Wexyd/watches.json    ← Watch-Konfiguration
~/Library/Application Support/Wexyd/state.json      ← letzter bekannter Stand
~/Library/Application Support/Wexyd/settings.json   ← Standard-Intervall
```

## Installation (Release-DMG)

Fertige, signierte und notarisierte DMGs liegen unter
[Releases](https://github.com/themb94/wexyd/releases). DMG öffnen und Wexyd in
den Ordner „Programme“ ziehen. Ein Homebrew-Tap ist geplant.

## Release erstellen

Ein SemVer-Tag `vX.Y.Z` (z. B. `git tag v0.1.0 && git push origin v0.1.0`)
startet die Pipeline `.github/workflows/release-macos.yml`, die die App baut,
mit **Developer ID** signiert, **notarisiert**, das Ticket anheftet, ein DMG
(`Wexyd-{version}.dmg`) mit SHA256 erzeugt und als GitHub-Release
veröffentlicht. Einrichtung von Zertifikat, Secrets und Apple-Account:
siehe [RELEASING.md](RELEASING.md).

## Core-Tests (ohne Xcode, auch unter Linux)

```sh
swift test --package-path WexydCore
```

CI führt genau das bei jedem Push in einem Linux-Container aus
(`.github/workflows/core-linux.yml`) und stellt damit sicher, dass der Core
frei von Apple-only-Abhängigkeiten bleibt.
