import Darwin
import CryptoKit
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
                reasoning: "", modelDisplayName: "ç³»ç»Ÿ", record: row)
            row.revisionGraphData = nil
            row.revisionArchiveData = nil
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
                reasoning: "", modelDisplayName: "ç³»ç»Ÿ", record: row)
            context.insert(replacement)
            row.revisionGraphData = nil
            row.revisionArchiveData = nil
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


/// A receipt outlives both conversations. No inverse relationship or cascade.
@Model
final class HanlinLocalForkReceipt {
    var requestID: UUID = UUID()
    var payload: Data = Data()

    init(_ receipt: HanlinConversationForkReceipt) throws {
        requestID = receipt.request.requestID
        payload = try JSONEncoder().encode(receipt)
    }
}

/// The local writer runs synchronously on the original app's main actor. Never
/// construct it as a fallback for an injected or managed store.
@MainActor
final class HanlinLocalConversationForkStore: HanlinAtomicConversationForkStore {
    typealias ReadDocument = @MainActor (URL) throws -> Data
    private let lifetime: HanlinConversationLifetime
    private let readAuthorizedDocument: ReadDocument

    /// Pass the original live URLs from the native picker, never URL strings
    /// reconstructed from a transcript. A denied or expired grant aborts the fork.
    init(lifetime: HanlinConversationLifetime, authorizedDocuments: [URL] = []) {
        self.lifetime = lifetime
        self.readAuthorizedDocument = { try Self.readDocument($0, authorizedBy: authorizedDocuments) }
    }

    static func readDocument(_ stored: URL, authorizedBy grants: [URL]) throws -> Data {
        guard stored.isFileURL, let selected = grants.first(where: {
            $0.isFileURL && $0.absoluteString.utf8.elementsEqual(stored.absoluteString.utf8)
        }) else { throw CocoaError(.fileReadNoPermission) }
        // The picker also supplies app-local copies without a security scope.
        let scoped = selected.startAccessingSecurityScopedResource()
        defer { if scoped { selected.stopAccessingSecurityScopedResource() } }
        let descriptor = Darwin.open(selected.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw CocoaError(.fileReadNoPermission) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat(), after = stat()
        guard fstat(descriptor, &before) == 0, before.st_mode & S_IFMT == S_IFREG else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let data = try handle.readToEnd() ?? Data()
        guard fstat(descriptor, &after) == 0, before.st_size == data.count,
              before.st_size == after.st_size, before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return data
    }

    /// All local fork writers use the same persistent sidecar inode. A crash
    /// releases the descriptor. Never remove the lock file while another process
    /// may be using it. This does not serialize CloudKit on different devices.
    static func acquireWriteLock(_ container: ModelContainer) throws -> Int32? {
        guard container.configurations.count == 1, let config = container.configurations.first else {
            throw HanlinHostError.invalidContext
        }
        guard !config.isStoredInMemoryOnly else { return nil }
        let lock = config.url.resolvingSymlinksInPath().appendingPathExtension("fork.lock")
        let fd = Darwin.open(lock.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard fd >= 0 else { throw CocoaError(.fileLocking) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else {
            Darwin.close(fd)
            throw CocoaError(.fileLocking)
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let busy = errno == EWOULDBLOCK
            Darwin.close(fd)
            if busy { throw LockBusy() }
            throw CocoaError(.fileLocking)
        }
        return fd
    }

    struct LockBusy: Error {}

    private func authorize(_ sourceID: UUID) throws -> HanlinApplicationConfiguration {
        let app = lifetime.context
        let config = app.configuration
        guard case .hanlin = config.storage, config.legacyWriteAuthority == nil,
              config.appIdentifier == "hanlin", config.accountIdentifier == "local-personal-library",
              config.workspaceIdentifier == "swiftdata",
              HanlinApplicationContextRegistry.context(for: app.modelContainer) === app,
              lifetime.conversationID == sourceID else { throw HanlinHostError.denied }
        try lifetime.validateMountedSource()
        guard !app.modelContainer.mainContext.hasChanges else { throw HanlinHostError.unresolvedWrite }
        return config
    }

    func currentRevision() throws -> UInt64 {
        let id = lifetime.conversationID
        _ = try authorize(id)
        let reader = ModelContext(lifetime.context.modelContainer)
        reader.autosaveEnabled = false
        return try Self.history(id, in: reader).revision
    }

    func forkConversation(_ request: HanlinConversationForkRequest) async throws -> HanlinConversationForkReceipt {
        while true {
            try Task.checkCancellation()
            let config = try authorize(request.sourceID)
            do {
                return try Self.commit(request, in: lifetime.context.modelContainer, configuration: config,
                    lifetime: lifetime, readDocument: readAuthorizedDocument,
                    validate: { _ = try self.authorize(request.sourceID) })
            } catch is LockBusy {
                try await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private struct RevisionRow: Encodable {
        let id, group: UUID
        let timestamp: Date
        let role, text, reasoning, tool, documentText: String?
        let searchEngine: String?
        let forkDisplayOnly: Bool?
        let images, audio, owned: Data?
        let documents: [String]?
    }

    /// The agent CAS alone omits legacy-only messages and edits.
    static func history(_ id: UUID, in context: ModelContext) throws
        -> (source: ChatRecords, rows: [ChatMessages], revision: UInt64) {
        let matches = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        guard matches.count == 1, let source = matches.first else { throw HanlinHostError.staleContext }
        let rows = (source.messages ?? []).sorted {
            $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp < $1.timestamp
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var hash = SHA256()
        hash.update(data: try encoder.encode(source.agentSDKRecordData))
        hash.update(data: try encoder.encode(source.lastEdited))
        for row in rows {
            guard row.record === source else { throw HanlinHostError.invalidRecord }
            hash.update(data: try encoder.encode(RevisionRow(id: row.id, group: row.groupID,
                timestamp: row.timestamp, role: row.role, text: row.text, reasoning: row.reasoning,
                tool: row.toolContent, documentText: row.document_text,
                searchEngine: row.searchEngine, forkDisplayOnly: row.forkDisplayOnly, images: row.images,
                audio: row.audioData, owned: row.forkDocumentsData, documents: row.documents)))
        }
        let revision = hash.finalize().prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        return (source, rows, revision)
    }

    private static var saving = false

    static func commit(_ request: HanlinConversationForkRequest, in container: ModelContainer,
                       configuration: HanlinApplicationConfiguration,
                       lifetime: HanlinConversationLifetime? = nil, readDocument: ReadDocument,
                       validate: () throws -> Void) throws -> HanlinConversationForkReceipt {
        guard !saving, configuration.legacyWriteAuthority == nil,
              case .hanlin = configuration.storage else { throw HanlinHostError.denied }
        if let registered = HanlinApplicationContextRegistry.context(for: container) {
            guard let lifetime, lifetime.context === registered, lifetime.conversationID == request.sourceID,
                  registered.configuration.legacyWriteAuthority == nil,
                  case .hanlin = registered.configuration.storage,
                  try registered.configuration.namespace(conversationID: request.sourceID, temporary: false) == request.namespace
            else { throw HanlinHostError.denied }
            try lifetime.validateMountedSource()
        } else {
            // The transaction fixture uses a standalone, unregistered container.
            #if DEBUG
            guard lifetime == nil else { throw HanlinHostError.denied }
            #else
            throw HanlinHostError.denied
            #endif
        }
        saving = true
        defer { saving = false }
        try Task.checkCancellation()
        try validate()
        let scope = try configuration.namespace(conversationID: request.sourceID, temporary: false)
        guard request.namespace == scope else { throw HanlinConversationForkError.wrongNamespace }
        let descriptor = try acquireWriteLock(container)
        defer { if let descriptor { Darwin.close(descriptor) } }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let key = request.requestID
        let receipts = try context.fetch(FetchDescriptor<HanlinLocalForkReceipt>(
            predicate: #Predicate { $0.requestID == key }))
        var winner: HanlinConversationForkReceipt?
        for entry in receipts {
            let receipt = try JSONDecoder().decode(HanlinConversationForkReceipt.self, from: entry.payload)
            guard receipt.request.namespace == scope else { continue }
            _ = try request.replay(receipt, in: scope)
            guard winner == nil || winner == receipt else { throw HanlinConversationForkError.requestConflict }
            winner = receipt
        }
        if let winner { return winner }

        let (source, rows, revision) = try history(request.sourceID, in: context)
        // Validate the entire snapshot, including IDs beyond the selected boundary.
        // Only the inclusive prefix needs a role representable by the shared contract.
        guard revision == request.sourceRevision else { throw HanlinConversationForkError.staleSource }
        guard Set(rows.map(\.id)).count == rows.count else { throw HanlinConversationForkError.invalidHistory }
        guard let anchor = rows.firstIndex(where: { $0.id == request.messageID }) else {
            throw HanlinConversationForkError.invalidUserMessage
        }
        let prefix = rows[...anchor]
        let summary = HanlinSharedConversationSummary(conversationID: request.sourceID, origin: scope,
            title: source.name ?? "", createdAt: rows.first?.timestamp ?? source.lastEdited,
            updatedAt: source.lastEdited, revision: revision, messageCount: prefix.count, memberships: [])
        let messages = try prefix.map { row -> HanlinSharedConversationMessage in
            let display = HanlinConversationForkRequest.isDisplayRole(row.role)
            guard row.forkDisplayOnly != true || display,
                  let role = display ? .system : HanlinSharedMessageRole(rawValue: row.role ?? "")
            else { throw HanlinHostError.invalidRecord }
            return .init(id: row.id, namespace: scope, role: role, createdAt: row.timestamp,
                text: row.text ?? (display ? "" : row.toolContent ?? ""), reasoning: row.reasoning ?? "")
        }
        let plan = try request.prepare(in: scope, source: summary, history: messages,
            resolveTargetNamespace: { try configuration.namespace(conversationID: $0, temporary: false) })
        let target = ChatRecords(id: plan.receipt.targetID, name: source.name, type: source.type)
        var groups: [UUID: UUID] = [:]
        var copied: [ChatMessages] = []
        for (row, projection) in zip(prefix, plan.messages) {
            try Task.checkCancellation()
            let group = groups[row.groupID] ?? UUID()
            groups[row.groupID] = group
            let display = HanlinConversationForkRequest.isDisplayRole(row.role)
            let clone = ChatMessages(id: projection.id, role: display ? row.role : projection.role.rawValue,
                text: display ? row.text : projection.text,
                images_text: row.images_text, reasoning: projection.reasoning, document_text: row.document_text,
                searchEngine: display ? row.searchEngine : nil,
                modelName: row.modelName, modelDisplayName: row.modelDisplayName, groupID: group,
                timestamp: row.timestamp)
            if display { clone.forkDisplayOnly = true }
            try clone.copyForkMedia(from: row, readDocument: readDocument)
            copied.append(clone)
        }
        target.messages = copied
        let receipt = try HanlinLocalForkReceipt(plan.receipt)
        do {
            context.insert(target)
            context.insert(receipt)
            try validate()
            let check = ModelContext(container)
            check.autosaveEnabled = false
            guard try history(request.sourceID, in: check).revision == revision else {
                throw HanlinConversationForkError.staleSource
            }
            try Task.checkCancellation()
            try lifetime?.validateMountedSource()
            try context.save()
            return plan.receipt
        } catch {
            context.rollback()
            throw error
        }
    }
}
