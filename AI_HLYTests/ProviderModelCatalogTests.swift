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
    func applicationModelSnapshotCarriesTheOriginalPriceTier() throws {
        let model = AllModels(name: "test-model", displayName: "Test model", position: 0,
                              company: "OPENROUTER", price: 1)
        let source = "https://openrouter.ai/api/v1/models"
        let rates = ["prompt": "0.000001", "completion": "0.000002"]

        func storeQuote(verifiedAt: Date) throws {
            let metadata = ProviderModelCatalogMetadata(modelID: "test-model", source: source,
                verifiedAt: verifiedAt, pricing: rates, architecture: nil, parameters: nil)
            model.catalogMetadataJSON = String(decoding: try JSONEncoder().encode(metadata), as: UTF8.self)
        }

        try storeQuote(verifiedAt: .now)
        #expect(HanlinApplicationModel(model).catalogPriceTier == 4)
        try storeQuote(verifiedAt: .now.addingTimeInterval(-90_000))
        #expect(HanlinApplicationModel(model).catalogPriceTier == -1)
        model.company = "CUSTOM_FIXTURE"
        #expect(HanlinApplicationModel(model).catalogPriceTier == 1)
    }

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
        #expect(text == "Answer" && thought == "<think>reason</think>")
        var plain = HanlinLocalOutputProjection(supportsReasoning: false)
        var projected = ""
        for chunk in ["<prefix", "/>", "שלום", " world"] {
            let consumedChunk = plain.consume(chunk, onText: { projected += $0 }, onReasoning: { _ in Issue.record("Unexpected reasoning") })
            #expect(consumedChunk)
        }
        #expect(projected == "שלום world")
        let keepGoing = plain.consume("im_end", onText: { projected += $0 }, onReasoning: { _ in })
        #expect(!keepGoing)
        #expect(projected == "שלום world")
        #expect(plain.accumulatedOutput == "<prefix/>שלום worldim_end")
    }

    @Test @MainActor
    func localOutputPreservesAnswerAcrossPrefixChunkBoundaries() {
        for marker in ["im_end", "im_start"] {
            var stopped = HanlinLocalOutputProjection(supportsReasoning: false)
            var output = ""
            let started = stopped.consume("<|im_", onText: { output += $0 }, onReasoning: { _ in })
            let continued = stopped.consume(String(marker.dropFirst(3)), onText: { output += $0 }, onReasoning: { _ in })
            #expect(started)
            #expect(!continued)
            #expect(output.isEmpty)
            #expect(stopped.finish() == nil)
        }

        for marker in ["im_end", "im_start", "<|im_end|>", "<|im_start|>"] {
            let input = "<think>reason</think>שלום world" + marker + "discard"
            for split in 0...input.count {
                var projection = HanlinLocalOutputProjection(supportsReasoning: true)
                var output = "", thought = ""
                var more = true
                for chunk in [String(input.prefix(split)), String(input.dropFirst(split))] where more {
                    more = projection.consume(chunk, onText: { output += $0 }, onReasoning: { thought += $0 })
                }
                output += projection.finish(onReasoning: { thought += $0 }) ?? ""
                #expect(!more)
                #expect(output == "שלום world")
                #expect(thought == "<think>reason</think>")
            }
        }

        for (input, expected) in [
            ("literal <|im_en", "literal <|im_en"),
            ("literal im_stuff", "literal im_stuff"),
            ("<prefix/>שלום world", "שלום world"),
            ("<prefix/>  answer", "  answer"),
            ("1 < 2", "1 < 2"),
            ("<b>שלום</b>", "<b>שלום</b>"),
            ("<3", "<3"),
            ("<prefix/>", "")
        ] {
            for split in 0...input.count {
                var projection = HanlinLocalOutputProjection(supportsReasoning: false)
                var output = ""
                for chunk in [String(input.prefix(split)), String(input.dropFirst(split))] {
                    let more = projection.consume(chunk, onText: { output += $0 },
                                                  onReasoning: { _ in Issue.record("Unexpected reasoning") })
                    #expect(more)
                }
                output += projection.finish() ?? ""
                #expect(output == expected)
                #expect(projection.finish() == nil)
                #expect(projection.accumulatedOutput == input)
            }
        }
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


extension ProviderModelCatalogTests {
    private static func provenanceFixture(
        source: String = "https://openrouter.ai/api/v1/models?output_modalities=all",
        verifiedAt: Date = .now
    ) -> ProviderModelCatalogMetadata {
        .init(modelID: "vendor/model:free", canonicalSlug: "vendor/canonical-slug",
              source: source, verifiedAt: verifiedAt,
              pricing: ["prompt": "0", "completion": "0"],
              architecture: .init(input_modalities: ["text", "image"],
                                  output_modalities: ["text", "image"]),
              parameters: ["tools"])
    }

    @MainActor
    private static func provenanceModel() -> AllModels {
        AllModels(name: "vendor/model:free", displayName: "Original catalog fixture",
                  position: 19, company: "OPENROUTER", price: 0,
                  supportsImageGen: true, systemProvision: false)
    }

    private static func storedProvenance(_ metadata: ProviderModelCatalogMetadata) throws -> String {
        String(decoding: try JSONEncoder().encode(metadata), as: UTF8.self)
    }

    @Test(arguments: ["different-model", "different-provider", "nil-model", "nil-provider",
                      "canonical-slug", "different-duplicate-suffix"])
    @MainActor
    func originalCatalogReadRejectsChangedWireIdentity(_ scenario: String) throws {
        let model = Self.provenanceModel()
        let raw = try Self.storedProvenance(Self.provenanceFixture())
        model.catalogMetadataJSON = raw
        try #require(model.catalogMetadata != nil)
        switch scenario {
        case "different-model": model.name = "vendor/a-different-model:free"
        case "different-provider": model.company = "A_DIFFERENT_PROVIDER"
        case "nil-model": model.name = nil
        case "nil-provider": model.company = nil
        case "canonical-slug": model.name = "vendor/canonical-slug"
        case "different-duplicate-suffix": model.name = "vendor/model:free_repeat_OTHER"
        default: Issue.record("Unknown identity fixture")
        }
        #expect(model.catalogMetadata == nil)
        #expect(model.catalogMetadataJSON == raw)
        if model.company == "OPENROUTER" {
            #expect(model.catalogPriceTier == -1)
            #expect(!model.hasVerifiedImageOutput)
        }
    }

    @Test(arguments: ["future-schema", "older-schema", "foreign-provider", "lowercase-payload-provider",
                      "empty-model", "http-source", "foreign-source", "lookalike-host",
                      "wrong-path", "userinfo-source", "fragment-source", "wrong-port"])
    @MainActor
    func originalCatalogReadRejectsUntrustedPersistedProvenance(_ scenario: String) throws {
        let model = Self.provenanceModel()
        let encoded = try JSONEncoder().encode(Self.provenanceFixture())
        let decoded = try JSONSerialization.jsonObject(with: encoded)
        var document = try #require(decoded as? [String: Any])
        switch scenario {
        case "future-schema": document["schemaVersion"] = 2
        case "older-schema": document["schemaVersion"] = 0
        case "foreign-provider": document["provider"] = "OTHER"
        case "lowercase-payload-provider": document["provider"] = "openrouter"
        case "empty-model": document["modelID"] = ""
        case "http-source": document["source"] = "http://openrouter.ai/api/v1/models"
        case "foreign-source": document["source"] = "https://catalog.invalid/api/v1/models"
        case "lookalike-host": document["source"] = "https://openrouter.ai.invalid/api/v1/models"
        case "wrong-path": document["source"] = "https://openrouter.ai/api/v1/chat/completions"
        case "userinfo-source": document["source"] = "https://not-a-credential@openrouter.ai/api/v1/models"
        case "fragment-source": document["source"] = "https://openrouter.ai/api/v1/models#not-a-catalog-response"
        case "wrong-port": document["source"] = "https://openrouter.ai:8443/api/v1/models"
        default: Issue.record("Unknown persisted provenance fixture")
        }
        let raw = String(decoding: try JSONSerialization.data(withJSONObject: document), as: UTF8.self)
        // The actual Codable payload remains readable; the original row must
        // reject its provenance before a price/image presentation trusts it.
        _ = try JSONDecoder().decode(ProviderModelCatalogMetadata.self, from: Data(raw.utf8))
        model.catalogMetadataJSON = raw
        #expect(model.catalogMetadata == nil)
        #expect(model.catalogPriceTier == -1)
        #expect(!model.hasVerifiedImageOutput)
        #expect(model.catalogMetadataJSON == raw && model.price == 0 && model.supportsImageGen)
    }

    @Test(arguments: [
        "https://openrouter.ai/api/v1/models",
        "https://openrouter.ai/api/v1/models?output_modalities=all",
        "https://openrouter.ai:443/api/v1/models?output_modalities=all"
    ])
    @MainActor
    func originalCatalogReadKeepsAuthoritativeEndpointForms(_ source: String) throws {
        let model = Self.provenanceModel()
        model.catalogMetadataJSON = try Self.storedProvenance(Self.provenanceFixture(source: source))
        let original = try #require(model.catalogMetadata)
        #expect(original.source == source && original.modelID == "vendor/model:free")
        #expect(model.catalogPriceTier == 0 && model.hasVerifiedImageOutput)
    }

    @Test(arguments: ["direct", "legacy-duplicate", "lowercase-row-provider", "lowercase-legacy-duplicate"])
    @MainActor
    func originalCatalogReadKeepsOnlyTheExistingDuplicateNameRule(_ scenario: String) throws {
        let model = Self.provenanceModel()
        switch scenario {
        case "legacy-duplicate": model.name = "vendor/model:free_repeat_OPENROUTER"
        case "lowercase-row-provider": model.company = "openrouter"
        case "lowercase-legacy-duplicate":
            model.company = "openrouter"
            model.name = "vendor/model:free_repeat_openrouter"
        case "direct": break
        default: Issue.record("Unknown original duplicate fixture")
        }
        model.catalogMetadataJSON = try Self.storedProvenance(Self.provenanceFixture())
        try #require(model.catalogMetadata != nil)
        #expect(model.catalogPriceTier == 0 && model.hasVerifiedImageOutput)
        #expect(model.position == 19 && model.displayName == "Original catalog fixture")
    }

    @Test(arguments: ["current", "last-fresh-second", "exact-expiry", "expired", "future", "distant-future"])
    func originalCatalogFreshnessHasFiniteNonfutureBounds(_ scenario: String) throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let ages: [String: (TimeInterval, Bool)] = [
            "current": (0, true), "last-fresh-second": (86_399, true),
            "exact-expiry": (86_400, false), "expired": (90_000, false),
            "future": (-1, false), "distant-future": (-90_000, false)
        ]
        let fixture = try #require(ages[scenario])
        let metadata = Self.provenanceFixture(verifiedAt: now.addingTimeInterval(-fixture.0))
        #expect(metadata.isFresh(at: now) == fixture.1)
    }

    @Test(arguments: [3_600.0, -90_000.0])
    @MainActor
    func originalCatalogPresentationRejectsFutureAndExpiredVerification(_ offset: TimeInterval) throws {
        let model = Self.provenanceModel()
        model.catalogMetadataJSON = try Self.storedProvenance(
            Self.provenanceFixture(verifiedAt: Date(timeIntervalSinceNow: offset)))
        try #require(model.catalogMetadata != nil)
        #expect(model.catalogPriceTier == -1)
        #expect(!model.hasVerifiedImageOutput)
        #expect(model.price == 0 && model.supportsImageGen)
    }

    @Test
    func originalCatalogFreshnessRejectsNonfiniteClockValues() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!Self.provenanceFixture(verifiedAt: Date(timeIntervalSince1970: .infinity)).isFresh(at: now))
        #expect(!Self.provenanceFixture(verifiedAt: Date(timeIntervalSince1970: -.infinity)).isFresh(at: now))
        #expect(!Self.provenanceFixture(verifiedAt: Date(timeIntervalSince1970: .nan)).isFresh(at: now))
        #expect(!Self.provenanceFixture(verifiedAt: now).isFresh(at: Date(timeIntervalSince1970: .infinity)))
    }

    @Test @MainActor
    func originalSavedCatalogRowStopsLendingBadgesAfterItsWireModelChanges() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true,
            groupContainer: .none, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AllModels.self, APIKeys.self, configurations: configuration)
        let context = container.mainContext
        context.autosaveEnabled = false
        let model = Self.provenanceModel()
        context.insert(model)
        ModelRefreshService.applyCatalogMetadata(Self.provenanceFixture(), to: model)
        try context.save()
        try #require(model.catalogPriceTier == 0 && model.hasVerifiedImageOutput)
        let originalID = model.id
        let originalRaw = try #require(model.catalogMetadataJSON)
        let originalPriceDescription = try #require(model.catalogPriceDescription)
        model.name = "vendor/another-model:free"
        try context.save()

        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        let rows = try reader.fetch(FetchDescriptor<AllModels>())
        try #require(rows.count == 1)
        let restored = try #require(rows.first)
        #expect(restored.id == originalID && restored.name == "vendor/another-model:free")
        #expect(restored.catalogMetadataJSON == originalRaw)
        #expect(restored.catalogMetadata == nil && restored.catalogPriceTier == -1)
        #expect(!restored.hasVerifiedImageOutput)
        #expect(restored.catalogPriceDescription != originalPriceDescription)
        #expect(restored.position == 19 && !restored.systemProvision)
        #expect(restored.price == 0 && restored.supportsImageGen)
        withExtendedLifetime((container, context, reader)) {}
    }

    @Test @MainActor
    func originalNoncatalogModelKeepsItsManualPresentation() {
        let model = AllModels(name: "manual-model", displayName: "Custom",
                              position: 7, company: "CUSTOM", price: 3,
                              supportsImageGen: true, systemProvision: false)
        model.catalogMetadataJSON = "{}"
        #expect(model.catalogMetadata == nil)
        #expect(model.catalogPriceTier == 3 && model.hasVerifiedImageOutput)
        #expect(model.catalogPriceDescription == nil)
        #expect(model.name == "manual-model" && model.position == 7)
    }
}

@Suite("OpenRouter text-token estimates")
struct OpenRouterTextTokenQuoteTests {
    private func quote(_ rates: [String: String], model: String = "vendor/model",
                       age: TimeInterval = 0, media: Bool = false, conditional: Bool = false,
                       endpoint: String = "https://openrouter.ai/api/v1/chat/completions") -> OpenRouterTextTokenQuote? {
        let metadata = ProviderModelCatalogMetadata(modelID: "vendor/model", source: "https://openrouter.ai/api/v1/models",
            verifiedAt: Date(timeIntervalSinceNow: -age), pricing: rates,
            architecture: .init(input_modalities: ["text", "image"], output_modalities: ["text"]),
            parameters: nil, hasUnresolvedPricing: conditional)
        let messages = [["content": [["type": media ? "image_url" : "text", "text": "fixture"]]]]
        let body: [String: Any] = ["model": model, "messages": messages]
        return OpenRouterTextTokenQuote(metadata, endpoint: URL(string: endpoint), request: body)
    }

    @Test func decimalPerTokenIncludesOutputOnceAndDiscountsOnlyCacheHits() throws {
        let item = try #require(quote(["prompt": "4e-7", "completion": "1.6e-6", "input_cache_read": "1e-7"]))
        #expect(item.estimateUSD(input: 1000, output: 100, read: 600, written: nil, total: 1100) == Decimal(string: "0.00038"))
        #expect(item.estimateUSD(input: 1000, output: 100, read: nil, written: nil, total: 1100) == nil)
    }

    @Test func separateWriteTariffAndAmbiguousDuration() throws {
        var rates = ["prompt": "3e-6", "completion": "15e-6", "input_cache_read": "3e-7", "input_cache_write": "3.75e-6"]
        let item = try #require(quote(rates))
        #expect(item.estimateUSD(input: 1000, output: 100, read: 600, written: 300, total: 1100) == Decimal(string: "0.003105"))
        #expect(item.estimateUSD(input: 1000, output: 100, read: 600, written: nil, total: 1100) == nil)
        rates["input_cache_write_1h"] = "6e-6"
        let ambiguous = try #require(quote(rates))
        #expect(ambiguous.estimateUSD(input: 1000, output: 100, read: 600, written: 300, total: 1100) == nil)
    }

    @Test func zeroIsDistinctFromInvalidOrIncompleteUsage() throws {
        let item = try #require(quote(["prompt": "0", "completion": "0"]))
        #expect(item.estimateUSD(input: 0, output: 0, read: 0, written: 0, total: 0) == 0)
        #expect(item.estimateUSD(input: nil, output: 0, read: 0, written: 0, total: 0) == nil)
        #expect(item.estimateUSD(input: 1, output: 0, read: 1, written: 0, total: 1) == nil)
        #expect(item.estimateUSD(input: 1, output: 0, read: 0, written: 0, total: 2) == nil)
        #expect(item.estimateUSD(input: 1, output: 0, read: -1, written: 0, total: 1) == nil)
        #expect(item.estimateUSD(input: Int.max, output: 1, read: 0, written: 0, total: 0) == nil)
    }

    @Test func noQuoteForUnknownStaleConditionalOrMediaRequest() {
        let rates = ["prompt": "0", "completion": "0"]
        #expect(quote([:]) == nil)
        #expect(quote(rates, model: "other/model") == nil)
        #expect(quote(rates, age: 86400) == nil)
        #expect(quote(rates, media: true) == nil)
        #expect(quote(rates, conditional: true) == nil)
        #expect(quote(rates, endpoint: "https://other.invalid/api/v1/chat/completions") == nil)
    }
}
