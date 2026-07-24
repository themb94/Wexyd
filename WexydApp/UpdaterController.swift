import Combine
import Foundation
import Sparkle

/// Dünne Anbindung von Sparkle an die SwiftUI-Welt.
///
/// Sparkle übernimmt das komplette Auto-Update: Es liest den signierten
/// Appcast-Feed (`SUFeedURL` in der Info.plist), vergleicht die Version mit dem
/// laufenden Bundle, lädt bei einer neueren Version das DMG, prüft dessen
/// EdDSA-Signatur gegen `SUPublicEDKey` und installiert nach Bestätigung.
/// Standardmäßig sucht Sparkle einmal pro Tag im Hintergrund
/// (`SUEnableAutomaticChecks`); zusätzlich gibt es den manuellen Menüpunkt.
@MainActor
final class UpdaterController: ObservableObject {
    private let controller: SPUStandardUpdaterController

    /// Ob gerade nach Updates gesucht werden darf (false z. B. während bereits
    /// ein Check läuft). Steuert den Enabled-Zustand des Menüpunkts.
    @Published private(set) var canCheckForUpdates = false

    init() {
        // `startingUpdater: true` startet den Scheduler sofort; ohne eigene
        // Delegates genügt Sparkles Standardverhalten (Standard-UI-Dialoge).
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .assign(to: &$canCheckForUpdates)
    }

    /// Manuelle Prüfung (Menü „Auf Updates prüfen …“). Zeigt bei vorhandenem
    /// Update den Sparkle-Dialog, sonst „Sie sind auf dem neuesten Stand“.
    func checkForUpdates() {
        controller.updater.checkForUpdates()
    }
}
