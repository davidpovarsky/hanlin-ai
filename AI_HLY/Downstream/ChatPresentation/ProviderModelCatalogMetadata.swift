import Foundation

struct ProviderModelArchitecture: Codable, Sendable {
    var input_modalities: [String]?
    var output_modalities: [String]?
}

struct ProviderModelCatalogMetadata: Codable, Sendable {
    enum PriceStatus: String, Codable { case free, paid, unknown }
    let schemaVersion: Int
    let provider: String
    let modelID: String
    let canonicalSlug: String?
    let source: String
    let verifiedAt: Date
    let pricingUSD: [String: String]
    let hasUnresolvedPricing: Bool?
    let inputModalities: [String]?
    let outputModalities: [String]?
    let supportedParameters: [String]?

    init(modelID: String, canonicalSlug: String? = nil, source: String, verifiedAt: Date = .now,
         pricing: [String: String]?, architecture: ProviderModelArchitecture?, parameters: [String]?,
         hasUnresolvedPricing: Bool? = nil) {
        schemaVersion = 1
        provider = "OPENROUTER"
        self.modelID = modelID
        self.canonicalSlug = canonicalSlug
        self.source = source
        self.verifiedAt = verifiedAt
        pricingUSD = pricing ?? [:]
        self.hasUnresolvedPricing = hasUnresolvedPricing
        inputModalities = architecture?.input_modalities
        outputModalities = architecture?.output_modalities
        supportedParameters = parameters
    }

    /// Only the original catalog endpoint and exact wire identity may lend
    /// provenance to a stored model. The legacy duplicate suffix is not an alias.
    func applies(toModelName name: String?, providerName: String?) -> Bool {
        guard schemaVersion == 1, provider == "OPENROUTER",
              let providerName, providerName.uppercased() == provider,
              !modelID.isEmpty,
              name == modelID || name == modelID + "_repeat_" + providerName,
              let origin = URLComponents(string: source),
              origin.scheme?.lowercased() == "https",
              origin.host?.lowercased() == "openrouter.ai",
              origin.path == "/api/v1/models",
              origin.port == nil || origin.port == 443,
              origin.user == nil, origin.password == nil, origin.fragment == nil else { return false }
        return true
    }

    var isFresh: Bool { isFresh(at: .now) }

    func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(verifiedAt)
        return age.isFinite && age >= 0 && age < 24 * 60 * 60
    }
    var hasImageOutput: Bool { outputModalities?.contains("image") == true }
    var priceStatus: PriceStatus {
        guard hasUnresolvedPricing != true, pricingUSD["prompt"] != nil, pricingUSD["completion"] != nil else { return .unknown }
        let parsed = pricingUSD.values.compactMap { Self.rate($0) }
        guard parsed.count == pricingUSD.count else { return .unknown }
        return parsed.allSatisfy { $0 == 0 } ? .free : .paid
    }
    static func rate(_ text: String) -> Decimal? {
        guard text.range(of: #"^[+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$"#, options: .regularExpression) != nil,
              let number = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
              !number.isNaN, number >= 0 else { return nil }
        return number
    }
    var rateDescription: String? {
        guard priceStatus != .unknown, let input = pricingUSD["prompt"].flatMap(Self.rate),
              let output = pricingUSD["completion"].flatMap(Self.rate) else { return nil }
        let million = NSDecimalNumber(value: 1_000_000)
        return "$\(NSDecimalNumber(decimal: input).multiplying(by: million).stringValue) in / $\(NSDecimalNumber(decimal: output).multiplying(by: million).stringValue) out · 1M tokens"
    }
}

/// Snapshot for one text-only chat request. Never a provider invoice or a fee estimate.
struct OpenRouterTextTokenQuote: Sendable {
    private let catalog: ProviderModelCatalogMetadata

    init?(_ catalog: ProviderModelCatalogMetadata?, endpoint: URL?, request: Any) {
        guard let catalog, catalog.isFresh, catalog.priceStatus != .unknown,
              endpoint?.absoluteString == "https://openrouter.ai/api/v1/chat/completions",
              let body = request as? [String: Any], let model = body["model"] as? String,
              catalog.applies(toModelName: model, providerName: "OPENROUTER"), model == catalog.modelID,
              !["openrouter/auto", "openrouter/free"].contains(model),
              body["models"] == nil, body["plugins"] == nil, body["audio"] == nil,
              body["modalities"] == nil || body["modalities"] as? [String] == ["text"],
              catalog.outputModalities == ["text"],
              let messages = body["messages"] as? [[String: Any]], !messages.isEmpty,
              messages.allSatisfy({ message in
                  if message["content"] is String { return true }
                  guard let parts = message["content"] as? [[String: Any]] else { return false }
                  return !parts.isEmpty && parts.allSatisfy { $0["type"] as? String == "text" && $0["text"] is String }
              }) else { return nil }
        self.catalog = catalog
    }

    func estimateUSD(input: Int?, output: Int?, read: Int?, written: Int?, total: Int?) -> Decimal? {
        let rates = catalog.pricingUSD
        guard catalog.isFresh, let input, let output, input >= 0, output >= 0,
              input <= Int.max - output, total == input + output,
              let prompt = rates["prompt"].flatMap(ProviderModelCatalogMetadata.rate),
              let completion = rates["completion"].flatMap(ProviderModelCatalogMetadata.rate),
              rates["internal_reasoning"] == nil,
              read != nil || rates["input_cache_read"] == nil,
              written != nil || (rates["input_cache_write"] == nil && rates["input_cache_write_1h"] == nil)
        else { return nil }
        let reads = read ?? 0
        let writes = written ?? 0
        guard reads >= 0, reads <= input, writes >= 0, writes <= input - reads else { return nil }
        // OpenRouter includes both cache buckets in prompt_tokens and reasoning in completion_tokens.
        var cost = Decimal(input - reads - writes) * prompt + Decimal(output) * completion
        if reads > 0 {
            guard let rate = rates["input_cache_read"].flatMap(ProviderModelCatalogMetadata.rate) else { return nil }
            cost += Decimal(reads) * rate
        }
        if writes > 0 {
            // The aggregate write count cannot disambiguate multiple TTL tariffs.
            guard let rate = rates["input_cache_write"].flatMap(ProviderModelCatalogMetadata.rate),
                  rates["input_cache_write_1h"] == nil else { return nil }
            cost += Decimal(writes) * rate
        }
        return cost.isNaN ? nil : cost
    }
}
