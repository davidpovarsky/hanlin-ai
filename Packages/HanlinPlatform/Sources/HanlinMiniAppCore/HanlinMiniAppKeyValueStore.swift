import Foundation
import HanlinPlatformContracts

/// Durable synchronous KV for native bridges, using the existing shared SQLite
/// service and canonical Mini App State directory. A nil app identity selects
/// the explicitly shared namespace, which cannot collide with a valid app ID.
public final class HanlinMiniAppKeyValueStore: @unchecked Sendable {
    public struct Value: Equatable, Sendable {
        public enum Kind: String, Sendable { case json, data }
        public let kind: Kind
        public let content: String
        public init(kind: Kind, content: String) { self.kind = kind; self.content = content }
    }

    private let lock = NSLock()
    private let database: HanlinSQLiteService
    private let handle = "canonical-kv"

    public init(root: URL, appID: HanlinAppID?) throws {
        database = try HanlinStoreFileAccess.withExclusiveAccess {
            var directory = root.standardizedFileURL
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for component in [appID?.rawValue ?? "__shared_storage__", "State"] {
                directory.append(path: component, directoryHint: .isDirectory)
                if FileManager.default.fileExists(atPath: directory.path),
                   try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                    throw CocoaError(.fileReadInvalidFileName)
                }
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            let file = directory.appending(path: "KeyValue.sqlite3")
            if FileManager.default.fileExists(atPath: file.path),
               try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                throw CocoaError(.fileReadInvalidFileName)
            }
            let database = HanlinSQLiteService(rootURL: directory)
            _ = try database.open(handle: "canonical-kv", name: "KeyValue.sqlite3")
            try database.execute(handle: "canonical-kv", sql: """
            CREATE TABLE IF NOT EXISTS hanlin_kv (key TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('json','data')), value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS hanlin_kv_migrations (identity TEXT PRIMARY KEY);
            """)
            return database
        }
    }

    public static func legacyScriptingStorageIdentity(for packageID: HanlinInstalledPackageID) -> String {
        "com.hanlin.scripting.storage.\(packageID.rawValue)"
    }

    /// Adopt the original private suite even when its package has not been
    /// launched since the canonical storage update. This reads only that
    /// installed package's known legacy domain and never deletes its source.
    public static func migrateUnopenedScriptingStorage(root: URL, appID: HanlinAppID,
                                                       installedPackageID: HanlinInstalledPackageID) throws {
        let identity = legacyScriptingStorageIdentity(for: installedPackageID)
        guard let defaults = UserDefaults(suiteName: identity) else {
            throw HanlinMiniAppKeyValueError.legacyStorageUnavailable
        }
        guard let values = defaults.persistentDomain(forName: identity), !values.isEmpty else { return }
        let store = try Self(root: root, appID: appID)
        try store.migrateLegacy(values, identity: identity)
    }

    public func value(for key: String) throws -> Value? {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            guard let row = try database.fetchAll(handle: handle, sql: "SELECT kind,value FROM hanlin_kv WHERE key=?", arguments: [key]).first else { return nil }
            guard let raw = row["kind"] as? String, let kind = Value.Kind(rawValue: raw), let content = row["value"] as? String else {
                throw HanlinMiniAppKeyValueError.invalidRecord(key)
            }
            return Value(kind: kind, content: content)
        }
    }

    public func set(_ value: Value, for key: String) throws {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            try write(value, for: key, preserveExisting: false)
        }
    }

    public func remove(key: String) throws {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            try database.execute(handle: handle, sql: "DELETE FROM hanlin_kv WHERE key=?", arguments: [key])
        }
    }

    public func contains(key: String) throws -> Bool {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            return try !database.fetchAll(handle: handle, sql: "SELECT 1 FROM hanlin_kv WHERE key=?", arguments: [key]).isEmpty
        }
    }

    public func keys() throws -> [String] {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            try database.execute(handle: handle, sql: "BEGIN")
            var committed = false
            defer { if !committed { try? database.execute(handle: handle, sql: "ROLLBACK") } }
            var result: [String] = []
            var previous: String?
            while true {
                // Keyset paging avoids the service's per-fetch row budget and does
                // not truncate the public keys() result. No payloads are selected.
                let rows = try database.fetchAll(handle: handle,
                    sql: previous == nil ? "SELECT key FROM hanlin_kv ORDER BY key LIMIT 500" : "SELECT key FROM hanlin_kv WHERE key>? ORDER BY key LIMIT 500",
                    arguments: previous.map { [$0] })
                let page = rows.compactMap { $0["key"] as? String }
                result.append(contentsOf: page)
                guard let last = page.last, page.count == 500 else {
                    try database.execute(handle: handle, sql: "COMMIT")
                    committed = true
                    return result
                }
                previous = last
            }
        }
    }

    public func clear() throws {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            // Keep migration markers so an explicit clear never resurrects the
            // preserved UserDefaults values on the next launch.
            try database.execute(handle: handle, sql: "DELETE FROM hanlin_kv")
        }
    }

    public func migrateLegacy(_ values: [String: Any], identity: String) throws {
        return try HanlinStoreFileAccess.withExclusiveAccess {
            lock.lock(); defer { lock.unlock() }
            try ensureDatabaseOpen()
            try database.execute(handle: handle, sql: "BEGIN IMMEDIATE")
            do {
                let imported = try database.fetchAll(handle: handle, sql: "SELECT identity FROM hanlin_kv_migrations WHERE identity=?", arguments: [identity])
                if imported.isEmpty {
                    var keys = Set<String>()
                    for raw in values.keys.sorted() {
                        let key: String
                        let value: Value
                        if let data = values[raw] as? Data, raw.utf8.starts(with: "__hanlin_data__:".utf8) {
                            key = String(decoding: raw.utf8.dropFirst("__hanlin_data__:".utf8.count), as: UTF8.self)
                            value = Value(kind: .data, content: data.base64EncodedString())
                        } else if let string = values[raw] as? String {
                            key = raw
                            value = Value(kind: .json, content: string)
                        } else { throw HanlinMiniAppKeyValueError.invalidLegacyValue(raw) }
                        guard keys.insert(key).inserted else { throw HanlinMiniAppKeyValueError.invalidLegacyValue(raw) }
                        try write(value, for: key, preserveExisting: true)
                    }
                    try database.execute(handle: handle, sql: "INSERT INTO hanlin_kv_migrations(identity) VALUES(?)", arguments: [identity])
                }
                try database.execute(handle: handle, sql: "COMMIT")
            } catch {
                try? database.execute(handle: handle, sql: "ROLLBACK")
                throw error
            }
        }
    }

    private func ensureDatabaseOpen() throws {
        guard database.openDatabaseCount == 0 else { return }
        _ = try database.open(handle: handle, name: "KeyValue.sqlite3")
        try database.execute(handle: handle, sql: """
        CREATE TABLE IF NOT EXISTS hanlin_kv (key TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('json','data')), value TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS hanlin_kv_migrations (identity TEXT PRIMARY KEY);
        """)
    }

    private func write(_ value: Value, for key: String, preserveExisting: Bool) throws {
        let sql = preserveExisting
            ? "INSERT OR IGNORE INTO hanlin_kv(key,kind,value) VALUES(?,?,?)"
            : "INSERT INTO hanlin_kv(key,kind,value) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET kind=excluded.kind,value=excluded.value"
        try database.execute(handle: handle, sql: sql, arguments: [key,value.kind.rawValue,value.content])
    }
}

public enum HanlinMiniAppKeyValueError: Error, LocalizedError, Sendable {
    case invalidRecord(String)
    case invalidLegacyValue(String)
    case legacyStorageUnavailable
    public var errorDescription: String? {
        switch self {
        case .legacyStorageUnavailable: "Legacy scripting storage could not be opened. Its original data was preserved."
        case .invalidRecord(let key): "The stored KV record is invalid: \(key)"
        case .invalidLegacyValue(let key): "Legacy KV migration could not preserve this value: \(key). The original defaults remain intact."
        }
    }
}
