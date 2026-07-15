import XCTest
@testable import WexydCore

final class PersistenceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WexydTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testLoadReturnsNilForMissingFile() throws {
        let store = JSONDocumentStore<[Watch]>(fileURL: directory.appendingPathComponent("watches.json"))
        XCTAssertNil(try store.load())
    }

    func testWatchListRoundTrip() throws {
        let store = JSONDocumentStore<[Watch]>(fileURL: directory.appendingPathComponent("watches.json"))
        let watches = [
            Watch(name: "Tickets", url: URL(string: "https://example.com/tickets")!, rule: .keywordDisappears("ausverkauft")),
            Watch(name: "Shop", url: URL(string: "https://example.com/shop")!, checkInterval: 60, rule: .cssSelector("#stock")),
        ]
        try store.save(watches)
        XCTAssertEqual(try store.load(), watches)
    }

    func testStatusRoundTripPreservesDates() throws {
        let store = JSONDocumentStore<[UUID: WatchStatus]>(fileURL: directory.appendingPathComponent("state.json"))
        let id = UUID()
        // ISO-8601 hat Sekunden-Auflösung — auf ganze Sekunden runden.
        let date = Date(timeIntervalSince1970: 1_752_000_000)
        let status = WatchStatus(
            lastSnapshot: WatchSnapshot(fingerprint: "abc123", fetchedAt: date, httpStatus: 200),
            lastCheckedAt: date,
            lastChangeAt: nil,
            lastError: nil
        )
        try store.save([id: status])
        XCTAssertEqual(try store.load(), [id: status])
    }

    func testSaveOverwritesAtomically() throws {
        let store = JSONDocumentStore<[Watch]>(fileURL: directory.appendingPathComponent("watches.json"))
        try store.save([Watch(name: "Erste", url: URL(string: "https://example.com/1")!)])
        let second = [Watch(name: "Zweite", url: URL(string: "https://example.com/2")!)]
        try store.save(second)
        XCTAssertEqual(try store.load(), second)
    }

    func testNewerSchemaIsRejected() throws {
        let fileURL = directory.appendingPathComponent("watches.json")
        let writer = JSONDocumentStore<[Watch]>(fileURL: fileURL, schemaVersion: 99)
        try writer.save([])
        let reader = JSONDocumentStore<[Watch]>(fileURL: fileURL, schemaVersion: 1)
        XCTAssertThrowsError(try reader.load()) { error in
            XCTAssertEqual(error as? StoreError, .incompatibleSchema(found: 99, supported: 1))
        }
    }
}
