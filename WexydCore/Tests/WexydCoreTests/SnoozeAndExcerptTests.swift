import XCTest
@testable import WexydCore

final class SnoozeTests: XCTestCase {
    func testNotSnoozedByDefault() {
        let watch = Watch(name: "T", url: URL(string: "https://example.com")!)
        XCTAssertFalse(watch.isSnoozed())
    }

    func testSnoozedWhileFuture() {
        var watch = Watch(name: "T", url: URL(string: "https://example.com")!)
        let now = Date()
        watch.snoozedUntil = now.addingTimeInterval(3600)
        XCTAssertTrue(watch.isSnoozed(at: now))
        XCTAssertFalse(watch.isSnoozed(at: now.addingTimeInterval(3601)))
    }

    func testSnoozeSurvivesRoundTrip() throws {
        var watch = Watch(name: "T", url: URL(string: "https://example.com")!)
        watch.snoozedUntil = Date(timeIntervalSince1970: 1_752_000_000)
        let store = JSONDocumentStore<[Watch]>(
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("snooze-\(UUID().uuidString).json")
        )
        try store.save([watch])
        XCTAssertEqual(try store.load(), [watch])
        try? FileManager.default.removeItem(at: store.fileURL)
    }

    func testOldJSONWithoutSnoozeStillDecodes() throws {
        // Simuliert eine Datei aus einer Version vor dem Snooze-Feld.
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("legacy-\(UUID().uuidString).json")
        let legacy = """
        {
          "schemaVersion": 1,
          "payload": [
            {
              "id": "\(UUID().uuidString)",
              "name": "Alt",
              "url": "https://example.com",
              "isEnabled": true,
              "rule": { "smartContent": {} }
            }
          ]
        }
        """
        try legacy.write(to: fileURL, atomically: true, encoding: .utf8)
        let store = JSONDocumentStore<[Watch]>(fileURL: fileURL)
        let loaded = try store.load()
        XCTAssertEqual(loaded?.first?.name, "Alt")
        XCTAssertNil(loaded?.first?.snoozedUntil)
        try? FileManager.default.removeItem(at: fileURL)
    }
}

final class ExcerptTests: XCTestCase {
    func testClipCollapsesWhitespace() {
        XCTAssertEqual(WatchSnapshot.clip("  a   b\n\tc  "), "a b c")
    }

    func testClipTruncatesLongText() {
        let long = String(repeating: "x", count: WatchSnapshot.excerptLimit + 50)
        let clipped = WatchSnapshot.clip(long)
        XCTAssertEqual(clipped.count, WatchSnapshot.excerptLimit + 1) // +1 für das „…"
        XCTAssertTrue(clipped.hasSuffix("…"))
    }

    func testSnapshotStoresClippedExcerpt() {
        let snapshot = WatchSnapshot(fingerprint: "x", fetchedAt: Date(), httpStatus: 200, excerpt: "  viel   Text  ")
        XCTAssertEqual(snapshot.excerpt, "viel Text")
    }

    func testSmartDetectorProvidesBeforeAndAfterExcerpts() {
        let detector = SmartContentDetector()
        let watch = Watch(name: "T", url: URL(string: "https://example.com")!, rule: .smartContent)
        let soldOut = FetchedContent(body: Data("<h1>Karten</h1><p>ausverkauft</p>".utf8), statusCode: 200, contentType: "text/html")
        let available = FetchedContent(body: Data("<h1>Karten</h1><p>verfügbar</p>".utf8), statusCode: 200, contentType: "text/html")

        guard case .initial(let base) = detector.assess(current: soldOut, previous: nil, watch: watch) else {
            return XCTFail("Expected .initial")
        }
        guard case .changed(_, let description) = detector.assess(current: available, previous: base, watch: watch) else {
            return XCTFail("Expected .changed")
        }
        XCTAssertEqual(description.previousExcerpt, "Karten · ausverkauft")
        XCTAssertEqual(description.currentExcerpt, "Karten · verfügbar")
    }
}
