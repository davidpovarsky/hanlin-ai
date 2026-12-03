import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Provider catalog provenance")
struct ProviderModelCatalogTests {
    @Test func conditionalPricingPreservesCatalogAndNeverClaimsFree() throws {
        let json = #"""
        {"data":[
          {"id":"tiered","pricing":{"prompt":"0","completion":"0","overrides":[{"min_prompt_tokens":100,"prompt":"0.01"}]},"supported_parameters":["tools"]},
          {"id":"flat","pricing":{"prompt":"0","completion":"0"}}
        ]}
        """#
        let models = try JSONDecoder().decode(OpenAIModelsResponse.self, from: Data(json.utf8)).data
        #expect(models.count == 2)
        let metadata = try models.map { entry in
            var model = entry
            model.catalogSource = "https://openrouter.ai/api/v1/models"
            return try #require(model.catalogMetadata)
        }
        #expect(metadata[0].pricingUSD["prompt"] == "0")
        #expect(metadata[0].supportedParameters == ["tools"])
        #expect(metadata[0].priceStatus == .unknown)
        #expect(metadata[0].rateDescription == nil)
        #expect(metadata[1].priceStatus == .free)
        let stored = try JSONEncoder().encode(metadata[0])
        #expect(try JSONDecoder().decode(ProviderModelCatalogMetadata.self, from: stored).priceStatus == .unknown)
    }

    @Test func freePaidUnknownAndMalformedPricesNeverUseTheModelName() {
        func entry(_ rates: [String: String]?) -> ProviderModelCatalogMetadata {
            .init(modelID: "nvidia/test:free", source: "https://openrouter.ai/api/v1/models",
                pricing: rates, architecture: nil, parameters: nil)
        }
        #expect(entry(["prompt": "0", "completion": "0"]).priceStatus == .free)
        #expect(entry(["prompt": "0.000001", "completion": "0.000002"]).priceStatus == .paid)
        #expect(entry(nil).priceStatus == .unknown)
        #expect(entry(["prompt": "-1", "completion": "0"]).priceStatus == .unknown)
        #expect(entry(["prompt": "0junk", "completion": "0"]).priceStatus == .unknown)
    }

    @Test func imageInputDoesNotClaimImageOutputAndExpiredDataIsNotFresh() {
        let metadata = ProviderModelCatalogMetadata(modelID: "vision", source: "https://openrouter.ai/api/v1/models",
            verifiedAt: Date(timeIntervalSinceNow: -90_000), pricing: ["prompt": "0", "completion": "0"],
            architecture: .init(input_modalities: ["text", "image"], output_modalities: ["text"]), parameters: ["tools"])
        #expect(!metadata.hasImageOutput)
        #expect(!metadata.isFresh)
    }
}

import HanlinHostContracts
import SwiftData

extension ProviderModelCatalogTests {
    @Test @MainActor
    func originalHostModelAdmissionRefusesAChangedDurableProvider() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true,
            groupContainer: .none, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AllModels.self, APIKeys.self,
                                           configurations: configuration)
        let context = container.mainContext
        let provider = APIKeys(name: "Fixture", company: "HOST_CATALOG_FIXTURE",
            key: "literal-test-only-credential", requestURL: "https://catalog.invalid/v1",
            isHidden: false, apiType: .openAI, from: .custom)
        let model = AllModels(name: "test-model", displayName: "Test model", position: 0,
                              company: "HOST_CATALOG_FIXTURE", supportsToolUse: true)
        context.insert(provider); context.insert(model); try context.save()
        let admission = try HanlinApplicationHostModelAdmission(context: context, id: model.id,
                                                                requireCurrentHost: {})
        try admission.requireCurrent()
        let original = try admission.configuration()
        #expect(original.baseModelID == "test-model")
        let externalWriter = ModelContext(container)
        externalWriter.autosaveEnabled = false
        let externalProvider = try #require(externalWriter.fetch(FetchDescriptor<APIKeys>()).first)
        externalProvider.requestURL = "https://changed.invalid/v1"
        try externalWriter.save()
        #expect(throws: HanlinHostError.staleContext) { try admission.requireCurrent() }
        // This is the real original SwiftData/provider-generation boundary.
        // No real credential, transport, process runtime or host document is supplied.
        withExtendedLifetime((container, externalWriter, context)) {}
    }

    @Test @MainActor
    func originalHostModelAdmissionNeverRelabelsRevokedHostOrChangedModel() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true,
            groupContainer: .none, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AllModels.self, APIKeys.self,
                                           configurations: configuration)
        let context = container.mainContext
        let provider = APIKeys(name: "Fixture", company: "HOST_SCOPE_FIXTURE",
            key: "literal-test-only-credential", requestURL: "https://scope.invalid/v1",
            isHidden: false, apiType: .openAI, from: .custom)
        let model = AllModels(name: "stable-model", displayName: "Stable model", position: 0,
                              company: "HOST_SCOPE_FIXTURE")
        context.insert(provider); context.insert(model); try context.save()
        @MainActor final class HostLease {
            var isCurrent = true
            func requireCurrent() throws {
                guard isCurrent else { throw HanlinHostError.staleContext }
            }
        }
        let lease = HostLease()
        let admission = try HanlinApplicationHostModelAdmission(context: context, id: model.id,
            requireCurrentHost: { try lease.requireCurrent() })
        try admission.requireCurrent()
        lease.isCurrent = false
        #expect(throws: HanlinHostError.staleContext) { try admission.requireCurrent() }
        let next = try HanlinApplicationHostModelAdmission(context: context, id: model.id,
                                                           requireCurrentHost: {})
        model.name = "different-wire-model"
        try context.save()
        #expect(throws: HanlinHostError.staleContext) { try next.requireCurrent() }
        withExtendedLifetime((container, context)) {}
    }
}


import HanlinChatCore

extension ProviderModelCatalogTests {
    @Test @MainActor
    func originalAgentPresetKeepsWireProviderAndRefusesChangedPersonality() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true,
            groupContainer: .none, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AllModels.self, APIKeys.self, configurations: configuration)
        let context = container.mainContext
        let provider = APIKeys(name: "Original provider", company: "PRESET_FIXTURE",
            key: "literal-test-only-credential", requestURL: "https://preset.invalid/v1",
            isHidden: false, apiType: .openAI, from: .custom)
        let model = AllModels(name: "original-wire-model_agent_123", displayName: "Original preset",
            identity: "agent", position: 0, company: "PRESET_FIXTURE", supportsToolUse: true,
            characterDesign: "  Answer with the supplied original sources.  ")
        context.insert(provider); context.insert(model); try context.save()
        let admission = try HanlinApplicationHostModelAdmission(context: context, id: model.id, requireCurrentHost: {})
        let settings = try admission.configuration()
        #expect(settings.modelID == "original-wire-model_agent_123")
        #expect(settings.baseModelID == "original-wire-model" && settings.supportsToolUse)
        #expect(settings.endpoint.absoluteString == "https://preset.invalid/v1")
        #expect(HanlinAISDKProviderFactory.descriptor(for: settings).kind == .openAICompatible)
        let expected = """
        # Personality
        You are [Original preset].
        Your configuration is:
        Answer with the supplied original sources.
        Please remember this configuration and always follow it when replying.
        """
        #expect(try admission.personalityPrompt(language: "en") == expected)
        #expect(try admission.personalityPrompt(language: "he") == expected)
        let writer = ModelContext(container)
        writer.autosaveEnabled = false
        let external = try #require(writer.fetch(FetchDescriptor<AllModels>()).first)
        external.characterDesign = "A different preset instruction"
        try writer.save()
        #expect(throws: HanlinHostError.staleContext) { try admission.requireCurrent() }
        withExtendedLifetime((container, context, writer)) {}
    }

    @Test @MainActor
    func originalLocalOutputProjectionKeepsReasoningPrefixAndStopRules() {
        var reasoning = HanlinLocalOutputProjection(supportsReasoning: true)
        var text = "", thought = ""
        let consumedReasoning = reasoning.consume("<think>reason", onText: { text += $0 }, onReasoning: { thought += $0 })
        #expect(consumedReasoning)
        let consumedAnswer = reasoning.consume("</think>Answer", onText: { text += $0 }, onReasoning: { thought += $0 })
        #expect(consumedAnswer)
        #expect(text == "Answer" && thought == "<think>reason</think>Answer")
        var plain = HanlinLocalOutputProjection(supportsReasoning: false)
        var projected = ""
        for chunk in ["<prefix", "/>", "שלום", " world"] {
            let consumedChunk = plain.consume(chunk, onText: { projected += $0 }, onReasoning: { _ in Issue.record("Unexpected reasoning") })
            #expect(consumedChunk)
        }
        #expect(projected == "שלום world")
        let keepGoing = plain.consume("im_end", onText: { projected += $0 }, onReasoning: { _ in })
        #expect(!keepGoing)
        #expect(plain.accumulatedOutput == "<prefix/>שלום worldim_end")
    }

    @Test @MainActor
    func localFileGenerationChangeDoesNotMasqueradeAsOriginalModel() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-local-identity-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = root.appendingPathComponent("controlled-identity.gguf")
        try Data("not-a-real-model; file identity fixture".utf8).write(to: model)
        let original = try HanlinLocalModelFileIdentity(url: model)
        #expect(try HanlinLocalModelFileIdentity(url: model) == original)
        try Data("a different file generation".utf8).write(to: model, options: .atomic)
        #expect(try HanlinLocalModelFileIdentity(url: model) != original)
        let link = root.appendingPathComponent("link.gguf")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: model)
        #expect(throws: HanlinHostError.staleContext) { _ = try HanlinLocalModelFileIdentity(url: link) }
        // No driver/native model has been initialized by this metadata check.
    }
}
