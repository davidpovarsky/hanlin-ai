import Foundation
import HanlinHostContracts
import SwiftData

/// The SDK store is an adapter of the existing application conversation, not a new database.
/// Legacy ChatMessages remain display projections; canonical SDK parts/receipts live here once.
@MainActor
final class HanlinAppConversationStore: HanlinConversationStore {
    let namespace: HanlinConversationNamespace
    let conversationID: UUID
    private let ownerConversationID: UUID
    private let childStorageGeneration: UUID?
    var isChild: Bool { conversationID != ownerConversationID }
    // A Session can finish its durable receipt after the scene/test owner exits.
    // Keep the original storage owner alive for exactly this adapter's lifetime;
    // retaining a main ModelContext alone is not a storage-lifetime contract.
    private let storageOwner: ModelContainer
    private let context: ModelContext
    private weak var conversation: ChatRecords?
    private let temporary: Bool
    private var transientRecord: HanlinConversationRecord?
    private let legacyWriteScope: HanlinApplicationLegacyWriteAuthority.MutationScope

    init(context: ModelContext, conversation: ChatRecords, namespace: HanlinConversationNamespace,
         conversationID: UUID, temporary: Bool, childConversationID: UUID? = nil,
         legacyWriteAuthority: HanlinApplicationLegacyWriteAuthority? = nil) {
        self.storageOwner = context.container
        self.context = context; self.conversation = conversation; self.namespace = namespace
        self.ownerConversationID = conversationID
        self.conversationID = childConversationID ?? conversationID
        self.childStorageGeneration = conversation.agentChildStorageGeneration
        self.temporary = temporary
        self.legacyWriteScope = legacyWriteAuthority?.capturedScope(for: conversation, in: context)
            ?? HanlinApplicationLegacyWriteAuthority.capture(for: conversation, in: context)
    }

    func requireOriginalConversation() throws -> ChatRecords {
        guard let conversation, !isChild || conversation.agentChildStorageGeneration == childStorageGeneration else {
            throw HanlinHostError.staleContext
        }
        return try withExtendedLifetime(storageOwner) {
            try Self.requireOriginalConversation(context: context, conversation: conversation,
                conversationID: ownerConversationID, temporary: temporary)
        }
    }

    /// The same original-row check is also used before the Session/engine exists.
    /// Validation never constructs another store or creates a missing conversation.
    static func requireOriginalConversation(context: ModelContext, conversation: ChatRecords,
                                            conversationID: UUID, temporary: Bool) throws -> ChatRecords {
        if !temporary {
            let id = conversationID
            let rows = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            guard rows.count == 1, rows.first === conversation else { throw HanlinHostError.staleContext }
        }
        guard conversation.id == conversationID else { throw HanlinHostError.staleContext }
        return conversation
    }

    func belongsTo(context: ModelContext, conversation: ChatRecords, temporary: Bool) -> Bool {
        self.context === context && self.conversation === conversation && self.temporary == temporary
    }

    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        try readOriginalRecord(id, namespace: namespace)
    }

    /// Captures the exact original CAS record without yielding during an owner's history clear.
    func canonicalHistorySnapshot() throws -> HanlinConversationRecord? {
        try readOriginalRecord(conversationID, namespace: namespace)
    }

    /// A read/check/write stays in one synchronous MainActor operation. A suspended caller
    /// cannot validate an older revision and then overwrite a clear-history revision.
    private func readOriginalRecord(_ id: UUID, namespace: HanlinConversationNamespace) throws -> HanlinConversationRecord? {
        guard id == conversationID, namespace == self.namespace else { throw HanlinHostError.staleContext }
        let row = try requireOriginalConversation()
        let record: HanlinConversationRecord?
        if isChild { record = try childRecords(in: row)[id] }
        else if temporary { record = transientRecord }
        else if let bytes = row.agentSDKRecordData {
            guard bytes.count <= 4 * 1_048_576 else { throw HanlinHostError.storageLimitExceeded }
            record = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
        } else { record = nil }
        if let record {
            try record.validate()
            guard record.conversationID == id, record.namespace == namespace else { throw HanlinHostError.invalidRecord }
        }
        return record
    }

    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        try saveRecord(record, replacing: revision)
    }

    private func saveRecord(_ record: HanlinConversationRecord, replacing revision: UInt64?) throws {
        if temporary { try saveOriginal(record, replacing: revision, save: { throw HanlinHostError.denied }); return }
        let row = try requireOriginalConversation()
        try legacyWriteScope.perform(on: row, in: context) { save in
            try saveOriginal(record, replacing: revision, save: save)
        }
    }

    private func saveOriginal(_ record: HanlinConversationRecord, replacing revision: UInt64?,
                              save: () throws -> Void) throws {
        try record.validate()
        let old = try readOriginalRecord(record.conversationID, namespace: record.namespace)
        guard old?.revision == revision,
              revision.map({ $0 < UInt64.max && record.revision == $0 + 1 }) ?? (record.revision == 0) else {
            throw HanlinHostError.storeConflict
        }
        let row = try requireOriginalConversation()
        let bytes = try JSONEncoder().encode(record)
        guard bytes.count <= 4 * 1_048_576 else { throw HanlinHostError.storageLimitExceeded }
        if temporary {
            if isChild {
                var children = try childRecords(in: row); children[conversationID] = record
                row.agentTransientChildSDKRecordsData = try JSONEncoder().encode(children)
            } else { transientRecord = record }
            return
        }
        if isChild {
            var children = try childRecords(in: row)
            children[conversationID] = record
            let original = row.agentChildSDKRecordsData
            row.agentChildSDKRecordsData = try JSONEncoder().encode(children)
            do { try save() }
            catch { row.agentChildSDKRecordsData = original; throw error }
        } else {
            let original = row.agentSDKRecordData
            row.agentSDKRecordData = bytes
            do { try save() }
            catch { row.agentSDKRecordData = original; throw error }
        }
    }

    /// The owner holds original conversation admission across this synchronous
    /// read/check/write. A stale UI snapshot cannot overwrite a newer model save.
    func homeState(_ key: HanlinAgentHomeStateKey) throws -> HanlinAgentHomeStateSnapshot {
        guard !isChild, key.conversationID == conversationID, key.profileRevision > 0 else {
            throw HanlinHostError.invalidContext
        }
        let record = try readOriginalRecord(conversationID, namespace: namespace)
        guard record?.workflowRun == nil else { throw HanlinHostError.invalidRecord }
        return .init(recordRevision: record?.revision, state: record?.agentHomeStates?.first { $0.key == key })
    }

    func saveHomeState(_ state: HanlinAgentHomeState, replacing revision: UInt64?) throws -> HanlinAgentHomeStateSnapshot {
        guard !isChild else { throw HanlinHostError.denied }
        try state.validate(conversationID: conversationID)
        let old = try readOriginalRecord(conversationID, namespace: namespace)
        guard old?.revision == revision, old?.workflowRun == nil else { throw HanlinHostError.storeConflict }
        guard revision != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        var states = old?.agentHomeStates ?? []
        if let index = states.firstIndex(where: { $0.key == state.key }) { states[index] = state }
        else { states.append(state) }
        let next = HanlinConversationRecord(namespace: namespace, conversationID: conversationID,
            revision: revision.map { $0 + 1 } ?? 0, model: old?.model, draft: old?.draft ?? "",
            entries: old?.entries ?? [], agentProfileSnapshots: old?.agentProfileSnapshots,
            agentRunLineage: old?.agentRunLineage, modelAttempts: old?.modelAttempts, agentHomeStates: states)
        try saveRecord(next, replacing: revision)
        return .init(recordRevision: next.revision, state: state)
    }

    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        if temporary { try deleteOriginal(id, namespace: namespace, replacing: revision, save: { throw HanlinHostError.denied }); return }
        let row = try requireOriginalConversation()
        try legacyWriteScope.perform(on: row, in: context) { save in
            try deleteOriginal(id, namespace: namespace, replacing: revision, save: save)
        }
    }

    private func deleteOriginal(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64,
                                save: () throws -> Void) throws {
        guard try readOriginalRecord(id, namespace: namespace)?.revision == revision else { throw HanlinHostError.storeConflict }
        let row = try requireOriginalConversation()
        if temporary {
            if isChild {
                var children = try childRecords(in: row); children.removeValue(forKey: conversationID)
                row.agentTransientChildSDKRecordsData = try JSONEncoder().encode(children)
            } else { transientRecord = nil }
            return
        }
        if isChild {
            var children = try childRecords(in: row)
            children.removeValue(forKey: conversationID)
            let original = row.agentChildSDKRecordsData
            row.agentChildSDKRecordsData = try JSONEncoder().encode(children)
            do { try save() }
            catch { row.agentChildSDKRecordsData = original; throw error }
        } else {
            let original = row.agentSDKRecordData
            row.agentSDKRecordData = nil
            do { try save() }
            catch { row.agentSDKRecordData = original; throw error }
        }
    }
    func childRecordSnapshots() throws -> [HanlinConversationRecord] {
        Array(try childRecords(in: requireOriginalConversation()).values)
    }

    private func childRecords(in row: ChatRecords) throws -> [UUID: HanlinConversationRecord] {
        guard let bytes = temporary ? row.agentTransientChildSDKRecordsData : row.agentChildSDKRecordsData else { return [:] }
        let records = try JSONDecoder().decode([UUID: HanlinConversationRecord].self, from: bytes)
        for (id, record) in records {
            try record.validate()
            guard id == record.conversationID, record.namespace == namespace else { throw HanlinHostError.invalidRecord }
        }
        return records
    }

    /// Clears the original visible history and canonical history in the same save.
    /// An empty canonical revision remains as the CAS barrier, including revision zero when
    /// a producer has not yet made its first save. Resetting to nil would admit that old create.
    /// This is logical conversation-history deletion, not physical-store or account erasure.
    /// Run provenance and retained Home form state are cleared with that history.
    func clearHistory(replacementText: String, beforeMutation: (() -> Void)? = nil) throws -> ChatMessages {
        guard !isChild else { throw HanlinHostError.denied }
        let row = try requireOriginalConversation()
        if temporary && row.modelContext == nil {
            beforeMutation?()
            return try clearOriginalHistory(replacementText: replacementText, save: { throw HanlinHostError.denied })
        }
        return try legacyWriteScope.perform(on: row, in: context) { save in
            beforeMutation?()
            return try clearOriginalHistory(replacementText: replacementText, save: save)
        }
    }

    private func clearOriginalHistory(replacementText: String, save: () throws -> Void) throws -> ChatMessages {
        guard !isChild else { throw HanlinHostError.denied }
        let row = try requireOriginalConversation()
        let old = try readOriginalRecord(conversationID, namespace: namespace)
        guard old?.revision != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        let cleared = HanlinConversationRecord(namespace: namespace, conversationID: conversationID,
            revision: old.map { $0.revision + 1 } ?? 0)
        let bytes = try JSONEncoder().encode(cleared)
        guard row.modelContext == nil || row.modelContext === context else { throw HanlinHostError.staleContext }

        // A never-inserted temporary conversation remains entirely ephemeral.
        if temporary && row.modelContext == nil {
            let replacement = ChatMessages(role: "information", text: replacementText,
                reasoning: "", modelDisplayName: "系统", record: row)
            row.messages = [replacement]
            row.infoDescription = replacementText
            transientRecord = cleared
            row.agentTransientChildSDKRecordsData = nil
            row.agentTransientWorkflowSecrets = [:]
            row.agentChildSDKRecordsData = nil
            row.agentChildStorageGeneration = UUID()
            return replacement
        }

        // Preserve unrelated pending edits before establishing the rollback boundary.
        // No await separates this checkpoint, the deletion and the final save.
        if context.hasChanges { try save() }
        do {
            try HanlinDraftPersistence.removeStoredQuotes(from: row)
            for message in row.messages ?? [] { context.delete(message) }
            let replacement = ChatMessages(role: "information", text: replacementText,
                reasoning: "", modelDisplayName: "系统", record: row)
            context.insert(replacement)
            row.messages = [replacement]
            row.infoDescription = replacementText
            if !temporary { row.agentSDKRecordData = bytes }
            row.agentChildSDKRecordsData = nil
            row.agentChildStorageGeneration = UUID()
            try save()
            row.agentTransientChildSDKRecordsData = nil
            row.agentTransientWorkflowSecrets = [:]
            if temporary { transientRecord = cleared }
            return replacement
        } catch {
            // The checkpoint above means this rollback does not discard pre-existing edits.
            context.rollback()
            throw error
        }
    }

    /// Cold historical reconciliation only, when composition proves no live Session writer is
    /// running. Uses this SAME adapter/CAS and metadata receipt; never creates a missing record.
    func persistHistoricalReceipt(_ event: HanlinHostResultEvent, originReference: String,
                                  receiptReference: String, replacingUncertainReference: String? = nil) async throws {
        guard event.call.session.conversationID == conversationID,
              event.call.session.context.namespace == namespace,
              originReference.utf8.count <= 4096, receiptReference.utf8.count <= 4096,
              let old = try await load(conversationID, namespace: namespace), old.revision < UInt64.max,
              old.entries.contains(where: {
                  if case .presentationReference(1, let value) = $0.payload { return value.utf8.elementsEqual(originReference.utf8) }
                  return false
              }) else { throw HanlinHostError.staleContext }
        let hasOriginalIdentity = old.entries.contains {
            if case .hostResultIdentity(let id, let call) = $0.payload { return id == event.resultID && call == event.call }
            return false
        }
        let prior = old.entries.compactMap { entry -> HanlinHostExecutionResult? in
            guard entry.runID == event.call.runID, entry.step == event.call.step,
                  case .toolResult(let providerID, let receipt) = entry.payload,
                  providerID == event.call.providerCallID, receipt.result.invocationID == event.call.invocationID,
                  receipt.result.logicalToolID == event.call.logicalToolID, receipt.context == event.call.session.context else { return nil }
            return receipt
        }.last
        if hasOriginalIdentity {
            guard let prior else { throw HanlinHostError.invalidRecord }
            if prior.effectState == event.result.effectState,
               prior.reconciliationReference == event.result.reconciliationReference,
               prior.result.outcome == event.result.metadataReceipt().result.outcome { return }
            // Only an explicitly identified PROVISIONAL uncertain receipt may be reconciled.
            // A settled live Session receipt may lack the later cold-reference entry; it must
            // still reject changed outcomes instead of treating the first cold retry as new.
            guard prior.effectState == .uncertain, let replacingUncertainReference,
                  prior.reconciliationReference == replacingUncertainReference,
                  event.result.reconciliationReference?.hasPrefix(replacingUncertainReference + ":") == true else {
                throw HanlinHostError.resultMismatch
            }
        } else if prior != nil { throw HanlinHostError.invalidRecord }
        let prefix = "hanlin.split.receipt.v1:" + event.resultID.uuidString.lowercased() + ":"
        if old.entries.contains(where: {
            if case .presentationReference(1, let value) = $0.payload { return value.hasPrefix(prefix) }
            return false
        }) {
            // Exact persisted receipts returned above. An orphan/conflicting marker cannot stand
            // in for the actual canonical receipt, or permit another result for this identity.
            throw HanlinHostError.resultMismatch
        }
        guard old.entries.last?.sequence != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        let next = old.entries.last.map { $0.sequence + 1 } ?? 0
        guard next < UInt64.max - 3 else { throw HanlinHostError.storageLimitExceeded }
        let additions: [HanlinTranscriptPayload] = [.hostResultIdentity(resultID: event.resultID, call: event.call),
            .toolResult(providerCallID: event.call.providerCallID, result: event.result.metadataReceipt()),
            .presentationReference(version: 1, opaqueReference: receiptReference)]
        let entries = old.entries + additions.enumerated().map { offset, payload in
            HanlinTranscriptEntry(runID: event.call.runID, step: event.call.step,
                sequence: next + UInt64(offset), payload: payload)
        }
        try await save(.init(namespace: namespace, conversationID: conversationID, revision: old.revision + 1,
            model: old.model, draft: old.draft, entries: entries,
            agentProfileSnapshots: old.agentProfileSnapshots, agentRunLineage: old.agentRunLineage,
            workflowRun: old.workflowRun, modelAttempts: old.modelAttempts,
            agentHomeStates: old.agentHomeStates), replacing: old.revision)
    }

}
