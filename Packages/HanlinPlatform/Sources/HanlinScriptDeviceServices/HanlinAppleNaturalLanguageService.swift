import Foundation
#if canImport(NaturalLanguage)
@preconcurrency import NaturalLanguage

/// One native implementation for all consumers. Each invocation owns its
/// recognizer, tokenizer, tagger and model instances; NLTagger is never shared
/// across queues. Large enumerations run away from the main actor.
public struct HanlinAppleNaturalLanguageService: Sendable {
    private static let queue = DispatchQueue(label: "Hanlin.Apple.NaturalLanguage",
        qos: .userInitiated, attributes: .concurrent)
    public init() {}

    public func execute(_ request: HanlinNaturalLanguageRequest) async throws -> HanlinNaturalLanguageResult {
        try await execute(request, inputBudget: .standard)
    }

    public func execute(_ request: HanlinNaturalLanguageRequest,
                        inputBudget: HanlinAppleNaturalLanguageInputBudget) async throws -> HanlinNaturalLanguageResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        if request.operation == .requestTagAssets || request.operation == .requestContextualAssets {
            return try await Self.requestAssets(request)
        }
        let cancellation = HanlinNaturalLanguageCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Self.queue.async {
                    do {
                        let result = try autoreleasepool {
                            try Self.perform(request, inputBudget: inputBudget, cancellation: cancellation)
                        }
                        try cancellation.check()
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: cancellation.isCancelled ? CancellationError() : error)
                    }
                }
            }
        } onCancel: { cancellation.cancel() }
    }

    /// Legacy synchronous UI callers use the same recognizer implementation.
    /// New callers should use execute so arbitrary text stays off the main actor.
    public static func dominantLanguage(in text: String) -> String? {
        try? dominantLanguage(in: text, inputBudget: .standard)
    }

    /// The legacy optional surface returns nil when standard admission rejects
    /// the input. Call this overload to distinguish admission failure from no
    /// detected language. Accepted text reaches the same recognizer, without JSON.
    public static func dominantLanguage(in text: String,
                                        inputBudget: HanlinAppleNaturalLanguageInputBudget) throws -> String? {
        var request = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        request.text = text
        try inputBudget.validateInput(request)
        return recognize(text, hints: nil, constraints: nil).dominantLanguage?.rawValue
    }

    private static func recognize(_ text: String, hints: [String: Double]?,
                                  constraints: [String]?) -> NLLanguageRecognizer {
        let recognizer = NLLanguageRecognizer()
        if let hints {
            recognizer.languageHints = Dictionary(uniqueKeysWithValues:
                hints.map { (NLLanguage(rawValue: $0.key), $0.value) })
        }
        if let constraints { recognizer.languageConstraints = constraints.map(NLLanguage.init(rawValue:)) }
        recognizer.processString(text)
        return recognizer
    }

    private static func perform(_ request: HanlinNaturalLanguageRequest,
                                inputBudget: HanlinAppleNaturalLanguageInputBudget,
                                cancellation: HanlinNaturalLanguageCancellation) throws -> HanlinNaturalLanguageResult {
        try cancellation.check()
        var result = HanlinNaturalLanguageResult(operation: request.operation)
        switch request.operation {
        case .detectLanguage:
            let recognizer = recognize(request.text!, hints: request.languageHints,
                                       constraints: request.languageConstraints)
            result.dominantLanguage = recognizer.dominantLanguage?.rawValue
            if let count = request.maximumCount {
                result.languageHypotheses = Dictionary(uniqueKeysWithValues:
                    recognizer.languageHypotheses(withMaximum: count).map { ($0.key.rawValue, $0.value) })
            }
        case .tokenize, .tokenRange:
            let text = request.text!
            let tokenizer = NLTokenizer(unit: nativeUnit(request.unit ?? .word))
            tokenizer.string = text
            if let language = request.language { tokenizer.setLanguage(NLLanguage(rawValue: language)) }
            if request.operation == .tokenRange {
                let range: Range<String.Index>
                if let offset = request.indexUTF16 {
                    let index = try HanlinNaturalLanguageRange(location: offset, length: 0).range(in: text).lowerBound
                    range = tokenizer.tokenRange(at: index)
                } else { range = tokenizer.tokenRange(for: try request.rangeUTF16!.range(in: text)) }
                result.rangeUTF16 = .init(range, in: text)
                result.tokens = [.init(text: String(text[range]), rangeUTF16: .init(range, in: text))]
            } else {
                var tokens: [HanlinNaturalLanguageToken] = []
                tokenizer.enumerateTokens(in: try textRange(request, text: text)) { range, attributes in
                    guard !cancellation.isCancelled else { return false }
                    var names: [String] = []
                    if attributes.contains(.numeric) { names.append("numeric") }
                    if attributes.contains(.symbolic) { names.append("symbolic") }
                    if attributes.contains(.emoji) { names.append("emoji") }
                    tokens.append(.init(text: String(text[range]), rangeUTF16: .init(range, in: text),
                                        attributes: names))
                    return true
                }
                result.tokens = tokens
            }
        case .availableTagSchemes:
            result.availableSchemes = NLTagger.availableTagSchemes(
                for: nativeUnit(request.unit ?? .word), language: NLLanguage(rawValue: request.language!))
                .map(\.rawValue)
        case .tag, .tagHypotheses:
            let text = request.text!
            let schemes = request.schemes ?? [request.scheme!]
            let tagger = NLTagger(tagSchemes: schemes.map(nativeScheme))
            tagger.string = text
            if let language = request.language {
                tagger.setLanguage(NLLanguage(rawValue: language), range: text.startIndex..<text.endIndex)
            }
            if let gazetteers = request.gazetteers {
                // Each scheme receives the complete caller-provided set; no
                // unrelated gazetteer is retained between requests.
                let grouped = Dictionary(grouping: gazetteers, by: { $0.scheme ?? .nameType })
                for (scheme, values) in grouped {
                    tagger.setGazetteers(try values.map(makeGazetteer), for: nativeScheme(scheme))
                }
            }
            let language = tagger.dominantLanguage
            result.dominantLanguage = language?.rawValue
            if let language {
                let available = NLTagger.availableTagSchemes(for: nativeUnit(request.unit ?? .word), language: language)
                result.availableSchemes = available.map(\.rawValue)
                result.unavailableSchemes = schemes.filter { !available.contains(nativeScheme($0)) }.map(\.rawValue)
            }
            var tokens: [HanlinNaturalLanguageToken] = []
            if request.operation == .tagHypotheses {
                let offset = request.indexUTF16!
                let index = try HanlinNaturalLanguageRange(location: offset, length: 0).range(in: text).lowerBound
                let (hypotheses, range) = tagger.tagHypotheses(at: index,
                    unit: nativeUnit(request.unit ?? .word), scheme: nativeScheme(request.scheme!),
                    maximumCount: request.maximumCount!)
                tokens.append(.init(text: String(text[range]), rangeUTF16: .init(range, in: text),
                    scheme: request.scheme!.rawValue, hypotheses: hypotheses))
            } else {
                for scheme in schemes {
                    try cancellation.check()
                    tagger.enumerateTags(in: try textRange(request, text: text),
                        unit: nativeUnit(request.unit ?? .word), scheme: nativeScheme(scheme),
                        options: nativeOptions(request.options ?? [])) { tag, range in
                        guard !cancellation.isCancelled else { return false }
                        tokens.append(.init(text: String(text[range]), rangeUTF16: .init(range, in: text),
                            scheme: scheme.rawValue, tag: tag?.rawValue))
                        return true
                    }
                }
            }
            result.tokens = tokens
        case .embeddingInfo, .embeddingVector, .embeddingDistance, .embeddingNeighbors:
            try processEmbedding(request, result: &result, cancellation: cancellation)
        case .gazetteerCompile, .gazetteerLookup:
            let gazetteer: NLGazetteer
            if let specification = request.gazetteer { gazetteer = try makeGazetteer(specification) }
            else { gazetteer = try NLGazetteer(data: inputBudget.decodedGazetteerData(request.gazetteerDataBase64!)) }
            result.gazetteerLanguage = gazetteer.language?.rawValue
            if request.operation == .gazetteerCompile {
                result.gazetteerDataBase64 = gazetteer.data.base64EncodedString()
            } else {
                result.gazetteerLabel = gazetteer.label(for: request.text!)
                if result.gazetteerLabel == nil { result.status = "notFound" }
            }
        case .contextualModels:
            var filters: [NLContextualEmbeddingKey: Any] = [:]
            if let languages = request.languages { filters[.languages] = languages.map(NLLanguage.init(rawValue:)) }
            if let scripts = request.scripts { filters[.scripts] = scripts.map(NLScript.init(rawValue:)) }
            if let revision = request.revision { filters[.revision] = revision }
            result.contextualModels = NLContextualEmbedding.contextualEmbeddings(forValues: filters).map(modelInfo)
        case .contextualVectors:
            guard let model = contextualModel(request) else { result.status = "unavailable"; return result }
            result.contextualModels = [modelInfo(model)]
            guard model.hasAvailableAssets else {
                result.status = "assetsUnavailable"
                result.warnings = ["Request this model's assets explicitly before computing contextual vectors."]
                return result
            }
            try model.load()
            defer { model.unload() }
            try cancellation.check()
            let text = request.text!
            let embedding = try model.embeddingResult(for: text, language: request.language.map(NLLanguage.init(rawValue:)))
            let range = try textRange(request, text: text)
            var tokens: [HanlinNaturalLanguageToken] = []
            embedding.enumerateTokenVectors(in: range) { vector, tokenRange in
                guard !cancellation.isCancelled else { return false }
                tokens.append(.init(text: String(text[tokenRange]),
                    rangeUTF16: .init(tokenRange, in: text), vector: vector))
                return true
            }
            result.tokens = tokens
            result.dominantLanguage = embedding.language.rawValue
            result.sequenceLength = embedding.sequenceLength
            result.inputUTF16Length = text.utf16.count
            if let first = tokens.first, let last = tokens.last {
                result.coveredUTF16Range = .init(location: first.rangeUTF16.location,
                    length: last.rangeUTF16.location + last.rangeUTF16.length - first.rangeUTF16.location)
                let lastRange = try last.rangeUTF16.range(in: text)
                let uncovered = text[min(lastRange.upperBound, range.upperBound)..<range.upperBound]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                result.inputMayBeTruncated = embedding.sequenceLength >= model.maximumSequenceLength && !uncovered.isEmpty
            } else {
                result.inputMayBeTruncated = embedding.sequenceLength >= model.maximumSequenceLength && !text[range].isEmpty
            }
            if result.inputMayBeTruncated == true {
                result.warnings.append("The native model reached its maximum sequence length. Returned vectors do not claim complete input coverage.")
            }
        case .requestTagAssets, .requestContextualAssets:
            preconditionFailure("Asset requests are dispatched by the asynchronous entry point.")
        }
        try cancellation.check()
        return result
    }

    private static func processEmbedding(_ request: HanlinNaturalLanguageRequest,
        result: inout HanlinNaturalLanguageResult,
        cancellation: HanlinNaturalLanguageCancellation) throws {
        let language = NLLanguage(rawValue: request.language!)
        let kind = request.embeddingKind!
        let model: NLEmbedding?
        let revisions: [Int]
        let current: Int
        switch kind {
        case .word:
            revisions = Array(NLEmbedding.supportedRevisions(for: language))
            current = NLEmbedding.currentRevision(for: language)
            if let revision = request.revision { model = NLEmbedding.wordEmbedding(for: language, revision: revision) }
            else { model = NLEmbedding.wordEmbedding(for: language) }
        case .sentence:
            revisions = Array(NLEmbedding.supportedSentenceEmbeddingRevisions(for: language))
            current = NLEmbedding.currentSentenceEmbeddingRevision(for: language)
            if let revision = request.revision { model = NLEmbedding.sentenceEmbedding(for: language, revision: revision) }
            else { model = NLEmbedding.sentenceEmbedding(for: language) }
        }
        result.embedding = .init(kind: kind.rawValue, language: model?.language?.rawValue ?? request.language,
            available: model != nil, dimension: model?.dimension, vocabularySize: model?.vocabularySize,
            revision: model?.revision, currentRevision: current, supportedRevisions: revisions)
        guard let model else { result.status = "unavailable"; return }
        try cancellation.check()
        switch request.operation {
        case .embeddingVector:
            result.vector = model.vector(for: request.text!)
            if result.vector == nil { result.status = "notFound" }
        case .embeddingDistance:
            guard model.vector(for: request.text!) != nil, model.vector(for: request.otherText!) != nil else {
                result.status = "notFound"; return
            }
            let value = model.distance(between: request.text!, and: request.otherText!, distanceType: .cosine)
            guard value.isFinite else { throw HanlinAppleDeviceServiceError.invalidRequest("native_embedding_returned_nonfinite_distance") }
            result.distance = value
        case .embeddingNeighbors:
            var neighbors: [HanlinNaturalLanguageNeighbor] = []
            let consume: (String, Double) -> Bool = { text, distance in
                guard !cancellation.isCancelled else { return false }
                if distance.isFinite && (request.maximumDistance.map { distance <= $0 } ?? true) {
                    neighbors.append(.init(text: text, distance: distance))
                }
                return true
            }
            if let vector = request.vector {
                guard vector.count == model.dimension else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vector_dimension_does_not_match_native_model")
                }
                model.enumerateNeighbors(for: vector, maximumCount: request.maximumCount!,
                    distanceType: .cosine, using: consume)
            } else {
                guard model.vector(for: request.text!) != nil else { result.status = "notFound"; return }
                model.enumerateNeighbors(for: request.text!, maximumCount: request.maximumCount!,
                    distanceType: .cosine, using: consume)
            }
            result.neighbors = neighbors
        default: break
        }
    }

    private static func requestAssets(_ request: HanlinNaturalLanguageRequest) async throws -> HanlinNaturalLanguageResult {
        var result = HanlinNaturalLanguageResult(operation: request.operation)
        if request.operation == .requestTagAssets {
            let status = try await NLTagger.requestAssets(for: NLLanguage(rawValue: request.language!),
                tagScheme: nativeScheme(request.scheme!))
            switch status {
            case .available: result.assetsResult = "available"
            case .notAvailable: result.assetsResult = "notAvailable"
            case .error: result.assetsResult = "error"
            @unknown default: result.assetsResult = "unknown"
            }
            result.availableSchemes = NLTagger.availableTagSchemes(for: .word,
                language: NLLanguage(rawValue: request.language!)).map(\.rawValue)
        } else {
            guard let model = contextualModel(request) else { result.status = "unavailable"; return result }
            let status = try await model.requestAssets()
            switch status {
            case .available: result.assetsResult = "available"
            case .notAvailable: result.assetsResult = "notAvailable"
            case .error: result.assetsResult = "error"
            @unknown default: result.assetsResult = "unknown"
            }
            result.contextualModels = [modelInfo(model)]
        }
        if result.assetsResult != "available" { result.status = "assetsUnavailable" }
        result.warnings.append("Apple owns model asset downloads and exposes no cancellation API for an admitted download.")
        try Task.checkCancellation()
        return result
    }

    private static func contextualModel(_ request: HanlinNaturalLanguageRequest) -> NLContextualEmbedding? {
        if let id = request.modelIdentifier { return NLContextualEmbedding(modelIdentifier: id) }
        if let language = request.language { return NLContextualEmbedding(language: NLLanguage(rawValue: language)) }
        if let script = request.script { return NLContextualEmbedding(script: NLScript(rawValue: script)) }
        return nil
    }

    private static func modelInfo(_ model: NLContextualEmbedding) -> HanlinNaturalLanguageContextualModel {
        .init(modelIdentifier: model.modelIdentifier, languages: model.languages.map(\.rawValue),
            scripts: model.scripts.map(\.rawValue), revision: model.revision, dimension: model.dimension,
            maximumSequenceLength: model.maximumSequenceLength, hasAvailableAssets: model.hasAvailableAssets)
    }

    private static func makeGazetteer(_ specification: HanlinNaturalLanguageGazetteer) throws -> NLGazetteer {
        try NLGazetteer(dictionary: specification.entries,
            language: specification.language.map(NLLanguage.init(rawValue:)))
    }

    private static func textRange(_ request: HanlinNaturalLanguageRequest, text: String) throws -> Range<String.Index> {
        try request.rangeUTF16?.range(in: text) ?? text.startIndex..<text.endIndex
    }
    private static func nativeUnit(_ value: HanlinNaturalLanguageUnit) -> NLTokenUnit {
        switch value { case .word: .word; case .sentence: .sentence; case .paragraph: .paragraph; case .document: .document }
    }
    private static func nativeScheme(_ value: HanlinNaturalLanguageScheme) -> NLTagScheme {
        switch value {
        case .tokenType: .tokenType
        case .lexicalClass: .lexicalClass
        case .nameType: .nameType
        case .nameTypeOrLexicalClass: .nameTypeOrLexicalClass
        case .lemma: .lemma
        case .language: .language
        case .script: .script
        case .sentimentScore: .sentimentScore
        }
    }
    private static func nativeOptions(_ values: [HanlinNaturalLanguageTagOption]) -> NLTagger.Options {
        values.reduce(into: NLTagger.Options()) { result, value in
            switch value {
            case .omitWords: result.insert(.omitWords)
            case .omitPunctuation: result.insert(.omitPunctuation)
            case .omitWhitespace: result.insert(.omitWhitespace)
            case .omitOther: result.insert(.omitOther)
            case .joinNames: result.insert(.joinNames)
            case .joinContractions: result.insert(.joinContractions)
            }
        }
    }
}

private final class HanlinNaturalLanguageCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.withLock { cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
    func check() throws { if isCancelled { throw CancellationError() } }
}
#else
public struct HanlinAppleNaturalLanguageService: Sendable {
    public init() {}
    public static func dominantLanguage(in text: String) -> String? {
        try? dominantLanguage(in: text, inputBudget: .standard)
    }
    public static func dominantLanguage(in text: String,
                                        inputBudget: HanlinAppleNaturalLanguageInputBudget) throws -> String? {
        var request = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        request.text = text
        try inputBudget.validateInput(request)
        return nil
    }
    public func execute(_ request: HanlinNaturalLanguageRequest) async throws -> HanlinNaturalLanguageResult {
        try await execute(request, inputBudget: .standard)
    }
    public func execute(_ request: HanlinNaturalLanguageRequest,
                        inputBudget: HanlinAppleNaturalLanguageInputBudget) async throws -> HanlinNaturalLanguageResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        throw HanlinAppleDeviceServiceError.invalidRequest("NaturalLanguage_framework_unavailable")
    }
}
#endif
