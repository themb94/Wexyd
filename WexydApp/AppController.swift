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
    @Published private(set) var statusLine = "Starte …"
    @Published private(set) var checkInfo: [UUID: String] = [:]
    @Published private(set) var lastChange: [UUID: ChangeDescription] = [:]
    @Published private(set) var erroredWatchIDs: Set<UUID> = []
    @Published private(set) var notificationStatus = "Unbekannt"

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

    private let engine: WexydEngine
    private let notifications = NotificationPresenter()
    private var eventTask: Task<Void, Never>?

    init() {
        let storageDirectory = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Wexyd", isDirectory: true)

        var configuration = EngineConfiguration(storageDirectory: storageDirectory)
        configuration.defaultInterval = 60
        // Fest codierter Test-Watch für das Grundgerüst. Die Watch-Liste liegt
        // danach in ~/Library/Application Support/Wexyd/watches.json und kann
        // dort (bis es UI dafür gibt) angepasst werden.
        configuration.bootstrapWatches = [
            Watch(
                name: "Beispiel (example.com)",
                url: URL(string: "https://example.com/")!,
                rule: .smartContent
            )
        ]

        engine = WexydEngine(configuration: configuration)
        launchAtLogin = LoginItemManager.isEnabled

        LoginItemManager.enableOnFirstLaunch()
        subscribeToEngineEvents()

        Task {
            await notifications.requestAuthorization()
            do {
                try await engine.start()
            } catch {
                statusLine = "Fehler beim Laden: \(error.localizedDescription)"
            }
            defaultInterval = await engine.currentDefaultInterval()
            await restoreCheckInfo()
        }
    }

    func checkNow() {
        Task { await engine.checkAllNow() }
    }

    // MARK: - Watch-Verwaltung (GUI)

    /// Legt einen neuen Watch mit Platzhalterwerten an und gibt seine ID
    /// zurück, damit die Liste ihn direkt auswählen kann.
    @discardableResult
    func createWatch() -> UUID {
        let watch = Watch(
            name: "Neuer Watch",
            url: URL(string: "https://example.com/")!,
            isEnabled: false,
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
            notificationStatus = Self.describe(await notifications.authorizationStatus())
        }
    }

    func sendTestNotification() {
        notifications.postTest()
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
                statusLine = "Erster Abruf um \(time)"
                checkInfo[watch.id] = "Baseline erfasst um \(time)"
                erroredWatchIDs.remove(watch.id)
            case .unchanged:
                statusLine = "Zuletzt geprüft um \(time)"
                checkInfo[watch.id] = "Unverändert, geprüft um \(time)"
                erroredWatchIDs.remove(watch.id)
            case .changed(_, let description):
                statusLine = "Änderung erkannt um \(time)"
                checkInfo[watch.id] = "Änderung erkannt um \(time)"
                lastChange[watch.id] = description
                erroredWatchIDs.remove(watch.id)
                // Snooze unterdrückt nur die Benachrichtigung; der Vergleichs-
                // stand ist durch den Check bereits aktualisiert.
                if watch.isSnoozed() {
                    checkInfo[watch.id] = "Änderung um \(time) (Benachrichtigung pausiert)"
                } else {
                    notifications.postChange(for: watch, description: description)
                }
            case .failed(let message):
                statusLine = "Fehler um \(time): \(message)"
                checkInfo[watch.id] = "Fehler um \(time): \(message)"
                erroredWatchIDs.insert(watch.id)
            }
        }
    }

    /// Beim Start die persistierten Zustände in Anzeige-Texte übersetzen,
    /// damit die GUI auch vor dem ersten frischen Check etwas zeigt.
    private func restoreCheckInfo() async {
        for watch in await engine.currentWatches() {
            guard let status = await engine.status(for: watch.id) else { continue }
            checkInfo[watch.id] = Self.describe(status)
            if status.lastError != nil {
                erroredWatchIDs.insert(watch.id)
            }
        }
    }

    private static func describe(_ status: WatchStatus) -> String {
        if let error = status.lastError {
            return "Fehler: \(error)"
        }
        guard let checked = status.lastCheckedAt else {
            return "Noch nicht geprüft"
        }
        let time = checked.formatted(date: .abbreviated, time: .shortened)
        if let change = status.lastChangeAt {
            return "Geprüft \(time) · letzte Änderung \(change.formatted(date: .abbreviated, time: .shortened))"
        }
        return "Zuletzt geprüft \(time)"
    }

    private static func describe(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized:
            return "Erlaubt"
        case .denied:
            return "Abgelehnt — bitte in den Systemeinstellungen erlauben"
        case .notDetermined:
            return "Noch nicht angefragt"
        case .provisional, .ephemeral:
            return "Eingeschränkt erlaubt"
        @unknown default:
            return "Unbekannt"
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
