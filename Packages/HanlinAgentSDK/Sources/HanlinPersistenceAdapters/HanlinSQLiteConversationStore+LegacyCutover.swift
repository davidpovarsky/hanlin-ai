import Foundation
import HanlinHostContracts

/// Persistent routing for one original producer. An interrupted prepare or rollback keeps
/// the legacy writer closed until the producer finishes the matching recovery operation.
public struct HanlinLegacyCutover: Equatable, Sendable {
    public enum Phase: Int64, Sendable { case legacy, prepared, canonical, rolledBack }
    public let conversationID: UUID
    public let phase: Phase
    public let generation: Int64
    public let migrationID: String?
}

/// In-memory admission for one original row, exact store/scene lease and durable generation.
/// Acquire before starting work. Revalidate around the actual synchronous mutation/save.
public struct HanlinLegacyWritePermit: Sendable {
    fileprivate let store: HanlinSQLiteConversationStore
    fileprivate let conversationID: UUID
    fileprivate let generation: Int64
}

private struct HanlinLegacyImportScope: Sendable {
    let store: HanlinSQLiteConversationStore
    let preparation: HanlinLegacyCutover
    @TaskLocal static var current: Self?
}

extension HanlinSQLiteConversationStore {
    private nonisolated func validateLegacyOrigin(_ origin: HanlinConversationNamespace, id: UUID) throws {
        guard Self.key(origin) == Self.key(context.namespace),
              origin.space.utf8.elementsEqual(id.uuidString.utf8) else { throw HanlinHostError.staleContext }
    }

    /// Caller already holds the access mutex and a database transaction.
    private nonisolated func cutover(_ id: UUID) throws -> HanlinLegacyCutover {
        guard let row = try database.rows("""
            SELECT host_key,phase,generation,migration_id FROM legacy_cutovers WHERE conversation_id=?
            """, [.text(Self.id(id))]).first else { return .init(conversationID: id, phase: .legacy, generation: 0, migrationID: nil) }
        guard try row[0].string == membershipKey else { throw HanlinHostError.denied }
        guard let phase = try HanlinLegacyCutover.Phase(rawValue: row[1].int) else {
            throw HanlinHostError.invalidRecord
        }
        return try .init(conversationID: id, phase: phase, generation: row[2].int, migrationID: row[3].string)
    }

    public func legacyCutover(for id: UUID, origin: HanlinConversationNamespace) throws -> HanlinLegacyCutover {
        try validateLegacyOrigin(origin, id: id)
        return try access.withAccess { try database.transaction(write: false) { try cutover(id) } }
    }

    public func admitLegacyWrite(for id: UUID, origin: HanlinConversationNamespace) throws -> HanlinLegacyWritePermit {
        let state = try legacyCutover(for: id, origin: origin)
        guard state.phase == .legacy else { throw HanlinHostError.staleContext }
        return .init(store: self, conversationID: id, generation: state.generation)
    }

    /// Run the original producer's *entire* non-suspending row change and durable save here,
    /// on the calling actor. BEGIN IMMEDIATE excludes prepare on other connections. The body's
    /// only persistence target is its original store; it must not reenter this lease or database.
    public nonisolated func withLegacyWrite<Result>(_ permit: HanlinLegacyWritePermit,
                                                     _ save: () throws -> Result) throws -> Result {
        guard permit.store === self else { throw HanlinHostError.staleContext }
        return try access.withAccess {
            try database.transaction(write: true) {
                let state = try cutover(permit.conversationID)
                guard state.phase == .legacy, state.generation == permit.generation,
                      try database.rows("SELECT 1 FROM conversations WHERE id=?", [.text(Self.id(permit.conversationID))]).isEmpty else {
                    throw HanlinHostError.staleContext
                }
                return try save()
            }
        }
    }

    /// After stopping admission and draining/saving the original producer, persist the fence
    /// before export. Failure during export/import leaves this exact operation resumable.
    @discardableResult
    public func prepareLegacyCutover(_ permit: HanlinLegacyWritePermit, migrationID: String) throws -> HanlinLegacyCutover {
        guard permit.store === self else { throw HanlinHostError.staleContext }
        guard !migrationID.isEmpty, migrationID.utf8.count <= 256 else { throw HanlinHostError.invalidArguments }
        let id = permit.conversationID
        return try access.withAccess {
            try database.transaction(write: true) {
                let state = try cutover(id)
                guard state.generation == permit.generation else { throw HanlinHostError.staleContext }
                if state.phase == .prepared, state.migrationID?.utf8.elementsEqual(migrationID.utf8) == true { return state }
                guard state.phase == .legacy,
                      try database.rows("SELECT 1 FROM conversations WHERE id=?", [.text(Self.id(id))]).isEmpty,
                      try database.rows("""
                        SELECT 1 FROM migrations WHERE scope_key=? AND migration_id=?
                          AND (conversation_id!=? OR state!=0)
                        """, [.text(scopeKey), .text(migrationID), .text(Self.id(id))]).isEmpty else {
                    throw HanlinHostError.storeConflict
                }
                if let previous = state.migrationID {
                    try reserveBytes(Int64(migrationID.utf8.count - previous.utf8.count))
                } else {
                    try reserveBytes(Int64(membershipKey.utf8.count + migrationID.utf8.count + 128))
                }
                try database.execute("""
                    INSERT INTO legacy_cutovers(conversation_id,scope_key,host_key,migration_id,generation,phase)
                    VALUES(?,?,?,?,0,1) ON CONFLICT(conversation_id) DO UPDATE SET migration_id=excluded.migration_id,phase=1
                    """, [.text(Self.id(id)), .text(scopeKey), .text(membershipKey), .text(migrationID)])
                return try cutover(id)
            }
        }
    }

    // Applies across receiving apps, so an import can be read back but cannot be edited
    // before the producer verifies it. Unmanaged conversation writes keep their original rules.
    func requireCanonicalWrite(_ id: UUID) throws {
        guard try database.rows("SELECT 1 FROM legacy_cutovers WHERE conversation_id=? AND phase!=2",
            [.text(Self.id(id))]).isEmpty else { throw HanlinHostError.denied }
    }

    /// Run the original exporter's importAndVerify(into:) with this preparation. Passing
    /// the scope through the task preserves its existing store protocol and full readback.
    public nonisolated func withLegacyCutoverImport<Result: Sendable>(
        _ preparation: HanlinLegacyCutover, operation: @Sendable () async throws -> Result
    ) async rethrows -> Result {
        try await HanlinLegacyImportScope.$current.withValue(.init(store: self, preparation: preparation),
                                                              operation: operation)
    }

    // Attachment staging is also a mutation. Reject late scoped uploads before allocating
    // quota or writing blobs, even when a delayed producer never reaches migrate().
    func requireCurrentImportScope() throws {
        guard let scope = HanlinLegacyImportScope.current else { return }
        let expected = scope.preparation
        let state = try cutover(expected.conversationID)
        guard scope.store === self, expected.phase == .prepared,
              expected.generation == state.generation,
              let migrationID = expected.migrationID,
              state.migrationID?.utf8.elementsEqual(migrationID.utf8) == true,
              state.phase == .prepared || state.phase == .canonical else { throw HanlinHostError.storeConflict }
    }

    func requireCutoverImport(_ source: HanlinSharedConversationMigration) throws {
        guard try database.rows("""
            SELECT 1 FROM legacy_cutovers WHERE scope_key=? AND migration_id=? AND conversation_id!=?
            """, [.text(scopeKey), .text(source.migrationID), .text(Self.id(source.conversationID))]).isEmpty else {
            throw HanlinHostError.storeConflict
        }
        let state = try cutover(source.conversationID)
        let scope = HanlinLegacyImportScope.current
        if state.migrationID == nil && scope == nil { return }
        try validateLegacyOrigin(source.origin, id: source.conversationID)
        guard let scope, scope.preparation.conversationID == source.conversationID,
              scope.preparation.migrationID?.utf8.elementsEqual(source.migrationID.utf8) == true else {
            throw HanlinHostError.storeConflict
        }
        try requireCurrentImportScope()
    }

    /// Verify the exact producer-owned receipt and immutable checkpoint inside the transition.
    private func checkpoint(_ receipt: HanlinSharedConversationMigrationReceipt) throws -> Data {
        guard let origin = try ownedMigration(receipt.migrationID) else { throw HanlinHostError.invalidRecord }
        try validateLegacyOrigin(origin, id: receipt.conversationID)
        guard let row = try database.rows("""
            SELECT body,receipt,state FROM migrations WHERE scope_key=? AND migration_id=? AND conversation_id=?
            """, [.text(scopeKey), .text(receipt.migrationID), .text(Self.id(receipt.conversationID))]).first,
              try row[1].data == Self.encode(receipt), try row[2].int == (receipt.state == .applied ? 1 : 0) else {
            throw HanlinHostError.storeConflict
        }
        let bytes = try row[0].data
        guard Self.digest(bytes) == receipt.contentSHA256 else { throw HanlinHostError.invalidRecord }
        return bytes
    }

    /// Call after the original exporter's full importAndVerify readback. The prepared window
    /// rejects canonical writes, so the SQLite import's verified revision is still current.
    public func finishLegacyCutover(_ preparation: HanlinLegacyCutover,
                                    verified receipt: HanlinSharedConversationMigrationReceipt) throws {
        try access.withAccess {
            try database.transaction(write: true) {
                let state = try cutover(receipt.conversationID)
                guard preparation.conversationID == receipt.conversationID, preparation.phase == .prepared, receipt.state == .applied,
                      preparation.generation == state.generation,
                      preparation.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true,
                      state.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true,
                      state.phase == .prepared || state.phase == .canonical else { throw HanlinHostError.storeConflict }
                _ = try checkpoint(receipt)
                if state.phase == .canonical { return }
                let summary = try requireSummary(receipt.conversationID, revision: receipt.appliedRevision)
                guard summary.messageCount == receipt.messageCount else { throw HanlinHostError.invalidRecord }
                try database.execute("UPDATE legacy_cutovers SET phase=2 WHERE conversation_id=?",
                                     [.text(Self.id(receipt.conversationID))])
            }
        }
    }

    /// A raw migration ID and unchanged imported revision may recur across two cutovers.
    /// Bind managed rollback to the producer's observed generation inside the original transaction.
    public func rollbackLegacyCutover(_ expected: HanlinLegacyCutover,
                                      replacing revision: UInt64) throws -> HanlinSharedConversationMigrationReceipt {
        guard let migrationID = expected.migrationID else { throw HanlinHostError.invalidArguments }
        return try rollbackMigration(migrationID, replacing: revision, cutover: expected)
    }

    func requireCutoverRollback(_ receipt: HanlinSharedConversationMigrationReceipt,
                                expected: HanlinLegacyCutover?) throws {
        let state = try cutover(receipt.conversationID)
        if state.migrationID == nil && expected == nil { return }
        guard let expected, expected.conversationID == receipt.conversationID,
              expected.generation == state.generation,
              state.phase != .legacy, expected.phase != .legacy,
              receipt.state != .rolledBack || state.phase == .rolledBack,
              state.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true,
              expected.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true else {
            throw HanlinHostError.storeConflict
        }
    }

    /// Abandon a failed export before an import has committed. A retained checkpoint from
    /// an earlier rolled-back generation does not prove that this generation was imported.
    public func cancelUnimportedLegacyCutover(_ prepared: HanlinLegacyCutover,
                                              origin: HanlinConversationNamespace) throws {
        let id = prepared.conversationID
        try validateLegacyOrigin(origin, id: id)
        try access.withAccess {
            try database.transaction(write: true) {
                let state = try cutover(id)
                guard prepared.phase == .prepared, prepared.generation < Int64.max,
                      let operation = prepared.migrationID,
                      state.migrationID?.utf8.elementsEqual(operation.utf8) == true,
                      (state.phase == .prepared && state.generation == prepared.generation)
                        || (state.phase == .legacy && state.generation == prepared.generation + 1),
                      try database.rows("SELECT 1 FROM conversations WHERE id=?", [.text(Self.id(id))]).isEmpty,
                      try database.rows("SELECT 1 FROM migrations WHERE scope_key=? AND conversation_id=? AND state=1",
                          [.text(scopeKey), .text(Self.id(id))]).isEmpty else { throw HanlinHostError.storeConflict }
                if state.phase == .legacy { return }
                try database.execute("UPDATE legacy_cutovers SET phase=0,generation=generation+1 WHERE conversation_id=?",
                                     [.text(Self.id(id))])
            }
        }
    }

    /// After the original rollback succeeds, the host re-exports its retained/restored source.
    /// Require the complete original payload (including historical records), not a claimed
    /// digest alone. Advancing the generation prevents delayed pre-cutover writes after reopen.
    public func resumeLegacyWrites(after cutoverState: HanlinLegacyCutover,
                                   rolledBack receipt: HanlinSharedConversationMigrationReceipt,
                                   restoredSource: HanlinSharedConversationMigration) throws {
        try validateLegacyOrigin(restoredSource.origin, id: receipt.conversationID)
        try access.withAccess {
            try database.transaction(write: true) {
                let state = try cutover(receipt.conversationID)
                guard cutoverState.conversationID == receipt.conversationID, receipt.state == .rolledBack, cutoverState.phase == .rolledBack,
                      cutoverState.generation < Int64.max,
                      (state.phase == .rolledBack && cutoverState.generation == state.generation)
                        || (state.phase == .legacy && cutoverState.generation + 1 == state.generation),
                      cutoverState.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true,
                      state.migrationID?.utf8.elementsEqual(receipt.migrationID.utf8) == true,
                      try database.rows("SELECT 1 FROM conversations WHERE id=?",
                          [.text(Self.id(receipt.conversationID))]).isEmpty else { throw HanlinHostError.storeConflict }
                let original = try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint(receipt))
                guard try migrationReplayDigest(original) == migrationReplayDigest(restoredSource) else {
                    throw HanlinHostError.idempotencyConflict
                }
                if state.phase == .legacy { return }
                try database.execute("UPDATE legacy_cutovers SET phase=0,generation=generation+1 WHERE conversation_id=?",
                                     [.text(Self.id(receipt.conversationID))])
            }
        }
    }
}
