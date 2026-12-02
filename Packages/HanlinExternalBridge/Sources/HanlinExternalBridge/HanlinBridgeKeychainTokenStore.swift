import Foundation
#if canImport(Security)
import Security
#endif

/// One process-owned store per issuer subject. Credentials are neither synced nor
/// shared through App Groups. Reuse this actor for all clients of the same slot.
public actor HanlinBridgeKeychainTokenStore {
    public nonisolated let service: String
    public nonisolated let account: String
    private var revision = UUID()

    public init(service: String, account: String) throws {
        guard HanlinBridgeOAuthConfiguration.isBoundedIdentifier(service, maximum: 256),
              HanlinBridgeOAuthConfiguration.isBoundedIdentifier(account, maximum: 1024) else {
            throw HanlinBridgeOAuthError.invalidConfiguration
        }
        self.service = service
        self.account = account
    }

    struct Snapshot: Sendable {
        let revision: UUID
        let credential: HanlinBridgeOAuthCredential?
        let pendingRevocation: Bool
    }

    private struct Record: Codable {
        let schemaVersion: Int
        let credential: HanlinBridgeOAuthCredential
        let pendingRevocation: Bool
    }

    func snapshot() throws -> Snapshot {
        let record = try readRecord()
        return Snapshot(revision: revision, credential: record?.credential, pendingRevocation: record?.pendingRevocation ?? false)
    }

    /// CAS prevents a cancelled login/refresh from restoring credentials after revoke.
    func replace(_ credential: HanlinBridgeOAuthCredential, expectedRevision: UUID) throws {
        guard revision == expectedRevision else { throw HanlinBridgeOAuthError.superseded }
        try writeRecord(Record(schemaVersion: 1, credential: credential, pendingRevocation: false))
        revision = UUID()
    }

    /// Persists a tombstone before network revocation. Offline revocation can be
    /// retried without making the retained credential available to tool requests.
    func beginRevocation() throws -> Snapshot {
        revision = UUID()
        guard let record = try readRecord() else {
            return Snapshot(revision: revision, credential: nil, pendingRevocation: false)
        }
        try writeRecord(Record(schemaVersion: 1, credential: record.credential, pendingRevocation: true))
        return Snapshot(revision: revision, credential: record.credential, pendingRevocation: true)
    }

    /// Persist the consumed-token fence before attempting a rotating refresh.
    /// A crash or lost response must require fresh authorization, not replay.
    func reserveRefresh(expectedRevision: UUID) throws -> Snapshot {
        guard revision == expectedRevision else { throw HanlinBridgeOAuthError.superseded }
        return try beginRevocation()
    }

    func delete(expectedRevision: UUID) throws {
        guard revision == expectedRevision else { throw HanlinBridgeOAuthError.superseded }
        revision = UUID()
        #if canImport(Security)
        let status = SecItemDelete(query() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw HanlinBridgeOAuthError.keychainUnavailable
        }
        #else
        throw HanlinBridgeOAuthError.platformUnavailable
        #endif
    }

    private func readRecord() throws -> Record? {
        #if canImport(Security)
        var request = query()
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw HanlinBridgeOAuthError.keychainUnavailable }
        guard let data = result as? Data, data.count <= 65_536,
              let record = try? JSONDecoder().decode(Record.self, from: data),
              record.schemaVersion == 1 else {
            throw HanlinBridgeOAuthError.invalidStoredCredential
        }
        return record
        #else
        throw HanlinBridgeOAuthError.platformUnavailable
        #endif
    }

    private func writeRecord(_ record: Record) throws {
        #if canImport(Security)
        guard let data = try? JSONEncoder().encode(record), data.count <= 65_536 else {
            throw HanlinBridgeOAuthError.invalidStoredCredential
        }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query() as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query()
            for (key, value) in attributes { item[key] = value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
                throw HanlinBridgeOAuthError.keychainUnavailable
            }
        } else if status != errSecSuccess {
            throw HanlinBridgeOAuthError.keychainUnavailable
        }
        #else
        throw HanlinBridgeOAuthError.platformUnavailable
        #endif
    }

    #if canImport(Security)
    private func query() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true
        ]
    }
    #endif
}
