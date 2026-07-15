import XCTest
@testable import WexydCore

final class CSSSelectorDetectorTests: XCTestCase {
    private func content(_ body: String, status: Int = 200) -> FetchedContent {
        FetchedContent(body: Data(body.utf8), statusCode: status, contentType: "text/html")
    }

    private func watch(_ selector: String) -> Watch {
        Watch(name: "Test", url: URL(string: "https://example.com")!, rule: .cssSelector(selector))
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

    func testExtractsOnlySelectedElement() throws {
        let html = """
        <html><body>
          <div id="ad">Wechselnde Werbung 12:00</div>
          <div id="stock">Ausverkauft</div>
        </body></html>
        """
        XCTAssertEqual(try CSSSelectorDetector.extract(selector: "#stock", from: html), "Ausverkauft")
    }

    func testChangeInSelectedRegionIsDetected() {
        let detector = CSSSelectorDetector(selector: "#stock")
        let soldOut = "<body><div id=\"ad\">A</div><div id=\"stock\">Ausverkauft</div></body>"
        let available = "<body><div id=\"ad\">B</div><div id=\"stock\">Verfügbar</div></body>"
        let first = detector.assess(current: content(soldOut), previous: nil, watch: watch("#stock"))
        guard case .initial = first else { return XCTFail("Expected .initial, got \(first)") }
        let second = detector.assess(current: content(available), previous: snapshot(of: first), watch: watch("#stock"))
        guard case .changed = second else { return XCTFail("Expected .changed, got \(second)") }
    }

    func testChangeOutsideSelectedRegionIsIgnored() {
        let detector = CSSSelectorDetector(selector: "#stock")
        let page1 = "<body><div id=\"ad\">Werbung A</div><div id=\"stock\">Ausverkauft</div></body>"
        let page2 = "<body><div id=\"ad\">Werbung B</div><div id=\"stock\">Ausverkauft</div></body>"
        let first = detector.assess(current: content(page1), previous: nil, watch: watch("#stock"))
        let second = detector.assess(current: content(page2), previous: snapshot(of: first), watch: watch("#stock"))
        guard case .unchanged = second else { return XCTFail("Expected .unchanged, got \(second)") }
    }

    func testElementAppearingIsAChange() {
        let detector = CSSSelectorDetector(selector: ".buy-button")
        let without = "<body><p>Ausverkauft</p></body>"
        let with = "<body><p>Verfügbar</p><button class=\"buy-button\">In den Warenkorb</button></body>"
        let first = detector.assess(current: content(without), previous: nil, watch: watch(".buy-button"))
        // Ohne Treffer: leerer Extrakt als Baseline.
        let second = detector.assess(current: content(with), previous: snapshot(of: first), watch: watch(".buy-button"))
        guard case .changed = second else { return XCTFail("Expected .changed, got \(second)") }
    }

    func testFingerprintHasCssPrefix() {
        let detector = CSSSelectorDetector(selector: "#stock")
        let outcome = detector.assess(current: content("<div id=\"stock\">x</div>"), previous: nil, watch: watch("#stock"))
        XCTAssertTrue(snapshot(of: outcome).fingerprint.hasPrefix("css:"))
    }

    func testInvalidSelectorIsFailure() {
        let detector = CSSSelectorDetector(selector: "###")
        let outcome = detector.assess(current: content("<div>x</div>"), previous: nil, watch: watch("###"))
        guard case .failed = outcome else { return XCTFail("Expected .failed, got \(outcome)") }
    }

    func testServerErrorIsFailure() {
        let detector = CSSSelectorDetector(selector: "#stock")
        XCTAssertEqual(detector.assess(current: content("boom", status: 503), previous: nil, watch: watch("#stock")), .failed("HTTP 503"))
    }

    func testRoutedThroughRuleBasedDetector() {
        let ruleBased = RuleBasedDetector()
        let w = watch("#stock")
        let first = ruleBased.assess(current: content("<div id=\"stock\">Ausverkauft</div>"), previous: nil, watch: w)
        let second = ruleBased.assess(current: content("<div id=\"stock\">Verfügbar</div>"), previous: snapshot(of: first), watch: w)
        guard case .changed = second else { return XCTFail("Expected .changed, got \(second)") }
    }
}
