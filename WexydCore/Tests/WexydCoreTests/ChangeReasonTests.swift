import XCTest
@testable import WexydCore

final class ChangeReasonTests: XCTestCase {
    func testEnglishSummariesAreTheBaseLanguageFallback() {
        XCTAssertEqual(ChangeReason.contentChanged.englishSummary, "The page content changed.")
        XCTAssertEqual(ChangeReason.relevantContentChanged.englishSummary, "The relevant page content changed.")
        XCTAssertEqual(ChangeReason.keywordAppeared("available").englishSummary, "“available” appeared on the page.")
        XCTAssertEqual(ChangeReason.keywordDisappeared("sold out").englishSummary, "“sold out” disappeared from the page.")
        XCTAssertEqual(ChangeReason.regionChanged(selector: "#stock").englishSummary, "The monitored area (“#stock”) changed.")
    }

    func testDescriptionSummaryDelegatesToReason() {
        let description = ChangeDescription(reason: .keywordAppeared("verfügbar"))
        XCTAssertEqual(description.summary, ChangeReason.keywordAppeared("verfügbar").englishSummary)
    }
}
