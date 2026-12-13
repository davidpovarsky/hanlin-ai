import Foundation
import SwiftData
import Synchronization
import Testing
@testable import AI_Hanlin

@Suite("Catalog response provenance")
@MainActor
struct ProviderModelCatalogResponseProvenanceTests {
    private static let modelID = "vendor/catalog-response:free"
    private static let canonicalSource = "https://openrouter.ai/api/v1/models?output_modalities=all"

    @Test(arguments: ["canonical-string", "object", "null"])
    func providerJSONCannotAttachCatalogProvenance(_ wireClaim: String) throws {
        var document = Self.modelDocument()
        switch wireClaim {
        case "canonical-string": document["catalogSource"] = Self.canonicalSource
        case "object": document["catalogSource"] = ["source": Self.canonicalSource]
        case "null": document["catalogSource"] = NSNull()
        default: throw URLError(.unknown)
        }
        let data = try JSONSerialization.data(withJSONObject: document)
        let entry = try JSONDecoder().decode(APIModelResponse.self, from: data)
        Self.expectOriginalFields(entry)
        #expect(entry.catalogSource == nil)
        #expect(entry.catalogMetadata == nil)
    }

    @Test(arguments: ["custom-endpoint", "plain-http", "wrong-catalog-path",
                      "foreign-response", "noncatalog-response", "other-provider"])
    func originalDiscoveryCannotTurnWireClaimsIntoCatalogAuthority(_ scenario: String) async throws {
        var endpoint = "https://openrouter.ai/api/v1/chat/completions"
        var responseSource = Self.canonicalSource
        var company = "OPENROUTER"
        switch scenario {
        case "custom-endpoint":
            endpoint = "https://custom-catalog.invalid/v1/chat/completions"
            responseSource = "https://custom-catalog.invalid/v1/models"
        case "plain-http":
            endpoint = "http://openrouter.ai/api/v1/chat/completions"
            responseSource = "http://openrouter.ai/api/v1/models"
        case "wrong-catalog-path":
            endpoint = "https://openrouter.ai/other/v1/chat/completions"
            responseSource = "https://openrouter.ai/other/v1/models"
        case "foreign-response":
            responseSource = "https://other-catalog.invalid/v1/models"
        case "noncatalog-response":
            responseSource = "https://openrouter.ai/api/v1/chat/completions"
        case "other-provider":
            company = "OTHER"
        default: throw URLError(.unknown)
        }

        let fixture = try await Self.discover(endpoint: endpoint, company: company,
                                              responseSource: responseSource)
        let entry = try #require(fixture.models.first)
        #expect(fixture.models.count == 1)
        Self.expectOriginalFields(entry)
        #expect(entry.catalogSource == nil)
        #expect(entry.catalogMetadata == nil)
        #expect(fixture.requests.count == 1)
        #expect(fixture.requests.first?.method == "GET")
        #expect(fixture.requests.first?.authorization == "Bearer synthetic-catalog-credential")
        #expect(fixture.requests.first?.url?.host == URL(string: endpoint)?.host)
        #expect(fixture.provider.key == "synthetic-stored-credential")
        #expect(fixture.provider.requestURL == endpoint)

        // This is the original add-model path used by ModelManagementView.
        // Untrusted discovery still supplies the legitimate model ID, but no
        // price or capabilities may arrive through its claimed catalog source.
        let container = try Self.container()
        let context = container.mainContext
        context.autosaveEnabled = false
        let added = try ModelRefreshService.addModelToDatabase(
            modelId: entry.id, displayName: "Imported original model",
            company: company, context: context, catalogMetadata: entry.catalogMetadata)
        #expect(added.price == -1 && added.catalogMetadataJSON == nil)
        #expect(added.supportsTextGen)
        #expect(!added.supportsMultimodal && !added.supportsImageGen)
        #expect(!added.supportsVoiceGen && !added.supportsToolUse)
        #expect(!added.supportsReasoning && !added.supportReasoningChange)
        let reopenedContext = ModelContext(container)
        let reopenedRows = try reopenedContext.fetch(FetchDescriptor<AllModels>())
        let reopened = try #require(reopenedRows.first)
        #expect(reopened.id == added.id && reopened.name == Self.modelID + "_repeat_" + company)
        #expect(reopened.catalogMetadataJSON == nil && reopened.price == -1)
    }

    @Test(arguments: [
        "https://openrouter.ai/api/v1/models?output_modalities=all",
        "https://openrouter.ai:443/api/v1/models"
    ])
    func originalCanonicalDiscoveryUsesTheActualResponseAndKeepsStoredIdentity(_ responseSource: String) async throws {
        let fixture = try await Self.discover(
            endpoint: "https://openrouter.ai/api/v1/chat/completions",
            company: "OPENROUTER", responseSource: responseSource,
            wireSource: "https://untrusted-wire-claim.invalid/models")
        let entry = try #require(fixture.models.first)
        Self.expectOriginalFields(entry)
        let metadata = try #require(entry.catalogMetadata)
        #expect(metadata.source == responseSource)
        #expect(entry.catalogSource == responseSource)
        #expect(metadata.modelID == Self.modelID && metadata.canonicalSlug == "vendor/canonical")
        #expect(metadata.isFresh && metadata.priceStatus == .free && metadata.hasImageOutput)
        #expect(fixture.requests.count == 1)
        #expect(fixture.requests.first?.url?.absoluteString == Self.canonicalSource)

        let container = try Self.container()
        let context = container.mainContext
        context.autosaveEnabled = false
        let row = Self.originalRow()
        context.insert(row)
        try context.save()
        let originalID = row.id
        let originalPersistentID = row.persistentModelID
        ModelRefreshService.applyCatalogMetadata(metadata, to: row)
        try context.save()
        #expect(row.id == originalID && row.persistentModelID == originalPersistentID)
        #expect(row.displayName == "Existing original row" && row.position == 23)
        #expect(row.name == Self.modelID && row.company == "OPENROUTER")
        #expect(row.isHidden && row.supportsSearch && !row.systemProvision)
        #expect(row.price == 0 && row.catalogPriceTier == 0)
        #expect(row.supportsTextGen && row.supportsMultimodal && row.supportsImageGen)
        #expect(row.supportsVoiceGen && row.supportsToolUse)
        #expect(row.supportsReasoning && row.supportReasoningChange)

        let savedContext = ModelContext(container)
        let savedRows = try savedContext.fetch(FetchDescriptor<AllModels>())
        let saved = try #require(savedRows.first)
        #expect(saved.id == originalID && saved.catalogMetadata?.source == responseSource)
        #expect(saved.hasVerifiedImageOutput && saved.catalogPriceTier == 0)

        let added = try ModelRefreshService.addModelToDatabase(
            modelId: entry.id, displayName: "New original row", company: "OPENROUTER",
            context: context, catalogMetadata: metadata)
        #expect(added.id != originalID)
        #expect(added.name == Self.modelID + "_repeat_OPENROUTER")
        #expect(added.catalogMetadata?.source == responseSource)
        #expect(added.hasVerifiedImageOutput && added.price == 0)
        #expect(try context.fetch(FetchDescriptor<AllModels>()).count == 2)
    }

    @Test(arguments: ["request", "response", "missing-response"])
    func rebindingToAnUntrustedExchangeRevokesOnlyTheCatalogClaim(_ scenario: String) throws {
        let data = try JSONSerialization.data(withJSONObject: Self.modelDocument())
        var entry = try JSONDecoder().decode(APIModelResponse.self, from: data)
        let canonical = try #require(URL(string: Self.canonicalSource))
        let foreign = try #require(URL(string: "https://other-catalog.invalid/v1/models"))
        entry.bindCatalogSource(requestURL: canonical, responseURL: canonical)
        try #require(entry.catalogMetadata != nil)

        switch scenario {
        case "request": entry.bindCatalogSource(requestURL: foreign, responseURL: canonical)
        case "response": entry.bindCatalogSource(requestURL: canonical, responseURL: foreign)
        case "missing-response": entry.bindCatalogSource(requestURL: canonical, responseURL: nil)
        default: throw URLError(.unknown)
        }
        Self.expectOriginalFields(entry)
        #expect(entry.catalogSource == nil && entry.catalogMetadata == nil)
    }

    @Test(arguments: ["foreign-source", "http-source", "wrong-path", "userinfo",
                      "wrong-port", "future-schema", "expired", "future",
                      "model-identity", "provider-identity"])
    func rejectedMetadataCannotMutateTheOriginalPersistedRow(_ scenario: String) throws {
        let container = try Self.container()
        let context = container.mainContext
        context.autosaveEnabled = false
        let row = Self.originalRow()
        let old = ProviderModelCatalogMetadata(
            modelID: Self.modelID, source: Self.canonicalSource,
            pricing: ["prompt": "0.01", "completion": "0.02"],
            architecture: .init(input_modalities: ["text"], output_modalities: ["text"]),
            parameters: [])
        row.catalogMetadataJSON = String(decoding: try JSONEncoder().encode(old), as: UTF8.self)
        context.insert(row)
        try context.save()
        let before = StoredSnapshot(row)

        let candidate = ProviderModelCatalogMetadata(
            modelID: Self.modelID, source: Self.canonicalSource,
            pricing: ["prompt": "0", "completion": "0"],
            architecture: .init(input_modalities: ["text", "image"],
                                output_modalities: ["text", "image", "audio"]),
            parameters: ["tools", "reasoning"])
        let encoded = try JSONEncoder().encode(candidate)
        let decodedDocument = try JSONSerialization.jsonObject(with: encoded)
        var document = try #require(decodedDocument as? [String: Any])
        switch scenario {
        case "foreign-source": document["source"] = "https://other-catalog.invalid/api/v1/models"
        case "http-source": document["source"] = "http://openrouter.ai/api/v1/models"
        case "wrong-path": document["source"] = "https://openrouter.ai/api/v1/chat/completions"
        case "userinfo": document["source"] = "https://synthetic-user@openrouter.ai/api/v1/models"
        case "wrong-port": document["source"] = "https://openrouter.ai:8443/api/v1/models"
        case "future-schema": document["schemaVersion"] = 2
        case "expired": document["verifiedAt"] = Date.now.addingTimeInterval(-90_000).timeIntervalSinceReferenceDate
        case "future": document["verifiedAt"] = Date.now.addingTimeInterval(3_600).timeIntervalSinceReferenceDate
        case "model-identity": document["modelID"] = "vendor/other-model"
        case "provider-identity": document["provider"] = "OTHER"
        default: throw URLError(.unknown)
        }
        let rejected = try JSONDecoder().decode(ProviderModelCatalogMetadata.self,
            from: JSONSerialization.data(withJSONObject: document))
        ModelRefreshService.applyCatalogMetadata(rejected, to: row)
        #expect(StoredSnapshot(row) == before)
        #expect(!context.hasChanges)
        try context.save()
        let savedContext = ModelContext(container)
        let savedRows = try savedContext.fetch(FetchDescriptor<AllModels>())
        let saved = try #require(savedRows.first)
        #expect(StoredSnapshot(saved) == before)
    }

    @Test
    func canonicalUnknownPriceAndMissingCapabilityFieldsKeepTheirOriginalMeaning() throws {
        let container = try Self.container()
        let context = container.mainContext
        context.autosaveEnabled = false
        let row = Self.originalRow()
        row.supportsMultimodal = true
        row.supportsToolUse = true
        context.insert(row)
        try context.save()
        let before = StoredSnapshot(row)
        let partial = ProviderModelCatalogMetadata(
            modelID: Self.modelID, source: Self.canonicalSource,
            pricing: ["prompt": "0"], architecture: nil, parameters: nil)
        ModelRefreshService.applyCatalogMetadata(partial, to: row)
        #expect(row.price == -1 && row.catalogPriceTier == -1)
        #expect(row.catalogMetadata?.priceStatus == .unknown)
        #expect(row.supportsMultimodal && row.supportsToolUse)
        #expect(StoredSnapshot(row).capabilities == before.capabilities)
        #expect(row.id == before.id && row.displayName == before.displayName && row.position == before.position)
        try context.save()
        let savedContext = ModelContext(container)
        let savedRows = try savedContext.fetch(FetchDescriptor<AllModels>())
        let saved = try #require(savedRows.first)
        #expect(saved.catalogMetadata?.source == Self.canonicalSource)
        #expect(saved.price == -1 && StoredSnapshot(saved).capabilities == before.capabilities)
    }

    private static func modelDocument() -> [String: Any] {
        [
            "id": modelID, "object": "model", "created": 17, "owned_by": "vendor",
            "canonical_slug": "vendor/canonical", "catalogSource": canonicalSource,
            "pricing": ["prompt": "0", "completion": "0"],
            "architecture": ["input_modalities": ["text", "image"],
                             "output_modalities": ["text", "image", "audio"]],
            "supported_parameters": ["tools", "reasoning"]
        ]
    }

    private static func expectOriginalFields(_ entry: APIModelResponse) {
        #expect(entry.id == modelID && entry.object == "model" && entry.created == 17)
        #expect(entry.owned_by == "vendor" && entry.canonical_slug == "vendor/canonical")
        #expect(entry.pricing?["prompt"]?.flatRate == "0")
        #expect(entry.pricing?["completion"]?.flatRate == "0")
        #expect(entry.architecture?.input_modalities == ["text", "image"])
        #expect(entry.architecture?.output_modalities == ["text", "image", "audio"])
        #expect(entry.supported_parameters == ["tools", "reasoning"])
    }

    private static func discover(
        endpoint: String, company: String, responseSource: String,
        wireSource: String? = nil
    ) async throws -> (models: [APIModelResponse], requests: [CatalogResponseURLProtocol.ObservedRequest], provider: APIKeys) {
        let fixtureID = UUID().uuidString
        var document = modelDocument()
        document["catalogSource"] = wireSource ?? canonicalSource
        let body = try JSONSerialization.data(withJSONObject: ["data": [document]])
        let responseURL = try #require(URL(string: responseSource))
        CatalogResponseURLProtocol.register(id: fixtureID, responseURL: responseURL, body: body)
        defer { CatalogResponseURLProtocol.remove(id: fixtureID) }
        let transport = URLSessionConfiguration.ephemeral
        transport.protocolClasses = [CatalogResponseURLProtocol.self]
        transport.httpAdditionalHeaders = ["X-Hanlin-Catalog-Fixture": fixtureID]
        let session = URLSession(configuration: transport)
        defer { session.invalidateAndCancel() }
        let provider = APIKeys(name: "Original catalog discovery", company: company,
            key: "synthetic-stored-credential", requestURL: endpoint, isHidden: false)
        let override = ModelRefreshProviderConfiguration(provider: provider, credential: "synthetic-catalog-credential")
        let models = try await ModelRefreshService.fetchModelsFromAPI(
            apiKey: provider, configurationOverride: override, session: session)
        return (models, CatalogResponseURLProtocol.snapshot(id: fixtureID), provider)
    }

    private static func container() throws -> ModelContainer {
        try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
    }

    private static func originalRow() -> AllModels {
        AllModels(name: modelID, displayName: "Existing original row", position: 23,
            company: "OPENROUTER", price: 4, isHidden: true, supportsSearch: true,
            systemProvision: false)
    }

    private struct StoredSnapshot: Equatable {
        let id: UUID
        let name: String?
        let displayName: String?
        let identity: String?
        let position: Int?
        let company: String?
        let price: Int16
        let isHidden: Bool
        let supportsSearch: Bool
        let systemProvision: Bool
        let metadataJSON: String?
        let capabilities: ModelCapabilities

        @MainActor init(_ row: AllModels) {
            id = row.id
            name = row.name
            displayName = row.displayName
            identity = row.identity
            position = row.position
            company = row.company
            price = row.price
            isHidden = row.isHidden
            supportsSearch = row.supportsSearch
            systemProvision = row.systemProvision
            metadataJSON = row.catalogMetadataJSON
            capabilities = ModelCapabilities(
                supportsTextGen: row.supportsTextGen, supportsMultimodal: row.supportsMultimodal,
                supportsReasoning: row.supportsReasoning, supportReasoningChange: row.supportReasoningChange,
                supportsImageGen: row.supportsImageGen, supportsVoiceGen: row.supportsVoiceGen,
                supportsToolUse: row.supportsToolUse)
        }
    }
}

/// Only an explicitly injected ephemeral session uses this protocol. Intercept
/// every request so no synthetic fixture credential can leave the process.
private final class CatalogResponseURLProtocol: URLProtocol, @unchecked Sendable {
    struct ObservedRequest: Sendable {
        let url: URL?
        let method: String?
        let authorization: String?
    }

    private struct Exchange: Sendable {
        let responseURL: URL
        let body: Data
        var requests: [ObservedRequest] = []
    }

    private static let exchanges = Mutex<[String: Exchange]>([:])

    static func register(id: String, responseURL: URL, body: Data) {
        exchanges.withLock { $0[id] = Exchange(responseURL: responseURL, body: body) }
    }

    static func snapshot(id: String) -> [ObservedRequest] {
        exchanges.withLock { $0[id]?.requests ?? [] }
    }

    static func remove(id: String) {
        _ = exchanges.withLock { $0.removeValue(forKey: id) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let fixtureID = request.value(forHTTPHeaderField: "X-Hanlin-Catalog-Fixture") else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let exchange = Self.exchanges.withLock { values -> Exchange? in
            guard var entry = values[fixtureID] else { return nil }
            entry.requests.append(ObservedRequest(url: request.url, method: request.httpMethod,
                authorization: request.value(forHTTPHeaderField: "Authorization")))
            values[fixtureID] = entry
            return entry
        }
        guard let exchange,
              let response = HTTPURLResponse(url: exchange.responseURL, statusCode: 200,
                httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: exchange.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
