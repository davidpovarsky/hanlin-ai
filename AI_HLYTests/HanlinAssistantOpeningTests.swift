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
            if calls.total == 1 && key.key != rotated {
                key.key = rotated
                do { try context.save() }
                catch {
                    Issue.record("Could not commit the rotated fixture handle")
                    return false
                }
            }
            return true
        }
        #expect(calls.total == 2)
        #expect(try store.load()?.credentialReference == rotated)
        let data = try Data(contentsOf: url)
        #expect(data.range(of: Data("synthetic-resolved-value".utf8)) == nil)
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

    @Test func publicationIgnoresPendingEndpointAndCredentialEvenAfterSuspension() async throws {
        let database = try container(), context = database.mainContext
        context.autosaveEnabled = false
        let reference = handle()
        let key = APIKeys(company: "A", key: reference, requestURL: "https://committed.invalid", isHidden: false)
        context.insert(key)
        context.insert(row("A"))
        try context.save()
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = HanlinCompactAgentConfigStore(customURL: url)
        let calls = Calls()
        let service = HanlinScriptingPlatformAIIntegration(modelContext: context, compactConfigStore: store) { _ in
            calls.record()
            return "fixture"
        }
        try await service.publishCompactAgentConfig {
            if calls.total == 1 { key.requestURL = "https://draft.invalid" }
            return true
        }
        let committed = try #require(try store.load())
        #expect(committed.endpoint.host == "committed.invalid" && committed.credentialReference == reference)
        key.key = handle()
        try await service.publishCompactAgentConfig { true }
        #expect(try store.load()?.credentialReference == reference)
        #expect(context.hasChanges && key.requestURL == "https://draft.invalid")
    }

    @Test func visibilityRetriesCommittedRotationAndDistinguishesUnreadableFromEmpty() async throws {
        let database = try container(), context = database.mainContext
        let key = APIKeys(company: "A", key: handle(), isHidden: false)
        let model = row("A")
        context.insert(key)
        context.insert(model)
        try context.save()
        let next = handle(), calls = Calls()
        try await HanlinModelVisibility.reconcile(in: context, afterProbe: {
            if key.key != next {
                key.key = next
                try context.save()
            }
        }, read: { reference in
            calls.record()
            return reference == next ? nil : ""
        })
        #expect(calls.total == 2 && !key.isHidden && !model.isHidden)
        let final = handle()
        try await HanlinModelVisibility.reconcile(in: context, afterProbe: {
            if key.key != final {
                key.key = final
                try context.save()
            }
        }, read: { reference in
            calls.record()
            return reference == final ? "" : "fixture"
        })
        #expect(calls.total == 4 && model.isHidden && !key.isHidden)
    }

    @Test func replacementWithSameUUIDChangesTheObservedIdentity() throws {
        let database = try container(), context = database.mainContext
        let original = row("A")
        context.insert(original)
        try context.save()
        let before = HanlinModelCatalogSelection.identities([original])
        let replacement = AllModels(id: original.id, name: "other", displayName: "Other", position: 0, company: "B")
        context.delete(original)
        try context.save()
        context.insert(replacement)
        try context.save()
        #expect(before != HanlinModelCatalogSelection.identities([replacement]))
        var cached = [original], index = 0
        HanlinModelCatalogSelection.refresh(models: &cached, selectedModelIndex: &index,
            selectedModelID: replacement.id, from: [replacement])
        #expect(index == 0 && cached.first === replacement)
    }

    @Test func externalWriterRotatesEndpointAndHandleTogetherDuringPublication() async throws {
        let database = try container(), context = database.mainContext
        let first = handle(), next = handle()
        let provider = APIKeys(company: "A", key: first, requestURL: "https://first.invalid", isHidden: false)
        context.insert(provider)
        context.insert(row("A"))
        try context.save()
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = HanlinCompactAgentConfigStore(customURL: url)
        let calls = Calls()
        let service = HanlinScriptingPlatformAIIntegration(modelContext: context, compactConfigStore: store) { handle in
            calls.record()
            return handle == next ? "synthetic-resolved-value" : ""
        }
        var rotated = false
        try await service.publishCompactAgentConfig {
            if !rotated && calls.total == 1 {
                do {
                    let writer = ModelContext(database)
                    writer.autosaveEnabled = false
                    guard let key = try writer.fetch(FetchDescriptor<APIKeys>()).first else { return false }
                    key.key = next
                    key.requestURL = "https://next.invalid"
                    try writer.save()
                    rotated = true
                } catch { Issue.record("Could not rotate fixture"); return false }
            }
            return true
        }
        let config = try #require(try store.load())
        #expect(rotated && calls.total == 2)
        #expect(config.endpoint.host == "next.invalid" && config.credentialReference == next)
        let data = try Data(contentsOf: url)
        #expect(data.range(of: Data("synthetic-resolved-value".utf8)) == nil)
    }

    @Test func firstLaunchSeedsBothCatalogsWithAnUnrelatedPendingEdit() throws {
        let database = try ModelContainer(for: AppDataManager.schema, configurations: [
            ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        ])
        let context = database.mainContext
        context.autosaveEnabled = false
        context.insert(UserInfo())
        try #require(context.hasChanges)
        AppDataManager(modelContainer: database).preloadDataIfNeeded()
        let reader = ModelContext(database)
        #expect(try reader.fetchCount(FetchDescriptor<AllModels>()) > 0)
        #expect(try reader.fetchCount(FetchDescriptor<APIKeys>()) > 0)
    }

    @Test func cleanupDoesNotRedirectFromADeletedFirstRowToAnotherUser() throws {
        let database = try container(), context = database.mainContext
        context.insert(UserInfo())
        context.insert(UserInfo())
        try context.save()
        let users = try context.fetch(FetchDescriptor<UserInfo>())
        try #require(users.count == 2)
        users[0].timestamp = .now
        users[1].timestamp = .distantPast
        users[1].optimizationTextModel = "my-hanlin-model"
        try context.save()
        preloadUserInfoIfNeeded(context: context)
        let kept = try context.fetch(FetchDescriptor<UserInfo>())
        try #require(kept.count == 1)
        #expect(kept[0] === users[1])
        #expect(kept[0].optimizationTextModel == "my-hanlin-model")
    }

    @Test(arguments: [false, true])
    func mountedVisibilityResumesAfterHostEdit(save: Bool) async throws {
        let database = try container(), context = database.mainContext
        context.autosaveEnabled = false
        let model = row("A")
        context.insert(model)
        try context.save()
        model.displayName = "Pending"
        var waits = 0
        try await HanlinModelVisibility.reconcileWhileMounted(in: context) {
            waits += 1
            try #require(waits == 1 && context.hasChanges && !model.isHidden)
            if save { try context.save() } else { context.rollback() }
        }
        #expect(waits == 1 && model.isHidden)
        #expect(model.displayName == (save ? "Pending" : "Fixture"))
    }
}

extension HanlinAssistantOpeningTests {
    @Test func searchSeedsImmediatelyAndRechecksSelectionAfterProtectedReads() async throws {
        let database = try container(), context = database.mainContext
        preloadSearchKeysIfNeeded(context: context)
        let keys = try context.fetch(FetchDescriptor<SearchKeys>())
        let automatic = try #require(keys.first { $0.company == AutomaticSearchMigration.automaticCompany })
        let manual = try #require(keys.first { $0.company != AutomaticSearchMigration.automaticCompany })
        #expect(automatic.isUsing && !context.hasChanges)
        manual.key = "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased()
        try context.save()
        let calls = Calls()
        let locked = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in
            calls.record()
            throw ReadError.locked
        }
        #expect(calls.total == 0 && automatic.isUsing)
        await locked?.value
        #expect(calls.total == 1 && automatic.isUsing && !manual.isUsing)

        let stale = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in
            calls.record()
            return "fixture"
        }
        manual.key = "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased()
        try context.save()
        await stale?.value
        #expect(automatic.isUsing && !manual.isUsing)
        let fresh = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in
            calls.record()
            return "fixture"
        }
        await fresh?.value
        #expect(calls.total == 3 && !automatic.isUsing && !manual.isUsing)
        manual.isUsing = true
        try context.save()
        let unavailable = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in nil }
        await unavailable?.value
        #expect(manual.isUsing && !automatic.isUsing && !context.hasChanges)

        automatic.isUsing = true
        manual.isUsing = false
        try context.save()
        let external = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "fixture" }
        let writer = ModelContext(database)
        let otherRows = try writer.fetch(FetchDescriptor<SearchKeys>())
        let other = try #require(otherRows.first { $0.persistentModelID == manual.persistentModelID })
        other.key = ""
        try writer.save()
        await external?.value
        let reader = ModelContext(database)
        let saved = try reader.fetch(FetchDescriptor<SearchKeys>())
        #expect(saved.contains { $0.company == AutomaticSearchMigration.automaticCompany && $0.isUsing })
    }

    @Test(.timeLimit(.minutes(1)))
    func providerTogglesSettleIndependentlyAndRetryOnlyUnavailableHandles() async throws {
        let database = try container(), context = database.mainContext
        let blocked = handle(), transient = handle()
        let rows = [APIKeys(company: "LOCAL", key: "LOCAL"), APIKeys(company: "Plain", key: "fixture"),
                    APIKeys(company: "Empty", key: ""), APIKeys(company: "Slow", key: blocked),
                    APIKeys(company: "Retry", key: transient), APIKeys(company: "Shared", key: transient)]
        for row in rows { context.insert(row) }
        try context.save()
        @MainActor func enabled(_ result: HanlinCredentialProbe.Result?) -> [Bool] {
            rows.map { HanlinCredentialProbe.toggleEnabled($0, result: result, in: context) }
        }
        let initial = [true, true, false, false, false, false]
        #expect(enabled(nil) == initial)
        let gate = DispatchSemaphore(value: 0)
        let slow = Calls(), fast = Calls()
        var snapshots: [[Bool]] = []
        let probe = HanlinCredentialProbe(rows, in: context)
        await probe.observeAvailability(read: { reference in
            if reference == blocked {
                slow.record()
                let released = gate.wait(timeout: .now() + 5)
                #expect(released == .success)
            } else {
                fast.record()
                if fast.total == 1 { throw ReadError.locked }
            }
            return "fixture"
        }, retryDelay: .milliseconds(10)) { result in
            let next = enabled(result)
            snapshots.append(next)
            if next[4] && !next[3] { gate.signal() }
        }
        #expect(slow.total == 1 && fast.total == 2)
        #expect(snapshots == [initial, initial, [true, true, false, false, true, true],
                              [true, true, false, true, true, true]])
    }

    @Test(.timeLimit(.minutes(1)))
    func dismissalStopsProviderRetriesAndReactivationReprobesTheSameHandle() async throws {
        let database = try container(), context = database.mainContext
        let key = APIKeys(company: "A", key: handle())
        context.insert(key)
        try context.save()
        let probe = HanlinCredentialProbe([key], in: context)
        let calls = Calls()
        let mounted = Task { @MainActor in
            await probe.observeAvailability(read: { _ in
                calls.record()
                throw ReadError.locked
            }) { state in
                #expect(!HanlinCredentialProbe.toggleEnabled(key, result: state, in: context))
                if calls.total > 0 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await mounted.value
        #expect(calls.total == 1)
        var enabled = false
        await probe.observeAvailability(read: { _ in calls.record(); return "fixture" }) { state in
            enabled = HanlinCredentialProbe.toggleEnabled(key, result: state, in: context)
        }
        #expect(calls.total == 2 && enabled)
    }

    @Test func workspaceReadinessCannotReplaceAnExplicitChoiceOrAuthorizeSend() async throws {
        let database = try container(), context = database.mainContext
        let local = row("LOCAL"), remote = row("A")
        remote.position = -1
        let provider = APIKeys(company: "A", key: handle(), isHidden: false)
        let offline = APIKeys(company: "LOCAL", key: "LOCAL", isHidden: false)
        context.insert(remote)
        context.insert(local)
        context.insert(provider)
        context.insert(offline)
        try context.save()
        let calls = Calls()
        let bridge = HanlinActiveComposerSessionBridge()
        let suggestion = try await HanlinDefaultChatPolicy.workspaceDefault(in: [local, remote],
            providers: [provider, offline], context: context,
            read: { _ in calls.record(); return "fixture" },
            downloaded: { name in calls.record(); return name == "fixture" })
        #expect(calls.total == 2 && suggestion == 1)
        bridge.homeSelectedModelIndex = 0
        bridge.applyHomeDefault(suggestion)
        #expect(bridge.homeSelectedModelIndex == 0)
        let automatic = HanlinActiveComposerSessionBridge()
        automatic.applyHomeDefault(suggestion)
        #expect(automatic.homeSelectedModelIndex == 1)
        provider.key = ""
        try context.save()
        do {
            _ = try HanlinConversationCreation.makeDetached(in: context, modelID: remote.id)
            Issue.record("Home readiness bypassed the provider check")
        } catch HanlinApplicationError.noChatModelReady {}
    }

    @Test func pendingOrderDisplaysLiveGroupsAndRejectsOutdatedSorts() async throws {
        let database = try container(), context = database.mainContext
        let z = APIKeys(name: "Zulu", company: "Z", from: .custom)
        let a = APIKeys(name: "Alpha", company: "A", from: .custom)
        let duplicate = APIKeys(name: "Other", company: "Z", from: .custom)
        let rows = [z, a, duplicate]
        for row in rows { context.insert(row) }
        try context.save()
        let order = HanlinProviderOrder(rows, in: context)
        #expect(order.displayIDs(nil) == [z.persistentModelID, a.persistentModelID])
        let sorted = try await order.sortedIDs()
        #expect(order.displayIDs((order, sorted)) == [a.persistentModelID, z.persistentModelID])
        context.delete(z)
        try context.save()
        let current = HanlinProviderOrder(rows, in: context)
        #expect(current.displayIDs((order, sorted)) == [a.persistentModelID, duplicate.persistentModelID])
    }

    @Test func pickerCancellationAllowsImmediateCatalogRetry() async throws {
        let database = try container(), context = database.mainContext
        context.insert(row("OPENROUTER"))
        try context.save()
        let attempts = Calls()
        let dismissed = Task { @MainActor in
            await ModelRefreshService.refreshOpenRouterMetadata(in: context) { request in
                attempts.count.withLock { $0 += 1 }
                let url = try #require(request.url)
                let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
                withUnsafeCurrentTask { $0?.cancel() }
                return (Data(#"{"data":[{"id":"fixture"}]}"#.utf8), response)
            }
        }
        await dismissed.value
        await ModelRefreshService.refreshOpenRouterMetadata(in: context) { _ in
            attempts.count.withLock { $0 += 1 }
            throw URLError(.cancelled)
        }
        #expect(attempts.total == 2)
    }
}

extension HanlinAssistantOpeningTests {
    @Test(arguments: [false, true])
    func sendDuringHomeRetryUsesCurrentSynchronousPolicy(ready: Bool) async throws {
        let database = try container(), context = database.mainContext
        let first = row("A"), preferred = row("A")
        preferred.position = -1
        let models = [first, preferred]
        let key = APIKeys(company: "A", key: handle(), isHidden: false)
        context.insert(first)
        context.insert(preferred)
        context.insert(key)
        try context.save()
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "draft"
        var waits = 0
        var alerts = 0
        var attempts: [UUID] = []
        let target = UUID()
        await bridge.prepareHomeModel(in: models, providers: [key], context: context, read: { _ in
            throw ReadError.locked
        }) {
            waits += 1
            try #require(waits == 1 && !bridge.hasHomeModelSelection)
            key.key = ready ? "fixture" : ""
            try context.save()
            let result = bridge.beginHomeFirstTurn(availableModels: models, providers: [key],
                onNoModelReady: { alerts += 1 }) { id in
                attempts.append(id)
                return ChatRecords(id: target, name: "New", type: "chat", lastEdited: Date())
            }
            #expect(result == (ready ? target : nil))
        }
        #expect(waits == 1 && alerts == (ready ? 0 : 1))
        #expect(attempts == (ready ? [preferred.id] : []))
        #expect(bridge.hasHomeModelSelection == ready)
        #expect(bridge.homeMessage == (ready ? "" : "draft"))
        #expect(bridge.pendingFirstTurn?.targetChatID == (ready ? target : nil))
    }

    @Test func homeRetriesLockedCredentialsAndDetectsRotationAndModelChanges() async throws {
        let database = try container(), context = database.mainContext
        let first = row("A"), preferred = row("A")
        let models = [first, preferred]
        let original = handle(), next = handle()
        let key = APIKeys(company: "A", key: original, isHidden: false)
        context.insert(first)
        context.insert(preferred)
        context.insert(key)
        try context.save()
        let bridge = HanlinActiveComposerSessionBridge()
        @MainActor func input(_ active: Bool = true) -> HanlinDefaultChatPolicy.WorkspaceInput? {
            bridge.homeReadinessInput(active: active, models: models, providers: [key], context: context)
        }
        let initial = try #require(input())
        #expect(input(false) == nil)
        let calls = Calls()
        var retries = 0
        await bridge.prepareHomeModel(in: models, providers: [key], context: context, read: { reference in
            calls.record()
            if reference == original { throw ReadError.locked }
            #expect(reference == next)
            return "fixture"
        }) {
            retries += 1
            try #require(retries == 1 && !bridge.hasHomeModelSelection)
            key.key = next
            let rotated = try #require(input())
            #expect(rotated != initial)
            preferred.position = -1
            #expect(input() != rotated)
            try context.save()
        }
        #expect(retries == 1 && calls.total == 2)
        #expect(bridge.hasHomeModelSelection && bridge.homeSelectedModelIndex == 1)
        #expect(input() == nil)
        bridge.homeMessage = "draft"
        var attempts: [UUID] = []
        let result = bridge.beginHomeFirstTurn(availableModels: models, providers: [key]) { id in
            attempts.append(id)
            return nil
        }
        #expect(result == nil && attempts == [preferred.id] && bridge.homeMessage == "draft")
    }

    @Test(arguments: [true, false])
    func explicitChoiceOrDismissalStopsHomeRetries(explicit: Bool) async throws {
        let database = try container(), context = database.mainContext
        let first = row("A"), preferred = row("A")
        preferred.position = -1
        let key = APIKeys(company: "A", key: handle(), isHidden: false)
        context.insert(first)
        context.insert(preferred)
        context.insert(key)
        try context.save()
        let models = [first, preferred]
        let bridge = HanlinActiveComposerSessionBridge()
        let calls = Calls()
        let task = Task { @MainActor in
            await bridge.prepareHomeModel(in: models, providers: [key], context: context, read: { _ in
                calls.record()
                return nil
            }) {
                try #require(calls.total == 1)
                if explicit { bridge.homeSelectedModelIndex = 0 }
                else { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await task.value
        #expect(calls.total == 1 && bridge.hasHomeModelSelection == explicit)
        #expect(bridge.homeReadinessInput(active: false, models: models, providers: [key], context: context) == nil)
        await bridge.prepareHomeModel(in: models, providers: [key], context: context, read: { _ in
            calls.record()
            return "fixture"
        })
        #expect(calls.total == (explicit ? 1 : 2))
        #expect(bridge.homeSelectedModelIndex == (explicit ? 0 : 1))
    }

    @Test func emptyHomeRemainsUnselectedUntilFirstLaunchRowsArrive() async throws {
        let database = try container(), context = database.mainContext
        let bridge = HanlinActiveComposerSessionBridge()
        await bridge.prepareHomeModel(in: [], providers: [], context: context)
        let empty = try #require(bridge.homeReadinessInput(active: true, models: [], providers: [], context: context))
        bridge.homeMessage = "draft"
        let result = bridge.beginHomeFirstTurn(availableModels: [], providers: [],
            onNoModelReady: { Issue.record("No row should reach validation") }) { _ in
            Issue.record("An empty catalog cannot authorize a chat")
            return nil
        }
        #expect(result == nil && !bridge.hasHomeModelSelection && bridge.homeMessage == "draft")
        let model = row("A")
        let key = APIKeys(company: "A", key: " ", isHidden: false)
        context.insert(model)
        context.insert(key)
        try context.save()
        let seeded = try #require(bridge.homeReadinessInput(active: true, models: [model], providers: [key], context: context))
        #expect(empty != seeded)
        await bridge.prepareHomeModel(in: [model], providers: [key], context: context)
        #expect(!bridge.hasHomeModelSelection)
        key.key = "fixture"
        #expect(bridge.homeReadinessInput(active: true, models: [model], providers: [key], context: context) != seeded)
        await bridge.prepareHomeModel(in: [model], providers: [key], context: context)
        #expect(bridge.hasHomeModelSelection && bridge.homeSelectedModelIndex == 0)
    }

    @Test(arguments: ["fixture", "", " \n", "locked", "missing"])
    func doubleSearchSelectionRestoresAutomaticOnlyForConfirmedEmptyKeys(value: String) async throws {
        let database = try container(), context = database.mainContext
        let auto = AutomaticSearchMigration.makeAutomaticSearchKey(isUsing: true)
        let reference = "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased()
        let manual = SearchKeys(company: "TAVILY", key: reference, isUsing: true)
        context.insert(auto)
        context.insert(manual)
        try context.save()
        let calls = Calls()
        let task = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in
            calls.record()
            if value == "locked" { throw ReadError.locked }
            return value == "missing" ? nil : value
        }
        #expect(calls.total == 0 && !auto.isUsing && manual.isUsing)
        let during = ModelContext(database)
        let active = try during.fetch(FetchDescriptor<SearchKeys>(predicate: #Predicate { $0.isUsing == true }))
        #expect(active.map(\.company) == ["TAVILY"])
        let empty = value == "" || value == " \n"
        let state: HanlinCredentialPresence = ["locked", "missing"].contains(value)
            ? .unavailable : HanlinCredentialPresence(value)
        let route = APIManager.searchProvider(from: active) { _ in state.preservesSelection }
        #expect(route?.company == (empty ? AutomaticSearchMigration.automaticCompany : "TAVILY"))
        await task?.value
        let reader = ModelContext(database)
        let saved = try reader.fetch(FetchDescriptor<SearchKeys>())
        let storedAuto = try #require(saved.first { $0.company == AutomaticSearchMigration.automaticCompany })
        let storedManual = try #require(saved.first { $0.company == "TAVILY" })
        #expect(calls.total == 1 && storedManual.isUsing && storedManual.key == reference)
        #expect(storedAuto.isUsing == empty)
        #expect(AutomaticSearchMigration.pendingAutomatic(for: manual) == nil)
    }

    @Test func emptyManualKeyNeverEnablesAPreviouslyDisabledAutomaticProvider() async throws {
        let database = try container(), context = database.mainContext
        let auto = AutomaticSearchMigration.makeAutomaticSearchKey(isUsing: false)
        let manual = SearchKeys(company: "TAVILY", key: "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased(),
                                isUsing: true)
        context.insert(auto)
        context.insert(manual)
        try context.save()
        let task = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "" }
        #expect(AutomaticSearchMigration.pendingAutomatic(for: manual) == nil)
        await task?.value
        #expect(!auto.isUsing && manual.isUsing && !context.hasChanges)
    }

    @Test func emptySearchResultCannotRestoreAutomaticAcrossAnExternalEdit() async throws {
        let database = try container(), context = database.mainContext
        let auto = AutomaticSearchMigration.makeAutomaticSearchKey(isUsing: true)
        let manual = SearchKeys(company: "TAVILY", key: "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased(),
                                isUsing: true)
        context.insert(auto)
        context.insert(manual)
        try context.save()
        let task = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "" }
        let writer = ModelContext(database)
        let rows = try writer.fetch(FetchDescriptor<SearchKeys>())
        let edited = try #require(rows.first { $0.company == "TAVILY" })
        edited.requestURL = "https://changed.invalid"
        try writer.save()
        #expect(AutomaticSearchMigration.pendingAutomatic(for: manual) == nil)
        await task?.value
        let reader = ModelContext(database)
        let saved = try reader.fetch(FetchDescriptor<SearchKeys>())
        #expect(saved.filter(\.isUsing).map(\.company) == ["TAVILY"])
        #expect(saved.first { $0.company == "TAVILY" }?.requestURL == "https://changed.invalid")
    }

    @Test func pendingSearchCannotOverrideRotationOrUserChoice() async throws {
        let database = try container(), context = database.mainContext
        let auto = AutomaticSearchMigration.makeAutomaticSearchKey(isUsing: true)
        let manual = SearchKeys(company: "TAVILY", key: "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased(),
                                isUsing: true)
        context.insert(auto)
        context.insert(manual)
        try context.save()
        let cancelled = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "" }
        cancelled?.cancel()
        await cancelled?.value
        #expect(!auto.isUsing && manual.isUsing)
        #expect(AutomaticSearchMigration.pendingAutomatic(for: manual) == nil)

        auto.isUsing = true
        try context.save()
        let rotated = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "" }
        manual.key = "hanlin-keychain:v1:search:" + UUID().uuidString.lowercased()
        try context.save()
        #expect(AutomaticSearchMigration.pendingAutomatic(for: manual) == nil)
        await rotated?.value
        #expect(!auto.isUsing && manual.isUsing)

        auto.isUsing = true
        try context.save()
        let disabled = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in " " }
        manual.isUsing = false
        try context.save()
        await disabled?.value
        #expect(!auto.isUsing && !manual.isUsing)

        auto.isUsing = true
        manual.isUsing = true
        try context.save()
        let changed = AutomaticSearchMigration.reconcileDefaultProvider(in: context) { _ in "fixture" }
        auto.isUsing = true
        manual.isUsing = false
        try context.save()
        await changed?.value
        #expect(auto.isUsing && !manual.isUsing)
        #expect(APIManager.searchProvider(from: [auto]) === auto)
    }

    @Test func homeDiscardsAReadThatRotatesInFlightAndRecoversWithoutRemounting() async throws {
        let database = try container(), context = database.mainContext
        let model = row("A")
        let original = handle(), next = handle()
        let provider = APIKeys(company: "A", key: original, isHidden: false)
        context.insert(model)
        context.insert(provider)
        try context.save()
        let bridge = HanlinActiveComposerSessionBridge()
        let calls = Calls()
        let gate = DispatchSemaphore(value: 0)
        let rotate: @MainActor @Sendable () -> Void = {
            provider.key = next
            gate.signal()
        }
        var waits = 0
        await bridge.prepareHomeModel(in: [model], providers: [provider], context: context, read: { reference in
            calls.record()
            if reference == original {
                Task { @MainActor in rotate() }
                let changed = gate.wait(timeout: .now() + 5)
                #expect(changed == .success)
                return "old"
            }
            #expect(reference == next)
            if calls.total == 2 { throw ReadError.locked }
            return "fixture"
        }) {
            waits += 1
            try #require(waits <= 2 && !bridge.hasHomeModelSelection)
        }
        #expect(waits == 2 && calls.total == 3 && bridge.hasHomeModelSelection)
    }
}
