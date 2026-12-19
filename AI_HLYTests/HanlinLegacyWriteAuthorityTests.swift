import Darwin
import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import SwiftData
import Testing
@testable import AI_Hanlin

@Model
private final class LegacyWriterForeignEntity {
    var text: String
    init(text: String) { self.text = text }
}

/// Real original rows, the original App store and the actual PR29 SQLite fence.
/// The production admission body is called directly so these fixtures never
/// install/reset the process-global application runtime or touch its container.
@MainActor
@Suite("Original App legacy writer participation", .serialized)
struct HanlinLegacyWriteAuthorityTests {
    @MainActor
    private final class Fixture {
        struct PersistedMessage {
            let id: UUID
            let text: String?
        }
        struct PersistedConversation {
            let name: String?
            let input: String?
            let agentSDKRecordData: Data?
            let messages: [PersistedMessage]
        }
        let container: ModelContainer
        let context: ModelContext
        let original: ChatRecords
        let foreign: ChatRecords
        let originalMessage: ChatMessages
        let foreignMessage: ChatMessages
        let foreignEntity: LegacyWriterForeignEntity
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let namespace: HanlinConversationNamespace
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let sqlite: HanlinSQLiteConversationStore
        var sourceIsCurrent = true

        init(directory: URL) throws {
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "legacy-writer-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self, LegacyWriterForeignEntity.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let original = ChatRecords(id: UUID(), name: "Original conversation", type: "chat")
            let foreign = ChatRecords(id: UUID(), name: "Foreign conversation", type: "chat")
            let originalMessage = ChatMessages(role: "user", text: "Original message", record: original)
            let foreignMessage = ChatMessages(role: "user", text: "Foreign message", record: foreign)
            let foreignEntity = LegacyWriterForeignEntity(text: "Other host data")
            context.insert(original); context.insert(foreign)
            context.insert(originalMessage); context.insert(foreignMessage); context.insert(foreignEntity)
            original.messages = [originalMessage]; foreign.messages = [foreignMessage]
            try context.save()
            let namespace = try configuration.namespace(conversationID: original.id!, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext, isTemporary: false, isPrivate: false)
            self.container = container; self.context = context
            self.original = original; self.foreign = foreign
            self.originalMessage = originalMessage; self.foreignMessage = foreignMessage
            self.foreignEntity = foreignEntity; self.authority = authority
            self.configuration = configuration; self.namespace = namespace
            self.hostContext = hostContext; self.access = access
            self.sqlite = try HanlinSQLiteConversationStore(directory: directory, access: access)
        }

        @discardableResult
        func admit() async throws -> HanlinLegacyWritePermit {
            try await authority.admitLegacyWrite(for: original.id!, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: sqlite, access: access) { [weak self] in
                    guard let self, sourceIsCurrent else { throw HanlinHostError.staleContext }
                }
        }

        func originalStore(managed: Bool = true) -> HanlinAppConversationStore {
            HanlinAppConversationStore(context: context, conversation: original, namespace: namespace,
                conversationID: original.id!, temporary: false, legacyWriteAuthority: managed ? authority : nil)
        }

        func record(revision: UInt64 = 0, draft: String = "Committed SDK draft") -> HanlinConversationRecord {
            HanlinConversationRecord(namespace: namespace, conversationID: original.id!, revision: revision, draft: draft)
        }

        func persistedRecord(_ id: UUID) throws -> PersistedConversation {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let value: UUID? = id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == value }))
            #expect(rows.count == 1)
            let row = try #require(rows.first)
            return withExtendedLifetime(reader) {
                PersistedConversation(name: row.name, input: row.input, agentSDKRecordData: row.agentSDKRecordData,
                    messages: (row.messages ?? []).map { .init(id: $0.id, text: $0.text) })
            }
        }
    }

    private func withFixture(_ operation: (Fixture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLegacyWriter-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Fixture(directory: directory)
        defer { fixture.authority.invalidate() }
        try await operation(fixture)
    }

    private func rejects(_ expected: HanlinHostError, _ operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Original writer unexpectedly accepted a rejected operation") }
        catch { #expect((error as? HanlinHostError) == expected) }
    }

    enum ForeignChange: CaseIterable {
        case record, message, insertedMessage, deletedMessage, deletedRecord, hostEntity
    }

    @Test
    func managedStoreWithoutAdmissionCannotFallBackToLocalSave() async throws {
        try await withFixture { fixture in
            let store = fixture.originalStore()
            await rejects(.staleContext) { try await store.save(fixture.record(), replacing: nil) }
            #expect(fixture.original.agentSDKRecordData == nil && !fixture.context.hasChanges)
        }
    }

    @Test(arguments: ForeignChange.allCases)
    func foreignPendingEditsAreNeitherFlushedNorRolledBack(_ change: ForeignChange) async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let store = fixture.originalStore()
            let foreignID = try #require(fixture.foreign.id)
            switch change {
            case .record: fixture.foreign.name = "Unsaved foreign title"
            case .message: fixture.foreignMessage.text = "Unsaved foreign text"
            case .insertedMessage:
                fixture.context.insert(ChatMessages(role: "user", text: "Unsaved foreign insertion", record: fixture.foreign))
            case .deletedMessage: fixture.context.delete(fixture.foreignMessage)
            case .deletedRecord: fixture.context.delete(fixture.foreign)
            case .hostEntity: fixture.foreignEntity.text = "Unsaved other host data"
            }
            #expect(fixture.context.hasChanges)
            let inserted = Set(fixture.context.insertedModelsArray.map { ObjectIdentifier($0) })
            let deleted = Set(fixture.context.deletedModelsArray.map { ObjectIdentifier($0) })
            await rejects(.unresolvedWrite) { try await store.save(fixture.record(), replacing: nil) }
            #expect(fixture.original.agentSDKRecordData == nil && fixture.context.hasChanges)
            #expect(Set(fixture.context.insertedModelsArray.map { ObjectIdentifier($0) }) == inserted)
            #expect(Set(fixture.context.deletedModelsArray.map { ObjectIdentifier($0) }) == deleted)
            switch change {
            case .record: #expect(fixture.foreign.name == "Unsaved foreign title")
            case .message: #expect(fixture.foreignMessage.text == "Unsaved foreign text")
            case .hostEntity: #expect(fixture.foreignEntity.text == "Unsaved other host data")
            case .insertedMessage, .deletedMessage, .deletedRecord: break
            }
            let stored = try fixture.persistedRecord(foreignID)
            #expect(stored.name == "Foreign conversation" && stored.messages.count == 1)
            #expect(stored.messages.first?.text == "Foreign message")
            #expect(try fixture.persistedRecord(fixture.original.id!).agentSDKRecordData == nil)
        }
    }

    @Test(arguments: [false, true])
    func reparentedForeignMessageDoesNotBecomeOriginalOwnership(_ afterAdmission: Bool) async throws {
        try await withFixture { fixture in
            if afterAdmission { try await fixture.admit() }
            fixture.foreignMessage.record = fixture.original
            fixture.foreignMessage.text = "Pending reparented foreign text"
            #expect(fixture.foreignMessage.record === fixture.original && fixture.context.hasChanges)
            if afterAdmission {
                let store = fixture.originalStore()
                await rejects(.unresolvedWrite) { try await store.save(fixture.record(), replacing: nil) }
            } else {
                await rejects(.unresolvedWrite) { try await fixture.admit() }
            }
            #expect(fixture.original.agentSDKRecordData == nil && fixture.context.hasChanges)
            #expect(fixture.foreignMessage.record === fixture.original)
            #expect(fixture.foreignMessage.text == "Pending reparented foreign text")
            let original = try fixture.persistedRecord(fixture.original.id!)
            let foreign = try fixture.persistedRecord(fixture.foreign.id!)
            #expect(original.messages.map(\.id) == [fixture.originalMessage.id])
            #expect(foreign.messages.map(\.id) == [fixture.foreignMessage.id])
            #expect(foreign.messages.first?.text == "Foreign message")
        }
    }

    @Test
    func prepareAndReadmissionRejectOldStoreAndCapturedMetadataScope() async throws {
        try await withFixture { fixture in
            let firstPermit = try await fixture.admit()
            let oldStore = fixture.originalStore()
            let metadataScope = fixture.authority.capturedScope(for: fixture.original, in: fixture.context)
            try await oldStore.save(fixture.record(), replacing: nil)
            let originalBytes = try #require(fixture.original.agentSDKRecordData)
            let prepared = try await fixture.sqlite.prepareLegacyCutover(firstPermit, migrationID: "original-writer-generation")
            await rejects(.staleContext) {
                try await oldStore.save(fixture.record(revision: 1, draft: "Prepared write must not land"), replacing: 0)
            }
            #expect(fixture.original.agentSDKRecordData == originalBytes)
            try await fixture.sqlite.cancelUnimportedLegacyCutover(prepared, origin: fixture.namespace)
            try await fixture.admit()
            await rejects(.staleContext) {
                try await oldStore.save(fixture.record(revision: 1, draft: "Old store must not borrow admission"), replacing: 0)
            }
            var metadataEntered = false
            await rejects(.staleContext) {
                try metadataScope.perform(on: fixture.original, in: fixture.context) { save in
                    metadataEntered = true
                    fixture.original.name = "Stale generated title"
                    try save()
                }
            }
            #expect(!metadataEntered && fixture.original.name == "Original conversation")
            let freshStore = fixture.originalStore()
            try await freshStore.save(fixture.record(revision: 1, draft: "Fresh original writer"), replacing: 0)
            let restored = try JSONDecoder().decode(HanlinConversationRecord.self,
                from: #require(fixture.original.agentSDKRecordData))
            #expect(restored.revision == 1 && restored.draft == "Fresh original writer")
        }
    }

    enum Revocation: CaseIterable { case access, source, authority }

    @Test(arguments: Revocation.allCases)
    func retainedAdmissionRevalidatesItsActualAuthority(_ revocation: Revocation) async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let store = fixture.originalStore()
            let previousInput = try fixture.persistedRecord(fixture.original.id!).input
            fixture.original.input = "Unsaved original draft"
            switch revocation {
            case .access: fixture.access.revoke()
            case .source: fixture.sourceIsCurrent = false
            case .authority: fixture.authority.invalidate()
            }
            await rejects(.staleContext) { try await store.save(fixture.record(), replacing: nil) }
            #expect(fixture.original.agentSDKRecordData == nil && fixture.context.hasChanges)
            #expect(fixture.original.input == "Unsaved original draft")
            #expect(try fixture.persistedRecord(fixture.original.id!).input == previousInput)
        }
    }

    enum AdmissionMismatch: CaseIterable { case scene, namespace, copiedAccess, autosave }

    enum InvalidExecutionIdentity: CaseIterable { case namespace, conversation, corrupt, unsupported }

    @Test(arguments: InvalidExecutionIdentity.allCases)
    func metadataOnlyWriteCannotRelabelOrRewriteInvalidOriginalExecution(_ invalid: InvalidExecutionIdentity) async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let scope = fixture.authority.capturedScope(for: fixture.original, in: fixture.context)
            let bytes: Data
            switch invalid {
            case .namespace:
                let other = try HanlinConversationNamespace(app: fixture.namespace.app, account: "another-account",
                    workspace: fixture.namespace.workspace, space: fixture.namespace.space)
                bytes = try JSONEncoder().encode(HanlinConversationRecord(namespace: other,
                    conversationID: fixture.original.id!, revision: 0))
            case .conversation:
                bytes = try JSONEncoder().encode(HanlinConversationRecord(namespace: fixture.namespace,
                    conversationID: UUID(), revision: 0))
            case .corrupt: bytes = Data("{invalid-original-record".utf8)
            case .unsupported:
                bytes = try JSONEncoder().encode(HanlinConversationRecord(formatVersion: HanlinConversationRecord.currentFormat + 1,
                    namespace: fixture.namespace, conversationID: fixture.original.id!, revision: 0))
            }
            // Construct retained legacy/corrupt input directly in this isolated
            // fixture; no production writer is used to manufacture invalid data.
            fixture.original.agentSDKRecordData = bytes
            try fixture.context.save()
            let expected: HanlinHostError = invalid == .unsupported ? .unsupportedVersion : .invalidRecord
            await rejects(expected) {
                try HanlinConversationMutation.rename(fixture.original, title: "Must not rename",
                    announceChange: true, in: fixture.context, scope: scope)
            }
            #expect(fixture.original.name == "Original conversation" && !fixture.original.metadataWasManuallyEdited)
            #expect(fixture.original.agentSDKRecordData == bytes && !fixture.context.hasChanges)
            #expect(fixture.original.messages?.count == 1)
            await rejects(expected) { try await fixture.admit() }
            #expect(try fixture.persistedRecord(fixture.original.id!).agentSDKRecordData == bytes)
        }
    }

    @Test(arguments: AdmissionMismatch.allCases)
    func admissionRequiresExactOriginalScopeAndDisabledAutosave(_ mismatch: AdmissionMismatch) async throws {
        try await withFixture { fixture in
            var configuration = fixture.configuration
            var sceneID = fixture.hostContext.sceneID
            var access = fixture.access
            switch mismatch {
            case .scene: sceneID = UUID()
            case .namespace:
                configuration = .init(appIdentifier: fixture.configuration.appIdentifier,
                    accountIdentifier: "another-account", workspaceIdentifier: fixture.configuration.workspaceIdentifier,
                    storage: .inMemory, legacyWriteAuthority: fixture.authority)
            case .copiedAccess:
                access = try .init(verifiedContext: fixture.hostContext, isTemporary: false, isPrivate: false)
            case .autosave: fixture.context.autosaveEnabled = true
            }
            defer { fixture.context.autosaveEnabled = false }
            await rejects(.staleContext) {
                try await fixture.authority.admitLegacyWrite(for: fixture.original.id!, sceneID: sceneID,
                    configuration: configuration, modelContext: fixture.context, store: fixture.sqlite, access: access) {}
            }
            #expect(fixture.original.agentSDKRecordData == nil && !fixture.context.hasChanges)
        }
    }

    @Test(arguments: [false, true])
    func oneOriginalPermitAllowsItsOwnPendingMessageAndClearHistory(_ beforeAdmission: Bool) async throws {
        try await withFixture { fixture in
            if !beforeAdmission { try await fixture.admit() }
            fixture.originalMessage.text = "Owned pending text"
            let added = ChatMessages(role: "assistant", text: "New original message", record: fixture.original)
            fixture.context.insert(added)
            if beforeAdmission { try await fixture.admit() }
            let store = fixture.originalStore()
            try await store.save(fixture.record(), replacing: nil)
            let persisted = try fixture.persistedRecord(fixture.original.id!)
            #expect(persisted.messages.contains { $0.id == added.id })
            #expect(persisted.messages.first { $0.id == fixture.originalMessage.id }?.text == "Owned pending text")
            let replacement = try store.clearHistory(replacementText: "Original clear-history marker")
            #expect(fixture.original.messages?.map(\.id) == [replacement.id])
            let record = try #require(try store.canonicalHistorySnapshot())
            #expect(record.revision == 1 && record.entries.isEmpty)
            #expect(try fixture.persistedRecord(fixture.foreign.id!).messages.first?.id == fixture.foreignMessage.id)
        }
    }

    @Test
    func unconfiguredOriginalStoreKeepsItsExistingSaveContract() async throws {
        try await withFixture { fixture in
            let configuration = HanlinApplicationConfiguration(appIdentifier: "unmanaged-original", storage: .inMemory)
            #expect(configuration.legacyWriteAuthority == nil)
            let store = fixture.originalStore(managed: false)
            try await store.save(fixture.record(), replacing: nil)
            #expect(try store.canonicalHistorySnapshot()?.revision == 0)
        }
    }
}

@MainActor
@Suite("Local SwiftData fork", .serialized)
struct HanlinLocalForkTests {
    typealias Store = HanlinLocalConversationForkStore

    @Test func authorizedReaderAndLockContention() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "file.txt")
        try Data([1, 3, 5]).write(to: url)
        #expect(try Store.readDocument(url, authorizedBy: [url]) == Data([1, 3, 5]))
        do {
            _ = try Store.readDocument(url, authorizedBy: [directory.appending(path: "other.txt")])
            Issue.record("An unrelated document grant was accepted")
        } catch CocoaError.fileReadNoPermission {}
        let schema = Schema([ChatRecords.self, ChatMessages.self, HanlinLocalForkReceipt.self])
        let db = try ModelContainer(for: schema,
            configurations: ModelConfiguration(url: directory.appending(path: "chat.store"), cloudKitDatabase: .none))
        let descriptor = try #require(try Store.acquireWriteLock(db))
        defer { Darwin.close(descriptor) }
        do {
            if let foreign = try Store.acquireWriteLock(db) { Darwin.close(foreign) }
            Issue.record("A competing writer acquired the same store")
        } catch is Store.LockBusy {}
    }

    @Test(arguments: ["search", "error", "unknown"])
    func unsupportedRoleAfterAnchorDoesNotBlockFork(role: String) throws {
        let schema = Schema([ChatRecords.self, ChatMessages.self, HanlinLocalForkReceipt.self])
        let db = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let sourceID = UUID()
        let source = ChatRecords(id: sourceID, name: "Prefix", type: "chat")
        let anchor = ChatMessages(role: "assistant", text: "keep", timestamp: Date(timeIntervalSince1970: 1))
        let later = ChatMessages(role: role, text: "omit", timestamp: Date(timeIntervalSince1970: 2))
        source.messages = [later, anchor]
        db.mainContext.insert(source)
        try db.mainContext.save()

        let config = HanlinApplicationConfiguration.hanlin
        let scope = try config.namespace(conversationID: sourceID, temporary: false)
        let state = try Store.history(sourceID, in: db.mainContext)
        let request = HanlinConversationForkRequest(namespace: scope, sourceID: sourceID,
            sourceRevision: state.revision, messageID: anchor.id, requestID: UUID())
        let receipt = try Store.commit(request, in: db, configuration: config,
            readDocument: { _ in throw HanlinHostError.denied }, validate: {})
        let target = try Store.history(receipt.targetID, in: ModelContext(db))
        #expect(target.rows.count == 1)
        #expect(target.rows.first?.text == "keep")
        #expect(target.rows.first?.role == "assistant")
        let original = try Store.history(sourceID, in: ModelContext(db))
        #expect(original.revision == state.revision)
        #expect(original.rows.last?.role == role)

        later.text = "changed"
        try db.mainContext.save()
        let stale = HanlinConversationForkRequest(namespace: scope, sourceID: sourceID,
            sourceRevision: state.revision, messageID: anchor.id, requestID: UUID())
        do {
            _ = try Store.commit(stale, in: db, configuration: config,
                readDocument: { _ in throw HanlinHostError.denied }, validate: {})
            Issue.record("A suffix edit bypassed source revision validation")
        } catch HanlinConversationForkError.staleSource {}
    }

    @Test func migrationRollbackReplayAndIndependentDocuments() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "conversation.store")
        let sourceID = UUID(), userID = UUID()
        let old = [ChatRecords.self, ChatMessages.self] as [any PersistentModel.Type]
        func open(_ types: [any PersistentModel.Type]) throws -> ModelContainer {
            try ModelContainer(for: Schema(types), configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        }
        do {
            let legacy = try open(old)
            let row = ChatRecords(id: sourceID, name: "שלום", type: "chat")
            let user = ChatMessages(id: userID, role: "user", text: "A", documents: ["file:///sample.pdf"],
                agentRunJSON: "never replay", timestamp: Date(timeIntervalSince1970: 1))
            row.messages = [user, ChatMessages(role: "assistant", text: "later", timestamp: Date(timeIntervalSince1970: 2))]
            legacy.mainContext.insert(row)
            try legacy.mainContext.save()
        }
        let schema = old + [HanlinLocalForkReceipt.self]
        let config = HanlinApplicationConfiguration.hanlin
        let scope = try config.namespace(conversationID: sourceID, temporary: false)
        let request: HanlinConversationForkRequest
        let winner: HanlinConversationForkReceipt
        do {
            let db = try open(schema)
            let state = try Store.history(sourceID, in: db.mainContext)
            #expect(state.rows.allSatisfy { $0.forkDisplayOnly == nil })
            request = .init(namespace: scope, sourceID: sourceID, sourceRevision: state.revision,
                userMessageID: userID, requestID: UUID())
            var checks = 0
            do {
                _ = try Store.commit(request, in: db, configuration: config, readDocument: { _ in Data([42]) }) {
                    checks += 1
                    if checks == 2 { throw CancellationError() }
                }
                Issue.record("Cancellation committed a fork")
            } catch is CancellationError {}
            let fresh = ModelContext(db)
            #expect(try fresh.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
            #expect(try fresh.fetchCount(FetchDescriptor<HanlinLocalForkReceipt>()) == 0)
            winner = try Store.commit(request, in: db, configuration: config,
                readDocument: { _ in Data([42]) }, validate: {})
            let conflict = HanlinConversationForkRequest(namespace: scope, sourceID: sourceID,
                sourceRevision: state.revision, userMessageID: UUID(), requestID: request.requestID)
            do {
                _ = try Store.commit(conflict, in: db, configuration: config,
                    readDocument: { _ in throw HanlinHostError.denied }, validate: {})
                Issue.record("Request identifier reused for different content")
            } catch HanlinConversationForkError.requestConflict {}
            let target = try Store.history(winner.targetID, in: ModelContext(db))
            #expect(target.rows.count == 1)
            let clone = try #require(target.rows.first)
            #expect(clone.id != userID)
            #expect(clone.agentRunJSON == nil)
            #expect(clone.documents == nil)
            let bytes = try #require(clone.forkDocumentsData)
            let docs = try JSONDecoder().decode([HanlinForkDocument].self, from: bytes)
            #expect(docs.first?.data == Data([42]))
            state.rows.first?.text = "edited"
            try db.mainContext.save()
        }
        let reopened = try open(schema)
        let target = try Store.history(winner.targetID, in: reopened.mainContext)
        reopened.mainContext.delete(target.source)
        try reopened.mainContext.save()
        let replay = try Store.commit(request, in: reopened, configuration: config,
            readDocument: { _ in throw HanlinHostError.denied }, validate: {})
        #expect(replay == winner)
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<HanlinLocalForkReceipt>()) == 1)
    }
}
