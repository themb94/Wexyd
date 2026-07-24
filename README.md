# Wexyd

A macOS menu bar app that watches web pages for changes — especially
"back in stock" states (tickets, inventory, appointments) — and alerts you
with a link to the page when a change is detected: by default via its
on-screen mascot "Wexy", or a native macOS notification.

The project is split into a platform-independent core as a Swift package
(`WexydCore/`, also builds on Linux — enforced by CI) and a thin macOS shell
(`WexydApp/`).

## Installation

1. Download the latest `Wexyd-{version}.dmg` from the
   [Releases page](https://github.com/themb94/wexyd/releases/latest).
2. Open the DMG and drag **Wexyd** into the **Applications** folder.
3. Launch Wexyd from **Applications**. The app is signed with a Developer ID
   and **notarized** by Apple, so it opens without an "unverified
   developer" warning (on the very first launch, macOS may show the normal
   "downloaded from the internet" prompt → *Open*).

Wexyd is a **pure menu bar app**: a binoculars icon appears in the top-right
menu bar — **no Dock icon, no window**. Use that icon to reach "Manage
watches …", "Check now", and the settings.

On first launch:
- Wexyd asks for **notification** permission → allow it (without it, you
  won't get notified of changes);
- Wexyd registers itself as a **login item** (auto-start), which you can
  disable in System Settings → General → Login Items, or via the toggle in
  the menu.

Verify the checksum before installing (optional):

```sh
shasum -a 256 ~/Downloads/Wexyd-1.0.0.dmg
```

The value must match the one in the `Wexyd-{version}.dmg.sha256` asset (on
the same release). A Homebrew tap is planned (`brew install --cask …`).

Once installed, Wexyd **keeps itself up to date** — see
[Auto-Update (Sparkle)](#auto-update-sparkle) below.

## Auto-Update (Sparkle)

Wexyd updates itself via [Sparkle](https://sparkle-project.org), the standard
update framework for macOS apps outside the App Store. There is nothing to do
as a user:

- Wexyd checks for a new version **automatically in the background** (about
  once a day) and offers to install it. You can also trigger a check any time
  via the menu → **"Check for updates …"**.
- Updates are pulled from the project's GitHub Releases. Every release ships a
  signed `appcast.xml`; the `SUFeedURL` points at the `latest` release, so the
  app always sees the newest version.
- Each update's DMG is verified twice before it runs: Apple's notarization
  (Gatekeeper) **and** an EdDSA signature that Sparkle checks against the
  public key baked into the app. A tampered download is rejected.

### One-time maintainer setup

Auto-update needs a single EdDSA key pair. Generate it **once** with Sparkle's
tool (the key stays valid across all future releases):

```sh
# Downloads Sparkle's CLI tools; the key is stored in your login keychain.
./bin/generate_keys
```

`generate_keys` prints a **public key** and stores the private key in your
keychain. Then:

1. Put the printed public key into `Config/Info.plist` under `SUPublicEDKey`
   (replacing the `REPLACE_WITH_SPARKLE_EDDSA_PUBLIC_KEY` placeholder), commit
   it. This is safe to publish — it only lets clients *verify* updates.
2. Export the **private** key and store it as the repository secret
   `SPARKLE_EDDSA_PRIVATE_KEY` (Settings → Secrets and variables → Actions):

   ```sh
   ./bin/generate_keys -x sparkle_private_key   # writes the private key to a file
   # paste the file's contents into the SPARKLE_EDDSA_PRIVATE_KEY secret,
   # then delete the file
   ```

   Never commit the private key. The release pipeline uses it to sign each
   release's `appcast.xml`.

After that, cutting a release works exactly as before — push a `vX.Y.Z` tag.
The pipeline builds, signs, notarizes, **generates and signs the appcast**, and
uploads it alongside the DMG. Installed copies pick up the new version on their
next check.

## Requirements

- **Usage:** macOS 14 (Sonoma) or newer; Apple Silicon or Intel (universal
  binary).
- **Development/build:** additionally Xcode 16 or newer.

## Build & Run

1. Open `Wexyd.xcodeproj` in Xcode.
2. In the *Wexyd* target, under *Signing & Capabilities*, select your own
   team (automatic signing).
3. Run (⌘R). A binoculars icon appears in the menu bar — no Dock icon, no
   window.

On first launch:
- the app asks for notification permission (allow it),
- it registers itself once as a login item (visible and toggleable in
  System Settings → General → Login Items, or via the toggle in the menu).
  Note: as long as the app runs from the Xcode build folder (DerivedData),
  the login item points there. For everyday use, copy the built app to
  `/Applications` and launch it once from there.

## Current Status

- **Management GUI:** Menu → "Manage watches …" opens a window with a watch
  list and editor (name, URL, active toggle, interval per watch), plus a
  General tab (language, default interval, autostart, mascot on/off with
  display duration and a preview, notification permission including a test
  notification). Add a watch with the "+" button (enter a URL; the name is
  optional and defaults to the page), remove the selected one with "–".
  Check intervals range from 30 seconds to 1 hour.
- **Rules per watch:**
  - *Automatic (recommended)* — Wexyd detects the relevant text content
    itself and ignores noise (dates, times, counters, session IDs). No
    selector, no keyword needed; notifies when a meaningful text block is
    added or removed. Default for new watches.
  - *Any change* — hash comparison of the raw response (strict; can trigger
    often on dynamic pages)
  - *Keyword disappears* — e.g. "sold out": notifies as soon as the word is
    no longer in the visible text
  - *Keyword appears* — e.g. "available": notifies as soon as the word shows
    up
  - *CSS selector* — watches the text content of elements matching a
    selector (e.g. `#stock`, `.availability`). For cases where you know
    exactly which area matters; numbers are not treated as noise here.
  The text rules (Automatic, Keyword) operate on the visible text (scripts,
  styles, meta tags, and comments don't count) and only notify on the change
  in the subscribed direction. Note: Automatic treats plain numbers as
  noise — for "notify exactly when the quantity changes", use the Keyword
  or CSS-selector rule instead.
- A match triggers an alert with an excerpt of the new content; clicking it
  opens the page in the browser (by default the on-screen mascot below,
  otherwise a native notification). "Check now" in the menu triggers an
  immediate check.
- **Per-watch snooze:** notifications can be paused for 1/4/24 h in the
  editor — checks keep running, you just won't be notified.
- **Error visibility:** if a check fails, the menu bar icon turns red; in
  the watch list, icons mark errors (⚠️) and snooze (🌙).
- **"What changed":** the editor and the change alert show a before/after
  excerpt of the watched content.
- **Mascot "Wexy":** an orange pixel-art exclamation mark that pops up on
  screen when a change is detected — with a speech bubble showing what
  changed; clicking the bubble or Wexy himself opens the page. By default he
  stays until dismissed; alternatively a display duration
  (10 s / 30 s / 1 min) can be chosen in the General tab. The figure can be
  dragged anywhere on the screen — the position is remembered and reused
  next time ("Reset position" in the General tab). While the mascot is
  enabled it replaces the macOS notification; when disabled, the regular
  notification is shown instead. Try it via the preview button; snooze also
  suppresses the mascot.
- **Language:** German and English, switchable in the General tab and
  applied immediately. Default is "System (automatic)" — Wexyd follows the
  macOS language and falls back to English if the system language isn't
  supported.

All data is stored as JSON under:

```
~/Library/Application Support/Wexyd/watches.json    ← watch configuration
~/Library/Application Support/Wexyd/state.json       ← last known state
~/Library/Application Support/Wexyd/settings.json    ← default interval
```

## Core Tests (no Xcode required, also runs on Linux)

```sh
swift test --package-path WexydCore
```

CI runs exactly this on every push in a Linux container
(`.github/workflows/core-linux.yml`), ensuring the core stays free of
Apple-only dependencies.

## License

Wexyd is released under the [MIT License](LICENSE).
