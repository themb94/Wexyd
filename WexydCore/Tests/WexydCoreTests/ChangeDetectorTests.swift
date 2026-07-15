import XCTest
@testable import WexydCore

final class ChangeDetectorTests: XCTestCase {
    private let watch = Watch(name: "Test", url: URL(string: "https://example.com")!)
    private let detector = RawHashDetector()

    private func content(_ body: String, status: Int = 200) -> FetchedContent {
        FetchedContent(body: Data(body.utf8), statusCode: status, contentType: "text/html")
    }

    func testFirstCheckIsInitial() {
        let outcome = detector.assess(current: content("hello"), previous: nil, watch: watch)
        guard case .initial = outcome else {
            return XCTFail("Expected .initial, got \(outcome)")
        }
    }

    func testSameBodyIsUnchanged() {
        guard case .initial(let snapshot) = detector.assess(current: content("hello"), previous: nil, watch: watch) else {
            return XCTFail("Expected .initial")
        }
        let outcome = detector.assess(current: content("hello"), previous: snapshot, watch: watch)
        guard case .unchanged = outcome else {
            return XCTFail("Expected .unchanged, got \(outcome)")
        }
    }

    func testDifferentBodyIsChanged() {
        guard case .initial(let snapshot) = detector.assess(current: content("ausverkauft"), previous: nil, watch: watch) else {
            return XCTFail("Expected .initial")
        }
        let outcome = detector.assess(current: content("verfügbar"), previous: snapshot, watch: watch)
        guard case .changed = outcome else {
            return XCTFail("Expected .changed, got \(outcome)")
        }
    }

    func testServerErrorIsFailureNotChange() {
        guard case .initial(let snapshot) = detector.assess(current: content("ok"), previous: nil, watch: watch) else {
            return XCTFail("Expected .initial")
        }
        let outcome = detector.assess(current: content("Service Unavailable", status: 503), previous: snapshot, watch: watch)
        XCTAssertEqual(outcome, .failed("HTTP 503"))
    }

    func testFingerprintIsStable() {
        let data = Data("Wexyd".utf8)
        XCTAssertEqual(FNV1a.hexDigest(data), FNV1a.hexDigest(data))
        XCTAssertNotEqual(FNV1a.hexDigest(data), FNV1a.hexDigest(Data("wexyd".utf8)))
    }
}
