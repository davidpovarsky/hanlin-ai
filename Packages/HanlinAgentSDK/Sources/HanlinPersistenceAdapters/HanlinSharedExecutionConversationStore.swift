import Foundation
import HanlinHostContracts

/// Inject this adapter into an original Session only after the host has freshly verified its
/// context and explicitly continued the canonical UUID. Membership is not a tool grant.
public struct HanlinSharedExecutionConversationStore: HanlinConversationStore {
    private let store: any HanlinSharedConversationWriter
    public init(store: any HanlinSharedConversationWriter) { self.store = store }
    public func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        guard namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        return try await store.loadExecutionRecord(id)
    }
    public func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        guard record.namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        try await store.saveExecutionRecord(record, replacing: revision)
    }
    public func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        guard namespace == store.context.namespace else { throw HanlinHostError.staleContext }
        try await store.deleteExecutionRecord(id, replacing: revision)
    }
}
