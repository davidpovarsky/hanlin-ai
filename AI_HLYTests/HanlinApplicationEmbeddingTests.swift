import AISDKProvider
import Foundation
import HanlinChatCore
import HanlinChatPresentation
import HanlinHostContracts
import HanlinLocalization
import Security
import SwiftData
import SwiftUI
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original application embedding")
struct HanlinApplicationEmbeddingTests {
    @Test
    func hostedRowMetadataSurvivesSwiftDataRefetchWithoutChangingLegacyRows() throws {
        let fixture = try selectionFixture()
        let row = ChatRecords(name: "Hosted", type: "chat", useModel: -1)
        row.hostedScopeDigest = Data(repeating: 5, count: 32)
        fixture.container.mainContext.insert(row)
        try fixture.container.mainContext.save()
        let reader = ModelContext(fixture.container)
        let rows = try reader.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.first { $0.id == row.id }?.hostedScopeDigest == row.hostedScopeDigest)
        #expect(rows.first { $0.id == fixture.record.id }?.hostedScopeDigest == nil)
        #expect(rows.count == 2)
    }

    @Test
    func aSendErrorNeverShowsATypeName() {
        enum Internal: Error { case first, second }
        #expect(!HanlinHostedText.message(for: Internal.second).contains("Internal"))
        #expect(HanlinHostedText.message(for: HanlinHostError.denied) == HanlinHostError.denied.localizedDescription)
        let offline = URLError(.notConnectedToInternet)
        #expect(HanlinHostedText.message(for: offline) == offline.localizedDescription)
        let provider = NSError(domain: "provider", code: 401, userInfo: [NSLocalizedDescriptionKey: "refused"])
        #expect(HanlinHostedText.message(for: provider) == "refused")
        let key = APICallError(message: "Incorrect API key provided: made-up", url: "https://example.com", requestBodyValues: nil, statusCode: 401)
        #expect(!HanlinHostedText.message(for: key).contains("made-up"))
        let request = APICallError(message: "max_tokens is too large", url: "https://example.com", requestBodyValues: nil, statusCode: 400)
        #expect(HanlinHostedText.message(for: request) == request.localizedDescription)
        // OpenAI-compatible providers go through another engine with an error of its own.
        let body = #"{"error":{"message":"Incorrect API key provided: made-up"}}"#
        #expect(HanlinHostedText.message(for: HanlinChatError.serverError(statusCode: 401, message: body))
            == HanlinHostedText.message(for: key))
        #expect(HanlinHostedText.message(for: HanlinChatError.serverError(statusCode: 400,
            message: #"{"error":{"message":"max_tokens is too large"}}"#)) == "max_tokens is too large")
        #expect(!HanlinHostedText.message(for: HanlinChatError.networkFailure("Stream ended")).contains("Stream"))
    }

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


    private func selectionFixture() throws -> (
        container: ModelContainer, access: HanlinApplicationModelAccess,
        first: AllModels, second: AllModels, record: ChatRecords
    ) {
        let container = try ModelContainer(for: APIKeys.self, AllModels.self, ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        context.insert(APIKeys(name: "Selection provider", company: "SELECTION_FIXTURE", isHidden: false, from: .custom))
        let first = AllModels(name: "first", displayName: "First model", position: 0, company: "SELECTION_FIXTURE")
        let second = AllModels(name: "second", displayName: "Second model", position: 1, company: "SELECTION_FIXTURE")
        let record = ChatRecords(name: "Original selection", type: "chat", useModel: 0)
        context.insert(first); context.insert(second); context.insert(record)
        try context.save()
        return (container, .init(context: context), first, second, record)
    }

    @Test
    func stableModelSelectionSurvivesCatalogReorderingAndContextReload() throws {
        let fixture = try selectionFixture()
        let selection = try fixture.access.selectModel(fixture.second.id, for: fixture.record)
        #expect(selection.index == 1 && fixture.record.useModel == 1)
        #expect(fixture.record.selectedModelID == fixture.second.id)
        fixture.first.position = 10
        fixture.second.position = 0
        try fixture.container.mainContext.save()
        // The old index now points at the other model. UUID remains authoritative.
        #expect(try fixture.access.orderedModels()[1].id == fixture.first.id)
        #expect(try fixture.access.selectedModel(for: fixture.record)?.id == fixture.second.id)

        let reloaded = ModelContext(fixture.container)
        let record = try #require(reloaded.fetch(FetchDescriptor<ChatRecords>()).first)
        let access = HanlinApplicationModelAccess(context: reloaded)
        #expect(record.selectedModelID == fixture.second.id)
        #expect(try access.selectedModel(for: record)?.id == fixture.second.id)
    }

    @Test
    func deletedSelectedModelNeverFallsBackToAnotherModelAtTheOldIndex() throws {
        let fixture = try selectionFixture()
        let selectedID = fixture.first.id
        try fixture.access.selectModel(selectedID, for: fixture.record)
        fixture.container.mainContext.delete(fixture.first)
        try fixture.container.mainContext.save()
        #expect(try fixture.access.orderedModels().first?.id == fixture.second.id)
        #expect(throws: HanlinApplicationModelConfigurationError.modelNotFound(selectedID)) {
            try fixture.access.selectedModel(for: fixture.record)
        }
        #expect(fixture.record.selectedModelID == selectedID && fixture.record.useModel == 0)
    }

    @Test
    func modelActivationPreservesOriginalRowAndDisabledSelectionIsRejected() throws {
        let fixture = try selectionFixture()
        try fixture.access.selectModel(fixture.first.id, for: fixture.record)
        let originalID = fixture.first.persistentModelID
        let disabled = try fixture.access.setModelEnabled(false, forModel: fixture.first.id)
        #expect(disabled.isHidden && fixture.first.persistentModelID == originalID)
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(fixture.first.id)) {
            try fixture.access.selectedModel(for: fixture.record)
        }
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(fixture.first.id)) {
            try fixture.access.selectModel(fixture.first.id, for: fixture.record)
        }
        #expect(fixture.record.selectedModelID == fixture.first.id && fixture.record.useModel == 0)
        let enabled = try fixture.access.setModelEnabled(true, forModel: fixture.first.id)
        #expect(!enabled.isHidden && fixture.first.persistentModelID == originalID)
        #expect(try fixture.access.selectedModel(for: fixture.record)?.id == fixture.first.id)
    }

    @Test
    func disabledOrMissingProviderRejectsSelectionAndActivationWithoutChangingIdentity() throws {
        let fixture = try selectionFixture()
        try fixture.access.selectModel(fixture.first.id, for: fixture.record)
        let provider = try fixture.access.provider("SELECTION_FIXTURE")
        provider.isHidden = true
        try fixture.container.mainContext.save()
        #expect(throws: HanlinApplicationModelConfigurationError.providerDisabled("SELECTION_FIXTURE")) {
            try fixture.access.selectModel(fixture.second.id, for: fixture.record)
        }
        #expect(throws: HanlinApplicationModelConfigurationError.providerDisabled("SELECTION_FIXTURE")) {
            try fixture.access.selectedModel(for: fixture.record)
        }
        fixture.second.isHidden = true
        try fixture.container.mainContext.save()
        #expect(throws: HanlinApplicationModelConfigurationError.providerDisabled("SELECTION_FIXTURE")) {
            try fixture.access.setModelEnabled(true, forModel: fixture.second.id)
        }
        #expect(fixture.second.isHidden)
        #expect(fixture.record.selectedModelID == fixture.first.id && fixture.record.useModel == 0)

        fixture.container.mainContext.delete(provider)
        try fixture.container.mainContext.save()
        #expect(throws: HanlinApplicationModelConfigurationError.providerNotFound("SELECTION_FIXTURE")) {
            try fixture.access.selectedModel(for: fixture.record)
        }
        #expect(fixture.record.selectedModelID == fixture.first.id)
    }

    @Test
    func ambiguousModelIdentityCannotChooseAnArbitraryOriginalRow() throws {
        let fixture = try selectionFixture()
        try fixture.access.selectModel(fixture.first.id, for: fixture.record)
        let duplicate = AllModels(id: fixture.first.id, name: "duplicate",
            displayName: "Duplicate identity", position: 2, company: "SELECTION_FIXTURE")
        fixture.container.mainContext.insert(duplicate)
        try fixture.container.mainContext.save()
        #expect(throws: HanlinApplicationModelConfigurationError.ambiguousModel(fixture.first.id)) {
            try fixture.access.selectedModel(for: fixture.record)
        }
        #expect(throws: HanlinApplicationModelConfigurationError.ambiguousModel(fixture.first.id)) {
            try fixture.access.selectModel(fixture.first.id, for: fixture.record)
        }
        #expect(fixture.record.selectedModelID == fixture.first.id && fixture.record.useModel == 0)
    }

    @Test
    func modelSelectionRejectsForeignOrDeletedConversationsAndSupportsExplicitTemporaryRows() throws {
        let first = try selectionFixture(), second = try selectionFixture()
        #expect(throws: HanlinApplicationModelConfigurationError.foreignConversation) {
            try first.access.selectModel(first.first.id, for: second.record)
        }
        #expect(second.record.selectedModelID == nil && second.record.useModel == 0)
        let temporary = ChatRecords(name: "Detached temporary chat", type: "chat")
        #expect(throws: HanlinApplicationModelConfigurationError.foreignConversation) {
            try first.access.selectModel(first.first.id, for: temporary)
        }
        try first.access.selectModel(first.first.id, for: temporary, temporary: true)
        #expect(temporary.modelContext == nil && temporary.selectedModelID == first.first.id)
        #expect(try first.access.selectedModel(for: temporary, temporary: true)?.id == first.first.id)
        first.container.mainContext.delete(first.record)
        try first.container.mainContext.save()
        #expect(throws: HanlinApplicationModelConfigurationError.foreignConversation) {
            try first.access.selectModel(first.second.id, for: first.record)
        }
    }

    @Test
    func legacyNilModelIdentityReadsTheExistingIndexAndStabilizesOnSelection() throws {
        let fixture = try selectionFixture()
        fixture.record.useModel = 1
        try fixture.container.mainContext.save()
        #expect(fixture.record.selectedModelID == nil)
        #expect(try fixture.access.selectedModel(for: fixture.record)?.id == fixture.second.id)
        #expect(fixture.record.selectedModelID == nil) // Readback does not migrate or choose a default.
        try fixture.access.selectModel(fixture.second.id, for: fixture.record)
        #expect(fixture.record.selectedModelID == fixture.second.id && fixture.record.useModel == 1)
        let empty = ChatRecords(name: "No legacy selection", type: "chat", useModel: -1)
        fixture.container.mainContext.insert(empty)
        try fixture.container.mainContext.save()
        #expect(try fixture.access.selectedModel(for: empty) == nil)
    }


    @Test
    func originalPickerOmitsUnavailableProvidersWithoutDuplicatingItsFeaturedRows() throws {
        let fixture = try selectionFixture()
        let provider = try fixture.access.provider("SELECTION_FIXTURE")
        let nativeID = UUID()
        let native = AllModels(id: nativeID, name: "native", displayName: "Native",
            position: 2, company: "APPLE")
        let models = [fixture.first, fixture.second, native]
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID,
            nativeAvailable: true, providers: [provider]) == [0, 1, 2])
        provider.isHidden = true
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID,
            nativeAvailable: true, providers: [provider]) == [2])
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: 0,
            nativeID: nativeID, nativeAvailable: true, providers: [provider]) == [2])
        provider.isHidden = false
        let duplicate = APIKeys(company: provider.company, isHidden: false)
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID,
            nativeAvailable: true, providers: [provider, duplicate]) == [2])
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID,
            nativeAvailable: false, providers: []) == [])
    }

    @Test
    func failedModelSelectionSaveRestoresBothStableAndLegacyIdentity() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-selection-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Original.store")
        @MainActor func database(allowsSave: Bool) throws -> ModelContainer {
            try ModelContainer(for: APIKeys.self, AllModels.self, ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(url: url, allowsSave: allowsSave, cloudKitDatabase: .none))
        }
        @MainActor func seed() throws -> (UUID, UUID) {
            let container = try database(allowsSave: true), context = container.mainContext
            context.insert(APIKeys(company: "SELECTION_FIXTURE", isHidden: false, from: .custom))
            let first = AllModels(name: "first", displayName: "First", position: 0, company: "SELECTION_FIXTURE")
            let second = AllModels(name: "second", displayName: "Second", position: 1, company: "SELECTION_FIXTURE")
            let row = ChatRecords(name: "Persisted selection", type: "chat", useModel: 0)
            row.selectedModelID = first.id
            context.insert(first); context.insert(second); context.insert(row)
            try context.save()
            return (first.id, second.id)
        }
        let (firstID, secondID) = try seed()
        let container = try database(allowsSave: false), context = container.mainContext
        context.autosaveEnabled = false
        let record = try #require(context.fetch(FetchDescriptor<ChatRecords>()).first)
        let access = HanlinApplicationModelAccess(context: context)
        #expect(throws: (any Error).self) {
            try access.selectModel(secondID, for: record)
        }
        #expect(record.selectedModelID == firstID && record.useModel == 0)
        #expect(try access.selectedModel(for: record)?.id == firstID)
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
        let localization = try #require(HanlinLocalization.bundle.preferredLocalizations.first)
        let expectedAnnouncements = [
            "en": "Conversation renamed to Renamed שלום",
            "he": "שם השיחה שונה ל־Renamed שלום",
            "zh-Hans": "对话已重命名为 Renamed שלום"
        ]
        let originalExpectedAnnouncement = try #require(expectedAnnouncements[localization])
        let expectedAnnouncement = String(format: String(localized: "Conversation renamed to %@",
            bundle: HanlinLocalization.bundle), "Renamed שלום")
        #expect(expectedAnnouncement == originalExpectedAnnouncement)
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

/// Runs in the application's own context and on its real store: a process has
/// one runtime, so a second context cannot be made here. Every test has its own
/// namespace and deletes its rows.
@MainActor
@Suite("Hosted conversations")
struct HanlinHostedConversationTests {
    /// The model alert was English in a Hebrew app: sending with no model showed a fixed English text.
    @Test func conversationErrorsAreInHebrew() throws {
        let path = try #require(HanlinLocalization.bundle.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path))
        for error in [HanlinConversationControllerError.invalidImage, .unavailableModel, .emptyResponse, .modelCannotReadImages] {
            let text = String(localized: error.messageKey, table: "HostedConversations", bundle: hebrew)
            #expect(text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }, "\(text)")
        }
    }

    private let application: HanlinApplicationContext
    private let host: HanlinConversationNamespace

    init() throws {
        application = try #require(HanlinApplicationContextRegistry.soleContext())
        host = try .init(app: "reader-" + UUID().uuidString, account: "owner", workspace: "workspace", space: "space")
    }

    private func session(_ id: UUID, in namespace: HanlinConversationNamespace? = nil, book: String) -> HanlinHostSession {
        .init(conversationID: id, context: .init(namespace: namespace ?? host, sceneID: UUID(), generation: UUID(),
            objectReference: book, selectionReferences: [book + "/1"], sourceRevision: book + "-revision"))
    }

    private func open(_ id: UUID, in namespace: HanlinConversationNamespace? = nil, book: String = "first",
                      draft: String? = nil, quotation: HanlinQuotation? = nil,
                      validate: @escaping @MainActor () throws -> Void = {}) throws -> HanlinHostedConversation {
        try application.openHostedConversation(session: session(id, in: namespace, book: book),
            initialDraft: draft, initialQuotation: quotation, validate: validate, services: { _, original in original })
    }

    private func removeRows() throws {
        let context = application.modelContainer.mainContext
        let owner: Data? = HanlinHostedConversation.ownerDigest(host)
        for row in try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.hostedScopeDigest == owner })) {
            context.delete(row)
        }
        for receipt in try context.fetch(FetchDescriptor<HostedImportReceipt>()) where receipt.ownerDigest == owner {
            context.delete(receipt)
        }
        try context.save()
    }

    private func write(_ text: String, in id: UUID) throws {
        let context = application.modelContainer.mainContext
        context.insert(ChatMessages(role: "user", text: text, record: try application.record(id)))
        try context.save()
    }

    @Test
    func savedChatReopensWithAnotherBook() async throws {
        defer { try? removeRows() }
        let id = UUID()
        let first = try open(id, book: "first")
        try write("A question about the first book", in: id)
        try await first.revokeAndDrain()
        #expect(!first.isOpen)

        let second = try open(id, book: "second")
        #expect(second.session.context.objectReference == "second")
        #expect(try application.record(id).messages?.map(\.text) == ["A question about the first book"])
        // The earlier session keeps nothing: its book is no longer admitted.
        #expect(throws: HanlinHostError.staleContext) { try first.validate() }
        try await second.revokeAndDrain()
    }

    @Test
    func savedHistoryFromAnotherBookIsAccepted() async throws {
        defer { try? removeRows() }
        let id = UUID()
        try await open(id, book: "first").revokeAndDrain()
        let record = try application.record(id)
        record.agentSDKRecordData = try JSONEncoder().encode(HanlinConversationRecord(namespace: host, conversationID: id, revision: 0))
        try await open(id, book: "second").revokeAndDrain()
        // The same row with a history written under another namespace is damaged, not ours.
        let other = try HanlinConversationNamespace(app: "other", account: "owner", workspace: "workspace", space: "space")
        record.agentSDKRecordData = try JSONEncoder().encode(HanlinConversationRecord(namespace: other, conversationID: id, revision: 0))
        #expect(throws: HanlinHostError.staleContext) { try open(id, book: "second") }
    }

    @Test
    func anotherNamespaceIsRefused() async throws {
        defer { try? removeRows() }
        let id = UUID()
        try await open(id).revokeAndDrain()
        for other in [
            try HanlinConversationNamespace(app: "other", account: host.account, workspace: host.workspace, space: host.space),
            try HanlinConversationNamespace(app: host.app, account: "other", workspace: host.workspace, space: host.space),
            try HanlinConversationNamespace(app: host.app, account: host.account, workspace: "other", space: host.space),
            try HanlinConversationNamespace(app: host.app, account: host.account, workspace: host.workspace, space: "other"),
            // The same letters with another border between the fields.
            try HanlinConversationNamespace(app: host.app + "o", account: "wner", workspace: host.workspace, space: host.space)
        ] {
            #expect(throws: HanlinHostError.staleContext) { try open(id, in: other) }
        }
    }

    @Test
    func applicationChatIsNeverAdopted() throws {
        let context = application.modelContainer.mainContext
        let row = ChatRecords(name: "The application's own", type: "chat", useModel: -1)
        context.insert(row)
        try context.save()
        defer { context.delete(row); try? context.save() }
        #expect(throws: HanlinHostError.staleContext) { try open(#require(row.id)) }
    }

    @Test
    func bookPermissionIsCheckedForEverySession() async throws {
        defer { try? removeRows() }
        let id = UUID()
        try await open(id, book: "first").revokeAndDrain()
        // Having been opened before grants nothing: this session's host refuses.
        #expect(throws: HanlinHostError.denied) {
            try open(id, book: "second", validate: { throw HanlinHostError.denied })
        }
        var allowed = true
        let mount = try open(id, book: "second", validate: { if !allowed { throw HanlinHostError.denied } })
        try mount.validate()
        allowed = false
        #expect(throws: HanlinHostError.denied) { try mount.validate() }
        try await mount.revokeAndDrain()
    }

    @Test
    func historyIsNotReadFromTheOtherStorage() async throws {
        defer { try? removeRows() }
        let id = UUID()
        try await open(id).revokeAndDrain()
        try application.record(id).hostedHistoryIsExternal = true
        #expect(throws: HanlinHostError.storeConflict) { try open(id) }
    }

    @Test
    func initialDraftWaitsForTheReaderAndIsUsedOnce() async throws {
        defer { try? removeRows() }
        let id = UUID(), quotation = "A quotation\n(Source 1:1)"
        let mount = try open(id, draft: quotation)
        #expect(mount.initialDraftPlacement == .waiting)
        #expect(mount.openComposer(savedDraft: "", hasAttachments: false) == quotation)
        #expect(mount.initialDraftPlacement == .placed)
        // The reader cleared it, and the screen appears again.
        #expect(mount.openComposer(savedDraft: "", hasAttachments: false).isEmpty)
        #expect(!mount.isActive)
        #expect((try application.record(id).messages ?? []).isEmpty)
        try await mount.revokeAndDrain()

        let blank = try open(id, draft: " \n")
        #expect(blank.initialDraftPlacement == .noDraft)
        try await blank.revokeAndDrain()
    }

    @Test
    func initialDraftKeepsWhatTheReaderTyped() async throws {
        defer { try? removeRows() }
        let id = UUID()
        let typed = try open(id, draft: "A quotation")
        #expect(typed.openComposer(savedDraft: "My own words", hasAttachments: false) == "My own words")
        #expect(typed.initialDraftPlacement == .keptExistingDraft)
        try await typed.revokeAndDrain()

        let attached = try open(id, draft: "A quotation")
        #expect(attached.openComposer(savedDraft: "", hasAttachments: true).isEmpty)
        #expect(attached.initialDraftPlacement == .keptExistingDraft)
        try await attached.revokeAndDrain()
    }

    @Test
    func photoDeliveryOutlivesPickerDismissal() async throws {
        @Bindable var media = HanlinHostedConversation.DraftMedia()
        let original = UIImage()
        media.images = [original]
        let picker = ImagePicker(selectedImages: $media.images, sourceType: .photoLibrary, maxImageNumber: 5) {
            media.photoLoadFailed = true
        }
        let data = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).pngData { _ in }

        // Drop the last external reference before the main actor can deliver the result.
        picker.makeCoordinator().didLoadPhoto(data)
        try await eventually { media.images.count == 2 }
        #expect(!media.photoLoadFailed)

        for failed in [nil, Data()] as [Data?] {
            media.photoLoadFailed = false
            picker.makeCoordinator().didLoadPhoto(failed)
            try await eventually { media.photoLoadFailed }
            #expect(media.images.count == 2)
            #expect(media.images.first === original)
        }
    }

    @Test
    func unsentMediaBelongsToTheOpenMount() async throws {
        defer { try? removeRows() }
        let id = UUID(), mount = try open(id)
        let photo = UIImage(), file = URL(fileURLWithPath: "/draft.pdf")
        let window = HanlinActiveComposerSessionBridge(), column = HanlinActiveComposerSessionBridge()
        let chat = HanlinConversationView(hostedConversation: mount)
        // Separate bridges prevent the compact dock cache from supplying the answer.
        try await withWindow(chat.environment(\.hanlinComposerSessionBridge, window)) {
            try await eventually { window.activeEndpoint != nil }
            let first = try #require(window.activeEndpoint)
            first.selectedImages.wrappedValue = [photo]
            first.selectedDocumentURLs.wrappedValue = [file]
            try await withWindow(chat.environment(\.hanlinComposerSessionBridge, column)) {
                try await eventually { column.activeEndpoint != nil }
                let second = try #require(column.activeEndpoint)
                #expect(second.selectedImages.wrappedValue.first === photo)
                #expect(second.selectedDocumentURLs.wrappedValue == [file])
                second.selectedImages.wrappedValue = []
                #expect(mount.draftMedia.images.isEmpty)
            }
        }
        try await mount.revokeAndDrain()
        let reopened = try open(id)
        #expect(reopened.draftMedia.documents.isEmpty)
        try await reopened.revokeAndDrain()
    }

    @Test
    func closingScreenDoesNotEraseTheNextDraft() async throws {
        defer { try? removeRows() }
        let id = UUID()
        let closing = try open(id)
        _ = closing.openComposer(savedDraft: "", hasAttachments: false)
        #expect(closing.acceptsDraft(from: closing))
        try await closing.revokeAndDrain()
        let next = try open(id, draft: "A quotation")
        // Until the next screen reads the row, the closing one may still save into it.
        #expect(next.acceptsDraft(from: closing))
        _ = next.openComposer(savedDraft: "", hasAttachments: false)
        #expect(!next.acceptsDraft(from: closing))
        #expect(next.acceptsDraft(from: next))
        try await next.revokeAndDrain()
    }

    @Test
    func drainingBeforeDisappearanceSavesTheClaimedDraft() async throws {
        defer { try? removeRows() }
        let id = UUID(), first = try open(id)
        let draft = HanlinComposerDraft()
        first.claimDraft(draft)
        draft.text = first.openComposer(savedDraft: "", hasAttachments: false)
        let lines = (1...8).map { "שורה \($0)" }.joined(separator: "\n")
        draft.text = lines
        try await first.revokeAndDrain()

        let reader = ModelContext(application.modelContainer)
        let saved = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        #expect(saved.first?.input == lines)
        let next = try open(id, book: "second")
        #expect(next.acceptsDraft(from: first, draft: draft))
        let incoming = HanlinComposerDraft(text: try application.record(id).input ?? "")
        next.claimDraft(incoming)
        incoming.text = next.openComposer(savedDraft: incoming.text, hasAttachments: false)
        #expect(incoming.text == lines)
        #expect(!next.acceptsDraft(from: first, draft: draft))
        incoming.text = ""
        try await next.revokeAndDrain()
        #expect(try application.record(id).input == "")
    }

    @Test
    func retiringTheNextSessionDoesNotRestoreTheOldWriter() async throws {
        defer { try? removeRows() }
        let id = UUID(), first = try open(id)
        let empty = HanlinComposerDraft()
        first.claimDraft(empty)
        _ = first.openComposer(savedDraft: "", hasAttachments: false)
        try await first.revokeAndDrain()
        #expect(first.acceptsDraft(from: first, draft: empty))

        let next = try open(id)
        let draft = HanlinComposerDraft()
        next.claimDraft(draft)
        _ = next.openComposer(savedDraft: "", hasAttachments: false)
        draft.text = "newer"
        try await next.revokeAndDrain()
        // With no registered mount, canWriteDraft falls back to the screen's own mount.
        #expect(!first.acceptsDraft(from: first, draft: empty))
        first.claimDraft(empty)
        #expect(next.acceptsDraft(from: next, draft: draft))
        #expect(try application.record(id).input == "newer")
    }

    @Test
    func movingBeforeTheDelayedSaveTransfersDraftOwnership() async throws {
        defer { try? removeRows() }
        let id = UUID(), mount = try open(id)
        let window = HanlinActiveComposerSessionBridge(), column = HanlinActiveComposerSessionBridge()
        let chat = HanlinConversationView(hostedConversation: mount)
        try await withWindow(chat.environment(\.hanlinComposerSessionBridge, window)) {
            try await eventually { window.activeEndpoint != nil }
            let first = try #require(window.activeEndpoint)
            first.message.wrappedValue = "last keystroke"
            try await withWindow(chat.environment(\.hanlinComposerSessionBridge, column)) {
                try await eventually { column.activeEndpoint != nil }
                let second = try #require(column.activeEndpoint)
                #expect(second.currentMessage == "last keystroke")
                #expect(try application.record(id).input == "last keystroke")
                second.message.wrappedValue = "newer"
                try await eventually { try application.record(id).input == "newer" }
                first.message.wrappedValue = "late callback"
                try await Task.sleep(for: .milliseconds(650))
                #expect(try application.record(id).input == "newer")
            }
        }
        #expect(try application.record(id).input == "newer")
        try await mount.revokeAndDrain()
    }

    @Test
    func aSecondScreenOfTheSameChatCanSend() async throws {
        defer { try? removeRows() }
        let id = UUID(), mount = try open(id), scene = mount.session.context.sceneID
        let first = HanlinAppAgentSessionOwner(), second = HanlinAppAgentSessionOwner()
        try mount.attach(first, sceneID: scene)
        // Sending attaches again, so this is what refused every question.
        try mount.attach(second, sceneID: scene)
        #expect(throws: HanlinHostError.staleContext) { try mount.attach(second, sceneID: UUID()) }
        try await mount.revokeAndDrain()
        withExtendedLifetime((first, second)) {}
    }

    @Test
    func mountedScreenForwardsStopToTheRunningWriter() async throws {
        defer { try? removeRows() }
        let id = UUID(), mount = try open(id)
        let writer = try HanlinConversationRunLease.acquire(container: application.modelContainer, conversationID: id)
        defer { writer.release() }
        var stopped = false
        writer.onRevoke(allowsHostedStop: true) { stopped = true; writer.release() }
        let bridge = HanlinActiveComposerSessionBridge()
        let chat = HanlinConversationView(hostedConversation: mount)
        try await withWindow(chat.environment(\.hanlinComposerSessionBridge, bridge)) {
            try await eventually { bridge.activeEndpoint != nil }
            let endpoint = try #require(bridge.activeEndpoint)
            #expect(endpoint.isResponding.wrappedValue)
            endpoint.onCancel()
            #expect(stopped)
            #expect(!endpoint.isResponding.wrappedValue)
            #expect(try rows(id).isEmpty)
        }
        try await mount.revokeAndDrain()
    }

    @Test
    func mountedScreenShowsTheDraftWithoutSendingIt() async throws {
        defer { try? removeRows() }
        let id = UUID(), quotation = "A quotation\n(Source 1:1)"
        let mount = try open(id, draft: quotation)
        try await withWindow(HanlinConversationView(hostedConversation: mount)) {
            // The composer saves what it shows, so the row proves the text reached it.
            try await eventually { mount.initialDraftPlacement == .placed }
            // At once and not with the delayed save: a screen that appears a second time
            // reads the row again, and the mount gives its draft only once.
            #expect(try application.record(id).input == quotation)
            #expect(!mount.isActive)
            #expect((try application.record(id).messages ?? []).isEmpty)
        }
        try await mount.revokeAndDrain()
    }

    @Test
    func quotationWaitsUnsentAndOutlivesItsScreen() async throws {
        defer { try? removeRows() }
        let id = UUID(), quotation = try #require(HanlinQuotation(text: "First line\nSecond line", source: "Source 1:1"))
        let mount = try open(id, book: "first", quotation: quotation)
        #expect(mount.initialQuotationPlacement == .placed)
        #expect(!mount.isActive)
        #expect((try application.record(id).messages ?? []).isEmpty)
        #expect(try application.hostedConversationSummaries(in: host).map(\.id) == [id])
        try await withWindow(HanlinConversationView(hostedConversation: mount)) {
            try await Task.sleep(for: .seconds(1))
            #expect(try application.record(id).quotationDraft == quotation)
            // It is beside the question, not inside its text.
            #expect((try application.record(id).input ?? "").isEmpty)
        }
        try await mount.revokeAndDrain()

        let next = try open(id, book: "second")
        #expect(next.initialQuotationPlacement == .noDraft)
        #expect(try application.record(id).quotationDraft == quotation)
        try await next.revokeAndDrain()
    }

    @Test
    func quotationStandsBesideTypedTextButNotOverAnotherQuotation() async throws {
        defer { try? removeRows() }
        let id = UUID(), first = try #require(HanlinQuotation(text: "First"))
        try await open(id).revokeAndDrain()
        try application.record(id).input = "My own words"
        let mount = try open(id, quotation: first)
        #expect(mount.initialQuotationPlacement == .placed)
        #expect(try application.record(id).input == "My own words")
        try await mount.revokeAndDrain()

        let again = try open(id, quotation: first)
        #expect(again.initialQuotationPlacement == .placed)
        try await again.revokeAndDrain()
        let other = try open(id, quotation: HanlinQuotation(text: "Second"))
        #expect(other.initialQuotationPlacement == .keptExistingDraft)
        #expect(try application.record(id).quotationDraft == first)
        try await other.revokeAndDrain()
    }

    @Test
    func modelReceivesTheWholeQuotationWithItsSource() throws {
        let quotation = try #require(HanlinQuotation(text: " First line\nSecond line ", source: "Source 1:1"))
        #expect(HanlinQuotation(text: " \n", source: "Source") == nil)
        let message = ChatMessages(role: "user", text: "What does it mean?")
        message.quotationData = try JSONEncoder().encode(quotation)
        let request = HanlinConversationStreamProjection.requestMessages(from: [message], limit: -1)
        #expect(request.map(\.text) == ["Source 1:1\n\n> First line\n> Second line\n\nWhat does it mean?"])
        message.text = ""
        #expect(HanlinComposerCapabilities.messageText(for: message) == "Source 1:1\n\n> First line\n> Second line")
        #expect(ChatViewBottom.shouldEnableSend(message: "", selectedImagesCount: 0, selectedDocumentsCount: 0,
            selectedPromptsCount: 0, hasQuotation: true))
    }

    @Test
    func historyListsOnlyThisHost() async throws {
        defer { try? removeRows() }
        let written = UUID(), draftOnly = UUID(), untouched = UUID()
        for id in [written, draftOnly, untouched] { try await open(id).revokeAndDrain() }
        try write("A question", in: written)
        try application.record(draftOnly).input = "Not sent yet"
        try application.modelContainer.mainContext.save()

        let other = try HanlinConversationNamespace(app: host.app, account: "other", workspace: host.workspace, space: host.space)
        #expect(try Set(application.hostedConversationSummaries(in: host).map(\.id)) == [written, draftOnly])
        #expect(try application.hostedConversationSummaries(in: other).isEmpty)
        #expect(try !application.conversations().contains { [written, draftOnly, untouched].contains($0.id) })

        #expect(try application.renameHostedConversation(written, in: host, title: "New name").title == "New name")
        // Renaming from a list leaves no notice inside the chat.
        #expect(try application.record(written).messages?.count == 1)
        #expect(throws: HanlinApplicationError.self) {
            try application.renameHostedConversation(written, in: other, title: "Stolen")
        }
        await #expect(throws: HanlinApplicationError.self) {
            try await application.deleteHostedConversation(written, in: other)
        }
        #expect(try application.record(written).name == "New name")
    }

    @Test
    func deletingAnOpenChatClosesIt() async throws {
        defer { try? removeRows() }
        let id = UUID()
        let mount = try open(id)
        try write("A question", in: id)
        try await application.deleteHostedConversation(id, in: host)
        #expect(!mount.isOpen)
        #expect(application.hostedConversations[id] == nil)
        #expect(throws: HanlinApplicationError.self) { try application.record(id) }
    }

    @Test
    func openHostedChatClearsItsHistoryUnderItsOwnNamespace() async throws {
        defer { try? removeRows() }
        let id = UUID()
        let mount = try open(id)
        try write("A question", in: id)
        #expect(try HanlinApplicationContextRegistry.namespace(for: application.modelContainer,
            conversationID: id, temporary: false) == host)
        try application.clearConversationHistory(id)
        #expect(try application.record(id).messages?.contains { $0.role == "user" } == false)
        try await mount.revokeAndDrain()
        try await open(id, book: "second").revokeAndDrain()
    }

    @Test
    func tappedLinkGoesToTheHostFirst() async throws {
        let passage = try #require(URL(string: "reader://book/1")), page = try #require(URL(string: "https://example.com"))
        var offered: [HanlinTappedSource] = [], passedOn: [URL] = []
        let probe = OpenURLProbe()
        let view = probe.view
            .hanlinOpenSource { source in
                offered.append(source)
                return source.url == passage
            }
            .environment(\.openURL, OpenURLAction { passedOn.append($0); return .handled })
        try await withWindow(view) {
            try await eventually { probe.open != nil && probe.opener != nil }
            probe.open?(passage)
            probe.open?(page)
            try await eventually { !passedOn.isEmpty }
            #expect(offered.map(\.url) == [passage, page])
            #expect(passedOn == [page])
            #expect(probe.opener?.hostHandles(.init(url: passage, title: "Title", reference: "1:1")) == true)
            #expect(offered.last?.reference == "1:1")
        }
    }

    @Test
    func chatLinksAskTheHostAndStayUnchangedWithoutOne() async throws {
        let passage = try #require(URL(string: "reader://book/1"))
        var offered: [URL?] = []
        let hosted = OpenURLProbe(), plain = OpenURLProbe()
        let view = VStack {
            hosted.view.modifier(ChatLinkPresentation()).hanlinOpenSource { offered.append($0.url); return true }
            plain.view.modifier(ChatLinkPresentation())
        }
        try await withWindow(view) {
            try await eventually { hosted.open != nil && plain.open != nil }
            #expect(plain.opener == nil)
            var accepted: [Bool] = []
            hosted.open?(passage) { accepted.append($0) }
            plain.open?(passage) { accepted.append($0) }
            try await eventually { accepted.count == 2 }
            #expect(accepted == [true, false])
            #expect(offered == [passage])
        }
    }

    @Test
    func hostedTextIsTranslated() throws {
        let path = try #require(HanlinLocalization.bundle.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path))
        for key in ["Connect", "Connect a model to start chatting", "No saved chats yet", "Rename", "Rename chat",
                    "Chat name", "The chat could not be renamed.", "Delete this chat?", "The chat could not be deleted."] {
            let text = hebrew.localizedString(forKey: key, value: "missing", table: "HostedConversations")
            #expect(text != "missing" && text != key, "\(key)")
        }
    }

    // MARK: Importing a host's old chats

    private func oldChat(_ id: UUID = UUID(), title: String? = "Old chat",
                         _ messages: [HanlinHostedConversationImport.Message]? = nil) -> HanlinHostedConversationImport {
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        return .init(conversationID: id, title: title, lastEdited: day.addingTimeInterval(60), messages: messages ?? [
            .init(id: UUID(), role: .user, text: "First question", date: day),
            .init(id: UUID(), role: .assistant, text: "First answer", date: day.addingTimeInterval(1))
        ])
    }

    private func rows(_ id: UUID) throws -> [ChatMessages] {
        try (application.record(id).messages ?? []).sorted { $0.timestamp < $1.timestamp }
    }

    /// What the next question would carry, built by the code that sends it.
    private func modelContext(_ id: UUID) throws -> [String] {
        try HanlinConversationStreamProjection.requestMessages(from: rows(id), limit: application.record(id).maxMessagesNum)
            .filter { $0.role != "information" }.map { $0.role + ": " + $0.text }
    }

    private func isImported(_ outcome: HanlinHostedImportOutcome) -> Bool { if case .imported = outcome { true } else { false } }
    private func isUnchanged(_ outcome: HanlinHostedImportOutcome) -> Bool { if case .alreadyImported = outcome { true } else { false } }
    private func isDeleted(_ outcome: HanlinHostedImportOutcome) -> Bool { if case .deletedByReader = outcome { true } else { false } }
    private func isFailed(_ outcome: HanlinHostedImportOutcome) -> Bool { if case .failed = outcome { true } else { false } }

    @Test
    func importedChatOpensWithItsMessagesForTheModel() async throws {
        defer { try? removeRows() }
        var chat = oldChat()
        chat.draft = "Not sent yet"
        #expect(isImported(application.importHostedConversation(chat, in: host)))

        let summary = try #require(application.hostedConversationSummaries(in: host).first)
        #expect(summary.id == chat.conversationID && summary.title == "Old chat" && summary.lastEdited == chat.lastEdited)
        #expect(try rows(chat.conversationID).map(\.id) == chat.messages.map(\.id))
        #expect(try modelContext(chat.conversationID) == ["user: First question", "assistant: First answer"])

        let mount = try open(chat.conversationID)
        try await withWindow(HanlinConversationView(hostedConversation: mount)) {
            try await eventually { mount.initialDraftPlacement == .noDraft }
            try await Task.sleep(for: .seconds(1))
            // Opening it sends nothing and changes nothing.
            #expect(!mount.isActive)
            #expect(try rows(chat.conversationID).count == 2)
        }
        try await mount.revokeAndDrain()
        #expect(try application.record(chat.conversationID).input == "Not sent yet")
        try await open(chat.conversationID, book: "second").revokeAndDrain()
    }

    @Test
    func secondImportChangesNothing() throws {
        defer { try? removeRows() }
        let chat = oldChat()
        #expect(isImported(application.importHostedConversation(chat, in: host)))
        #expect(isUnchanged(application.importHostedConversation(chat, in: host)))
        #expect(try rows(chat.conversationID).count == 2)

        // Continued and renamed since; the host's old copy even says something else.
        try write("A new question", in: chat.conversationID)
        try application.renameHostedConversation(chat.conversationID, in: host, title: "New name")
        #expect(isUnchanged(application.importHostedConversation(oldChat(chat.conversationID, title: "Other", []), in: host)))
        #expect(try rows(chat.conversationID).map(\.text) == ["First question", "First answer", "A new question"])
        #expect(try application.record(chat.conversationID).name == "New name")
    }

    @Test
    func deletedChatDoesNotComeBackInItsNamespace() async throws {
        defer { try? removeRows() }
        let chat = oldChat(), other = oldChat()
        for chat in [chat, other] { #expect(isImported(application.importHostedConversation(chat, in: host))) }
        try await application.deleteHostedConversation(chat.conversationID, in: host)
        // Deleted by another route than the hosted list.
        try application.deleteConversation(other.conversationID)
        for chat in [chat, other] { #expect(isDeleted(application.importHostedConversation(chat, in: host))) }
        #expect(try application.hostedConversationSummaries(in: host).isEmpty)

        // Another account never deleted it.
        let account = try HanlinConversationNamespace(app: host.app, account: "other", workspace: host.workspace, space: host.space)
        #expect(isImported(application.importHostedConversation(chat, in: account)))
        // Here it now belongs to that account, and must be neither filled nor judged.
        #expect(isFailed(application.importHostedConversation(chat, in: host)))
        try await application.deleteHostedConversation(chat.conversationID, in: account)
        let digest = HanlinHostedConversation.ownerDigest(account), context = application.modelContainer.mainContext
        for receipt in try context.fetch(FetchDescriptor<HostedImportReceipt>()) where receipt.ownerDigest == digest { context.delete(receipt) }
        try context.save()
    }

    @Test
    func tooLargeChatIsReportedAndNothingIsKept() throws {
        defer { try? removeRows() }
        let limit = HanlinHostedConversationImport.maximumByteCount
        var chat = oldChat()
        chat.messages[1].text = ""
        chat.messages[1].text = String(repeating: "a", count: limit - chat.byteCount + 1)
        for _ in 0..<2 {
            guard case .tooLarge(let size, limit) = application.importHostedConversation(chat, in: host) else {
                Issue.record("Expected a report of the size"); return
            }
            #expect(size == limit + 1)
        }
        #expect(throws: HanlinApplicationError.self) { try application.record(chat.conversationID) }

        // One byte less is imported whole.
        chat.messages[1].text.removeLast()
        #expect(isImported(application.importHostedConversation(chat, in: host)))
        #expect(try rows(chat.conversationID).last?.text?.utf8.count == chat.messages[1].text.utf8.count)
    }

    @Test
    func unfinishedAnswerIsShownAsInterrupted() throws {
        defer { try? removeRows() }
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let cut = oldChat(UUID(), [
            .init(id: UUID(), role: .user, text: "Question", date: day),
            .init(id: UUID(), role: .assistant, text: "Half an ans", date: day, isUnfinished: true)
        ])
        let empty = oldChat(UUID(), [
            .init(id: UUID(), role: .user, text: "Question", date: day),
            .init(id: UUID(), role: .assistant, text: "", date: day, isUnfinished: true)
        ])
        for chat in [cut, empty] { #expect(isImported(application.importHostedConversation(chat, in: host))) }
        #expect(try rows(cut.conversationID).map(\.role) == ["user", "assistant", "information"])
        #expect(try rows(cut.conversationID)[1].agentRun?.status == .cancelled)
        #expect(try rows(empty.conversationID).map(\.role) == ["user", "information"])
        #expect(try rows(empty.conversationID).last?.text == HanlinConversationStreamProjection.interruptedText)
    }

    @Test
    func badChatDoesNotStopTheOthers() throws {
        defer { try? removeRows() }
        let first = oldChat(), last = oldChat(), repeated = UUID(), date = Date.now
        let bad = oldChat(UUID(), [.init(id: repeated, role: .user, text: "a", date: date),
                                   .init(id: repeated, role: .user, text: "b", date: date)])
        let outcomes = [first, bad, oldChat(UUID(), []), last].map { application.importHostedConversation($0, in: host) }
        #expect(outcomes.map(isImported) == [true, false, false, true])
        #expect(outcomes.map(isFailed) == [false, true, true, false])
        #expect(try Set(application.hostedConversationSummaries(in: host).map(\.id)) == [first.conversationID, last.conversationID])
        #expect(!application.modelContainer.mainContext.hasChanges)
        // Nothing was remembered about it, so a corrected copy still comes in.
        #expect(isImported(application.importHostedConversation(oldChat(bad.conversationID), in: host)))
    }

    @Test
    func toolResultsAndSourcesAreShownButNotSent() throws {
        defer { try? removeRows() }
        let passage = try #require(URL(string: "reader://book/1")), date = Date(timeIntervalSince1970: 1_700_000_000)
        let chat = oldChat(UUID(), [
            .init(id: UUID(), role: .user, text: "Question", date: date),
            .init(id: UUID(), role: .assistant, text: "Answer", date: date, modelName: "Model",
                  sources: [.init(url: passage, title: "Genesis 1:1")],
                  toolResults: [.init(title: "search_books", input: "{}", output: "Found in one book"),
                                .init(title: "open_book", output: "No such book", status: .failed)])
        ])
        #expect(isImported(application.importHostedConversation(chat, in: host)))
        let answer = try #require(rows(chat.conversationID).last)
        #expect(answer.resources?.map(\.link) == [passage.absoluteString])
        #expect(answer.modelDisplayName == "Model")
        let run = try #require(answer.agentRun)
        // The list the reader sees, not only what is stored.
        let shown = AgentActivityComposer.compose(run).activities
        #expect(shown.contains { $0.outputPreview?.contains("Found in one book") == true && $0.status == .completed })
        #expect(shown.contains { $0.outputPreview?.contains("No such book") == true && $0.status == .failed })
        #expect(run.approvals.isEmpty && run.transcriptItems.isEmpty)
        #expect(try !modelContext(chat.conversationID).joined().contains("Found in one book"))
    }

    @Test
    func importedMessagesKeepTheirOrderAndStayBeforeNewOnes() throws {
        defer { try? removeRows() }
        // Equal dates, one that goes back, and one from a clock that was ahead.
        let day = Date(timeIntervalSince1970: 1_700_000_000), ahead = Date.now.addingTimeInterval(86_400)
        let dates = [day, day, day.addingTimeInterval(-60), ahead, ahead]
        let chat = oldChat(UUID(), dates.enumerated().map { index, date in
            .init(id: UUID(), role: index.isMultiple(of: 2) ? .user : .assistant, text: "\(index)", date: date)
        })
        #expect(isImported(application.importHostedConversation(chat, in: host)))
        try write("new", in: chat.conversationID)
        #expect(try rows(chat.conversationID).map(\.text) == ["0", "1", "2", "3", "4", "new"])
    }

    @Test
    func storeFromBeforeTheImportStillOpens() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-import-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Chat.store")
        func container(_ schema: Schema) throws -> ModelContainer {
            try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
        }
        func seed() throws {
            let old = try container(Schema(AppDataManager.modelTypes.filter { $0 != HostedImportReceipt.self }))
            old.mainContext.insert(ChatRecords(name: "Existing", type: "chat"))
            try old.mainContext.save()
        }
        try seed()
        let current = try container(AppDataManager.schema)
        #expect(try current.mainContext.fetch(FetchDescriptor<ChatRecords>()).map(\.name) == ["Existing"])
        #expect(try current.mainContext.fetchCount(FetchDescriptor<HostedImportReceipt>()) == 0)
    }

    @Test
    func chatOpenedBeforeTheImportIsFilledOnceItIsClosed() async throws {
        defer { try? removeRows() }
        let chat = oldChat()
        let mount = try open(chat.conversationID)
        #expect(isFailed(application.importHostedConversation(chat, in: host)))
        try await mount.revokeAndDrain()
        #expect(isImported(application.importHostedConversation(chat, in: host)))
        #expect(try rows(chat.conversationID).count == 2)
    }

    // MARK: Window and side column

    /// SwiftUI also builds the content of a hidden inspector. A chat built there read its messages and
    /// draft while the chat was new, and the column later showed that empty page.
    @Test(.enabled("the side column needs an iPad") { await UIDevice.current.userInterfaceIdiom == .pad })
    func theSideColumnBuildsItsChatOnlyWhenItOpens() async throws {
        let controller = HanlinChatPresentationController()
        var built: [HanlinChatPresentationMode] = []
        let host = Color.clear.hanlinChatPresentation(controller: controller) { mode in
            Color.clear.onAppear { built.append(mode) }
        }
        try await withWindow(host) {
            try await Task.sleep(for: .seconds(1))
            controller.present(.sheet)
            try await eventually { built.contains(.sheet) }
            try await Task.sleep(for: .seconds(1))
            #expect(!built.contains(.inspector))
            controller.switchTo(.inspector)
            try await eventually { built.contains(.inspector) }
            #expect(controller.mode == .inspector)
        }
    }

    // MARK: Mounting

    @MainActor
    private final class OpenURLProbe {
        var open: OpenURLAction?
        var opener: HanlinSourceOpener?
        var view: some View { Reader(probe: self) }

        private struct Reader: View {
            let probe: OpenURLProbe
            @Environment(\.openURL) private var open
            @Environment(\.hanlinSourceOpener) private var opener

            var body: some View {
                Color.clear.onAppear { probe.open = open; probe.opener = opener }
            }
        }
    }

    private func withWindow(_ view: some View, _ body: () async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: NavigationStack { view })
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        try await body()
    }

    private func eventually(_ condition: () throws -> Bool) async throws {
        for _ in 0..<200 {
            if try condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("The expected state was not reached within ten seconds")
    }
}
