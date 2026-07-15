import Foundation

public struct EngineConfiguration: Sendable {
    /// Verzeichnis für alle Wexyd-Dateien (Watch-Liste, Zustände).
    /// Wird von der Platform-Shell injiziert (macOS: Application Support),
    /// damit der Core keine plattformspezifischen Pfad-Annahmen trifft.
    public var storageDirectory: URL
    /// Globales Standardintervall in Sekunden.
    public var defaultInterval: TimeInterval
    /// Watches, die beim allerersten Start angelegt werden, wenn noch keine
    /// Watch-Liste existiert.
    public var bootstrapWatches: [Watch]

    public init(
        storageDirectory: URL,
        defaultInterval: TimeInterval = 300,
        bootstrapWatches: [Watch] = []
    ) {
        self.storageDirectory = storageDirectory
        self.defaultInterval = defaultInterval
        self.bootstrapWatches = bootstrapWatches
    }
}

/// Die plattformunabhängige Zentrale: verwaltet Watches, plant periodische
/// Checks, ruft Seiten ab, lässt Änderungen bewerten, persistiert Zustände
/// und meldet alles Relevante als `WexydEvent`-Strom an die Shell.
///
/// Ein Actor, damit Watch-Liste und Zustände ohne Locks konsistent bleiben,
/// während beliebig viele Check-Tasks parallel laufen.
public actor WexydEngine {
    public nonisolated let events: AsyncStream<WexydEvent>

    private let configuration: EngineConfiguration
    private let fetcher: Fetcher
    private let detector: ChangeDetector
    private let watchStore: JSONDocumentStore<[Watch]>
    private let statusStore: JSONDocumentStore<[UUID: WatchStatus]>
    private let settingsStore: JSONDocumentStore<PersistedSettings>
    private let eventContinuation: AsyncStream<WexydEvent>.Continuation

    private var watches: [Watch] = []
    private var statuses: [UUID: WatchStatus] = [:]
    private var checkLoops: [UUID: Task<Void, Never>] = [:]
    private var defaultInterval: TimeInterval

    /// Laufzeit-Einstellungen, getrennt von Watch-Konfiguration und State.
    private struct PersistedSettings: Codable {
        var defaultInterval: TimeInterval
    }

    public init(
        configuration: EngineConfiguration,
        fetcher: Fetcher = URLSessionFetcher(),
        detector: ChangeDetector = RuleBasedDetector()
    ) {
        self.configuration = configuration
        self.fetcher = fetcher
        self.detector = detector
        self.watchStore = JSONDocumentStore(
            fileURL: configuration.storageDirectory.appendingPathComponent("watches.json")
        )
        self.statusStore = JSONDocumentStore(
            fileURL: configuration.storageDirectory.appendingPathComponent("state.json")
        )
        self.settingsStore = JSONDocumentStore(
            fileURL: configuration.storageDirectory.appendingPathComponent("settings.json")
        )
        self.defaultInterval = configuration.defaultInterval
        let (stream, continuation) = AsyncStream<WexydEvent>.makeStream()
        self.events = stream
        self.eventContinuation = continuation
    }

    deinit {
        eventContinuation.finish()
    }

    // MARK: - Lifecycle

    /// Lädt den persistierten Stand und startet die periodischen Checks.
    public func start() throws {
        watches = try watchStore.load() ?? []
        statuses = (try? statusStore.load()) ?? [:]
        if let settings = try? settingsStore.load() {
            defaultInterval = max(10, settings.defaultInterval)
        }

        if watches.isEmpty, !configuration.bootstrapWatches.isEmpty {
            watches = configuration.bootstrapWatches
            try watchStore.save(watches)
        }

        eventContinuation.yield(.watchListChanged(watches))
        rescheduleAll()
    }

    public func stop() {
        for task in checkLoops.values {
            task.cancel()
        }
        checkLoops.removeAll()
    }

    // MARK: - Watch-Verwaltung

    public func currentWatches() -> [Watch] {
        watches
    }

    public func status(for watchID: UUID) -> WatchStatus? {
        statuses[watchID]
    }

    public func addWatch(_ watch: Watch) throws {
        watches.append(watch)
        try watchStore.save(watches)
        eventContinuation.yield(.watchListChanged(watches))
        if watch.isEnabled {
            scheduleLoop(for: watch)
        }
    }

    public func updateWatch(_ watch: Watch) throws {
        guard let index = watches.firstIndex(where: { $0.id == watch.id }) else { return }
        let previous = watches[index]
        watches[index] = watch
        try watchStore.save(watches)

        // Bei neuer URL oder neuer Regel ist der alte Fingerprint bedeutungslos —
        // zurücksetzen, damit der nächste Check eine frische Baseline zieht
        // statt eine falsche "Änderung" zu melden.
        if previous.url != watch.url || previous.rule != watch.rule {
            statuses[watch.id] = WatchStatus()
            try? statusStore.save(statuses)
        }

        eventContinuation.yield(.watchListChanged(watches))
        checkLoops[watch.id]?.cancel()
        checkLoops[watch.id] = nil
        if watch.isEnabled {
            scheduleLoop(for: watch)
        }
    }

    public func removeWatch(id: UUID) throws {
        watches.removeAll { $0.id == id }
        statuses[id] = nil
        checkLoops[id]?.cancel()
        checkLoops[id] = nil
        try watchStore.save(watches)
        try statusStore.save(statuses)
        eventContinuation.yield(.watchListChanged(watches))
    }

    // MARK: - Einstellungen

    public func currentDefaultInterval() -> TimeInterval {
        defaultInterval
    }

    /// Setzt das globale Standardintervall (persistiert) und plant alle
    /// laufenden Watch-Loops neu.
    public func setDefaultInterval(_ interval: TimeInterval) throws {
        let clamped = max(10, interval)
        guard clamped != defaultInterval else { return }
        defaultInterval = clamped
        try settingsStore.save(PersistedSettings(defaultInterval: clamped))
        rescheduleAll()
    }

    // MARK: - Checks

    /// Stößt sofort einen Check aller aktiven Watches an (Menü: "Jetzt prüfen").
    public func checkAllNow() async {
        for watch in watches where watch.isEnabled {
            await runCheck(watch)
        }
    }

    private func rescheduleAll() {
        stop()
        for watch in watches where watch.isEnabled {
            scheduleLoop(for: watch)
        }
    }

    /// Pro Watch eine eigene Endlosschleife: prüfen, Intervall schlafen,
    /// wiederholen. `Task.sleep` statt Timer, weil das ohne RunLoop auskommt
    /// und damit auf jeder Plattform identisch funktioniert.
    private func scheduleLoop(for watch: Watch) {
        let interval = watch.effectiveInterval(default: defaultInterval)
        checkLoops[watch.id]?.cancel()
        checkLoops[watch.id] = Task { [weak self, id = watch.id] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.runCheckIfPresent(id: id)
                do {
                    try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                } catch {
                    return // cancelled
                }
            }
        }
    }

    private func runCheckIfPresent(id: UUID) async {
        guard let watch = watches.first(where: { $0.id == id }) else { return }
        await runCheck(watch)
    }

    private func runCheck(_ watch: Watch) async {
        eventContinuation.yield(.checkStarted(watch))

        var status = statuses[watch.id] ?? WatchStatus()
        let outcome: CheckOutcome
        do {
            let content = try await fetcher.fetch(watch.url)
            outcome = detector.assess(current: content, previous: status.lastSnapshot, watch: watch)
        } catch {
            outcome = .failed(String(describing: error))
        }

        status.lastCheckedAt = Date()
        switch outcome {
        case .initial(let snapshot):
            status.lastSnapshot = snapshot
            status.lastError = nil
        case .unchanged(let snapshot):
            status.lastSnapshot = snapshot
            status.lastError = nil
        case .changed(let snapshot, _):
            status.lastSnapshot = snapshot
            status.lastChangeAt = Date()
            status.lastError = nil
        case .failed(let message):
            // Snapshot unangetastet lassen: nach einem Ausfall wird wieder
            // gegen den letzten guten Stand verglichen.
            status.lastError = message
        }
        statuses[watch.id] = status
        try? statusStore.save(statuses)

        eventContinuation.yield(.checkCompleted(watch, outcome))
    }
}
