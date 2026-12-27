import Foundation
import HanlinScriptExtensions
import SwiftData
import Synchronization
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Assistant opening")
struct HanlinAssistantOpeningTests {
    private enum ReadError: Error { case locked }

    private final class Calls: Sendable {
        let count = Mutex(0)

        func record() {
            #expect(!Thread.isMainThread)
            count.withLock { $0 += 1 }
        }

        var total: Int { count.withLock { $0 } }
    }

    private func container() throws -> ModelContainer {
        try ModelContainer(for: APIKeys.self, AllModels.self, UserInfo.self, SearchKeys.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func handle() -> String {
        "hanlin-keychain:v1:model:" + UUID().uuidString.lowercased()
    }

    private func row(_ company: String) -> AllModels {
        AllModels(name: "fixture", displayName: "Fixture", position: 0, company: company)
    }

    @Test func eachHandleIsReadOnceOffMainAndLegacyValuesNeverReachTheReader() async throws {
        let database = try container()
        let context = database.mainContext
        let reference = handle()
        let keys = [APIKeys(company: "A", key: reference), APIKeys(company: "B", key: reference),
                    APIKeys(company: "C", key: "fixture"), APIKeys(company: "D", key: " \n"),
                    APIKeys(company: "E", key: nil), APIKeys(company: "F", key: "")]
        for key in keys { context.insert(key) }
        try context.save()
        let calls = Calls()
        let result = try await HanlinCredentialProbe(keys, in: context).resolve { value in
            calls.record()
            #expect(value == reference)
            return "fixture"
        }
        #expect(calls.total == 1)
        let states = keys.map { result.presence(of: $0, in: context) }
        #expect(states == [.present, .present, .present, .whitespace, .empty, .empty])
        #expect(states[3].isNonempty && !states[3].preservesSelection)
        #expect(!HanlinCredentialPresence.unavailable.isNonempty)
        #expect(HanlinCredentialPresence.unavailable.preservesSelection)
        #expect(!context.hasChanges)
    }

    @Test func searchAndModelHandlesCannotShareAnAvailabilityResult() async throws {
        let database = try container()
        let context = database.mainContext
        let reference = handle()
        let model = APIKeys(company: "A", key: reference)
        let search = SearchKeys(company: "A", key: reference, isUsing: true)
        context.insert(model)
        context.insert(search)
        try context.save()
        let result = try await HanlinCredentialProbe([model], in: context).resolve { _ in "fixture" }
        #expect(result.presence(of: search, in: context) == .unavailable)
        let unavailable = try await HanlinCredentialProbe([search], in: context).resolve { _ in throw ReadError.locked }
        #expect(unavailable.presence(of: search, in: context) == .unavailable)
        #expect(search.isUsing)
    }

    @Test func rotatedDeletedOrForeignHandlesCannotReuseAvailability() async throws {
        let first = try container(), second = try container()
        let context = first.mainContext
        let reference = handle()
        let key = APIKeys(company: "A", key: reference)
        context.insert(key)
        try context.save()
        let result = try await HanlinCredentialProbe([key], in: context).resolve { _ in "fixture" }
        #expect(result.presence(of: key, in: context) == .present)
        let other = APIKeys(company: "A", key: reference)
        HanlinApplicationCredentialRegistry.shared.register(second, credentials: .init(service: UUID().uuidString))
        second.mainContext.insert(other)
        #expect(result.presence(of: other, in: second.mainContext) == .unavailable)
        key.key = handle()
        #expect(result.presence(of: key, in: context) == .unavailable)
        context.delete(key)
        try context.save()
        #expect(result.presence(of: key, in: context) == .unavailable)
    }

    @Test func lockedReadAndSharedProviderDoNotDisableChosenModels() async throws {
        let database = try container()
        let context = database.mainContext
        let key = APIKeys(company: "A", key: handle(), isHidden: false)
        let models = (0..<50).map { _ in row("A") }
        context.insert(key)
        for model in models { context.insert(model) }
        try context.save()
        let calls = Calls()
        try await HanlinModelVisibility.reconcile(in: context) { _ in
            calls.record()
            throw ReadError.locked
        }
        #expect(calls.total == 1)
        #expect(!key.isHidden && models.allSatisfy { !$0.isHidden })
        #expect(!context.hasChanges)
        try await HanlinModelVisibility.reconcile(in: context) { _ in "" }
        #expect(models.allSatisfy { $0.isHidden })
        #expect(!key.isHidden && !context.hasChanges)
    }

    @Test func missingKeysHideOnlyCredentialDependentRowsAndRespectDuplicateProviders() async throws {
        let database = try container()
        let context = database.mainContext
        let models = [row("A"), row("B"), row("C"), row("local"), row("COREAI"),
                      AllModels(id: HanlinAppleModelCatalogAdapter.catalogID, name: "native",
                                displayName: "Native", position: 1, company: "APPLE")]
        for model in models { context.insert(model) }
        for key in [APIKeys(company: "A", key: ""), APIKeys(company: "A", key: "fixture"),
                    APIKeys(company: "B", key: " "), APIKeys(company: "C", key: nil)] {
            context.insert(key)
        }
        try context.save()
        try await HanlinModelVisibility.reconcile(in: context)
        #expect(models.map(\.isHidden) == [false, false, true, false, false, false])
    }

    @Test func visibilityNeverCheckpointsUnrelatedEditsOrCancelledWork() async throws {
        let database = try container()
        let context = database.mainContext
        let model = row("A")
        context.insert(model)
        try context.save()
        model.displayName = "Pending host edit"
        try await HanlinModelVisibility.reconcile(in: context)
        #expect(context.hasChanges && !model.isHidden)
        try context.save()
        let job = Task { @MainActor in try await HanlinModelVisibility.reconcile(in: context) }
        job.cancel()
        await #expect(throws: CancellationError.self) { try await job.value }
        #expect(!model.isHidden && !context.hasChanges)
    }

    @Test func providerOrderUsesFirstRowAndOneTransformPerGroupOffMain() async throws {
        let database = try container()
        let context = database.mainContext
        let rows = [APIKeys(name: "Zulu", company: nil, from: .custom),
                    APIKeys(name: "alpha", company: "Unknown", from: .custom),
                    APIKeys(name: "ignored", company: "Unknown", from: .custom),
                    APIKeys(name: "Bravo", company: "B", from: .custom)]
        for provider in rows { context.insert(provider) }
        try context.save()
        let input = HanlinProviderOrder(rows, in: context)
        let calls = Calls()
        let ids = try await input.sortedIDs { label in
            calls.record()
            return label.uppercased()
        }
        #expect(calls.total == 3)
        #expect(ids == [rows[1].persistentModelID, rows[3].persistentModelID, rows[0].persistentModelID])
        let actual = try await input.sortedIDs()
        #expect(actual == ids)
        rows[1].name = "Renamed"
        #expect(HanlinProviderOrder(rows, in: context) != input)
        context.delete(rows[3])
        try context.save()
        let live = HanlinProviderOrder.rows(ids, from: rows, in: context)
        #expect(live.count == 2)
        #expect(Set(live.map { $0.key.persistentModelID }).count == 2)
    }

    @Test func backgroundPublicationKeepsUnavailableHandleAndRejectsEmptyPayloads() async throws {
        let database = try container()
        let context = database.mainContext
        let reference = handle()
        let key = APIKeys(company: "A", key: reference, requestURL: "https://example.invalid", isHidden: false)
        context.insert(key)
        context.insert(row("A"))
        try context.save()
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = HanlinCompactAgentConfigStore(customURL: url)
        let calls = Calls()
        let locked = HanlinScriptingPlatformAIIntegration(modelContext: context, compactConfigStore: store) { _ in
            calls.record()
            throw ReadError.locked
        }
        try await locked.publishCompactAgentConfig { true }
        let published = try #require(try store.load())
        #expect(published.credentialReference == reference && published.apiKey.isEmpty)
        #expect(calls.total == 1)
        let blank = HanlinScriptingPlatformAIIntegration(modelContext: context, compactConfigStore: store) { _ in " \n" }
        var current = true
        try await blank.publishCompactAgentConfig {
            defer { current = false }
            return current
        }
        #expect(try store.load()?.credentialReference == reference)
        try await blank.publishCompactAgentConfig { true }
        #expect(try store.load() == nil)
    }

    @Test func compactPublicationRechecksGenerationAndRereadsRotatedHandles() async throws {
        let database = try container()
        let context = database.mainContext
        let key = APIKeys(company: "A", key: handle(), requestURL: "https://example.invalid", isHidden: false)
        context.insert(key)
        context.insert(row("A"))
        try context.save()
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = HanlinCompactAgentConfigStore(customURL: url)
        let rotated = handle()
        let calls = Calls()
        let service = HanlinScriptingPlatformAIIntegration(modelContext: context, compactConfigStore: store) { ref in
            calls.record()
            return ref == rotated ? "synthetic-resolved-value" : ""
        }
        try await service.publishCompactAgentConfig {
            if calls.total == 1 { key.key = rotated }
            return true
        }
        #expect(calls.total == 2)
        #expect(try store.load()?.credentialReference == rotated)
        let data = try Data(contentsOf: url)
        #expect(data.range(of: Data("synthetic-resolved-value".utf8)) == nil)
    }

    @Test func cleanupUpdatesOnlyTheOldestUserEvenWhenFetchedLast() throws {
        let database = try container()
        let context = database.mainContext
        context.insert(UserInfo())
        context.insert(UserInfo())
        try context.save()
        let users = try context.fetch(FetchDescriptor<UserInfo>())
        try #require(users.count == 2)
        users[0].timestamp = .now
        users[1].timestamp = .distantPast
        users[1].optimizationTextModel = "old-HANLIN-model"
        users[1].chooseEmbeddingModel = "Hanlin"
        users[1].optimizationVisualModel = "keep"
        try context.save()
        preloadUserInfoIfNeeded(context: context)
        let kept = try context.fetch(FetchDescriptor<UserInfo>())
        try #require(kept.count == 1)
        #expect(kept[0] === users[1])
        #expect(kept[0].optimizationTextModel.isEmpty && kept[0].chooseEmbeddingModel == "")
        #expect(kept[0].optimizationVisualModel == "keep")
    }

    @Test func automaticDuplicatesDoNotOverrideAnActiveManualProvider() throws {
        let database = try container()
        let context = database.mainContext
        let chosen = SearchKeys(company: "A", key: "fixture", isUsing: true)
        context.insert(chosen)
        context.insert(AutomaticSearchMigration.makeAutomaticSearchKey(isUsing: true))
        context.insert(AutomaticSearchMigration.makeAutomaticSearchKey())
        try context.save()
        AutomaticSearchMigration.reconcileDefaultProvider(in: context)
        let keys = try context.fetch(FetchDescriptor<SearchKeys>())
        #expect(keys.count == 2)
        #expect(keys.filter(\.isUsing).map(\.company) == ["A"])
    }

    @Test func deletedModelCannotBeReadmittedOrReboundByLegacyIndex() throws {
        let database = try container()
        let context = database.mainContext
        let removed = row("A")
        context.insert(removed)
        try context.save()
        let replacement = AllModels(id: removed.id, name: "B", displayName: "B", position: 0, company: "B")
        var cached = [removed]
        var index = 0
        context.delete(removed)
        try context.save()
        HanlinModelCatalogSelection.refresh(models: &cached, selectedModelIndex: &index,
            selectedModelID: nil, from: [replacement])
        #expect(index == -1)
        #expect(throws: HanlinApplicationModelConfigurationError.invalidModel) {
            try HanlinApplicationModelAccess(context: context).requireSelectable(removed)
        }
    }

    @Test func ambiguousUUIDDoesNotSelectTheFirstProvider() {
        let first = row("A")
        let duplicate = AllModels(id: first.id, name: "B", displayName: "B", position: 1, company: "B")
        let models = [first, duplicate]
        var cache = models
        var index = 0
        HanlinModelCatalogSelection.refresh(models: &cache, selectedModelIndex: &index,
            selectedModelID: first.id, from: models)
        #expect(index == -1)
        let keys = [APIKeys(company: "A", key: "fixture", isHidden: false)]
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: keys,
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: first.id) == nil)
    }

    @Test func pickerRefreshSkipsDeletedTargetsAndChecksResponseOrigin() async throws {
        let database = try container()
        let context = database.mainContext
        let removed = row("OPENROUTER"), live = row("openrouter"), other = row("Other")
        live.name = "fixture_repeat_openrouter"
        let targets = [removed, live, other]
        for model in targets { context.insert(model) }
        try context.save()
        let request = try #require(URL(string: "https://openrouter.ai/api/v1/models"))
        let payload = Data(#"{"data":[{"id":"fixture"},{"id":"fixture"}]}"#.utf8)
        let foreign = try await ModelRefreshService.decodeOpenRouterCatalog(payload, requestURL: request,
            responseURL: URL(string: "https://example.invalid/api/v1/models"))
        #expect(foreign.isEmpty)
        let catalog = try await ModelRefreshService.decodeOpenRouterCatalog(payload,
            requestURL: request, responseURL: request)
        context.delete(removed)
        try context.save()
        try ModelRefreshService.applyOpenRouterCatalog(catalog, to: targets, in: context)
        #expect(live.catalogMetadata?.modelID == "fixture")
        #expect(other.catalogMetadataJSON == nil)
        #expect(!context.hasChanges)
    }

    @Test func catalogPositionsAndDefaultTieBreakStayStable() {
        let models = getModelList()
        #expect(models.map { $0.position ?? -1 } == Array(models.indices))
        let first = row("A"), second = row("B")
        #expect(HanlinDefaultChatPolicy.defaultModelIndex(in: [first, second]) == 0)
        #expect(HanlinDefaultChatPolicy.defaultModel(in: [first, second]) === first)
        second.position = -1
        #expect(HanlinDefaultChatPolicy.defaultModelIndex(in: [first, second]) == 1)
    }
}
