import Foundation
import XCTest
@testable import EnClip

final class EntryRepositoryTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("EnClipTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    func testOldestUnpinnedEntryIsEvicted() throws {
        let repository = try makeRepository()
        let baseDate = Date(timeIntervalSince1970: 1_000)

        try repository.insert(makeEntry(index: 0, date: baseDate), maximumUnpinnedEntries: 2)
        try repository.insert(makeEntry(index: 1, date: baseDate.addingTimeInterval(1)), maximumUnpinnedEntries: 2)
        try repository.insert(makeEntry(index: 2, date: baseDate.addingTimeInterval(2)), maximumUnpinnedEntries: 2)

        let rows = try repository.fetchMetadata()
        XCTAssertEqual(rows.map(\.sourceAppName), ["App 2", "App 1"])
        XCTAssertEqual(try repository.count(), 2)
    }

    func testMetadataPersistsAcrossReopen() throws {
        let databaseURL = temporaryDirectory.appendingPathComponent("history.sqlite3")
        do {
            let repository = try EntryRepository(databaseURL: databaseURL)
            try repository.insert(makeEntry(index: 7, date: Date()), maximumUnpinnedEntries: 50)
        }

        let reopened = try EntryRepository(databaseURL: databaseURL)
        let row = try XCTUnwrap(reopened.fetchMetadata().first)
        XCTAssertEqual(row.sourceAppName, "App 7")
        XCTAssertEqual(row.contentTypes, ["public.utf8-plain-text"])
        XCTAssertEqual(row.byteSize, 8)
        let stored = try XCTUnwrap(reopened.fetchEncryptedEntries().first)
        XCTAssertEqual(stored.envelope.nonce, Data(repeating: 5, count: 12))
        XCTAssertEqual(stored.metadata.id, row.id)
    }

    func testPinnedEntryIsExemptFromEviction() throws {
        let repository = try makeRepository()
        let baseDate = Date(timeIntervalSince1970: 2_000)
        try repository.insert(makeEntry(index: 0, date: baseDate, isPinned: true), maximumUnpinnedEntries: 1)
        try repository.insert(makeEntry(index: 1, date: baseDate.addingTimeInterval(1)), maximumUnpinnedEntries: 1)
        try repository.insert(makeEntry(index: 2, date: baseDate.addingTimeInterval(2)), maximumUnpinnedEntries: 1)

        let rows = try repository.fetchMetadata()
        XCTAssertEqual(rows.map(\.sourceAppName), ["App 2", "App 0"])
        XCTAssertEqual(rows.map(\.isPinned), [false, true])
    }

    func testLoweringMaximumEvictsImmediately() throws {
        let repository = try makeRepository()
        let baseDate = Date(timeIntervalSince1970: 3_000)
        for index in 0..<4 {
            try repository.insert(
                makeEntry(index: index, date: baseDate.addingTimeInterval(Double(index))),
                maximumUnpinnedEntries: 50
            )
        }

        try repository.enforceMaximumUnpinnedEntries(2)

        XCTAssertEqual(try repository.fetchMetadata().map(\.sourceAppName), ["App 3", "App 2"])
    }

    func testNewRepositoryUsesCurrentCryptoContextVersion() throws {
        let repository = try makeRepository()
        XCTAssertEqual(try repository.cryptoContextVersion(), 2)
    }

    func testPinUpdateAndClearAll() throws {
        let repository = try makeRepository()
        let entry = makeEntry(index: 4, date: Date())
        try repository.insert(entry, maximumUnpinnedEntries: 50)

        try repository.setPinned(true, id: entry.metadata.id)
        XCTAssertTrue(try XCTUnwrap(repository.fetchMetadata().first).isPinned)

        try repository.clearAll()
        XCTAssertEqual(try repository.count(), 0)
    }

    private func makeRepository() throws -> EntryRepository {
        try EntryRepository(databaseURL: temporaryDirectory.appendingPathComponent("history.sqlite3"))
    }

    private func makeEntry(index: Int, date: Date, isPinned: Bool = false) -> StoredEncryptedEntry {
        StoredEncryptedEntry(
            metadata: ClipboardMetadata(
                id: UUID(),
                capturedAt: date,
                sourceBundleID: "test.app.\(index)",
                sourceAppName: "App \(index)",
                contentTypes: ["public.utf8-plain-text"],
                byteSize: 8,
                isPinned: isPinned
            ),
            envelope: EncryptedEnvelope(
                version: 1,
                ephemeralPublicKey: Data([1, 2, 3]),
                hkdfSalt: Data(repeating: 4, count: 32),
                nonce: Data(repeating: 5, count: 12),
                ciphertext: Data([6, 7, 8]),
                tag: Data(repeating: 9, count: 16)
            )
        )
    }
}
