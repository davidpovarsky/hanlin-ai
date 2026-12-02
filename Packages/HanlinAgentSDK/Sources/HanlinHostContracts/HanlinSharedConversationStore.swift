import Foundation

/// A scoped view of one canonical database. The composing host verifies its actual signed-in
/// account/workspace before creating this view and revokes it before changing identity.
/// Reading never creates membership or execution authority.
public protocol HanlinSharedConversationStore: Sendable {
    var context: HanlinHostContext { get }
    func history(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage
    func conversation(_ id: UUID) async throws -> HanlinSharedConversationSummary?
    func messages(_ id: UUID, after cursor: Int64?, limit: Int) async throws -> HanlinSharedMessagePage
    func executionRecords(_ id: UUID) async throws -> [HanlinConversationRecord]
    func continueConversation(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws -> HanlinSharedConversationSummary
    func removeMembership(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws -> HanlinSharedConversationSummary
    func deleteConversation(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws
}

/// Mutations share the same canonical rows, transactions and scope as the read interface.
/// Execution subrecords keep their original namespace and original CAS revision.
public protocol HanlinSharedConversationWriter: HanlinSharedConversationStore {
    func createConversation(id: UUID, title: String, createdAt: Date) async throws -> HanlinSharedConversationSummary
    func appendMessages(_ messages: [HanlinSharedConversationMessage], to id: UUID,
                        replacing revision: UInt64, operationID: UUID,
                        joinMembership: Bool) async throws -> HanlinSharedConversationSummary
    func loadExecutionRecord(_ id: UUID) async throws -> HanlinConversationRecord?
    func saveExecutionRecord(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws
    func deleteExecutionRecord(_ id: UUID, replacing revision: UInt64) async throws
}

/// Explicit reversible import boundary. Original source retirement is the host's separate decision.
/// Receipt, checkpoint, replay and rollback are restricted to the origin app, account and
/// workspace, including after rollback or conversation deletion.
public protocol HanlinSharedConversationMigrationStore: HanlinSharedConversationWriter {
    func importAttachment(_ data: Data, fileName: String, mediaType: String, id: UUID) async throws -> HanlinSharedAttachment
    func migrate(_ migration: HanlinSharedConversationMigration) async throws -> HanlinSharedConversationMigrationReceipt
    func migrationReceipt(_ migrationID: String) async throws -> HanlinSharedConversationMigrationReceipt?
    func migrationCheckpoint(_ migrationID: String) async throws -> Data?
    func rollbackMigration(_ migrationID: String, replacing revision: UInt64) async throws -> HanlinSharedConversationMigrationReceipt
}
