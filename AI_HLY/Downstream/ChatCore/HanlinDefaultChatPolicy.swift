import Foundation
import SwiftData
import HanlinAgentCore
import HanlinChatCore
import HanlinScriptExtensions

/// The single model/generation policy used when Hanlin creates a conversation
/// without an existing per-chat selection (including compact extension chat).
enum HanlinDefaultChatPolicy {
    static func orderedModels(_ models: [AllModels]) -> [AllModels] {
        models.sorted {
            let lhsPosition = $0.position ?? Int.max
            let rhsPosition = $1.position ?? Int.max
            if lhsPosition != rhsPosition { return lhsPosition < rhsPosition }
            return ($0.name ?? "") < ($1.name ?? "")
        }
    }

    static func defaultModelIndex(in models: [AllModels]) -> Int? {
        defaultModelIndex(in: models, isEligible: { _ in true })
    }

    private static func defaultModelIndex(in models: [AllModels],
                                          isEligible: (AllModels) -> Bool) -> Int? {
        // Keep the first original index on ties, including legacy nil positions.
        models.indices.filter { index in
            let row = models[index]
            return !row.isHidden && !HanlinAppleModelCatalogAdapter.isNative(row) && isEligible(row)
        }.min { left, right in
            let lhs = models[left], rhs = models[right]
            let lp = lhs.position ?? Int.max, rp = rhs.position ?? Int.max
            return lp == rp ? (lhs.name ?? "") < (rhs.name ?? "") : lp < rp
        }
    }

    static func defaultModel(in models: [AllModels]) -> AllModels? {
        defaultModelIndex(in: models).map { models[$0] }
    }

    /// Resolve only a NEW conversation's initial selection. Existing useModel
    /// indices and explicit Composer selections are never rewritten by this policy.
    static func creationModelIndex(in models: [AllModels], providers: [APIKeys],
                                   nativeAvailable: Bool, downloadedLocalModels: Set<String>,
                                   readyCoreAIModelIDs: Set<UUID> = [],
                                   selectedModelID: UUID? = nil) -> Int? {
        if let selectedModelID {
            guard let index = models.firstIndex(where: { $0.id == selectedModelID }),
                  !models[index].isHidden, models[index].supportsTextGen else { return nil }
            let model = models[index]
            if HanlinCoreAIModelCatalogAdapter.isNative(model) {
                return readyCoreAIModelIDs.contains(model.id) ? index : nil
            }
            if HanlinAppleModelCatalogAdapter.isNative(model) { return nativeAvailable ? index : nil }
            let company = model.company?.uppercased()
            if company == "LOCAL" {
                let enabled = providers.contains { $0.company?.uppercased() == "LOCAL" && !$0.isHidden }
                let baseName = (model.name ?? "").components(separatedBy: "_agent_").first ?? ""
                return enabled && downloadedLocalModels.contains(baseName) ? index : nil
            }
            let ready = providers.contains { $0.company?.uppercased() == company && !$0.isHidden
                && !($0.resolvedKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return ready ? index : nil
        }
        let remoteConfigured = providers.contains {
            isRemoteCandidate($0) && !($0.resolvedKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return automaticIndex(in: models, providers: providers, remoteConfigured: remoteConfigured,
            nativeAvailable: nativeAvailable, downloadedLocalModels: downloadedLocalModels,
            readyCoreAIModelIDs: readyCoreAIModelIDs)
    }

    private static func isRemoteCandidate(_ provider: APIKeys) -> Bool {
        let company = provider.company?.uppercased()
        return company != "LOCAL" && company != "APPLE" && company != HanlinCoreAIModelCatalogAdapter.company
            && !provider.isHidden
    }

    private static func automaticIndex(in models: [AllModels], providers: [APIKeys], remoteConfigured: Bool,
                                       nativeAvailable: Bool, downloadedLocalModels: Set<String>,
                                       readyCoreAIModelIDs: Set<UUID>) -> Int? {
        if remoteConfigured {
            return defaultModelIndex(in: models) { model in
                !HanlinCoreAIModelCatalogAdapter.isNative(model)
                    || (model.supportsTextGen && readyCoreAIModelIDs.contains(model.id))
            }
        }
        let localEnabled = providers.contains { $0.company?.uppercased() == "LOCAL" && !$0.isHidden }
        return models.indices.filter { index in
            let model = models[index]
            guard !model.isHidden, model.supportsTextGen else { return false }
            if HanlinCoreAIModelCatalogAdapter.isNative(model) {
                return readyCoreAIModelIDs.contains(model.id)
            }
            if HanlinAppleModelCatalogAdapter.isNative(model) { return nativeAvailable }
            return localEnabled && model.company?.uppercased() == "LOCAL"
                && downloadedLocalModels.contains(model.name ?? "")
        }.min {
            let lhs = models[$0].position ?? Int.max
            let rhs = models[$1].position ?? Int.max
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }
    }

    /// Task identity includes selection inputs, never plaintext or a resolved credential.
    struct WorkspaceInput: Equatable {
        private struct Model: Equatable {
            let row: PersistentIdentifier
            let id: UUID
            let company: String?
            let name: String?
            let position: Int?
            let hidden: Bool
            let text: Bool
            let coreResource: UUID?
        }

        private struct Provider: Equatable {
            let row: PersistentIdentifier
            let company: String?
            let handle: String?
            let presence: HanlinCredentialPresence
        }

        private let catalog: [Model]
        private let enabled: [Provider]
        let probe: HanlinCredentialProbe

        @MainActor
        init(models: [AllModels], providers: [APIKeys], context: ModelContext) {
            catalog = models.compactMap { model in
                guard model.modelContext === context, !model.isDeleted else { return nil }
                let core = HanlinCoreAIModelCatalogAdapter.isNative(model)
                    ? (try? HanlinCoreAIModelCatalogAdapter.resourceIdentity(for: model)) : nil
                return Model(row: model.persistentModelID, id: model.id, company: model.company, name: model.name,
                             position: model.position, hidden: model.isHidden, text: model.supportsTextGen,
                             coreResource: core)
            }
            let live = providers.filter { $0.modelContext === context && !$0.isDeleted && !$0.isHidden }
            let credentials = HanlinCredentialProbe(live.filter(HanlinDefaultChatPolicy.isRemoteCandidate), in: context)
            probe = credentials
            enabled = live.map { provider in
                let value = provider.key ?? ""
                return Provider(row: provider.persistentModelID, company: provider.company,
                                handle: HanlinKeychainCredentialStore.isReference(value) ? value : nil,
                                presence: HanlinCredentialPresence(value))
            }
        }
    }

    enum WorkspaceReadinessError: Error { case retry }

    /// Home only proposes a default. Conversation creation still validates the selected model from scratch.
    @MainActor
    static func workspaceDefault(in models: [AllModels], providers: [APIKeys], context: ModelContext,
                                 read: HanlinCredentialProbe.Read? = nil,
                                 downloaded: @Sendable (String) -> Bool = { getLocalModelPath(for: $0) != nil })
        async throws -> Int? {
        let interval = HanlinOpeningMetrics.begin("ChatModelReadiness")
        defer { interval.end() }
        guard models.allSatisfy({ $0.modelContext === context && !$0.isDeleted }) else { return nil }
        let input = WorkspaceInput(models: models, providers: providers, context: context)
        var local = Set<String>()
        var core: [(UUID, UUID)] = []
        for model in models where !model.isHidden {
            if model.company?.uppercased() == "LOCAL", let name = model.name {
                local.insert(name.components(separatedBy: "_agent_").first ?? name)
            } else if HanlinCoreAIModelCatalogAdapter.runtimeAvailable, HanlinCoreAIModelCatalogAdapter.isNative(model),
                      let resource = try? HanlinCoreAIModelCatalogAdapter.resourceIdentity(for: model) {
                core.append((model.id, resource))
            }
        }
        let presence = try await input.probe.resolve(read: read)
        let ready = try await workspaceResources(local: local, core: core, downloaded: downloaded)
        try Task.checkCancellation()
        guard models.allSatisfy({ $0.modelContext === context && !$0.isDeleted }) else { return nil }
        let live = providers.filter { $0.modelContext === context && !$0.isDeleted }
        let current = live.filter(isRemoteCandidate)
        let states = current.map { presence.presence(of: $0, in: context) }
        guard input == WorkspaceInput(models: models, providers: providers, context: context),
              !states.contains(.unavailable) else { throw WorkspaceReadinessError.retry }
        let configured = states.contains(.present)
        return automaticIndex(in: models, providers: live, remoteConfigured: configured,
            nativeAvailable: ready.native, downloadedLocalModels: ready.local, readyCoreAIModelIDs: ready.core)
    }

    @concurrent
    private static func workspaceResources(local: Set<String>, core: [(UUID, UUID)],
                                           downloaded: @Sendable (String) -> Bool) async throws
        -> (native: Bool, local: Set<String>, core: Set<UUID>) {
        var ready = Set<UUID>()
        for (model, resource) in core {
            try Task.checkCancellation()
            let url = HanlinCoreAIModelCatalogAdapter.resourceURL(resource)
            if (try? HanlinCoreAIProvider.resourcesDirectory(for: url)) != nil { ready.insert(model) }
        }
        let files = try local.filter { name in
            try Task.checkCancellation()
            return downloaded(name)
        }
        return (HanlinAppleModelCatalogAdapter.isAvailable, files, ready)
    }

    @MainActor
    static func creationModelIndex(in models: [AllModels], providers: [APIKeys],
                                   selectedModelID: UUID? = nil) -> Int? {
        let interval = HanlinOpeningMetrics.begin("ChatModelReadiness")
        defer { interval.end() }
        // An explicit model never falls back. Probing other local files and
        // recursively validating unrelated CoreAI exports cannot change its admission.
        let candidates = selectedModelID.map { id in models.filter { $0.id == id } } ?? models
        let downloaded = Set(candidates.compactMap { model -> String? in
            guard model.company?.uppercased() == "LOCAL", !model.isHidden,
                  let rawName = model.name else { return nil }
            let name = rawName.components(separatedBy: "_agent_").first ?? rawName
            guard getLocalModelPath(for: name) != nil else { return nil }
            return name
        })
        let readyCoreAIModelIDs: Set<UUID>
        if HanlinCoreAIModelCatalogAdapter.runtimeAvailable {
            // Reuse the original imported-resource checks before admitting a new conversation.
            readyCoreAIModelIDs = Set(candidates.compactMap { model -> UUID? in
                guard HanlinCoreAIModelCatalogAdapter.isNative(model), !model.isHidden,
                      (try? HanlinCoreAIModelCatalogAdapter.configuration(for: model)) != nil else { return nil }
                return model.id
            })
        } else {
            readyCoreAIModelIDs = []
        }
        return creationModelIndex(in: models, providers: providers,
            nativeAvailable: HanlinAppleModelCatalogAdapter.isAvailable, downloadedLocalModels: downloaded,
            readyCoreAIModelIDs: readyCoreAIModelIDs, selectedModelID: selectedModelID)
    }

    static let temperature = HanlinChatGenerationDefaults.temperature
    static let topP = HanlinChatGenerationDefaults.topP
    static let maxTokens = HanlinChatGenerationDefaults.maxTokens
    static let thinkingLength = HanlinChatGenerationDefaults.thinkingLength
}
