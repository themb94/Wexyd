import XCTest
@testable import WexydCore

/// Stub-Fetcher: liefert pro Aufruf nacheinander die vorgegebenen Antworten.
private struct SequenceFetcher: Fetcher {
    let bodies: [String]
    let counter = Counter()

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func next() -> Int {
            lock.lock()
            defer { lock.unlock() }
            let current = value
            value += 1
            return current
        }
    }

    func fetch(_ url: URL) async throws -> FetchedContent {
        let index = min(counter.next(), bodies.count - 1)
        return FetchedContent(body: Data(bodies[index].utf8), statusCode: 200, contentType: "text/html")
    }
}

final class EngineTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WexydEngineTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testBootstrapSeedsAndDetectsChangeAcrossChecks() async throws {
        let watch = Watch(name: "Test", url: URL(string: "https://example.com")!)
        let config = EngineConfiguration(
            storageDirectory: directory,
            defaultInterval: 3600,
            bootstrapWatches: [watch]
        )
        let engine = WexydEngine(
            configuration: config,
            fetcher: SequenceFetcher(bodies: ["ausverkauft", "ausverkauft", "verfügbar"])
        )
        try await engine.start()
        await engine.stop() // periodische Loops aus, wir prüfen manuell

        let loaded = await engine.currentWatches()
        XCTAssertEqual(loaded, [watch], "Bootstrap-Watch muss angelegt werden")

        // Der Scheduler hat beim Start bereits Check 1 (initial) angestoßen —
        // dessen Timing ist hier nicht deterministisch, daher manuell prüfen:
        await engine.checkAllNow() // "ausverkauft" → initial oder unchanged
        await engine.checkAllNow() // "ausverkauft" → unchanged
        await engine.checkAllNow() // "verfügbar"  → changed

        let status = await engine.status(for: watch.id)
        XCTAssertNotNil(status?.lastChangeAt, "Wechsel des Inhalts muss als Änderung erfasst sein")
        XCTAssertNil(status?.lastError)

        // Neustart-Sicherheit: neue Engine-Instanz sieht denselben Stand.
        let engine2 = WexydEngine(configuration: config, fetcher: SequenceFetcher(bodies: ["verfügbar"]))
        try await engine2.start()
        await engine2.stop()
        let restored = await engine2.currentWatches()
        XCTAssertEqual(restored, [watch])
        let restoredStatus = await engine2.status(for: watch.id)
        XCTAssertEqual(restoredStatus?.lastSnapshot?.fingerprint, status?.lastSnapshot?.fingerprint)
    }
}
