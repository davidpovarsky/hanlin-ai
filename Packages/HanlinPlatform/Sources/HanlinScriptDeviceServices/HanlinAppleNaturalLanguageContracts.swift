import Foundation

public enum HanlinNaturalLanguageOperation: String, Codable, CaseIterable, Sendable {
    case detectLanguage = "detect_language"
    case tokenize
    case tokenRange = "token_range"
    case tag
    case tagHypotheses = "tag_hypotheses"
    case availableTagSchemes = "available_tag_schemes"
    case requestTagAssets = "request_tag_assets"
    case embeddingInfo = "embedding_info"
    case embeddingVector = "embedding_vector"
    case embeddingDistance = "embedding_distance"
    case embeddingNeighbors = "embedding_neighbors"
    case gazetteerCompile = "gazetteer_compile"
    case gazetteerLookup = "gazetteer_lookup"
    case contextualModels = "contextual_models"
    case requestContextualAssets = "request_contextual_assets"
    case contextualVectors = "contextual_vectors"

    public var requestKeys: Set<String> {
        let base: Set<String> = ["operation"]
        let text: Set<String> = ["text", "language"]
        let token: Set<String> = ["unit", "rangeUTF16"]
        let embedding: Set<String> = ["embeddingKind", "language", "revision"]
        let contextual: Set<String> = ["modelIdentifier", "language", "script"]
        switch self {
        case .detectLanguage: return base.union(["text", "languageHints", "languageConstraints", "maximumCount"])
        case .tokenize: return base.union(text).union(token)
        case .tokenRange: return base.union(text).union(token).union(["indexUTF16"])
        case .tag: return base.union(text).union(token).union(["schemes", "options", "gazetteers"])
        case .tagHypotheses: return base.union(text).union(["unit", "scheme", "indexUTF16", "maximumCount", "gazetteers"])
        case .availableTagSchemes: return base.union(["language", "unit"])
        case .requestTagAssets: return base.union(["language", "scheme"])
        case .embeddingInfo: return base.union(embedding)
        case .embeddingVector: return base.union(embedding).union(["text"])
        case .embeddingDistance: return base.union(embedding).union(["text", "otherText"])
        case .embeddingNeighbors: return base.union(embedding).union(["text", "vector", "maximumCount", "maximumDistance"])
        case .gazetteerCompile: return base.union(["gazetteer"])
        case .gazetteerLookup: return base.union(["gazetteer", "gazetteerDataBase64", "text"])
        case .contextualModels: return base.union(["languages", "scripts", "revision"])
        case .requestContextualAssets: return base.union(contextual)
        case .contextualVectors: return base.union(contextual).union(["text", "rangeUTF16"])
        }
    }
}

public enum HanlinNaturalLanguageUnit: String, Codable, CaseIterable, Sendable {
    case word, sentence, paragraph, document
}
public enum HanlinNaturalLanguageScheme: String, Codable, CaseIterable, Sendable {
    case tokenType, lexicalClass, nameType, nameTypeOrLexicalClass, lemma, language, script, sentimentScore
}
public enum HanlinNaturalLanguageTagOption: String, Codable, CaseIterable, Sendable {
    case omitWords, omitPunctuation, omitWhitespace, omitOther, joinNames, joinContractions
}
public enum HanlinNaturalLanguageEmbeddingKind: String, Codable, CaseIterable, Sendable {
    case word, sentence
}
public struct HanlinNaturalLanguageRange: Codable, Equatable, Sendable {
    public var location: Int
    public var length: Int
    public init(location: Int, length: Int) { self.location = location; self.length = length }

    /// All wire offsets are UTF-16, matching Foundation/Apple text APIs. A valid
    /// boundary must also be representable in the original Swift String.
    public func range(in text: String) throws -> Range<String.Index> {
        let units = text.utf16
        let count = units.count
        guard location >= 0, length >= 0,
              location <= count, length <= count - location else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_utf16_range")
        }
        // Foundation can preserve a UTF-16 interior index when the String is
        // backed by NSString (including JSON-decoded strings). Representability
        // alone does not prove that an offset avoids splitting a surrogate pair.
        func scalarBoundary(_ offset: Int) -> Bool {
            guard offset > 0, offset < count else { return true }
            let index = units.index(units.startIndex, offsetBy: offset)
            let current = units[index]
            let previous = units[units.index(before: index)]
            return !((0xD800...0xDBFF).contains(previous) && (0xDC00...0xDFFF).contains(current))
        }
        guard scalarBoundary(location), scalarBoundary(location + length),
              let range = Range(NSRange(location: location, length: length), in: text) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_utf16_range")
        }
        return range
    }
    public init(_ range: Range<String.Index>, in text: String) {
        let value = NSRange(range, in: text)
        location = value.location; length = value.length
    }
}
public struct HanlinNaturalLanguageGazetteer: Codable, Sendable {
    /// Each key is a native label and each value is its exact set of surface forms.
    public var entries: [String: [String]]
    public var language: String?
    public var scheme: HanlinNaturalLanguageScheme?
    public init(entries: [String: [String]], language: String? = nil,
                scheme: HanlinNaturalLanguageScheme? = nil) {
        self.entries = entries; self.language = language; self.scheme = scheme
    }
}

public struct HanlinNaturalLanguageRequest: Codable, Sendable {
    public var operation: HanlinNaturalLanguageOperation
    public var text: String?
    public var otherText: String?
    public var language: String?
    public var languageHints: [String: Double]?
    public var languageConstraints: [String]?
    public var maximumCount: Int?
    public var unit: HanlinNaturalLanguageUnit?
    public var rangeUTF16: HanlinNaturalLanguageRange?
    public var indexUTF16: Int?
    public var schemes: [HanlinNaturalLanguageScheme]?
    public var scheme: HanlinNaturalLanguageScheme?
    public var options: [HanlinNaturalLanguageTagOption]?
    public var embeddingKind: HanlinNaturalLanguageEmbeddingKind?
    public var revision: Int?
    public var vector: [Double]?
    public var maximumDistance: Double?
    public var gazetteers: [HanlinNaturalLanguageGazetteer]?
    public var gazetteer: HanlinNaturalLanguageGazetteer?
    public var gazetteerDataBase64: String?
    public var modelIdentifier: String?
    public var script: String?
    public var languages: [String]?
    public var scripts: [String]?

    public init(operation: HanlinNaturalLanguageOperation) { self.operation = operation }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String,
                              inputBudget: HanlinAppleNaturalLanguageInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let bytes = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinNaturalLanguageOperation(rawValue: raw),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_natural_language_operation_or_fields")
        }
        // Reject unknown nested fields instead of silently changing a caller's intent.
        if let range = object["rangeUTF16"] as? [String: Any],
           (!Set(range.keys).isSubset(of: ["location", "length"]) || range.values.contains(where: { $0 is NSNull })) {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_utf16_range_field")
        }
        let gazetteers = (object["gazetteers"] as? [[String: Any]] ?? []) +
            ((object["gazetteer"] as? [String: Any]).map { [$0] } ?? [])
        guard gazetteers.allSatisfy({ Set($0.keys).isSubset(of: ["entries", "language", "scheme"]) && !$0.values.contains(where: { $0 is NSNull }) }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_gazetteer_field")
        }
        let request = try JSONDecoder().decode(Self.self, from: bytes)
        try request.validate(inputBudget: inputBudget)
        return request
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleNaturalLanguageInputBudget) throws {
        // Admission precedes all encoding, collection copies, Base64 decoding
        // and native work; it does not replace the original operation validation.
        try inputBudget.validateInput(self)
        // The direct Swift surface enforces the same field ownership as JSON.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let encoded = try encoder.encode(self)
        try inputBudget.validateWireByteCount(encoded.count)
        guard let fields = try JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              Set(fields.keys).isSubset(of: operation.requestKeys) else { throw invalid("fields_do_not_belong_to_operation") }
        for value in [language, modelIdentifier, script].compactMap({ $0 }) {
            guard !value.isEmpty, !value.contains("\0") else { throw invalid("empty_or_invalid_identifier") }
        }
        for list in [languageConstraints, languages, scripts].compactMap({ $0 }) {
            guard !list.isEmpty, list.allSatisfy({ !$0.isEmpty && !$0.contains("\0") }),
                  Set(list).count == list.count else { throw invalid("invalid_identifier_list") }
        }
        if let maximumCount, maximumCount <= 0 { throw invalid("maximum_count_must_be_positive") }
        if let revision, revision <= 0 { throw invalid("revision_must_be_positive") }
        if let maximumDistance, !maximumDistance.isFinite || !(0...2).contains(maximumDistance) {
            throw invalid("cosine_distance_must_be_between_zero_and_two")
        }
        if let vector, vector.isEmpty || !vector.allSatisfy(\.isFinite) { throw invalid("vector_must_be_finite_and_nonempty") }
        if let hints = languageHints {
            guard !hints.isEmpty, hints.allSatisfy({ !$0.key.isEmpty && $0.value.isFinite && (0...1).contains($0.value) }),
                  hints.values.contains(where: { $0 > 0 }) else { throw invalid("invalid_language_hints") }
        }
        if let schemes, schemes.isEmpty || Set(schemes).count != schemes.count { throw invalid("invalid_tag_schemes") }
        if let options, Set(options).count != options.count { throw invalid("duplicate_tag_options") }
        if let text {
            if let rangeUTF16 { _ = try rangeUTF16.range(in: text) }
            if let indexUTF16 {
                guard indexUTF16 >= 0, indexUTF16 < text.utf16.count else { throw invalid("index_out_of_text") }
                _ = try HanlinNaturalLanguageRange(location: indexUTF16, length: 0).range(in: text)
            }
        }
        for value in (gazetteers ?? []) + (gazetteer.map { [$0] } ?? []) {
            guard !value.entries.isEmpty,
                  value.entries.allSatisfy({ !$0.key.isEmpty && !$0.value.isEmpty && $0.value.allSatisfy({ !$0.isEmpty }) }),
                  value.language.map({ !$0.isEmpty && !$0.contains("\0") }) ?? true else {
                throw invalid("invalid_gazetteer")
            }
        }
        switch operation {
        case .detectLanguage, .tokenize, .tag, .tagHypotheses, .tokenRange, .contextualVectors:
            guard text != nil else { throw invalid("text_required") }
        default: break
        }
        switch operation {
        case .tokenRange:
            guard (indexUTF16 != nil) != (rangeUTF16 != nil) else { throw invalid("choose_index_or_range") }
        case .tag:
            guard schemes?.isEmpty == false else { throw invalid("schemes_required") }
        case .tagHypotheses:
            guard scheme != nil, indexUTF16 != nil, maximumCount != nil else { throw invalid("scheme_index_count_required") }
        case .availableTagSchemes:
            guard language != nil else { throw invalid("language_required") }
        case .requestTagAssets:
            guard language != nil, scheme != nil else { throw invalid("language_and_scheme_required") }
        case .embeddingInfo, .embeddingVector, .embeddingDistance, .embeddingNeighbors:
            guard language != nil, embeddingKind != nil else { throw invalid("embedding_kind_and_language_required") }
            if operation == .embeddingVector || operation == .embeddingDistance {
                guard text?.isEmpty == false else { throw invalid("embedding_text_required") }
            }
            if operation == .embeddingDistance, otherText?.isEmpty != false { throw invalid("comparison_text_required") }
            if operation == .embeddingNeighbors {
                guard (text != nil) != (vector != nil), maximumCount != nil else { throw invalid("choose_text_or_vector_and_count") }
                if let text, text.isEmpty { throw invalid("embedding_text_required") }
            }
        case .gazetteerCompile:
            guard gazetteer != nil else { throw invalid("gazetteer_required") }
        case .gazetteerLookup:
            guard (gazetteer != nil) != (gazetteerDataBase64 != nil), text != nil else { throw invalid("choose_gazetteer_source_and_text") }
            if let encoded = gazetteerDataBase64 { _ = try inputBudget.decodedGazetteerData(encoded) }
        case .requestContextualAssets, .contextualVectors:
            guard [modelIdentifier, language, script].compactMap({ $0 }).count == 1 else {
                throw invalid("choose_one_contextual_model_selector")
            }
        default: break
        }
    }

    private func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        .invalidRequest("natural_language:\(reason)")
    }
}

public struct HanlinNaturalLanguageToken: Codable, Sendable {
    public var text: String
    public var rangeUTF16: HanlinNaturalLanguageRange
    public var attributes: [String]?
    public var scheme: String?
    public var tag: String?
    public var hypotheses: [String: Double]?
    public var vector: [Double]?
}
public struct HanlinNaturalLanguageEmbeddingInfo: Codable, Sendable {
    public var kind: String
    public var language: String?
    public var available: Bool
    public var dimension: Int?
    public var vocabularySize: Int?
    public var revision: Int?
    public var currentRevision: Int
    public var supportedRevisions: [Int]
}
public struct HanlinNaturalLanguageContextualModel: Codable, Sendable {
    public var modelIdentifier: String
    public var languages: [String]
    public var scripts: [String]
    public var revision: Int
    public var dimension: Int
    public var maximumSequenceLength: Int
    public var hasAvailableAssets: Bool
}
public struct HanlinNaturalLanguageNeighbor: Codable, Sendable {
    public var text: String
    public var distance: Double
}
public struct HanlinNaturalLanguageResult: Codable, Sendable {
    public var operation: HanlinNaturalLanguageOperation
    public var status: String = "completed"
    public var dominantLanguage: String?
    public var languageHypotheses: [String: Double]?
    public var tokens: [HanlinNaturalLanguageToken]?
    public var rangeUTF16: HanlinNaturalLanguageRange?
    public var availableSchemes: [String]?
    public var unavailableSchemes: [String]?
    public var assetsResult: String?
    public var embedding: HanlinNaturalLanguageEmbeddingInfo?
    public var vector: [Double]?
    public var distance: Double?
    public var neighbors: [HanlinNaturalLanguageNeighbor]?
    public var gazetteerDataBase64: String?
    public var gazetteerLanguage: String?
    public var gazetteerLabel: String?
    public var contextualModels: [HanlinNaturalLanguageContextualModel]?
    public var sequenceLength: Int?
    public var inputUTF16Length: Int?
    public var coveredUTF16Range: HanlinNaturalLanguageRange?
    /// True only when the OS maximum sequence length was reached and native
    /// vectors do not cover the complete non-whitespace requested input.
    public var inputMayBeTruncated: Bool?
    public var warnings: [String] = []
    public init(operation: HanlinNaturalLanguageOperation) { self.operation = operation }
}
