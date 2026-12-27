import Foundation
import HanlinChatCore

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

    private static func ambiguousIDs(in models: [AllModels]) -> Set<UUID> {
        var seen = Set<UUID>(), duplicates = Set<UUID>()
        for model in models where !seen.insert(model.id).inserted { duplicates.insert(model.id) }
        return duplicates
    }

    private static func defaultModelIndex(in models: [AllModels],
                                          isEligible: (AllModels) -> Bool) -> Int? {
        // Keep the first original index on ties, including legacy nil positions.
        let ambiguous = ambiguousIDs(in: models)
        return models.indices.filter { index in
            let row = models[index]
            return !row.isHidden && !ambiguous.contains(row.id) && !HanlinAppleModelCatalogAdapter.isNative(row) && isEligible(row)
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
                  !models.dropFirst(index + 1).contains(where: { $0.id == selectedModelID }),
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
            $0.company?.uppercased() != "LOCAL" && $0.company?.uppercased() != "APPLE"
                && $0.company?.uppercased() != HanlinCoreAIModelCatalogAdapter.company
                && !$0.isHidden && !($0.resolvedKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if remoteConfigured {
            return defaultModelIndex(in: models) { model in
                !HanlinCoreAIModelCatalogAdapter.isNative(model)
                    || (model.supportsTextGen && readyCoreAIModelIDs.contains(model.id))
            }
        }
        let ambiguous = ambiguousIDs(in: models)
        let localEnabled = providers.contains { $0.company?.uppercased() == "LOCAL" && !$0.isHidden }
        return models.indices.filter { index in
            let model = models[index]
            guard !model.isHidden, !ambiguous.contains(model.id), model.supportsTextGen else { return false }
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
