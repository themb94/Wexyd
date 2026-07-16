import XCTest
@testable import WexydCore

final class NoiseFilterTests: XCTestCase {
    func testMasksTimestampsDatesTimes() {
        XCTAssertEqual(NoiseFilter.normalize("Stand: 2026-07-15T10:00:00Z"), "Stand: ⟨ts⟩")
        XCTAssertEqual(NoiseFilter.normalize("Datum 15.07.2026"), "Datum ⟨date⟩")
        XCTAssertEqual(NoiseFilter.normalize("um 09:15 Uhr"), "um ⟨time⟩ Uhr")
    }

    func testMasksCountersIdsAndPercent() {
        XCTAssertEqual(NoiseFilter.normalize("1234 Aufrufe"), "⟨num⟩ Aufrufe")
        XCTAssertEqual(NoiseFilter.normalize("Rabatt 25 %"), "Rabatt ⟨pct⟩")
        XCTAssertEqual(NoiseFilter.normalize("session a1b2c3d4e5f60718"), "session ⟨id⟩")
    }

    func testMeaningfulContentDetection() {
        // Reiner Rausch-Block (nur Uhrzeit, Zähler, Satzzeichen) → verworfen.
        XCTAssertFalse(NoiseFilter.hasMeaningfulContent(NoiseFilter.normalize("15:04:22 · 3588")))
        // Block mit echten Wörtern bleibt erhalten, auch wenn Zahlen drinstehen.
        XCTAssertTrue(NoiseFilter.hasMeaningfulContent(NoiseFilter.normalize("Jetzt verfügbar 12 Stück")))
    }

    func testStableContentIsUnchangedDespiteNoise() {
        let a = NoiseFilter.normalize("Ausverkauft – aktualisiert 10:00:01, 3421 Aufrufe")
        let b = NoiseFilter.normalize("Ausverkauft – aktualisiert 10:05:47, 3588 Aufrufe")
        XCTAssertEqual(a, b)
    }
}

final class VisibleBlocksTests: XCTestCase {
    func testSplitsAtBlockLevelTags() {
        let html = "<div><h1>Titel</h1><p>Absatz eins</p><p>Absatz zwei</p></div>"
        XCTAssertEqual(HTMLTextExtractor.visibleBlocks(from: html), ["Titel", "Absatz eins", "Absatz zwei"])
    }

    func testInlineTagsStayInOneBlock() {
        let html = "<p>Leider <b>ausverkauft</b> heute</p>"
        XCTAssertEqual(HTMLTextExtractor.visibleBlocks(from: html), ["Leider ausverkauft heute"])
    }

    func testDropsInvisibleContent() {
        let html = "<script>var x=1</script><p>sichtbar</p><style>.a{}</style>"
        XCTAssertEqual(HTMLTextExtractor.visibleBlocks(from: html), ["sichtbar"])
    }
}

final class SmartContentDetectorTests: XCTestCase {
    private let detector = SmartContentDetector()
    private let watch = Watch(name: "Test", url: URL(string: "https://example.com")!, rule: .smartContent)

    private func content(_ body: String, status: Int = 200) -> FetchedContent {
        FetchedContent(body: Data(body.utf8), statusCode: status, contentType: "text/html")
    }

    private func snapshot(of outcome: CheckOutcome) -> WatchSnapshot {
        switch outcome {
        case .initial(let s), .unchanged(let s), .changed(let s, _):
            return s
        case .failed(let message):
            XCTFail("Unexpected failure: \(message)")
            return WatchSnapshot(fingerprint: "", fetchedAt: Date(), httpStatus: 0)
        }
    }

    func testNoiseOnlyChangesAreUnchanged() {
        // Gleicher Inhalt, aber tickende Uhr, Zähler und Session-ID unterscheiden sich.
        let page1 = """
        <html><body>
          <header>Session 0f8a2b1c9d4e6f70</header>
          <h1>Konzertkarten</h1>
          <p>Status: ausverkauft</p>
          <footer>Aktualisiert 2026-07-15T10:00:01Z · 4211 Besucher</footer>
        </body></html>
        """
        let page2 = """
        <html><body>
          <header>Session 77aa11bb22cc33dd</header>
          <h1>Konzertkarten</h1>
          <p>Status: ausverkauft</p>
          <footer>Aktualisiert 2026-07-15T10:03:48Z · 4530 Besucher</footer>
        </body></html>
        """
        let first = detector.assess(current: content(page1), previous: nil, watch: watch)
        guard case .initial = first else { return XCTFail("Expected .initial, got \(first)") }
        let second = detector.assess(current: content(page2), previous: snapshot(of: first), watch: watch)
        guard case .unchanged = second else { return XCTFail("Expected .unchanged, got \(second)") }
    }

    func testRelevantContentChangeIsDetected() {
        let soldOut = "<html><body><h1>Karten</h1><p>Status: ausverkauft</p></body></html>"
        let available = "<html><body><h1>Karten</h1><p>Status: verfügbar</p><a>Jetzt kaufen</a></body></html>"
        let first = detector.assess(current: content(soldOut), previous: nil, watch: watch)
        let second = detector.assess(current: content(available), previous: snapshot(of: first), watch: watch)
        guard case .changed(_, let description) = second else { return XCTFail("Expected .changed, got \(second)") }
        XCTAssertEqual(description.reason, .relevantContentChanged)
    }

    func testBlockReorderingIsNotAChange() {
        let a = "<ul><li>Alpha</li><li>Beta</li><li>Gamma</li></ul>"
        let b = "<ul><li>Gamma</li><li>Alpha</li><li>Beta</li></ul>"
        let first = detector.assess(current: content(a), previous: nil, watch: watch)
        let second = detector.assess(current: content(b), previous: snapshot(of: first), watch: watch)
        guard case .unchanged = second else { return XCTFail("Expected .unchanged, got \(second)") }
    }

    func testFingerprintHasSmartPrefix() {
        XCTAssertTrue(snapshot(of: detector.assess(current: content("<p>x</p>"), previous: nil, watch: watch)).fingerprint.hasPrefix("smart:"))
    }

    func testForeignFingerprintBecomesBaseline() {
        // Vorzustand aus anderer Regel (Roh-Hash) → keine falsche Änderung.
        let stale = WatchSnapshot(fingerprint: "deadbeefdeadbeef", fetchedAt: Date(), httpStatus: 200)
        let outcome = detector.assess(current: content("<p>neu</p>"), previous: stale, watch: watch)
        guard case .initial = outcome else { return XCTFail("Expected .initial, got \(outcome)") }
    }

    func testServerErrorIsFailure() {
        XCTAssertEqual(detector.assess(current: content("boom", status: 502), previous: nil, watch: watch), .failed("HTTP 502"))
    }
}
