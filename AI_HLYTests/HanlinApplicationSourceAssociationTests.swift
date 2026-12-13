import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import Security
import SwiftData
import Testing
@testable import AI_Hanlin

/// Original rows and saves only. These fixtures do not install a second
/// application runtime, make a provider request, or claim cross-process CAS.
@MainActor
@Suite("Original conversation source association", .serialized)
struct HanlinApplicationSourceAssociationTests {
    private func database(url: URL? = nil, allowsSave: Bool = true) throws -> ModelContainer {
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(url: url, allowsSave: allowsSave, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        let container = try ModelContainer(for: APIKeys.self, AllModels.self, ChatRecords.self, ChatMessages.self,
            configurations: configuration)
        container.mainContext.autosaveEnabled = false
        return container
    }

    private func withDiskStore<Result>(_ operation: (URL) throws -> Result) throws -> Result {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "HanlinSourceAssociation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        return try operation(directory.appending(path: "Original.store"))
    }

    private func withReadyStore<Result>(url: URL? = nil,
        _ operation: (ModelContainer, HanlinApplicationCredentials, UUID) throws -> Result) throws -> Result {
        let container = try database(url: url)
        let credentials = HanlinApplicationCredentials(service: "hanlin.source-association.tests." + UUID().uuidString)
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: credentials)
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: credentials.service] as CFDictionary)
        }
        let reference = try credentials.store.stage("source-association-test-noncredential",
            kind: .model, previousStoredValue: nil)
        let provider = APIKeys(company: "SOURCE_ASSOCIATION_FIXTURE", key: reference,
            requestURL: "https://example.invalid/v1/chat/completions", isHidden: false, from: .custom)
        let model = AllModels(name: "source-association-fixture", displayName: "Fixture model",
            position: 0, company: "SOURCE_ASSOCIATION_FIXTURE")
        container.mainContext.insert(provider)
        container.mainContext.insert(model)
        try container.mainContext.save()
        return try operation(container, credentials, model.id)
    }

    private func row(_ id: UUID, in context: ModelContext) throws -> ChatRecords {
        let identifier: UUID? = id
        let rows = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == identifier }))
        #expect(rows.count == 1)
        return try #require(rows.first)
    }

    private func durableBytes(_ id: UUID, in container: ModelContainer) throws -> Data? {
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        let record = try row(id, in: reader)
        return withExtendedLifetime(reader) { record.hostSourceAssociationData }
    }

    private func savedRow(in context: ModelContext, data: Data? = nil) throws -> ChatRecords {
        let record = ChatRecords(name: "Original conversation", type: "chat")
        record.hostSourceAssociationData = data
        context.insert(record)
        try context.save()
        return record
    }

    @Test
    func creationPersistsAssociationOnItsGeneratedOriginalRow() throws {
        try withReadyStore { container, _, modelID in
            let context = container.mainContext
            let bytes = Data([0, 255, 128, 0, 42])
            let record = try HanlinConversationCreation.create(in: context, title: "  Host source  ",
                modelID: modelID, sourceAssociation: bytes)
            let id = try #require(record.id)
            #expect(record.modelContext === context && record.name == "Host source")
            #expect(record.selectedModelID == modelID && record.metadataWasManuallyEdited)
            #expect(record.messages?.isEmpty != false)
            #expect(!context.hasChanges)
            #expect(try durableBytes(id, in: container) == bytes)
            #expect(try context.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
        }
    }

    @Test
    func originalCreationSignatureAndDetachedRowsKeepNilAssociation() throws {
        try withReadyStore { container, _, modelID in
            let persisted = try HanlinConversationCreation.create(in: container.mainContext, modelID: modelID)
            let detached = try HanlinConversationCreation.makeDetached(in: container.mainContext, modelID: modelID)
            #expect(persisted.hostSourceAssociationData == nil)
            #expect(detached.hostSourceAssociationData == nil && detached.modelContext == nil)
            #expect(persisted.id != detached.id)
            #expect(try durableBytes(#require(persisted.id), in: container) == nil)
        }
    }

    @Test
    func creationByteLimitRejectsBeforeProviderReadinessOrPendingChangesAreSaved() throws {
        let container = try database(), context = container.mainContext
        let existing = try savedRow(in: context)
        existing.name = "Pending original edit"
        let inserted = ChatRecords(name: "Pending insertion", type: "chat")
        context.insert(inserted)
        let beforeInsertions = Set(context.insertedModelsArray.map { ObjectIdentifier($0) })
        let beforeDeletions = Set(context.deletedModelsArray.map { ObjectIdentifier($0) })
        let oversized = Data(repeating: 7,
            count: HanlinApplicationContext.maximumConversationSourceAssociationBytes + 1)
        #expect(throws: HanlinHostError.storageLimitExceeded) {
            try HanlinConversationCreation.create(in: context, sourceAssociation: oversized)
        }
        #expect(existing.name == "Pending original edit" && context.hasChanges)
        #expect(Set(context.insertedModelsArray.map { ObjectIdentifier($0) }) == beforeInsertions)
        #expect(Set(context.deletedModelsArray.map { ObjectIdentifier($0) }) == beforeDeletions)
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        #expect(try row(#require(existing.id), in: reader).name == "Original conversation")
        #expect(try reader.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
    }

    @Test
    func maximumByteCountPersistsAndReopensWithTheSameConversation() throws {
        try withDiskStore { url in
            let bytes = Data(repeating: 255, count: HanlinApplicationContext.maximumConversationSourceAssociationBytes)
            // The writer/container leave this scope before the actual store is reopened.
            let id = try withReadyStore(url: url) { container, _, modelID in
                let record = try HanlinConversationCreation.create(in: container.mainContext,
                    modelID: modelID, sourceAssociation: bytes)
                return try #require(record.id)
            }
            let reopened = try database(url: url)
            let restored = try row(id, in: reopened.mainContext)
            #expect(restored.id == id && restored.hostSourceAssociationData == bytes)
            #expect(try reopened.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
        }
    }

    @Test
    func opaqueUpdatesDistinguishNilEmptyBinaryAndUnicodeRepresentations() throws {
        let container = try database(), context = container.mainContext
        let record = try savedRow(in: context)
        let values: [Data?] = [Data(), Data([0, 255, 128, 0]),
            Data("\u{00E9}".utf8), Data("e\u{0301}".utf8), nil]
        var previous: Data?
        for value in values {
            try HanlinConversationSourceAssociation.replace(record, with: value, expected: previous, in: context)
            #expect(try HanlinConversationSourceAssociation.read(record, in: context) == value)
            #expect(try durableBytes(#require(record.id), in: container) == value)
            previous = value
        }
    }

    @Test
    func aLaterOwnerLocalUpdateRejectsTheEarlierExpectedBytes() throws {
        let container = try database(), context = container.mainContext
        let record = try savedRow(in: context, data: Data([1]))
        try HanlinConversationSourceAssociation.replace(record, with: Data([2]), expected: Data([1]), in: context)
        #expect(throws: HanlinHostError.storeConflict) {
            try HanlinConversationSourceAssociation.replace(record, with: Data([3]), expected: Data([1]), in: context)
        }
        #expect(record.hostSourceAssociationData == Data([2]))
        #expect(try durableBytes(#require(record.id), in: container) == Data([2]))
    }

    @Test
    func mismatchedAndIdenticalUpdatesDoNotFlushUnrelatedPendingEdits() throws {
        let container = try database(), context = container.mainContext
        let record = try savedRow(in: context, data: Data([1]))
        let foreign = try savedRow(in: context)
        foreign.name = "Pending host edit"
        #expect(throws: HanlinHostError.storeConflict) {
            try HanlinConversationSourceAssociation.replace(record, with: Data([3]), expected: nil, in: context)
        }
        try HanlinConversationSourceAssociation.replace(record, with: Data([1]), expected: Data([1]), in: context)
        #expect(context.hasChanges && foreign.name == "Pending host edit")
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        #expect(try row(#require(foreign.id), in: reader).name == "Original conversation")
        #expect(record.hostSourceAssociationData == Data([1]))
    }

    @Test
    func oversizedReplacementLeavesOriginalAndPendingChangesIntact() throws {
        let container = try database(), context = container.mainContext
        let record = try savedRow(in: context, data: Data([1]))
        record.input = "Pending original draft"
        let oversized = Data(repeating: 0,
            count: HanlinApplicationContext.maximumConversationSourceAssociationBytes + 1)
        #expect(throws: HanlinHostError.storageLimitExceeded) {
            try HanlinConversationSourceAssociation.replace(record, with: oversized, expected: Data([1]), in: context)
        }
        #expect(record.hostSourceAssociationData == Data([1]) && record.input == "Pending original draft")
        let retainsPendingChangesAndOriginalBytes = try context.hasChanges
            && durableBytes(#require(record.id), in: container) == Data([1])
        #expect(retainsPendingChangesAndOriginalBytes)
    }

    @Test
    func anActualReadOnlyStoreFailureRestoresOnlyTheAssociationField() throws {
        try withDiskStore { url in
            @MainActor func seed() throws -> UUID {
                let container = try database(url: url)
                return try #require(savedRow(in: container.mainContext, data: Data([1])).id)
            }
            let id = try seed()
            let container = try database(url: url, allowsSave: false), context = container.mainContext
            let record = try row(id, in: context)
            record.name = "Unsaved host title"
            let pending = ChatRecords(name: "Unsaved host insertion", type: "chat")
            context.insert(pending)
            let insertions = Set(context.insertedModelsArray.map { ObjectIdentifier($0) })
            let deletions = Set(context.deletedModelsArray.map { ObjectIdentifier($0) })
            #expect(throws: (any Error).self) {
                try HanlinConversationSourceAssociation.replace(record, with: Data([2]), expected: Data([1]), in: context)
            }
            #expect(record.hostSourceAssociationData == Data([1]) && record.name == "Unsaved host title")
            #expect(context.hasChanges && pending.modelContext === context)
            #expect(Set(context.insertedModelsArray.map { ObjectIdentifier($0) }) == insertions)
            #expect(Set(context.deletedModelsArray.map { ObjectIdentifier($0) }) == deletions)
            #expect(try durableBytes(id, in: container) == Data([1]))
        }
    }

    @Test
    func failedCreationDoesNotPersistAnOrphanOrRollbackHostEdits() throws {
        try withDiskStore { url in
            try withReadyStore(url: url) { seeded, credentials, modelID in
                let existing = try savedRow(in: seeded.mainContext)
                let id = try #require(existing.id)
                let readOnly = try database(url: url, allowsSave: false)
                HanlinApplicationCredentialRegistry.shared.register(readOnly, credentials: credentials)
                let context = readOnly.mainContext
                let original = try row(id, in: context)
                original.name = "Pending host title"
                #expect(throws: (any Error).self) {
                    try HanlinConversationCreation.create(in: context, modelID: modelID,
                        sourceAssociation: Data([1, 2, 3]))
                }
                #expect(original.name == "Pending host title" && context.hasChanges)
                let reader = ModelContext(seeded)
                reader.autosaveEnabled = false
                #expect(try reader.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
                #expect(try row(id, in: reader).hostSourceAssociationData == nil)
            }
        }
    }

    @Test
    func sourceAssociationDoesNotBypassOriginalProviderReadiness() throws {
        let container = try database(), context = container.mainContext
        do {
            _ = try HanlinConversationCreation.create(in: context, sourceAssociation: Data([1]))
            Issue.record("Association bypassed original provider readiness")
        } catch HanlinApplicationError.noChatModelReady {
            // Match the original non-Equatable error case; all other errors propagate.
        }
        #expect(try context.fetchCount(FetchDescriptor<ChatRecords>()) == 0)
        #expect(!context.hasChanges)
    }

    @Test
    func detachedForeignDeletedAndDuplicateRowsCannotBeRelabeled() throws {
        let first = try database(), context = first.mainContext
        let original = try savedRow(in: context, data: Data([1]))
        let second = try database()
        let detached = ChatRecords(name: "Detached", type: "chat")
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinConversationSourceAssociation.replace(original, with: Data([2]), expected: Data([1]),
                in: second.mainContext)
        }
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinConversationSourceAssociation.replace(detached, with: Data([2]), expected: nil, in: context)
        }
        let duplicate = ChatRecords(id: original.id, name: "Duplicate identity", type: "chat")
        context.insert(duplicate)
        try context.save()
        #expect(throws: (any Error).self) {
            try HanlinConversationSourceAssociation.replace(original, with: Data([2]), expected: Data([1]), in: context)
        }
        context.delete(duplicate)
        try context.save()
        context.delete(original)
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinConversationSourceAssociation.replace(original, with: Data([2]), expected: Data([1]), in: context)
        }
        #expect(original.hostSourceAssociationData == Data([1]))
    }

    @MainActor
    private final class ManagedFixture {
        let container: ModelContainer
        let context: ModelContext
        let record: ChatRecords
        let foreign: ChatRecords
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let sqlite: HanlinSQLiteConversationStore
        var sourceIsCurrent = true

        init(directory: URL) throws {
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let record = ChatRecords(name: "Managed original", type: "chat")
            let foreign = ChatRecords(name: "Managed foreign", type: "chat")
            record.hostSourceAssociationData = Data([1])
            context.insert(record); context.insert(foreign)
            try context.save()
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "source-association-managed-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let namespace = try configuration.namespace(conversationID: record.id!, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext,
                isTemporary: false, isPrivate: false)
            let sqlite = try HanlinSQLiteConversationStore(directory: directory, access: access)
            self.container = container
            self.context = context
            self.record = record
            self.foreign = foreign
            self.authority = authority
            self.configuration = configuration
            self.hostContext = hostContext
            self.access = access
            self.sqlite = sqlite
        }

        func admit() async throws {
            _ = try await authority.admitLegacyWrite(for: record.id!, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: sqlite, access: access) { [weak self] in
                    guard let self, sourceIsCurrent else { throw HanlinHostError.staleContext }
                }
        }

        func replace(_ replacement: Data?, expected: Data?) throws {
            try HanlinConversationSourceAssociation.replace(record, with: replacement, expected: expected,
                in: context, scope: authority.capturedScope(for: record, in: context))
        }
    }

    private func withManagedFixture(_ operation: (ManagedFixture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "HanlinSourceAssociationManaged-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try ManagedFixture(directory: directory)
        defer { fixture.authority.invalidate() }
        try await operation(fixture)
    }

    @Test
    func managedUnadmittedAndInvalidatedNoopsStillRequireOriginalAuthority() async throws {
        try await withManagedFixture { fixture in
            #expect(throws: HanlinHostError.staleContext) {
                try fixture.replace(Data([1]), expected: Data([1]))
            }
            try await fixture.admit()
            let captured = fixture.authority.capturedScope(for: fixture.record, in: fixture.context)
            fixture.authority.invalidate()
            #expect(throws: HanlinHostError.staleContext) {
                try HanlinConversationSourceAssociation.replace(fixture.record, with: Data([1]), expected: Data([1]),
                    in: fixture.context, scope: captured)
            }
            #expect(fixture.record.hostSourceAssociationData == Data([1]) && !fixture.context.hasChanges)
        }
    }

    @Test
    func managedUpdateAndNoopRejectForeignPendingEditsWithoutFlushingOrRollback() async throws {
        try await withManagedFixture { fixture in
            try await fixture.admit()
            fixture.foreign.name = "Pending foreign title"
            for replacement in [Data([1]), Data([2])] {
                #expect(throws: HanlinHostError.unresolvedWrite) {
                    try fixture.replace(replacement, expected: Data([1]))
                }
            }
            #expect(fixture.record.hostSourceAssociationData == Data([1]))
            #expect(fixture.foreign.name == "Pending foreign title" && fixture.context.hasChanges)
            let reader = ModelContext(fixture.container)
            reader.autosaveEnabled = false
            #expect(try row(#require(fixture.foreign.id), in: reader).name == "Managed foreign")
        }
    }

    @Test
    func admittedUpdatePersistsButRevokedSourceCannotRefreshAssociation() async throws {
        try await withManagedFixture { fixture in
            try await fixture.admit()
            try fixture.replace(Data([2]), expected: Data([1]))
            #expect(try durableBytes(#require(fixture.record.id), in: fixture.container) == Data([2]))
            fixture.sourceIsCurrent = false
            #expect(throws: HanlinHostError.staleContext) {
                try fixture.replace(Data([3]), expected: Data([2]))
            }
            #expect(fixture.record.hostSourceAssociationData == Data([2]) && !fixture.context.hasChanges)
        }
    }
}
