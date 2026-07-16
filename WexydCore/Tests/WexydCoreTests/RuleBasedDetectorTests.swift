import XCTest
@testable import WexydCore

final class RuleBasedDetectorTests: XCTestCase {
    private let detector = RuleBasedDetector()

    private func content(_ body: String, status: Int = 200) -> FetchedContent {
        FetchedContent(body: Data(body.utf8), statusCode: status, contentType: "text/html")
    }

    private func watch(rule: DetectionRule) -> Watch {
        Watch(name: "Test", url: URL(string: "https://example.com")!, rule: rule)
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

    func testKeywordDisappearsTriggersOnlyInThatDirection() {
        let watch = watch(rule: .keywordDisappears("ausverkauft"))

        // Baseline: Keyword vorhanden.
        let first = detector.assess(current: content("<p>Leider Ausverkauft</p>"), previous: nil, watch: watch)
        guard case .initial = first else { return XCTFail("Expected .initial, got \(first)") }

        // Unverändert vorhanden → kein Alarm.
        let second = detector.assess(current: content("<p>immer noch AUSVERKAUFT!</p>"), previous: snapshot(of: first), watch: watch)
        guard case .unchanged = second else { return XCTFail("Expected .unchanged, got \(second)") }

        // Keyword weg → Alarm.
        let third = detector.assess(current: content("<p>Jetzt bestellen</p>"), previous: snapshot(of: second), watch: watch)
        guard case .changed(_, let description) = third else { return XCTFail("Expected .changed, got \(third)") }
        XCTAssertEqual(description.reason, .keywordDisappeared("ausverkauft"))

        // Rückweg (wieder ausverkauft) → Baseline aktualisieren, kein Alarm.
        let fourth = detector.assess(current: content("<p>ausverkauft</p>"), previous: snapshot(of: third), watch: watch)
        guard case .unchanged = fourth else { return XCTFail("Expected .unchanged, got \(fourth)") }

        // Und wieder weg → erneut Alarm.
        let fifth = detector.assess(current: content("<p>verfügbar</p>"), previous: snapshot(of: fourth), watch: watch)
        guard case .changed = fifth else { return XCTFail("Expected .changed, got \(fifth)") }
    }

    func testKeywordAppearsTriggersWhenKeywordShowsUp() {
        let watch = watch(rule: .keywordAppears("verfügbar"))

        let first = detector.assess(current: content("<p>ausverkauft</p>"), previous: nil, watch: watch)
        guard case .initial = first else { return XCTFail("Expected .initial, got \(first)") }

        let second = detector.assess(current: content("<p>Wieder verfügbar!</p>"), previous: snapshot(of: first), watch: watch)
        guard case .changed(_, let description) = second else { return XCTFail("Expected .changed, got \(second)") }
        XCTAssertEqual(description.reason, .keywordAppeared("verfügbar"))
    }

    func testKeywordInScriptDoesNotCount() {
        let watch = watch(rule: .keywordAppears("verfügbar"))
        let html = "<script>render(\"verfügbar\")</script><p>ausverkauft</p>"
        let outcome = detector.assess(current: content(html), previous: nil, watch: watch)
        XCTAssertEqual(snapshot(of: outcome).fingerprint, "keyword:absent")
    }

    func testStaleRawFingerprintBecomesNewBaselineWithoutAlarm() {
        // Vorzustand stammt von .anyChange (Roh-Hash) — nach Regelwechsel darf
        // daraus kein falscher Alarm entstehen.
        let watch = watch(rule: .keywordDisappears("ausverkauft"))
        let stale = WatchSnapshot(fingerprint: "a1b2c3d4e5f60718", fetchedAt: Date(), httpStatus: 200)
        let outcome = detector.assess(current: content("<p>Jetzt bestellen</p>"), previous: stale, watch: watch)
        guard case .initial = outcome else { return XCTFail("Expected .initial, got \(outcome)") }
    }

    func testServerErrorIsFailure() {
        let watch = watch(rule: .keywordDisappears("ausverkauft"))
        let outcome = detector.assess(current: content("kaputt", status: 500), previous: nil, watch: watch)
        XCTAssertEqual(outcome, .failed("HTTP 500"))
    }

    func testAnyChangeFallsBackToRawHash() {
        let watch = watch(rule: .anyChange)
        let first = detector.assess(current: content("a"), previous: nil, watch: watch)
        let second = detector.assess(current: content("b"), previous: snapshot(of: first), watch: watch)
        guard case .changed = second else { return XCTFail("Expected .changed, got \(second)") }
    }
}
