import Foundation
import HanlinHostContracts
import HanlinLocalization
import Security
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original application embedding")
struct HanlinApplicationEmbeddingTests {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: APIKeys.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func providerFixture() throws -> (ModelContainer, HanlinApplicationModelAccess, HanlinApplicationCredentials) {
        let container = try ModelContainer(for: APIKeys.self, AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let policy = HanlinApplicationCredentials(service: "hanlin.preload.tests." + UUID().uuidString)
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: policy)
        return (container, .init(context: container.mainContext), policy)
    }

    private func removeFixtureCredentials(_ policy: HanlinApplicationCredentials) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: policy.service] as CFDictionary)
    }

    @Test
    func providerCredentialLookupUsesTheRecordsContainer() throws {
        let app = "hanlin.embedding.tests." + UUID().uuidString.lowercased()
        let firstPolicy = HanlinApplicationConfiguration(
            appIdentifier: app, accountIdentifier: "first").credentials
        let secondPolicy = HanlinApplicationConfiguration(
            appIdentifier: app, accountIdentifier: "second").credentials
        let first = try container()
        let second = try container()
        HanlinApplicationCredentialRegistry.shared.register(first, credentials: firstPolicy)
        HanlinApplicationCredentialRegistry.shared.register(second, credentials: secondPolicy)
        defer {
            for policy in [firstPolicy, secondPolicy] {
                SecItemDelete([
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: policy.service
                ] as CFDictionary)
            }
        }

        let reference = try firstPolicy.store.stage("synthetic-host-credential",
            kind: .model, previousStoredValue: nil)
        let firstRecord = APIKeys(company: "fixture", key: reference)
        let secondRecord = APIKeys(company: "fixture", key: reference)
        first.mainContext.insert(firstRecord)
        second.mainContext.insert(secondRecord)
        try first.mainContext.save()
        try second.mainContext.save()

        #expect(try HanlinAppProviderCredentials.shared.resolve(firstRecord) == "synthetic-host-credential")
        #expect(throws: (any Error).self) {
            try HanlinAppProviderCredentials.shared.resolve(secondRecord)
        }
        // Opening/reading the second container must not change the first one.
        #expect(try HanlinAppProviderCredentials.shared.resolve(firstRecord) == "synthetic-host-credential")
    }

    @Test
    func originalRuntimeCannotBeRedirectedToAnotherContainer() throws {
        let runtime = HanlinApplicationProcessRuntime()
        let first = try container()
        let second = try container()
        let configuration = HanlinApplicationRuntimeConfiguration(
            directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
            mcpSecretService: "fixture.mcp", environmentSecretService: "fixture.environment")
        try runtime.install(configuration, modelContainer: first)
        try runtime.install(configuration, modelContainer: first)
        #expect(throws: HanlinApplicationError.self) {
            try runtime.install(configuration, modelContainer: second)
        }
        #expect(runtime.configuration == configuration)
    }

    @Test
    func programmaticProviderAndModelUseOriginalRowsAndProtectedWriter() throws {
        let container = try ModelContainer(for: APIKeys.self, AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let policy = HanlinApplicationCredentials(service: "hanlin.model-api.tests." + UUID().uuidString)
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: policy)
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: policy.service] as CFDictionary)
        }
        let access = HanlinApplicationModelAccess(context: container.mainContext)
        var configuration = HanlinApplicationProviderConfiguration(identifier: "CUSTOM_FIXTURE",
            displayName: "Host provider", endpoint: URL(string: "https://example.invalid/v1/chat/completions"))
        let provider = try access.createProvider(configuration, credential: "synthetic-first")
        #expect(provider.usesProtectedCredentialStorage)
        #expect(!provider.isBuiltIn)
        #expect(try access.providerCredential(provider.id) == "synthetic-first")
        let originalProvider = try access.provider(provider.id)
        let firstReference = originalProvider.key
        #expect(firstReference != "synthetic-first")
        configuration.displayName = "Renamed host provider"
        configuration.api = .anthropic
        let renamed = try access.updateProvider(configuration)
        #expect(renamed.id == provider.id)
        #expect(originalProvider.apiType == .anthropic)
        #expect(originalProvider.key == firstReference)
        try access.setProviderCredential("synthetic-rotated", provider: provider.id)
        #expect(originalProvider.key != firstReference)
        #expect(try access.providerCredential(provider.id) == "synthetic-rotated")
        try access.setProviderCredential("", provider: provider.id)
        #expect(try access.providerCredential(provider.id) == "")

        let capabilities = HanlinApplicationModelCapabilities(tools: true, search: true,
            reasoning: true, adjustableReasoning: true, imageInput: true)
        let created = try access.createModel(modelID: "fixture-model", displayName: "Host model",
            provider: provider.id, capabilities: capabilities, isHidden: false)
        #expect(created.baseModelID == "fixture-model")
        #expect(created.modelID == "fixture-model_repeat_CUSTOM_FIXTURE")
        #expect(created.capabilities == capabilities)
        #expect(!created.isBuiltIn)
        let changed = try access.updateModel(created.id, displayName: "Renamed model",
            capabilities: nil, isHidden: true, position: 12)
        #expect(changed.id == created.id)
        #expect(changed.modelID == created.modelID)
        #expect(changed.displayName == "Renamed model")
        #expect(changed.isHidden && changed.position == 12)
        let namesake = AllModels(name: created.modelID, displayName: "A distinct original row",
            position: 13, company: provider.id, systemProvision: false)
        container.mainContext.insert(namesake)
        try container.mainContext.save()
        try access.deleteModel(created.id)
        #expect(throws: HanlinApplicationModelConfigurationError.self) { try access.model(created.id) }
        #expect(try access.model(namesake.id).displayName == "A distinct original row")
        try access.deleteProvider(provider.id)
        #expect(try access.providers().isEmpty)
        #expect(try access.model(namesake.id).id == namesake.id)
    }

    @Test
    func hostConstructedActivitySnapshotPreservesIdentityAndOriginalPayloads() throws {
        let id = UUID()
        let group = UUID()
        let date = Date(timeIntervalSince1970: 1234)
        let images = [Data([0, 1, 255])]
        let snapshot = HanlinConversationMessageSnapshot(id: id, text: "Observed answer",
            reasoning: "Observed reasoning", toolContent: "Observed tool result", toolName: "host-tool",
            imageData: try JSONEncoder().encode(images), nativeUIBlocksJSON: "[]",
            agentRunJSON: "{\"hostFixture\":true}", presentationSnapshot: Data([3, 2, 1]),
            groupID: group, timestamp: date, finishReason: "stop")
        #expect(snapshot.id == id && snapshot.groupID == group && snapshot.timestamp == date)
        #expect(snapshot.toolContent == "Observed tool result")
        #expect(snapshot.agentRunJSON == "{\"hostFixture\":true}")
        #expect(snapshot.presentationSnapshot == Data([3, 2, 1]))
        #expect(try snapshot.decodedImageData() == images)
        #expect(HanlinConversationMessageSnapshot(id: id).groupID == id)
        _ = HanlinToolActivityView(message: snapshot)
    }

    @Test
    func providerPreloadingPreservesDistinctRoutingIdentitiesWithEqualNames() throws {
        let (container, access, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        for identifier in ["HOST_FIRST", "HOST_SECOND"] {
            try access.createProvider(.init(identifier: identifier, displayName: "Same display name",
                endpoint: URL(string: "https://example.invalid/" + identifier)), credential: "synthetic-" + identifier)
        }
        let first = try access.provider("HOST_FIRST"), second = try access.provider("HOST_SECOND")
        let firstID = first.persistentModelID, secondID = second.persistentModelID
        let firstKey = first.key, secondKey = second.key
        preloadAPIKeysIfNeeded(context: container.mainContext)
        #expect(try access.provider("HOST_FIRST").persistentModelID == firstID)
        #expect(try access.provider("HOST_SECOND").persistentModelID == secondID)
        #expect(first.key == firstKey && second.key == secondKey)
        #expect(try access.providerCredential("HOST_FIRST") == "synthetic-HOST_FIRST")
        #expect(try access.providerCredential("HOST_SECOND") == "synthetic-HOST_SECOND")
    }

    @Test
    func providerPreloadingKeepsCustomBuiltinRoutingOverride() throws {
        let (container, access, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        try access.createProvider(.init(identifier: "OPENAI", displayName: "Host-owned route",
            endpoint: URL(string: "https://example.invalid/messages"), api: .anthropic), credential: "synthetic-host-route")
        let original = try access.provider("OPENAI")
        let id = original.persistentModelID, reference = original.key
        preloadAPIKeysIfNeeded(context: container.mainContext)
        preloadAPIKeysIfNeeded(context: container.mainContext)
        let restored = try access.provider("OPENAI") // Exactly one original routing identity.
        #expect(restored.persistentModelID == id && restored.key == reference)
        #expect(restored.name == "Host-owned route" && restored.from == .custom)
        #expect(restored.requestURL == "https://example.invalid/messages" && restored.apiType == .anthropic)
        #expect(try access.providerCredential("OPENAI") == "synthetic-host-route")
    }

    @Test
    func providerPreloadingPreservesRenamedBuiltinCredentials() throws {
        let (container, access, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        preloadAPIKeysIfNeeded(context: container.mainContext)
        try access.setProviderCredential("synthetic-builtin", provider: "OPENAI")
        let original = try access.provider("OPENAI")
        let id = original.persistentModelID, reference = original.key
        var configuration = HanlinApplicationProvider(original).configuration
        configuration.displayName = "Renamed by the host"
        try access.updateProvider(configuration)
        preloadAPIKeysIfNeeded(context: container.mainContext)
        let restored = try access.provider("OPENAI")
        #expect(restored.persistentModelID == id && restored.key == reference)
        #expect(restored.name == "Renamed by the host" && restored.from == .system)
        #expect(try access.providerCredential("OPENAI") == "synthetic-builtin")
    }

    @Test
    func explicitBuiltinRequestOverrideStaysHostOwnedDuringPreload() throws {
        let (container, access, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        preloadAPIKeysIfNeeded(context: container.mainContext)
        try access.setProviderCredential("synthetic-custom-endpoint", provider: "OPENAI")
        let original = try access.provider("OPENAI")
        let id = original.persistentModelID, reference = original.key
        var configuration = HanlinApplicationProvider(original).configuration
        configuration.endpoint = URL(string: "https://example.invalid/v1/messages")
        configuration.api = .anthropic
        try access.updateProvider(configuration)
        preloadAPIKeysIfNeeded(context: container.mainContext)
        let restored = try access.provider("OPENAI")
        #expect(restored.persistentModelID == id && restored.key == reference)
        #expect(restored.from == .custom && restored.apiType == .anthropic)
        #expect(restored.requestURL == configuration.endpoint?.absoluteString)
        #expect(try access.providerCredential("OPENAI") == "synthetic-custom-endpoint")
    }

    @Test
    func providerPreloadingRetainsAmbiguousLegacyCredentialRows() throws {
        let (container, access, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        let first = APIKeys(name: "Legacy first", company: "OPENAI", requestURL: "https://first.invalid")
        let second = APIKeys(name: "Legacy second", company: "OPENAI", requestURL: "https://second.invalid")
        try HanlinAppProviderCredentials.shared.insert(first, value: "synthetic-first", in: container.mainContext)
        try HanlinAppProviderCredentials.shared.insert(second, value: "synthetic-second", in: container.mainContext)
        let firstID = first.persistentModelID, secondID = second.persistentModelID
        let firstKey = first.key, secondKey = second.key
        preloadAPIKeysIfNeeded(context: container.mainContext)
        #expect(throws: HanlinApplicationModelConfigurationError.self) { try access.provider("OPENAI") }
        let rows = try container.mainContext.fetch(FetchDescriptor<APIKeys>()).filter { $0.company == "OPENAI" }
        #expect(Set(rows.map(\.persistentModelID)) == Set([firstID, secondID]))
        #expect(first.key == firstKey && second.key == secondKey)
        #expect(first.requestURL == "https://first.invalid" && second.requestURL == "https://second.invalid")
        #expect(try HanlinAppProviderCredentials.shared.resolve(first) == "synthetic-first")
        #expect(try HanlinAppProviderCredentials.shared.resolve(second) == "synthetic-second")
    }

    @Test
    func modelPreloadingKeepsCustomMetadataForMatchingCatalogName() throws {
        let (container, _, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        let catalog = try #require(getModelList().first { $0.name?.isEmpty == false && $0.company != "LOCAL" })
        let model = AllModels(name: catalog.name, displayName: "Host-owned model",
            position: 900, company: "HOST_ROUTING_ID", price: -1, isHidden: true,
            supportsSearch: !catalog.supportsSearch, supportsTextGen: !catalog.supportsTextGen,
            supportsMultimodal: !catalog.supportsMultimodal, supportsReasoning: !catalog.supportsReasoning,
            supportReasoningChange: !catalog.supportReasoningChange, supportsImageGen: !catalog.supportsImageGen,
            supportsVoiceGen: !catalog.supportsVoiceGen, supportsToolUse: !catalog.supportsToolUse,
            systemProvision: false)
        container.mainContext.insert(model)
        try container.mainContext.save()
        let id = model.id, capabilities = HanlinApplicationModelCapabilities(model)
        preloadModelDataIfNeeded(context: container.mainContext)
        let rows = try container.mainContext.fetch(FetchDescriptor<AllModels>()).filter { $0.id == id }
        #expect(rows.count == 1)
        #expect(model.company == "HOST_ROUTING_ID" && model.displayName == "Host-owned model")
        #expect(model.position == 900 && model.price == -1 && model.isHidden)
        #expect(HanlinApplicationModelCapabilities(model) == capabilities)
    }
    @Test
    func modelPreloadingPreservesDistinctCustomRowsWithEqualNames() throws {
        let (container, _, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        let first = AllModels(name: "legacy-shared-name", displayName: "First custom model",
            position: 900, company: "HOST_FIRST", supportsToolUse: true, systemProvision: false)
        let second = AllModels(name: "legacy-shared-name", displayName: "Second custom model",
            position: 901, company: "HOST_SECOND", supportsReasoning: true, systemProvision: false)
        let malformed = AllModels(name: nil, displayName: "Retained legacy custom metadata",
            position: 902, company: "HOST_LEGACY", systemProvision: false)
        for model in [first, second, malformed] { container.mainContext.insert(model) }
        try container.mainContext.save()
        let ids = Set([first.id, second.id, malformed.id])
        preloadModelDataIfNeeded(context: container.mainContext)
        let retained = try container.mainContext.fetch(FetchDescriptor<AllModels>()).filter { ids.contains($0.id) }
        #expect(Set(retained.map(\.id)) == ids)
        #expect(first.company == "HOST_FIRST" && first.supportsToolUse)
        #expect(second.company == "HOST_SECOND" && second.supportsReasoning)
        #expect(malformed.displayName == "Retained legacy custom metadata")
    }

    @Test
    func modelPreloadingRetainsBuiltinCustomNameCollision() throws {
        let (container, _, policy) = try providerFixture()
        defer { removeFixtureCredentials(policy) }
        let builtin = try #require(getModelList().first { $0.name?.isEmpty == false && $0.company != "LOCAL" })
        let custom = AllModels(name: builtin.name, displayName: "Host-owned collision",
            position: 900, company: "HOST_ROUTING_ID", price: -1, isHidden: true,
            supportsToolUse: !builtin.supportsToolUse, systemProvision: false)
        container.mainContext.insert(builtin)
        container.mainContext.insert(custom)
        try container.mainContext.save()
        let ids = Set([builtin.id, custom.id])
        let company = builtin.company, capabilities = HanlinApplicationModelCapabilities(custom)
        preloadModelDataIfNeeded(context: container.mainContext)
        let retained = try container.mainContext.fetch(FetchDescriptor<AllModels>()).filter { ids.contains($0.id) }
        #expect(Set(retained.map(\.id)) == ids)
        #expect(builtin.company == company && builtin.systemProvision)
        #expect(custom.company == "HOST_ROUTING_ID" && custom.price == -1 && custom.isHidden)
        #expect(!custom.systemProvision && HanlinApplicationModelCapabilities(custom) == capabilities)
    }

    @Test
    func conversationMetadataMutatesOnlyTheOriginalRowsAndPreservesAnnouncement() throws {
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let original = ChatRecords(name: "Equal original title", type: "chat", input: "Unsent original draft")
        let namesake = ChatRecords(name: "Equal original title", type: "chat")
        context.insert(original); context.insert(namesake)
        try context.save()
        let originalID = original.persistentModelID, namesakeID = namesake.persistentModelID
        let announcement = try #require(try HanlinConversationMutation.rename(original, title: "Renamed שלום",
            announceChange: true, in: context))
        try HanlinConversationMutation.setPinned(original, isPinned: true, in: context)
        #expect(original.persistentModelID == originalID && original.isPinned)
        #expect(original.name == "Renamed שלום" && original.input == "Unsent original draft")
        #expect(namesake.persistentModelID == namesakeID && namesake.name == "Equal original title" && !namesake.isPinned)
        #expect(announcement.role == "information" && announcement.record === original)
        let expectedAnnouncement = String(format: String(localized: "Conversation renamed to %@",
            bundle: HanlinLocalization.bundle), "Renamed שלום")
        #expect(announcement.text == expectedAnnouncement)
        #expect(try HanlinConversationMutation.rename(original, title: "Renamed שלום",
            announceChange: true, in: context) == nil)
        #expect(try context.fetch(FetchDescriptor<ChatMessages>()).count == 1)
        #expect(throws: HanlinConversationMutationError.emptyTitle) {
            try HanlinConversationMutation.rename(original, title: "", announceChange: true, in: context)
        }
        let temporary = ChatRecords(name: "Detached temporary title", type: "chat")
        try HanlinConversationMutation.rename(temporary, title: "Renamed temporary title",
            announceChange: false, in: context, temporary: true)
        #expect(temporary.name == "Renamed temporary title" && temporary.modelContext == nil)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).count == 2)
        #expect(try context.fetch(FetchDescriptor<ChatMessages>()).count == 1)
    }

    @Test
    func conversationDeletionRevokesPreparationAndRejectsLateProjection() throws {
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let original = ChatRecords(name: "Original pending turn", type: "chat")
        let assistant = ChatMessages(role: "assistant", text: "Partial original answer", record: original)
        context.insert(original); context.insert(assistant); try context.save()
        let id = try #require(original.id), owner = HanlinAppAgentSessionOwner()
        let request = HanlinAppAgentSessionOwner.Request(conversation: original, conversationID: id,
            sceneID: UUID(), rowID: assistant.id, uiRunID: UUID(), temporary: false, interaction: nil)
        let access = try owner.prepareDataAccess(request: request, modelContext: context)
        let lease = try HanlinConversationRunLease.acquire(container: container, conversationID: id)
        let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "fixture")
        let projection = HanlinConversationStreamProjection(record: original, context: context,
            messages: [assistant], assistant: assistant, coordinator: coordinator, lease: lease)
        var revokedBeforeDelete = false
        lease.onRevoke {
            revokedBeforeDelete = lease.isRevoked && !original.isDeleted
            #expect(throws: HanlinHostError.staleContext) {
                try owner.requireDataAccess(access, request: request, modelContext: context)
            }
        }
        try HanlinConversationMutation.delete(original, in: context)
        #expect(revokedBeforeDelete)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<ChatMessages>()).isEmpty)
        projection.consume(StreamData(content: "Late answer must not return"))
        #expect(throws: CancellationError.self) { try projection.finish() }
        projection.fail(HanlinHostError.cancelled)
        projection.cancel()
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<ChatMessages>()).isEmpty)

        let replacement = ChatRecords(id: id, name: "Distinct replacement row", type: "chat")
        context.insert(replacement); try context.save()
        let next = try HanlinConversationRunLease.acquire(container: container, conversationID: id)
        defer { next.release() }
        lease.release()
        #expect(throws: HanlinHostError.duplicateInvocation) {
            try HanlinConversationRunLease.acquire(container: container, conversationID: id)
        }
        #expect(replacement.agentSDKRecordData == nil)
    }

    @Test
    func conversationMutationRejectsAForeignContainerBeforeRevocation() throws {
        @MainActor func database() throws -> ModelContainer {
            try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
        let first = try database(), second = try database(), id = UUID()
        let firstRow = ChatRecords(id: id, name: "First account row", type: "chat")
        let secondRow = ChatRecords(id: id, name: "Second account row", type: "chat")
        first.mainContext.insert(firstRow); second.mainContext.insert(secondRow)
        try first.mainContext.save(); try second.mainContext.save()
        let firstLease = try HanlinConversationRunLease.acquire(container: first, conversationID: id)
        let secondLease = try HanlinConversationRunLease.acquire(container: second, conversationID: id)
        defer { firstLease.release(); secondLease.release() }
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinConversationMutation.delete(firstRow, in: second.mainContext)
        }
        #expect(!firstLease.isRevoked && !secondLease.isRevoked)
        try HanlinConversationMutation.delete(firstRow, in: first.mainContext)
        #expect(firstLease.isRevoked && !secondLease.isRevoked)
        #expect(try second.mainContext.fetch(FetchDescriptor<ChatRecords>()).first === secondRow)
    }

    @Test
    func conversationMetadataAndDeletionReturnSaveFailuresAndRollback() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-mutation-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Original.store")
        @MainActor func database(allowsSave: Bool) throws -> ModelContainer {
            try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(url: url, allowsSave: allowsSave, cloudKitDatabase: .none))
        }
        @MainActor func seed() throws {
            let container = try database(allowsSave: true)
            let row = ChatRecords(name: "Durable original title", type: "chat", input: "Durable unsent draft")
            let message = ChatMessages(role: "user", text: "Durable original history", record: row)
            container.mainContext.insert(row); container.mainContext.insert(message)
            try container.mainContext.save()
        }
        try seed()
        let container = try database(allowsSave: false), context = container.mainContext
        context.autosaveEnabled = false
        let row = try #require(context.fetch(FetchDescriptor<ChatRecords>()).first)
        let operations: [@MainActor () throws -> Void] = [
            { _ = try HanlinConversationMutation.rename(row, title: "Must not persist", announceChange: true, in: context) },
            { try HanlinConversationMutation.setPinned(row, isPinned: true, in: context) },
            { try HanlinConversationMutation.delete(row, in: context) }
        ]
        for operation in operations {
            do { try operation(); Issue.record("Read-only original store reported mutation success") }
            catch { #expect(!context.hasChanges) }
            #expect(row.name == "Durable original title" && row.input == "Durable unsent draft" && !row.isPinned)
            #expect(try context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
            #expect(try context.fetch(FetchDescriptor<ChatMessages>()).map(\.text) == ["Durable original history"])
        }
    }

}

// Test-only H6 disk migration probe. AppDataManager remains the original full schema.
// These declarations are appended to the existing app-hosted test source in two
// separate source carriers. They are not a replacement model or migration schema.
import CryptoKit

private enum H6DiskProbeError: Error { case refused(String) }

private struct H6DiskRequest: Codable {
    let formatVersion: Int
    let phase: String
    let runID: UUID
    let oldProductionCommit: String
    let candidateProductionCommit: String
    let carrierCommit: String
    let previousObservationSHA256: String?
}

private struct H6DiskObservation: Codable {
    let formatVersion: Int
    let status: String
    let request: H6DiskRequest
    let productionOrigin: String
    let processID: Int32
    let processNonce: UUID
    let schemaNames: [String]
    let snapshot: [String: [[String: String]]]
    let selectedModelIDs: [String: String?]
    let resolvedModelIDs: [String: String?]
}

@MainActor
private enum H6DiskProbe {
    static let oldCommit = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
    static let candidateCommit = "9e35545895e5da16fc7f8e961ee6d42cc75e2140"
    static let provider = "H6_ORIGINAL_DISK_FIXTURE"
    static let firstID = UUID(uuidString: "61B4D466-96B0-439E-A59A-7B85D16E1781")!
    static let secondID = UUID(uuidString: "9884F953-39F0-4415-87D1-AB0C23CF5C12")!
    static let names = ["legacy-first", "legacy-second", "legacy-none", "legacy-nil",
                        "legacy-out-of-range", "legacy-nil-id"]
    static let expectedSchemaNames = ["APIKeys", "AllModels", "ChatMessages", "ChatRecords",
        "ChatSavedExcerpt", "KnowledgeChunk", "KnowledgeRecords", "MemoryArchive", "PromptRepo",
        "SearchKeys", "ToolKeys", "TranslationDic", "UserInfo"].map { "AI_Hanlin." + $0 }.sorted()

    static func demand(_ condition: Bool, _ message: String) throws {
        guard condition else { throw H6DiskProbeError.refused(message) }
    }

    static func json<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return try encoder.encode(value)
    }

    static func value<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try json(value), as: UTF8.self)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func readRegular(_ url: URL, maximum: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try demand(values.isRegularFile == true && values.isSymbolicLink != true,
                   "Fixture input is not a regular file")
        try demand((values.fileSize ?? -1) >= 0 && (values.fileSize ?? Int.max) <= maximum,
                   "Fixture input exceeds its declared bound")
        let data = try Data(contentsOf: url)
        try demand(data.count == values.fileSize, "Fixture input changed during read")
        return data
    }

    static func base() throws -> URL {
        let documents = try FileManager.default.url(for: .documentDirectory,
            in: .userDomainMask, appropriateFor: nil, create: false).resolvingSymlinksInPath()
        let root = documents.appendingPathComponent("H6OriginalModelMigration", isDirectory: true)
        let metadata = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try demand(metadata.isDirectory == true && metadata.isSymbolicLink != true,
                   "The original owner must stage the isolated request directory")
        try demand(root.resolvingSymlinksInPath() == root, "Fixture directory redirects outside Documents")
        return root
    }

    static func request(_ phase: String) throws -> (H6DiskRequest, URL) {
        let root = try base()
        let request = try JSONDecoder().decode(H6DiskRequest.self,
            from: readRegular(root.appendingPathComponent("request-" + phase + ".json"), maximum: 8192))
        try demand(request.formatVersion == 1 && request.phase == phase,
                   "This process was not selected for the exact requested phase")
        try demand(request.oldProductionCommit == oldCommit &&
                   request.candidateProductionCommit == candidateCommit,
                   "The request has different production origins")
        try demand(request.carrierCommit.count == 40 &&
                   request.carrierCommit.allSatisfy { "0123456789abcdef".contains($0) },
                   "A real source carrier commit is required")
        let runMarker = try readRegular(root.appendingPathComponent("run-id.txt"), maximum: 64)
        try demand(String(decoding: runMarker, as: UTF8.self) == request.runID.uuidString + "\n",
                   "The phase belongs to another isolated migration run")
        let directory = root.appendingPathComponent(phase, isDirectory: true)
            .appendingPathComponent(request.runID.uuidString, isDirectory: true)
        return (request, directory)
    }

    static func container(_ request: H6DiskRequest, directory: URL) throws -> ModelContainer {
        try demand(AppDataManager.modelTypes.map { String(reflecting: $0) }.sorted() == expectedSchemaNames,
                   "The original full thirteen-model module schema changed")
        let metadata = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try demand(metadata.isDirectory == true && metadata.isSymbolicLink != true,
                   "Fixture directory is not owned regular storage")
        try demand(directory.resolvingSymlinksInPath() == directory, "Fixture directory is redirected")
        let configuration = HanlinApplicationConfiguration(
            appIdentifier: "hanlin.h6.disk-migration." + request.runID.uuidString,
            accountIdentifier: "owned-source-fixture", workspaceIdentifier: "original-schema",
            storage: .file(directory.appendingPathComponent("Chat.store")))
        let container = try configuration.makeModelContainer()
        container.mainContext.autosaveEnabled = false
        return container
    }

    static func records(_ context: ModelContext) throws -> [ChatRecords] {
        let records = try context.fetch(FetchDescriptor<ChatRecords>())
        try demand(records.count == names.count && records.compactMap(\.name).sorted() == names.sorted(),
                   "The actual conversation set differs")
        return records.sorted { ($0.name ?? "") < ($1.name ?? "") }
    }

    static func snapshot(_ context: ModelContext) throws -> [String: [[String: String]]] {
        let providers = try context.fetch(FetchDescriptor<APIKeys>())
        let models = try context.fetch(FetchDescriptor<AllModels>()).sorted { $0.id.uuidString < $1.id.uuidString }
        let messages = try context.fetch(FetchDescriptor<ChatMessages>()).sorted { $0.id.uuidString < $1.id.uuidString }
        try demand(providers.count == 1 && providers[0].company == provider && providers[0].key == "",
                   "Fixture provider/empty credential changed")
        try demand(models.map(\.id).sorted { $0.uuidString < $1.uuidString } ==
                   [firstID, secondID].sorted { $0.uuidString < $1.uuidString }, "Fixture models changed")
        try demand(messages.count == 12, "An original message or relationship was lost")
        let providerRows = try providers.map { p in
            try ["name": value(p.name), "company": value(p.company), "key": value(p.key),
                 "requestURL": value(p.requestURL), "isHidden": value(p.isHidden), "help": value(p.help),
                 "apiType": value(p.apiType.rawValue), "from": value(p.from.rawValue),
                 "timestamp": value(p.timestamp), "autoProbeCapabilities": value(p.autoProbeCapabilities)]
        }
        let modelRows = try models.map { m in
            try ["id": value(m.id), "name": value(m.name), "displayName": value(m.displayName),
                 "identity": value(m.identity), "position": value(m.position), "company": value(m.company),
                 "price": value(m.price), "isHidden": value(m.isHidden), "supportsSearch": value(m.supportsSearch),
                 "supportsTextGen": value(m.supportsTextGen), "supportsMultimodal": value(m.supportsMultimodal),
                 "supportsReasoning": value(m.supportsReasoning), "supportReasoningChange": value(m.supportReasoningChange),
                 "supportsImageGen": value(m.supportsImageGen), "supportsVoiceGen": value(m.supportsVoiceGen),
                 "supportsToolUse": value(m.supportsToolUse), "systemProvision": value(m.systemProvision),
                 "icon": value(m.icon), "briefDescription": value(m.briefDescription),
                 "characterDesign": value(m.characterDesign), "relatedKnowledge": value(m.relatedKnowledge),
                 "catalogMetadataJSON": value(m.catalogMetadataJSON), "promptCachePolicyJSON": value(m.promptCachePolicyJSON)]
        }
        let allRecords = try records(context)
        try demand(allRecords.allSatisfy { ($0.messages ?? []).count == 2 },
                   "An original conversation-to-message relationship was lost")
        let relatedIDs = allRecords.flatMap { ($0.messages ?? []).map(\.id) }
        try demand(Set(relatedIDs) == Set(messages.map(\.id)) && relatedIDs.count == messages.count &&
                   messages.allSatisfy { message in
                       allRecords.contains { record in
                           message.record?.persistentModelID == record.persistentModelID &&
                           (record.messages ?? []).contains { $0.id == message.id }
                       }
                   }, "The original inverse relationships no longer agree")
        let recordRows = try allRecords.map { r in
            try ["id": value(r.id), "name": value(r.name), "type": value(r.type),
                 "infoDescription": value(r.infoDescription), "lastEdited": value(r.lastEdited),
                 "isPinned": value(r.isPinned), "metadataWasManuallyEdited": value(r.metadataWasManuallyEdited),
                 "icon": value(r.icon), "color": value(r.color), "input": value(r.input),
                 "useModel": value(r.useModel), "temperature": value(r.temperature), "topP": value(r.topP),
                 "maxTokens": value(r.maxTokens), "maxMessagesNum": value(r.maxMessagesNum),
                 "systemMessage": value(r.systemMessage), "useSystemMessage": value(r.useSystemMessage),
                 "canvas": value(r.canvas), "agentSDKRecordData": value(r.agentSDKRecordData),
                 "capabilityDraftData": value(r.capabilityDraftData),
                 "presentationAssignmentData": value(r.presentationAssignmentData),
                 "messageIDs": value((r.messages ?? []).map { $0.id.uuidString }.sorted())]
        }
        let messageRows = try messages.map { m in
            try ["id": value(m.id), "role": value(m.role), "text": value(m.text),
                 "translatedText": value(m.translatedText), "images": value(m.images), "images_text": value(m.images_text),
                 "reasoning": value(m.reasoning), "reasoningTime": value(m.reasoningTime),
                 "reasoningExpanded": value(m.reasoningExpanded), "toolContent": value(m.toolContent),
                 "toolName": value(m.toolName), "toolContentExpanded": value(m.toolContentExpanded),
                 "documents": value(m.documents), "document_text": value(m.document_text),
                 "resources": value(m.resources), "searchEngine": value(m.searchEngine),
                 "promptUse": value(m.promptUse), "locationsInfo": value(m.locationsInfo),
                 "routeInfoData": value(m.routeInfoData), "mailMessageData": value(m.mailMessageData),
                 "events": value(m.events), "htmlContent": value(m.htmlContent), "healthData": value(m.healthData),
                 "codeBlockData": value(m.codeBlockData), "knowledgeCard": value(m.knowledgeCard),
                 "nativeUIBlocksJSON": value(m.nativeUIBlocksJSON), "agentRunJSON": value(m.agentRunJSON),
                 "audioData": value(m.audioData), "audioExpanded": value(m.audioExpanded),
                 "showCanvas": value(m.showCanvas), "modelName": value(m.modelName),
                 "modelDisplayName": value(m.modelDisplayName), "groupID": value(m.groupID),
                 "timestamp": value(m.timestamp), "recordID": value(m.record?.id), "recordName": value(m.record?.name),
                 "capabilityAttachmentsData": value(m.capabilityAttachmentsData),
                 "presentationSnapshotData": value(m.presentationSnapshotData), "modelFinishReason": value(m.modelFinishReason)]
        }
        let emptyCounts = [
            "ChatSavedExcerpt": try context.fetchCount(FetchDescriptor<ChatSavedExcerpt>()),
            "SearchKeys": try context.fetchCount(FetchDescriptor<SearchKeys>()),
            "UserInfo": try context.fetchCount(FetchDescriptor<UserInfo>()),
            "PromptRepo": try context.fetchCount(FetchDescriptor<PromptRepo>()),
            "KnowledgeRecords": try context.fetchCount(FetchDescriptor<KnowledgeRecords>()),
            "KnowledgeChunk": try context.fetchCount(FetchDescriptor<KnowledgeChunk>()),
            "MemoryArchive": try context.fetchCount(FetchDescriptor<MemoryArchive>()),
            "TranslationDic": try context.fetchCount(FetchDescriptor<TranslationDic>()),
            "ToolKeys": try context.fetchCount(FetchDescriptor<ToolKeys>())]
        try demand(emptyCounts.values.allSatisfy { $0 == 0 }, "An unrelated schema entity changed")
        return ["providers": providerRows, "models": modelRows, "records": recordRows, "messages": messageRows,
                "emptyEntities": emptyCounts.keys.sorted().map { ["name": $0, "count": String(emptyCounts[$0]!)] }]
    }

    static func previous(_ request: H6DiskRequest, directory: URL, name: String,
                         phase: String, origin: String) throws -> H6DiskObservation {
        let data = try readRegular(directory.appendingPathComponent(name), maximum: 524288)
        try demand(digest(data) == request.previousObservationSHA256, "Previous observation bytes are not bound")
        let observation = try JSONDecoder().decode(H6DiskObservation.self, from: data)
        try demand(observation.formatVersion == 1 && observation.status == "OBSERVATION_REQUIRES_XCRESULT_AND_CLOSURE" &&
                   observation.request.runID == request.runID && observation.request.phase == phase &&
                   observation.productionOrigin == origin && observation.schemaNames == expectedSchemaNames,
                   "Previous observation has a different phase/source/schema")
        return observation
    }

    static func write(_ request: H6DiskRequest, directory: URL, name: String, origin: String,
                      context: ModelContext, selected: [String: String?], resolved: [String: String?]) throws {
        let observation = H6DiskObservation(formatVersion: 1,
            status: "OBSERVATION_REQUIRES_XCRESULT_AND_CLOSURE", request: request, productionOrigin: origin,
            processID: ProcessInfo.processInfo.processIdentifier, processNonce: UUID(),
            schemaNames: AppDataManager.modelTypes.map { String(reflecting: $0) }.sorted(),
            snapshot: try snapshot(context), selectedModelIDs: selected, resolvedModelIDs: resolved)
        let data = try json(observation)
        try demand(data.count <= 524288, "Observation exceeds the declared bound")
        try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
    }
}

@MainActor
@Suite("H6 original 4f disk writer", .serialized)
struct HanlinOriginalStoreWriterTests {
    @Test
    func writeOriginal4fSchemaToDisk() throws {
        let (request, directory) = try H6DiskProbe.request("old-writer")
        try H6DiskProbe.demand(request.previousObservationSHA256 == nil,
                               "The original writer cannot reuse another fixture")
        try H6DiskProbe.demand(!FileManager.default.fileExists(atPath: directory.path),
                               "The original writer requires a fresh owned run directory")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let container = try H6DiskProbe.container(request, directory: directory)
        let context = container.mainContext
        try H6DiskProbe.demand(try context.fetchCount(FetchDescriptor<ChatRecords>()) == 0 &&
                               context.fetchCount(FetchDescriptor<AllModels>()) == 0 &&
                               context.fetchCount(FetchDescriptor<APIKeys>()) == 0 &&
                               context.fetchCount(FetchDescriptor<ChatMessages>()) == 0,
                               "The old schema store was not newly created")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        context.insert(APIKeys(name: "Original disk fixture", company: H6DiskProbe.provider, key: "",
            requestURL: "https://example.invalid/v1/chat/completions", isHidden: false,
            help: "Local test fixture only", apiType: .anthropic, from: .custom,
            timestamp: date, autoProbeCapabilities: false))
        let first = AllModels(id: H6DiskProbe.firstID, name: "disk-first", displayName: "First מודל",
            position: 0, company: H6DiskProbe.provider, supportsToolUse: true, systemProvision: false)
        let second = AllModels(id: H6DiskProbe.secondID, name: "disk-second", displayName: "Second מודל",
            position: 1, company: H6DiskProbe.provider, supportsSearch: true, systemProvision: false)
        first.catalogMetadataJSON = "{\"fixture\":\"old-first\"}"
        second.promptCachePolicyJSON = nil
        context.insert(first)
        context.insert(second)
        let legacyIndices: [Int?] = [0, 1, -1, nil, 99, 0]
        let recordIDs = [
            "A26EE19D-871C-4823-AB8B-0DC728301101", "A26EE19D-871C-4823-AB8B-0DC728301102",
            "A26EE19D-871C-4823-AB8B-0DC728301103", "A26EE19D-871C-4823-AB8B-0DC728301104",
            "A26EE19D-871C-4823-AB8B-0DC728301105", "A26EE19D-871C-4823-AB8B-0DC728301106"]
        for index in H6DiskProbe.names.indices {
            var canvas = CanvasData()
            canvas.title = "Legacy canvas \(index)"
            canvas.content = "Original English / עברית \(index)"
            canvas.type = "text"
            canvas.saved = index.isMultiple(of: 2)
            canvas.id = UUID(uuidString: recordIDs[index])
            canvas.history = ["first", "שני"]
            canvas.index = 1
            let record = ChatRecords(id: index == 5 ? nil : UUID(uuidString: recordIDs[index]),
                name: H6DiskProbe.names[index], type: "chat", description: "Original description \(index)",
                lastEdited: date.addingTimeInterval(Double(index)), isPinned: index.isMultiple(of: 2),
                icon: "bubble.left.circle", color: "hlBlue", input: "Unsent draft טיוטה \(index)",
                useModel: legacyIndices[index], temperature: 0.25, topP: 0.8, maxTokens: 321,
                maxMessagesNum: 17, systemMessage: "Keep the original \(index)",
                useSystemMessage: true, canvas: canvas, messages: [])
            record.metadataWasManuallyEdited = true
            record.capabilityDraftData = Data("{\"fixture\":\"draft-\(index)\"}".utf8)
            record.presentationAssignmentData = Data("{\"fixture\":\"presentation-\(index)\"}".utf8)
            record.agentSDKRecordData = Data("{\"fixture\":\"agent-\(index)\"}".utf8)
            context.insert(record)
            for ordinal in 0..<2 {
                let message = ChatMessages(role: ordinal == 0 ? "user" : "assistant",
                    text: "Original message \(index)/\(ordinal) טקסט",
                    translatedText: "Translated \(index)/\(ordinal)",
                    reasoning: ordinal == 1 ? "Reasoning preserved" : nil,
                    toolContent: ordinal == 1 ? "{\"result\":1}" : nil,
                    toolName: ordinal == 1 ? "fixture.local" : nil,
                    documents: ["file:///fixture/\(index)-\(ordinal).txt"],
                    resources: [.init(icon: "doc", title: "Resource", link: "https://example.invalid/fixture")],
                    promptUse: [.init(name: "Original", content: "Original prompt")],
                    nativeUIBlocksJSON: "[]", modelName: "disk-first", modelDisplayName: "First מודל",
                    groupID: UUID(uuidString: recordIDs[index])!,
                    timestamp: date.addingTimeInterval(Double(100 + index * 2 + ordinal)), record: record)
                // Set these actual stored fields explicitly: the old initializer
                // does not assign every optional argument to its backing field.
                message.document_text = "Document bytes as text \(index)/\(ordinal)"
                message.images_text = "Image description \(index)/\(ordinal)"
                message.capabilityAttachmentsData = Data("[]".utf8)
                message.presentationSnapshotData = Data("{\"fixture\":true}".utf8)
                message.modelFinishReason = ordinal == 1 ? "stop" : nil
                context.insert(message)
            }
        }
        try context.save()
        try H6DiskProbe.demand(!context.hasChanges, "The original writer did not commit all rows")
        let stored = try H6DiskProbe.records(context)
        for index in H6DiskProbe.names.indices {
            let record = try #require(stored.first { $0.name == H6DiskProbe.names[index] })
            try H6DiskProbe.demand(record.useModel == legacyIndices[index] &&
                                   (index == 5 ? record.id == nil : record.id == UUID(uuidString: recordIDs[index])),
                                   "The original writer did not persist the exact legacy identity case")
        }
        try H6DiskProbe.demand(FileManager.default.fileExists(atPath: directory.appendingPathComponent("Chat.store").path),
                               "The original API did not create a real disk store")
        try H6DiskProbe.write(request, directory: directory, name: "old-observation.json",
            origin: H6DiskProbe.oldCommit, context: context, selected: [:], resolved: [:])
    }
}
