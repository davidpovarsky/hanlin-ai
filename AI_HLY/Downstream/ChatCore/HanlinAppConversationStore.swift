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
    // Capture once, never re-resolve against a successor's account or mount.
    private let executionLease: HanlinHostedConversation?

    init(context: ModelContext, conversation: ChatRecords, namespace: HanlinConversationNamespace,
         conversationID: UUID, temporary: Bool, childConversationID: UUID? = nil) {
        self.storageOwner = context.container
        self.context = context; self.conversation = conversation; self.namespace = namespace
        self.ownerConversationID = conversationID
        self.conversationID = childConversationID ?? conversationID
        self.childStorageGeneration = conversation.agentChildStorageGeneration
        self.temporary = temporary
        let mount = HanlinApplicationContextRegistry.context(for: context.container)?
            .hostedConversations[conversationID]
        executionLease = childConversationID == nil && mount?.store != nil ? mount : nil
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
        if let lease = executionLease, let store = lease.store {
            try validateLease(lease, id: id, namespace: namespace)
            let value = try await store.load(id, namespace: namespace)
            try validateLease(lease, id: id, namespace: namespace)
            if let value {
                try value.validate()
                guard value.conversationID == id, value.namespace == namespace else { throw HanlinHostError.invalidRecord }
            }
            transientRecord = value
            return value
        }
        return try readOriginalRecord(id, namespace: namespace)
    }

    private func validateLease(_ lease: HanlinHostedConversation, id: UUID,
                               namespace: HanlinConversationNamespace) throws {
        guard !temporary, !isChild, id == conversationID, namespace == self.namespace,
              lease.session.conversationID == id, lease.session.context.namespace == namespace else {
            throw HanlinHostError.staleContext
        }
        _ = try requireOriginalConversation()
        try lease.validate()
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
        else if let lease = executionLease {
            try validateLease(lease, id: id, namespace: namespace)
            record = transientRecord
        }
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
        try record.validate()
        if let lease = executionLease, let store = lease.store {
            try validateLease(lease, id: record.conversationID, namespace: record.namespace)
            try await store.save(record, replacing: revision)
            try validateLease(lease, id: record.conversationID, namespace: record.namespace)
            transientRecord = record
            return
        }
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
            do { try context.save() }
            catch { row.agentChildSDKRecordsData = original; throw error }
        } else {
            let original = row.agentSDKRecordData
            row.agentSDKRecordData = bytes
            do { try context.save() }
            catch { row.agentSDKRecordData = original; throw error }
        }
    }

    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        if let lease = executionLease, let store = lease.store {
            try validateLease(lease, id: id, namespace: namespace)
            try await store.delete(id, namespace: namespace, replacing: revision)
            try validateLease(lease, id: id, namespace: namespace)
            transientRecord = nil
            return
        }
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
            do { try context.save() }
            catch { row.agentChildSDKRecordsData = original; throw error }
        } else {
            let original = row.agentSDKRecordData
            row.agentSDKRecordData = nil
            do { try context.save() }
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
    func clearHistory(replacementText: String) throws -> ChatMessages {
        // A SwiftData-only transaction cannot clear an external CAS history.
        guard !isChild, executionLease == nil else { throw HanlinHostError.denied }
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
        if context.hasChanges { try context.save() }
        do {
            for message in row.messages ?? [] { context.delete(message) }
            let replacement = ChatMessages(role: "information", text: replacementText,
                reasoning: "", modelDisplayName: "系统", record: row)
            context.insert(replacement)
            row.messages = [replacement]
            row.infoDescription = replacementText
            if !temporary { row.agentSDKRecordData = bytes }
            row.agentChildSDKRecordsData = nil
            row.agentChildStorageGeneration = UUID()
            try context.save()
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
            workflowRun: old.workflowRun), replacing: old.revision)
    }

}
