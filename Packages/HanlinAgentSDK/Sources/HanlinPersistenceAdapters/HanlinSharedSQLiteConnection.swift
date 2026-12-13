import Foundation
#if canImport(Darwin)
import SQLite3
#else
import CSQLite
#endif
import HanlinHostContracts
#if canImport(Darwin)
import Darwin
#endif

/// After construction, the store holds its exact access lease's mutex for every operation,
/// including the entire transaction. That also protects synchronous original-writer callbacks
/// on their caller's isolation. Distinct connections serialize through SQLite.
final class HanlinSharedSQLiteConnection: @unchecked Sendable {
    enum Value {
        case text(String), integer(Int64), real(Double), blob(Data), null
        var string: String { get throws { guard case .text(let value) = self else { throw HanlinHostError.invalidRecord }; return value } }
        var int: Int64 { get throws { guard case .integer(let value) = self else { throw HanlinHostError.invalidRecord }; return value } }
        var number: Double {
            get throws {
                switch self { case .real(let value): return value
                case .integer(let value): return Double(value)
                default: throw HanlinHostError.invalidRecord }
            }
        }
        var data: Data { get throws { guard case .blob(let value) = self else { throw HanlinHostError.invalidRecord }; return value } }
    }
    private var database: OpaquePointer?
    let url: URL

    init(directory: URL) throws {
        guard directory.isFileURL else { throw HanlinHostError.invalidArguments }
        let directory = try Self.canonicalDirectory(directory.standardizedFileURL)
        try Self.rejectLinks(directory)
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.complete
        #endif
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: attributes)
        url = directory.appendingPathComponent("conversations.sqlite3", isDirectory: false)
        for suffix in ["", "-wal", "-shm"] { try Self.rejectLinks(URL(fileURLWithPath: url.path + suffix)) }
        let result = sqlite3_open_v2(url.path, &database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_NOFOLLOW, nil)
        guard result == SQLITE_OK else {
            if let database { sqlite3_close_v2(database) }
            database = nil
            throw HanlinHostError.invalidRecord
        }
        do {
            sqlite3_extended_result_codes(database, 1)
            sqlite3_busy_timeout(database, 5_000)
            let mode = try rows("PRAGMA journal_mode=WAL")
            guard try mode.first?.first?.string.lowercased() == "wal" else { throw HanlinHostError.invalidRecord }
            try execute("PRAGMA synchronous=FULL")
            try execute("PRAGMA foreign_keys=ON")
            try execute("PRAGMA trusted_schema=OFF")
            try execute("PRAGMA wal_autocheckpoint=1000")
            try transaction(write: true) {
                let version = try rows("PRAGMA user_version").first?.first?.int ?? 0
                guard (0...3).contains(version) else { throw HanlinHostError.unsupportedVersion }
                if version == 0 {
                    try schema()
                } else if version == 1 {
                    try upgradeMigrationOwners()
                }
                if version < 3 {
                    try execute("""
                        CREATE TABLE legacy_cutovers(conversation_id TEXT PRIMARY KEY, scope_key TEXT NOT NULL, host_key TEXT NOT NULL,
                          migration_id TEXT NOT NULL, generation INTEGER NOT NULL CHECK(generation>=0),
                          phase INTEGER NOT NULL CHECK(phase BETWEEN 0 AND 3), UNIQUE(scope_key,migration_id))
                        """)
                    try execute("PRAGMA user_version=3")
                }
                // This additive field is readable by existing v3 clients. Even a
                // connection opened before the upgrade assigns a fresh identity on INSERT.
                // Stamp existing rows once in the same transaction as the trigger, so
                // the empty column default never becomes an observable committed identity.
                if try rows("""
                    SELECT 1 FROM sqlite_master WHERE type='trigger' AND name='stamp_conversation_publication'
                    """).isEmpty {
                    try execute("ALTER TABLE conversations ADD COLUMN publication BLOB NOT NULL DEFAULT X''")
                    try execute("UPDATE conversations SET publication=randomblob(16)")
                    try execute("""
                        CREATE TRIGGER stamp_conversation_publication AFTER INSERT ON conversations BEGIN
                          UPDATE conversations SET publication=randomblob(16) WHERE id=NEW.id;
                        END
                        """)
                }
            }
            var fileAttributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
            #if os(iOS)
            fileAttributes[.protectionKey] = FileProtectionType.complete
            #endif
            for suffix in ["", "-wal", "-shm"] {
                let path = url.path + suffix
                if FileManager.default.fileExists(atPath: path) {
                    try FileManager.default.setAttributes(fileAttributes, ofItemAtPath: path)
                }
            }
        } catch {
            sqlite3_close_v2(database); database = nil
            throw error
        }
    }
    deinit { if let database { sqlite3_close_v2(database) } }

    func transaction<Result>(write: Bool, _ body: () throws -> Result) throws -> Result {
        for suffix in ["", "-wal", "-shm"] { try Self.rejectLinks(URL(fileURLWithPath: url.path + suffix)) }
        try execute(write ? "BEGIN IMMEDIATE" : "BEGIN")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
    func execute(_ sql: String, _ values: [Value] = []) throws {
        _ = try rows(sql, values)
    }
    func rows(_ sql: String, _ values: [Value] = []) throws -> [[Value]] {
        guard let database else { throw HanlinHostError.invalidRecord }
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else { throw Self.failure(prepared) }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32
            switch value {
            case .text(let text):
                result = text.withCString { sqlite3_bind_text(statement, index, $0, Int32(text.utf8.count), transient) }
            case .integer(let number): result = sqlite3_bind_int64(statement, index, number)
            case .real(let number): result = sqlite3_bind_double(statement, index, number)
            case .blob(let data):
                if data.isEmpty { result = sqlite3_bind_zeroblob(statement, index, 0) }
                else { result = data.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32(data.count), transient) } }
            case .null: result = sqlite3_bind_null(statement, index)
            }
            guard result == SQLITE_OK else { throw Self.failure(result) }
        }
        var output: [[Value]] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { return output }
            guard result == SQLITE_ROW else { throw Self.failure(result) }
            var row: [Value] = []
            for column in 0..<sqlite3_column_count(statement) {
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER: row.append(.integer(sqlite3_column_int64(statement, column)))
                case SQLITE_FLOAT: row.append(.real(sqlite3_column_double(statement, column)))
                case SQLITE_TEXT:
                    let count = Int(sqlite3_column_bytes(statement, column))
                    guard let pointer = sqlite3_column_text(statement, column),
                          let text = String(bytes: UnsafeBufferPointer(start: pointer, count: count), encoding: .utf8) else {
                        throw HanlinHostError.invalidRecord
                    }
                    row.append(.text(text))
                case SQLITE_BLOB:
                    let count = Int(sqlite3_column_bytes(statement, column))
                    if count == 0 { row.append(.blob(Data())) }
                    else {
                        guard let pointer = sqlite3_column_blob(statement, column) else { throw HanlinHostError.invalidRecord }
                        row.append(.blob(Data(bytes: pointer, count: count)))
                    }
                default: row.append(.null)
                }
            }
            output.append(row)
        }
    }
    private static func failure(_ code: Int32) -> HanlinHostError {
        switch code & 0xff {
        case SQLITE_BUSY, SQLITE_LOCKED, SQLITE_CONSTRAINT: return .storeConflict
        case SQLITE_FULL, SQLITE_TOOBIG: return .storageLimitExceeded
        default: return .invalidRecord
        }
    }
    private func schema() throws {
        let statements = [
            """
            CREATE TABLE scope_usage(scope_key TEXT PRIMARY KEY, used_bytes INTEGER NOT NULL CHECK(used_bytes>=0))
            """,
            """
            CREATE TABLE conversations(id TEXT PRIMARY KEY,scope_key TEXT NOT NULL,origin_app TEXT NOT NULL,
              origin BLOB NOT NULL,title TEXT NOT NULL,title_sort TEXT NOT NULL,created_at REAL NOT NULL,
              updated_at REAL NOT NULL,revision INTEGER NOT NULL CHECK(revision>=0),
              message_count INTEGER NOT NULL DEFAULT 0,next_ordinal INTEGER NOT NULL DEFAULT 0,
              tombstone INTEGER NOT NULL DEFAULT 0)
            """,
            "CREATE INDEX history_recent ON conversations(scope_key,tombstone,updated_at,id)",
            "CREATE INDEX history_origin ON conversations(scope_key,origin_app,tombstone,updated_at,id)",
            "CREATE INDEX history_title ON conversations(scope_key,tombstone,title_sort,id)",
            """
            CREATE TABLE memberships(conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
              namespace_key TEXT NOT NULL,namespace BLOB NOT NULL,app_key TEXT NOT NULL,joined_at REAL NOT NULL,
              state INTEGER NOT NULL,PRIMARY KEY(conversation_id,namespace_key))
            """,
            "CREATE INDEX member_history ON memberships(app_key,state,conversation_id)",
            """
            CREATE TABLE messages(conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
              message_id TEXT NOT NULL,ordinal INTEGER NOT NULL,namespace_key TEXT NOT NULL,body BLOB NOT NULL,
              search_text TEXT NOT NULL,PRIMARY KEY(conversation_id,message_id),UNIQUE(conversation_id,ordinal))
            """,
            """
            CREATE TABLE execution_records(conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
              namespace_key TEXT NOT NULL,namespace BLOB NOT NULL,revision INTEGER NOT NULL,body BLOB,
              tombstone INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(conversation_id,namespace_key))
            """,
            """
            CREATE TABLE operations(conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
              operation_id TEXT NOT NULL,fingerprint TEXT NOT NULL,PRIMARY KEY(conversation_id,operation_id))
            """,
            """
            CREATE TABLE blobs(scope_key TEXT NOT NULL,sha256 TEXT NOT NULL,body BLOB NOT NULL,created_at REAL NOT NULL,
              PRIMARY KEY(scope_key,sha256))
            """,
            """
            CREATE TABLE message_attachments(conversation_id TEXT NOT NULL,message_id TEXT NOT NULL,
              attachment_id TEXT NOT NULL,scope_key TEXT NOT NULL,sha256 TEXT NOT NULL,body BLOB NOT NULL,
              PRIMARY KEY(conversation_id,message_id,attachment_id),
              FOREIGN KEY(conversation_id,message_id) REFERENCES messages(conversation_id,message_id) ON DELETE CASCADE,
              FOREIGN KEY(scope_key,sha256) REFERENCES blobs(scope_key,sha256))
            """,
            """
            CREATE TABLE migrations(scope_key TEXT NOT NULL,migration_id TEXT NOT NULL,conversation_id TEXT NOT NULL,
              origin BLOB NOT NULL,fingerprint TEXT NOT NULL,body BLOB NOT NULL,receipt BLOB NOT NULL,state INTEGER NOT NULL,
              PRIMARY KEY(scope_key,migration_id))
            """,
            """
            CREATE TABLE migration_blobs(scope_key TEXT NOT NULL,migration_id TEXT NOT NULL,sha256 TEXT NOT NULL,
              PRIMARY KEY(scope_key,migration_id,sha256),
              FOREIGN KEY(scope_key,migration_id) REFERENCES migrations(scope_key,migration_id),
              FOREIGN KEY(scope_key,sha256) REFERENCES blobs(scope_key,sha256))
            """
        ]
        for statement in statements { try execute(statement) }
    }
    /// Producer ownership survives rollback. Extraction stays inside SQLite, without returning
    /// another host's complete checkpoint to the app that upgrades the database schema.
    private func upgradeMigrationOwners() throws {
        try execute("ALTER TABLE migrations ADD COLUMN origin BLOB")
        try execute("UPDATE migrations SET origin=CAST(json_extract(CAST(body AS TEXT),'$.origin') AS BLOB)")
        let invalid = try rows("""
            SELECT 1 FROM migrations WHERE origin IS NULL OR length(origin)>4096
              OR COALESCE(json_type(CAST(origin AS TEXT),'$.app'),'')!='text'
              OR COALESCE(json_type(CAST(origin AS TEXT),'$.account'),'')!='text'
              OR COALESCE(json_type(CAST(origin AS TEXT),'$.workspace'),'')!='text'
              OR COALESCE(json_type(CAST(origin AS TEXT),'$.space'),'')!='text'
            LIMIT 1
            """)
        guard invalid.isEmpty else { throw HanlinHostError.invalidRecord }
        try execute("""
            UPDATE scope_usage SET used_bytes=used_bytes+COALESCE(
              (SELECT SUM(length(origin)) FROM migrations WHERE migrations.scope_key=scope_usage.scope_key),0)
            """)
    }
    private static func canonicalDirectory(_ directory: URL) throws -> URL {
        #if canImport(Darwin)
        for alias in ["/var", "/tmp", "/etc"] where directory.path == alias || directory.path.hasPrefix(alias + "/") {
            guard let resolved = realpath(alias, nil) else { throw HanlinHostError.invalidRecord }
            defer { free(resolved) }
            let prefix = String(cString: resolved)
            guard prefix == alias || prefix == "/private" + alias else { throw HanlinHostError.invalidRecord }
            return URL(fileURLWithPath: prefix + String(directory.path.dropFirst(alias.count)), isDirectory: true)
        }
        #endif
        return directory
    }
    private static func rejectLinks(_ url: URL) throws {
        var path = url.path
        for _ in 0..<1024 {
            do {
                let attributes = try FileManager.default.attributesOfItem(atPath: path)
                if attributes[.type] as? FileAttributeType == .typeSymbolicLink { throw HanlinHostError.invalidRecord }
            } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
                [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code) {
                // attributesOfItem reports 260 on macOS; other FileManager APIs may report 4.
                // Missing new descendants are allowed, but every existing ancestor is checked.
            }
            let parent = (path as NSString).deletingLastPathComponent
            if parent == path { return }
            guard parent.utf8.count < path.utf8.count else { throw HanlinHostError.invalidRecord }
            path = parent
        }
        throw HanlinHostError.invalidRecord
    }
}
