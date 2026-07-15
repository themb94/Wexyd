import AppKit
import Combine
import Foundation
import WexydCore

/// Verbindet die plattformunabhängige Engine mit der macOS-Welt:
/// beobachtbarer Zustand fürs Menü, Notifications, Login-Item.
@MainActor
final class AppController: ObservableObject {
    @Published private(set) var watches: [Watch] = []
    @Published private(set) var statusLine = "Starte …"
    @Published var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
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
                url: URL(string: "https://example.com/")!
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
        }
    }

    func checkNow() {
        Task { await engine.checkAllNow() }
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
            case .unchanged:
                statusLine = "Zuletzt geprüft um \(time)"
            case .changed(_, let description):
                statusLine = "Änderung erkannt um \(time)"
                notifications.postChange(for: watch, description: description)
            case .failed(let message):
                statusLine = "Fehler um \(time): \(message)"
            }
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
