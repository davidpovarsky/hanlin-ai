import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Provider catalog provenance")
struct ProviderModelCatalogTests {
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

