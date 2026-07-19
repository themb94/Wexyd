import AppKit
import Combine
import Foundation
import UserNotifications
import WexydCore

/// Verbindet die plattformunabhängige Engine mit der macOS-Welt:
/// beobachtbarer Zustand fürs Menü, Notifications, Login-Item.
@MainActor
final class AppController: ObservableObject {
    @Published private(set) var watches: [Watch] = []
    @Published private(set) var statusLine = ""
    @Published private(set) var checkInfo: [UUID: String] = [:]
    @Published private(set) var lastChange: [UUID: ChangeDescription] = [:]
    @Published private(set) var erroredWatchIDs: Set<UUID> = []
    @Published private(set) var notificationStatus = ""

    /// SF-Symbol fürs Menüleisten-Icon: signalisiert Fehlerzustände, ohne dass
    /// der User das Menü öffnen muss.
    var menuBarSymbolName: String {
        erroredWatchIDs.isEmpty ? "binoculars" : "binoculars.fill"
    }

    /// Wird bei Fehlern rot eingefärbt (siehe Menü-Label).
    var hasErrors: Bool { !erroredWatchIDs.isEmpty }
    @Published var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }
    @Published var defaultInterval: TimeInterval = 300 {
        didSet {
            guard oldValue != defaultInterval else { return }
            let interval = defaultInterval
            Task { try? await engine.setDefaultInterval(interval) }
        }
    }

    /// Ob das Maskottchen bei erkannten Änderungen erscheint (Allgemein-Tab).
    /// Reine Shell-Einstellung, deshalb in UserDefaults statt settings.json.
    @Published var mascotEnabled: Bool {
        didSet { UserDefaults.standard.set(mascotEnabled, forKey: Self.mascotDefaultsKey) }
    }
    private static let mascotDefaultsKey = "WexydMascotEnabled"

    /// Anzeigedauer des Maskottchens in Sekunden; 0 = bleibt stehen, bis der
    /// User es wegklickt (Standard).
    @Published var mascotDuration: TimeInterval {
        didSet { UserDefaults.standard.set(mascotDuration, forKey: Self.mascotDurationKey) }
    }
    private static let mascotDurationKey = "WexydMascotDuration"

    /// Gemeinsamer Localization-Manager; wird auch in die SwiftUI-Umgebung
    /// injiziert, damit Views und Controller dieselbe Sprachwahl teilen.
    let localization: LocalizationManager

    private let engine: WexydEngine
    private let notifications = NotificationPresenter()
    private let mascot = MascotPresenter()
    private var eventTask: Task<Void, Never>?

    init() {
        let localization = LocalizationManager()
        self.localization = localization

        let storageDirectory = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Wexyd", isDirectory: true)

        var configuration = EngineConfiguration(storageDirectory: storageDirectory)
        configuration.defaultInterval = 60
        // Fest codierter Test-Watch für den ersten Start. Danach liegt die
        // Watch-Liste in ~/Library/Application Support/Wexyd/watches.json.
        configuration.bootstrapWatches = [
            Watch(
                name: localization.t(.watchExampleName),
                url: URL(string: "https://example.com/")!,
                rule: .smartContent
            )
        ]

        engine = WexydEngine(configuration: configuration)
        launchAtLogin = LoginItemManager.isEnabled
        // Standard: an — abschaltbar im Allgemein-Tab.
        mascotEnabled = UserDefaults.standard.object(forKey: Self.mascotDefaultsKey) == nil
            ? true
            : UserDefaults.standard.bool(forKey: Self.mascotDefaultsKey)
        // Standard: 0 = bleibt bis zum Wegklicken stehen.
        mascotDuration = UserDefaults.standard.object(forKey: Self.mascotDurationKey) as? TimeInterval ?? 0
        statusLine = localization.t(.statusStarting)

        LoginItemManager.enableOnFirstLaunch()
        subscribeToEngineEvents()

        Task {
            await notifications.requestAuthorization()
            try? await engine.start()
            defaultInterval = await engine.currentDefaultInterval()
            await restoreCheckInfo()
        }
    }

    func checkNow() {
        Task { await engine.checkAllNow() }
    }

    // MARK: - Watch-Verwaltung (GUI)

    /// Legt einen neuen Watch mit konkreter URL/Name an (aus dem Hinzufügen-
    /// Dialog) und gibt seine ID zurück, damit die Liste ihn direkt auswählt.
    @discardableResult
    func createWatch(name: String, url: URL) -> UUID {
        let watch = Watch(
            name: name.isEmpty ? (url.host ?? localization.t(.watchNewName)) : name,
            url: url,
            isEnabled: true,
            rule: .smartContent
        )
        Task { try? await engine.addWatch(watch) }
        return watch.id
    }

    func save(_ watch: Watch) {
        Task { try? await engine.updateWatch(watch) }
    }

    func removeWatch(id: UUID) {
        checkInfo[id] = nil
        lastChange[id] = nil
        erroredWatchIDs.remove(id)
        Task { try? await engine.removeWatch(id: id) }
    }

    // MARK: - Snooze (GUI)

    /// Pausiert Benachrichtigungen für einen Watch für die angegebene Dauer.
    /// Die periodischen Checks laufen weiter, damit der Vergleichsstand aktuell
    /// bleibt — es wird nur nicht benachrichtigt.
    func snooze(_ watch: Watch, for duration: TimeInterval) {
        var updated = watch
        updated.snoozedUntil = Date().addingTimeInterval(duration)
        Task { try? await engine.updateWatch(updated) }
    }

    func endSnooze(_ watch: Watch) {
        var updated = watch
        updated.snoozedUntil = nil
        Task { try? await engine.updateWatch(updated) }
    }

    // MARK: - Benachrichtigungen (GUI)

    func refreshNotificationStatus() {
        Task {
            notificationStatus = describe(await notifications.authorizationStatus())
        }
    }

    func sendTestNotification() {
        notifications.postTest(title: "Wexyd", body: localization.t(.notifTestBody))
    }

    /// Zeigt das Maskottchen mit einem Vorstellungs-Text (Allgemein-Tab),
    /// damit der User sieht, wie eine Einblendung aussieht — mit der aktuell
    /// eingestellten Anzeigedauer.
    func previewMascot() {
        mascot.show(MascotAnnouncement(
            title: "Wexy",
            message: localization.t(.mascotPreviewBody),
            hint: localization.t(.mascotHint),
            url: nil
        ), autoHideAfter: mascotDuration > 0 ? mascotDuration : nil)
    }

    /// Setzt Wexys Position auf den Standard (oben rechts) zurück.
    func resetMascotPosition() {
        mascot.resetPosition()
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    func open(_ watch: Watch) {
        NSWorkspace.shared.open(watch.url)
    }

    func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Private

    private func subscribeToEngineEvents() {
        eventTask = Task { [weak self] in
            guard let events = self?.engine.events else { return }
            for await event in events {
                self?.handle(event)
            }
        }
    }

    private func handle(_ event: WexydEvent) {
        switch event {
        case .watchListChanged(let watches):
            self.watches = watches

        case .checkStarted:
            break

        case .checkCompleted(let watch, let outcome):
            let time = Date().formatted(date: .omitted, time: .shortened)
            switch outcome {
            case .initial:
                statusLine = localization.t(.statusFirstFetch, time)
                checkInfo[watch.id] = localization.t(.infoBaseline, time)
                erroredWatchIDs.remove(watch.id)
            case .unchanged:
                statusLine = localization.t(.statusCheckedAt, time)
                checkInfo[watch.id] = localization.t(.infoUnchanged, time)
                erroredWatchIDs.remove(watch.id)
            case .changed(_, let description):
                statusLine = localization.t(.statusChangeAt, time)
                lastChange[watch.id] = description
                erroredWatchIDs.remove(watch.id)
                // Snooze unterdrückt nur die Benachrichtigung; der Vergleichs-
                // stand ist durch den Check bereits aktualisiert.
                if watch.isSnoozed() {
                    checkInfo[watch.id] = localization.t(.infoChangedSnoozed, time)
                } else {
                    checkInfo[watch.id] = localization.t(.infoChanged, time)
                    // Entweder Maskottchen oder native Notification — beides
                    // zugleich wäre doppelt gemeldet.
                    if mascotEnabled {
                        mascot.show(MascotAnnouncement(
                            title: watch.name,
                            message: localization.summary(for: description.reason),
                            hint: localization.t(.mascotHint),
                            url: watch.url
                        ), autoHideAfter: mascotDuration > 0 ? mascotDuration : nil)
                    } else {
                        notifications.postChange(
                            title: watch.name,
                            body: localization.summary(for: description.reason),
                            subtitle: description.currentExcerpt,
                            url: watch.url
                        )
                    }
                }
            case .failed(let message):
                statusLine = localization.t(.statusErrorAt, time, message)
                checkInfo[watch.id] = localization.t(.infoError, time, message)
                erroredWatchIDs.insert(watch.id)
            }
        }
    }

    /// Beim Start die persistierten Zustände in Anzeige-Texte übersetzen,
    /// damit die GUI auch vor dem ersten frischen Check etwas zeigt.
    private func restoreCheckInfo() async {
        for watch in await engine.currentWatches() {
            guard let status = await engine.status(for: watch.id) else { continue }
            checkInfo[watch.id] = describe(status)
            if status.lastError != nil {
                erroredWatchIDs.insert(watch.id)
            }
        }
    }

    private func describe(_ status: WatchStatus) -> String {
        if let error = status.lastError {
            return localization.t(.infoErrorPrefix, error)
        }
        guard let checked = status.lastCheckedAt else {
            return localization.t(.infoNeverChecked)
        }
        let time = checked.formatted(date: .abbreviated, time: .shortened)
        if let change = status.lastChangeAt {
            return localization.t(.infoCheckedChange, time, change.formatted(date: .abbreviated, time: .shortened))
        }
        return localization.t(.infoChecked, time)
    }

    private func describe(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized:
            return localization.t(.authAuthorized)
        case .denied:
            return localization.t(.authDenied)
        case .notDetermined:
            return localization.t(.authNotDetermined)
        case .provisional, .ephemeral:
            return localization.t(.authProvisional)
        @unknown default:
            return localization.t(.authUnknown)
        }
    }

    private func applyLaunchAtLogin() {
        guard launchAtLogin != LoginItemManager.isEnabled else { return }
        do {
            try LoginItemManager.setEnabled(launchAtLogin)
        } catch {
            // Zurückrollen, damit das Menü den echten Zustand zeigt.
            launchAtLogin = LoginItemManager.isEnabled
        }
    }
}
