import Foundation
import SQLite3

final class EntryRepository {
    private var database: OpaquePointer?
    private let databaseURL: URL

    init(databaseURL: URL) throws {
        self.databaseURL = databaseURL
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        guard sqlite3_open_v2(
            databaseURL.path,
            &database,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK else {
            throw StoreError.sqlite(message: lastError)
        }
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA synchronous=FULL")
        try execute("PRAGMA busy_timeout=3000")
        try migrate()
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: databaseURL.path)
    }

    deinit {
        sqlite3_close(database)
    }

    func insert(_ entry: StoredEncryptedEntry, maximumUnpinnedEntries: Int) throws {
        try transaction {
            let sql = """
                INSERT INTO entries (
                    id, captured_at, source_bundle_id, source_app_name, content_types,
                    byte_size, is_pinned, envelope_version, ephemeral_public_key,
                    hkdf_salt, nonce, ciphertext, tag
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """
            let statement = try prepare(sql)
            defer { sqlite3_finalize(statement) }
            let metadata = entry.metadata
            let contentTypes = try JSONEncoder().encode(metadata.contentTypes)
            bind(metadata.id.uuidString, at: 1, to: statement)
            sqlite3_bind_double(statement, 2, metadata.capturedAt.timeIntervalSince1970)
            bind(metadata.sourceBundleID, at: 3, to: statement)
            bind(metadata.sourceAppName, at: 4, to: statement)
            bind(contentTypes, at: 5, to: statement)
            sqlite3_bind_int64(statement, 6, sqlite3_int64(metadata.byteSize))
            sqlite3_bind_int(statement, 7, metadata.isPinned ? 1 : 0)
            sqlite3_bind_int(statement, 8, Int32(entry.envelope.version))
            bind(entry.envelope.ephemeralPublicKey, at: 9, to: statement)
            bind(entry.envelope.hkdfSalt, at: 10, to: statement)
            bind(entry.envelope.nonce, at: 11, to: statement)
            bind(entry.envelope.ciphertext, at: 12, to: statement)
            bind(entry.envelope.tag, at: 13, to: statement)
            try stepDone(statement)
            try evict(maximumUnpinnedEntries: maximumUnpinnedEntries)
        }
    }

    func fetchMetadata() throws -> [ClipboardMetadata] {
        let statement = try prepare("""
            SELECT id, captured_at, source_bundle_id, source_app_name,
                   content_types, byte_size, is_pinned
            FROM entries ORDER BY captured_at DESC
            """)
        defer { sqlite3_finalize(statement) }
        var rows: [ClipboardMetadata] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard
                let id = UUID(uuidString: text(statement, column: 0) ?? ""),
                let appName = text(statement, column: 3),
                let typesData = blob(statement, column: 4)
            else { throw StoreError.corruptRow }
            let types = try JSONDecoder().decode([String].self, from: typesData)
            rows.append(ClipboardMetadata(
                id: id,
                capturedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 1)),
                sourceBundleID: text(statement, column: 2),
                sourceAppName: appName,
                contentTypes: types,
                byteSize: Int(sqlite3_column_int64(statement, 5)),
                isPinned: sqlite3_column_int(statement, 6) != 0
            ))
        }
        return rows
    }

    func fetchEncryptedEntries() throws -> [StoredEncryptedEntry] {
        let statement = try prepare("""
            SELECT id, captured_at, source_bundle_id, source_app_name, content_types,
                   byte_size, is_pinned, envelope_version, ephemeral_public_key,
                   hkdf_salt, nonce, ciphertext, tag
            FROM entries ORDER BY captured_at DESC
            """)
        defer { sqlite3_finalize(statement) }
        var rows: [StoredEncryptedEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard
                let id = UUID(uuidString: text(statement, column: 0) ?? ""),
                let appName = text(statement, column: 3),
                let typesData = blob(statement, column: 4),
                let publicKey = blob(statement, column: 8),
                let salt = blob(statement, column: 9),
                let nonce = blob(statement, column: 10),
                let ciphertext = blob(statement, column: 11),
                let tag = blob(statement, column: 12)
            else { throw StoreError.corruptRow }
            let metadata = ClipboardMetadata(
                id: id,
                capturedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 1)),
                sourceBundleID: text(statement, column: 2),
                sourceAppName: appName,
                contentTypes: try JSONDecoder().decode([String].self, from: typesData),
                byteSize: Int(sqlite3_column_int64(statement, 5)),
                isPinned: sqlite3_column_int(statement, 6) != 0
            )
            rows.append(StoredEncryptedEntry(
                metadata: metadata,
                envelope: EncryptedEnvelope(
                    version: Int(sqlite3_column_int(statement, 7)),
                    ephemeralPublicKey: publicKey,
                    hkdfSalt: salt,
                    nonce: nonce,
                    ciphertext: ciphertext,
                    tag: tag
                )
            ))
        }
        return rows
    }

    func count() throws -> Int {
        let statement = try prepare("SELECT COUNT(*) FROM entries")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw StoreError.sqlite(message: lastError) }
        return Int(sqlite3_column_int64(statement, 0))
    }

    func enforceMaximumUnpinnedEntries(_ maximum: Int) throws {
        try transaction {
            try evict(maximumUnpinnedEntries: maximum)
        }
    }

    func setPinned(_ isPinned: Bool, id: UUID) throws {
        let statement = try prepare("UPDATE entries SET is_pinned = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, isPinned ? 1 : 0)
        bind(id.uuidString, at: 2, to: statement)
        try stepDone(statement)
    }

    func clearAll() throws {
        try execute("DELETE FROM entries")
        try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        try execute("VACUUM")
    }

    func cryptoContextVersion() throws -> Int {
        let statement = try prepare("PRAGMA user_version")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw StoreError.sqlite(message: lastError)
        }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func migrate() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS entries (
                id TEXT PRIMARY KEY NOT NULL,
                captured_at REAL NOT NULL,
                source_bundle_id TEXT,
                source_app_name TEXT NOT NULL,
                content_types BLOB NOT NULL,
                byte_size INTEGER NOT NULL CHECK(byte_size >= 0),
                is_pinned INTEGER NOT NULL DEFAULT 0 CHECK(is_pinned IN (0, 1)),
                envelope_version INTEGER NOT NULL,
                ephemeral_public_key BLOB NOT NULL,
                hkdf_salt BLOB NOT NULL,
                nonce BLOB NOT NULL,
                ciphertext BLOB NOT NULL,
                tag BLOB NOT NULL
            )
            """)
        try execute("CREATE INDEX IF NOT EXISTS entries_captured_at ON entries(captured_at DESC)")
        try execute("CREATE INDEX IF NOT EXISTS entries_eviction ON entries(is_pinned, captured_at)")
        if try cryptoContextVersion() == 0 {
            try execute("PRAGMA user_version=2")
        }
    }

    private func evict(maximumUnpinnedEntries: Int) throws {
        let statement = try prepare("""
            DELETE FROM entries WHERE id IN (
                SELECT id FROM entries WHERE is_pinned = 0
                ORDER BY captured_at DESC LIMIT -1 OFFSET ?
            )
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, sqlite3_int64(max(1, maximumUnpinnedEntries)))
        try stepDone(statement)
    }

    private func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw StoreError.sqlite(message: lastError)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            throw StoreError.sqlite(message: lastError)
        }
        return statement
    }

    private func stepDone(_ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw StoreError.sqlite(message: lastError)
        }
    }

    private func bind(_ value: String?, at index: Int32, to statement: OpaquePointer) {
        guard let value else {
            sqlite3_bind_null(statement, index)
            return
        }
        sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
    }

    private func bind(_ data: Data, at index: Int32, to statement: OpaquePointer) {
        _ = data.withUnsafeBytes { bytes in
            sqlite3_bind_blob(statement, index, bytes.baseAddress, Int32(bytes.count), sqliteTransient)
        }
    }

    private func text(_ statement: OpaquePointer, column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        return String(cString: pointer)
    }

    private func blob(_ statement: OpaquePointer, column: Int32) -> Data? {
        let count = Int(sqlite3_column_bytes(statement, column))
        guard count >= 0 else { return nil }
        if count == 0 { return Data() }
        guard let pointer = sqlite3_column_blob(statement, column) else { return nil }
        return Data(bytes: pointer, count: count)
    }

    private var lastError: String {
        database.flatMap { sqlite3_errmsg($0) }.map(String.init(cString:)) ?? "unknown SQLite error"
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum StoreError: LocalizedError {
    case sqlite(message: String)
    case corruptRow

    var errorDescription: String? {
        switch self {
        case .sqlite(let message): return "Database error: \(message)"
        case .corruptRow: return "The encrypted history contains a corrupt metadata row."
        }
    }
}
