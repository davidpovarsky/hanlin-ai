import Foundation
import HanlinHostContracts

/// Inject this adapter into an original Session only after the host has freshly verified its
/// context and explicitly continued the canonical UUID. Membership is not a tool grant.
/// SQLite publications are bound on first use; rollback/reimport requires a fresh adapter.
public struct HanlinSharedExecutionConversationStore: HanlinConversationStore {
    private let store: any HanlinSharedConversationWriter
    private let publications = Publications()

    public init(store: any HanlinSharedConversationWriter) { self.store = store }

    public func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        guard namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        if let sqlite = store as? HanlinSQLiteConversationStore {
            let publication = try await publications.version(for: id, store: sqlite)
            return try await sqlite.loadExecutionRecord(id, expecting: publication)
        }
        return try await store.loadExecutionRecord(id)
    }

    public func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        guard record.namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        if let sqlite = store as? HanlinSQLiteConversationStore {
            let publication = try await publications.version(for: record.conversationID, store: sqlite)
            try await sqlite.saveExecutionRecord(record, replacing: revision, expecting: publication)
        } else {
            try await store.saveExecutionRecord(record, replacing: revision)
        }
    }

    public func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        guard namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        if let sqlite = store as? HanlinSQLiteConversationStore {
            let publication = try await publications.version(for: id, store: sqlite)
            try await sqlite.deleteExecutionRecord(id, replacing: revision, expecting: publication)
        } else {
            try await store.deleteExecutionRecord(id, replacing: revision)
        }
    }

    /// Copies share the same lifetime binding. Reentrant first operations retain whichever
    /// publication was admitted first; SQLite revalidates it atomically with every operation.
    private actor Publications {
        private var versions: [UUID: HanlinExecutionPublication] = [:]

        func version(for id: UUID, store: HanlinSQLiteConversationStore) async throws -> HanlinExecutionPublication {
            if let retained = versions[id] { return retained }
            let current = try await store.executionPublication(id)
            if let retained = versions[id] { return retained }
            versions[id] = current
            return current
        }
    }
}
