import Foundation
import Testing
@testable import AI_Hanlin

@Suite("CoreAI conversation creation policy")
@MainActor
struct HanlinCoreAICreationPolicyTests {
    @Test("Ready CoreAI creates a conversation without any provider row")
    func readyCoreAICanCreateWithoutProviderRows() {
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 0, company: "OPENAI")
        let core = coreAI(position: 4)
        let models = [cloud, core]
        let originalIDs = models.map(\.id)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: []) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [core.id]) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [core.id], selectedModelID: core.id) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: core.id) == nil)
        #expect(models.map(\.id) == originalIDs)
    }

    @Test("A CoreAI provider key cannot activate remote defaults or replace imported-model readiness")
    func coreAIProviderKeysNeverReplaceReadiness() {
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 0, company: "OPENAI")
        let core = coreAI(position: 1)
        core.company = "coreai"
        let models = [cloud, core]
        let provider = APIKeys(company: "coreai", key: "unit-test-noncredential",
            isHidden: false, from: .custom)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: []) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [core.id]) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: core.id) == nil)
    }

    @Test("Hidden and non-generation CoreAI rows stay ineligible even when their IDs are ready")
    func hiddenAndNonGenerationCoreAIRowsRemainIneligible() {
        let hidden = coreAI(position: 0)
        hidden.isHidden = true
        let nonGeneration = coreAI(position: 1)
        nonGeneration.supportsTextGen = false
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 2, company: "CREATION_TEST")
        let models = [hidden, nonGeneration, cloud]
        let ready: Set<UUID> = [hidden.id, nonGeneration.id]
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [], readyCoreAIModelIDs: ready) == nil)
        for row in [hidden, nonGeneration] {
            #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
                nativeAvailable: false, downloadedLocalModels: [],
                readyCoreAIModelIDs: ready, selectedModelID: row.id) == nil)
        }
        let provider = remoteProvider()
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [], readyCoreAIModelIDs: ready) == 2)
    }

    @Test("An explicit CoreAI agent requires readiness for its own catalog UUID")
    func explicitCoreAIAgentUsesItsCatalogRowReadiness() {
        let base = coreAI(position: 0)
        let agent = coreAI(position: 1, identity: "agent",
            name: (base.name ?? "") + "_agent_" + UUID().uuidString)
        let models = [base, agent]
        let originalIDs = models.map(\.id)
        #expect(base.id != agent.id)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [base.id], selectedModelID: agent.id) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [agent.id], selectedModelID: agent.id) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [agent.id], selectedModelID: base.id) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [base.id, agent.id], selectedModelID: UUID()) == nil)
        #expect(models.map(\.id) == originalIDs)
    }

    @Test("Remote defaults skip unready CoreAI without renumbering or changing catalog ordering")
    func remoteDefaultsPreserveOrderingAndOriginalIndices() {
        let firstCore = coreAI(position: 0)
        let cloudZ = AllModels(name: "z-cloud", displayName: "Z", position: 3, company: "CREATION_TEST")
        let laterCore = coreAI(position: 4)
        let cloudA = AllModels(name: "a-cloud", displayName: "A", position: 3, company: "CREATION_TEST")
        let models = [firstCore, cloudZ, laterCore, cloudA]
        let originalIDs = models.map(\.id)
        let originalPositions = models.map(\.position)
        let provider = remoteProvider()
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: []) == 3)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [laterCore.id]) == 3)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [],
            readyCoreAIModelIDs: [firstCore.id, laterCore.id]) == 0)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [firstCore], providers: [provider],
            nativeAvailable: false, downloadedLocalModels: []) == nil)
        #expect(models.map(\.id) == originalIDs)
        #expect(models.map(\.position) == originalPositions)
    }

    @Test("CoreAI shares the original local fallback position and index tie-break")
    func fallbackOrdersReadyCoreAIWithOriginalLocalProviders() {
        let missing = coreAI(position: 0)
        let native = AllModels(id: HanlinAppleModelCatalogAdapter.catalogID,
            name: "apple-system-on-device", displayName: "Apple", position: 4, company: "APPLE")
        let core = coreAI(position: 4)
        let local = AllModels(name: "installed", displayName: "Local", position: 4, company: "LOCAL")
        let models = [missing, native, core, local]
        let localProvider = APIKeys(company: "LOCAL", key: "LOCAL", requestURL: "LOCAL", isHidden: false)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [localProvider],
            nativeAvailable: false, downloadedLocalModels: ["installed"],
            readyCoreAIModelIDs: [core.id]) == 2)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [localProvider],
            nativeAvailable: true, downloadedLocalModels: ["installed"],
            readyCoreAIModelIDs: [core.id]) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [localProvider],
            nativeAvailable: false, downloadedLocalModels: ["installed"]) == 3)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: ["installed"]) == nil)
    }

    @Test("The remote-default branch preserves existing non-CoreAI eligibility")
    func nonCoreAIRemoteDefaultsKeepExistingEligibility() {
        let native = AllModels(id: HanlinAppleModelCatalogAdapter.catalogID,
            name: "apple-system-on-device", displayName: "Apple", position: 0, company: "APPLE")
        let local = AllModels(name: "not-downloaded", displayName: "Local", position: 5, company: "LOCAL")
        let remote = AllModels(name: "legacy-default", displayName: "Remote", position: 3,
            company: "CREATION_TEST", supportsTextGen: false)
        let models = [native, local, remote]
        let provider = remoteProvider()
        #expect(HanlinDefaultChatPolicy.defaultModelIndex(in: models) == 2)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: true, downloadedLocalModels: []) == 2)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [native, local], providers: [provider],
            nativeAvailable: true, downloadedLocalModels: []) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: true, downloadedLocalModels: [], selectedModelID: remote.id) == nil)
    }

    @Test("The original adapter rejects a catalog row without imported resources")
    func originalAdapterRejectsCatalogRowsWithoutImportedResources() throws {
        let core = coreAI(position: 0)
        try #require(!FileManager.default.fileExists(
            atPath: HanlinCoreAIModelCatalogAdapter.resourceURL(core.id).path))
        #expect((try? HanlinCoreAIModelCatalogAdapter.configuration(for: core)) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [core], providers: []) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [core], providers: [],
            selectedModelID: core.id) == nil)
    }

    private func coreAI(position: Int?, identity: String = "model", name: String? = nil) -> AllModels {
        let id = UUID()
        return AllModels(id: id, name: name ?? "coreai-" + id.uuidString.lowercased(),
            displayName: "CoreAI", identity: identity, position: position, company: "COREAI",
            systemProvision: false)
    }

    private func remoteProvider() -> APIKeys {
        APIKeys(company: "CREATION_TEST", key: "unit-test-noncredential", isHidden: false, from: .custom)
    }
}
