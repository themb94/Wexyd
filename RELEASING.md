# Release & Distribution

Wexyd wird als **signiertes, notarisiertes DMG** über GitHub Releases
verteilt. Der Workflow [`.github/workflows/release-macos.yml`](.github/workflows/release-macos.yml)
baut, signiert (Developer ID), notarisiert, heftet das Ticket an, erzeugt das
DMG und lädt es als Release-Asset hoch — ausgelöst durch einen SemVer-Tag.

- **Bundle-Identifier (final, stabil):** `io.github.themb94.wexyd`
- **DMG-Namensschema:** `Wexyd-{version}.dmg` (z. B. `Wexyd-0.1.0.dmg`)
- **Versionierung:** SemVer-Tags `vX.Y.Z`; die Version aus dem Tag wird als
  `CFBundleShortVersionString` in den Build injiziert (Tag == App-Version,
  garantiert durch einen Check in der Pipeline).

---

## 1. Einmalige Einrichtung im Apple Developer Programm

Voraussetzung: zahlender Apple-Developer-Account.

### 1.1 Developer ID Application-Zertifikat erzeugen

Dieses Zertifikat signiert Apps für die Verteilung **außerhalb** des App Store.

**Variante A — über Xcode (am einfachsten):**

1. Xcode → *Settings* → *Accounts* → Apple-ID hinzufügen/auswählen.
2. Team markieren → *Manage Certificates…*
3. Unten links „+“ → **Developer ID Application** anlegen.

**Variante B — über das Developer-Portal:**

1. <https://developer.apple.com/account/resources/certificates/list>
2. „+“ → **Developer ID Application** → *Continue*.
3. Eine CSR (Certificate Signing Request) hochladen. Die CSR erzeugst du mit
   *Schlüsselbundverwaltung* → *Zertifikatsassistent* → *Zertifikat einer
   Zertifizierungsinstanz anfordern* (E-Mail eintragen, „Auf der Festplatte
   sichern“, „Schlüsselpaar-Informationen angeben“ → 2048 Bit, RSA).
4. Das erzeugte Zertifikat herunterladen und per Doppelklick in die
   *Schlüsselbundverwaltung* importieren.

### 1.2 Zertifikat als `.p12` exportieren

Die Pipeline braucht das Zertifikat **inklusive privatem Schlüssel** als
`.p12`-Datei:

1. *Schlüsselbundverwaltung* öffnen → Kategorie *Meine Zertifikate*.
2. Eintrag **„Developer ID Application: Dein Name (TEAMID)“** aufklappen —
   darunter muss der zugehörige private Schlüssel hängen.
3. Beide (Zertifikat **und** Schlüssel) markieren → Rechtsklick →
   *2 Objekte exportieren…* → Format **Personal Information Exchange (.p12)**.
4. Ein **Export-Passwort** vergeben (merken → wird zu `MACOS_CERTIFICATE_PASSWORD`).
5. Speichern, z. B. als `developer_id.p12`.

Dann für das GitHub-Secret base64-kodieren:

```sh
base64 -i developer_id.p12 | pbcopy   # Inhalt liegt jetzt in der Zwischenablage
```

### 1.3 Team ID nachschlagen

<https://developer.apple.com/account> → oben rechts bzw. *Membership details* →
**Team ID** (10 Zeichen, z. B. `AB12CD34EF`). → `APPLE_TEAM_ID`

### 1.4 App-spezifisches Passwort für notarytool erzeugen

`notarytool` meldet sich mit deiner Apple-ID + einem **app-spezifischen
Passwort** an (nicht dein normales Passwort):

1. <https://account.apple.com> → Anmelden.
2. Bereich *Anmeldung und Sicherheit* → **App-spezifische Passwörter**.
3. „+“ / *Passwort erzeugen*, Namen vergeben (z. B. „Wexyd notarytool“).
4. Das angezeigte Passwort (Format `abcd-efgh-ijkl-mnop`) kopieren →
   `APPLE_APP_SPECIFIC_PASSWORD`.

> Hinweis: Für die Notarisierung müssen die Apple-Developer-Vereinbarungen
> aktuell akzeptiert sein (<https://developer.apple.com/account> → *Agreements*).

---

## 2. GitHub-Secrets anlegen

Repository → *Settings* → *Secrets and variables* → *Actions* →
*New repository secret*. Genau diese Namen erwartet der Workflow:

| Secret-Name | Inhalt | Woher (siehe oben) |
|-------------|--------|--------------------|
| `MACOS_CERTIFICATE_BASE64`    | base64 der `.p12`-Datei             | 1.2 |
| `MACOS_CERTIFICATE_PASSWORD`  | Export-Passwort der `.p12`          | 1.2 |
| `APPLE_TEAM_ID`               | 10-stellige Team ID                 | 1.3 |
| `APPLE_ID`                    | Apple-ID-E-Mail des Accounts        | Account-Login |
| `APPLE_APP_SPECIFIC_PASSWORD` | app-spezifisches Passwort           | 1.4 |

Das Keychain-Passwort wird im Workflow zufällig erzeugt — dafür ist **kein**
Secret nötig.

---

## 3. Ein Release veröffentlichen

1. Sicherstellen, dass `main` den gewünschten Stand hat.
2. Tag setzen (SemVer, mit `v`-Präfix) und pushen:

   ```sh
   git tag v0.1.0
   git push origin v0.1.0
   ```

3. Der Workflow **Release (macOS)** läuft automatisch und:
   - baut die App (Release, universal), signiert sie mit Developer ID,
   - notarisiert die App und heftet das Ticket an (`stapler staple`),
   - erzeugt `Wexyd-0.1.0.dmg` (mit Applications-Symlink für Drag & Drop),
   - notarisiert und stapelt auch das DMG,
   - berechnet die SHA256 (in der Job-Summary und als `.sha256`-Asset),
   - erstellt das GitHub-Release und hängt DMG + Prüfsumme an.

Alternativ manuell über *Actions* → *Release (macOS)* → *Run workflow* mit
einem bestehenden Tag.

### Version im Projekt

`MARKETING_VERSION` im Xcode-Projekt ist nur der Default für lokale Builds —
für Releases **gewinnt immer der Tag** (die Pipeline überschreibt
`MARKETING_VERSION` mit der Tag-Version und bricht ab, wenn das gebaute Bundle
nicht dazu passt). Du kannst `MARKETING_VERSION` bei Bedarf mitpflegen, musst
es aber nicht.

---

## 4. Homebrew-Tap (später)

Die Pipeline ist darauf vorbereitet:

- **Stabiler Asset-Name** `Wexyd-{version}.dmg` → einfache `url` im Cask.
- **SemVer-Tag == App-Version** → `version` im Cask.
- **SHA256 pro Release** → direkt als `sha256` im Cask übernehmbar
  (Job-Summary oder `Wexyd-{version}.dmg.sha256`).

Beispiel-Cask (`Casks/wexyd.rb` in `themb94/homebrew-tap`):

```ruby
cask "wexyd" do
  version "0.1.0"
  sha256 "<SHA256 aus dem Release>"

  url "https://github.com/themb94/wexyd/releases/download/v#{version}/Wexyd-#{version}.dmg"
  name "Wexyd"
  desc "Menüleisten-App, die Webseiten auf Änderungen überwacht"
  homepage "https://github.com/themb94/wexyd"

  depends_on macos: ">= :sonoma"

  app "Wexyd.app"

  zap trash: [
    "~/Library/Application Support/Wexyd",
  ]
end
```

Installation für Nutzer: `brew install --cask themb94/tap/wexyd`.

---

## 5. Technische Notizen zur Pipeline

### DMG zweistufig erzeugen (UDRW → UDZO)

Das DMG wird **nicht** direkt aus `hdiutil create -srcfolder … -format UDZO`
gebaut, sondern in zwei Schritten:

```sh
hdiutil create -volname "Wexyd $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov rw.dmg
hdiutil convert rw.dmg -format UDZO -imagekey zlib-level=9 -o "Wexyd-$VERSION.dmg"
```

Grund: Ein direkt aus `-srcfolder` erzeugtes UDZO-Image ließ sich auf den
macOS-15-Runnern vom Apple-Notardienst **nicht entpacken**. Das Notar-Log
meldete dann:

```
"The contents of the package … could not be extracted."
"Package … has no signed executables or bundles. No tickets can be generated."
→ status: Invalid
```

Der `convert`-Schritt schreibt ein sauberes, mountbares UDIF-Image, das der
Notardienst inspizieren kann. Die eigentliche App-Notarisierung (Schritt davor)
war davon nie betroffen.

### notarytool `--force` beim DMG

Beim DMG wird `notarytool submit … --force` verwendet. `--force` überspringt
nur die **lokale** Format-Vorprüfung des Clients (die UDZO-Images auf macOS 15
fälschlich ablehnt); die eigentliche Notarisierung auf Apples Servern läuft
vollständig. Unbedenklich, da die `.app` im DMG bereits notarisiert und
gestapelt ist und das DMG zusätzlich mit Developer ID signiert wird.

### Debugging: Notar-Log ausgeben

Kommt eine Notarisierung als `Invalid` zurück, nennt das Notar-Log die genaue
Ursache pro Datei. So holst du es manuell:

```sh
xcrun notarytool log <submission-id> \
  --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD"
```

Die Pipeline macht das automatisch: Bei jedem Nicht-`Accepted`-Status gibt der
DMG-Schritt das vollständige Log aus und bricht dann ab.
