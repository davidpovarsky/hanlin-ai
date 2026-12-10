import Foundation

extension HanlinAppleCapabilityCatalog {
    static var naturalLanguageOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let identifiers: [String: Any] = ["type": "array", "minItems": 1, "uniqueItems": true, "items": nonempty]
        let positive: [String: Any] = ["type": "integer", "minimum": 1]
        let nonnegative: [String: Any] = ["type": "integer", "minimum": 0]
        let range = object(["location": nonnegative, "length": nonnegative], required: ["location", "length"])
        let schemes: [String: Any] = ["type": "string", "enum": HanlinNaturalLanguageScheme.allCases.map(\.rawValue)]
        let gazetteer = object([
            "entries": ["type": "object", "minProperties": 1, "additionalProperties":
                ["type": "array", "minItems": 1, "items": nonempty]],
            "language": nonempty, "scheme": schemes
        ], required: ["entries"])
        let definitions: [String: Any] = [
            "HanlinNaturalLanguageRange": range,
            "HanlinNaturalLanguageGazetteer": gazetteer,
            "HanlinNaturalLanguageToken": object([
                "text": string, "rangeUTF16": ["$ref": "#/$defs/HanlinNaturalLanguageRange"],
                "attributes": strings, "scheme": string, "tag": string,
                "hypotheses": ["type": "object", "additionalProperties": number],
                "vector": ["type": "array", "items": number]
            ], required: ["text", "rangeUTF16"]),
            "HanlinNaturalLanguageEmbeddingInfo": object([
                "kind": string, "language": string, "available": boolean,
                "dimension": integer, "vocabularySize": integer, "revision": integer,
                "currentRevision": integer, "supportedRevisions": ["type": "array", "items": integer]
            ], required: ["kind", "available", "currentRevision", "supportedRevisions"]),
            "HanlinNaturalLanguageContextualModel": object([
                "modelIdentifier": string, "languages": strings, "scripts": strings, "revision": integer,
                "dimension": integer, "maximumSequenceLength": integer, "hasAvailableAssets": boolean
            ], required: ["modelIdentifier", "languages", "scripts", "revision", "dimension", "maximumSequenceLength", "hasAvailableAssets"]),
            "HanlinNaturalLanguageNeighbor": object(["text": string, "distance": number], required: ["text", "distance"])
        ]
        var response = object([
            "operation": ["type": "string", "enum": HanlinNaturalLanguageOperation.allCases.map(\.rawValue)],
            "status": string, "dominantLanguage": string,
            "languageHypotheses": ["type": "object", "additionalProperties": number],
            "tokens": ["type": "array", "items": ["$ref": "#/$defs/HanlinNaturalLanguageToken"]],
            "rangeUTF16": ["$ref": "#/$defs/HanlinNaturalLanguageRange"],
            "availableSchemes": strings, "unavailableSchemes": strings, "assetsResult": string,
            "embedding": ["$ref": "#/$defs/HanlinNaturalLanguageEmbeddingInfo"],
            "vector": ["type": "array", "items": number], "distance": number,
            "neighbors": ["type": "array", "items": ["$ref": "#/$defs/HanlinNaturalLanguageNeighbor"]],
            "gazetteerDataBase64": ["type": "string", "contentEncoding": "base64"],
            "gazetteerLanguage": string, "gazetteerLabel": string,
            "contextualModels": ["type": "array", "items": ["$ref": "#/$defs/HanlinNaturalLanguageContextualModel"]],
            "sequenceLength": integer, "inputUTF16Length": integer,
            "coveredUTF16Range": ["$ref": "#/$defs/HanlinNaturalLanguageRange"],
            "inputMayBeTruncated": boolean, "warnings": strings
        ], required: ["operation", "status", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "text": string, "otherText": nonempty, "language": nonempty,
            "languageHints": ["type": "object", "minProperties": 1,
                "additionalProperties": ["type": "number", "minimum": 0, "maximum": 1],
                "description": "At least one weight must be positive. Language identifiers are native NLLanguage values."],
            "languageConstraints": identifiers, "maximumCount": positive,
            "unit": ["type": "string", "enum": HanlinNaturalLanguageUnit.allCases.map(\.rawValue), "default": "word"],
            "rangeUTF16": ["$ref": "#/$defs/HanlinNaturalLanguageRange"],
            "indexUTF16": nonnegative,
            "schemes": ["type": "array", "minItems": 1, "uniqueItems": true, "items": schemes],
            "scheme": schemes,
            "options": ["type": "array", "uniqueItems": true,
                "items": ["type": "string", "enum": HanlinNaturalLanguageTagOption.allCases.map(\.rawValue)]],
            "embeddingKind": ["type": "string", "enum": HanlinNaturalLanguageEmbeddingKind.allCases.map(\.rawValue)],
            "revision": positive, "vector": ["type": "array", "minItems": 1, "items": number],
            "maximumDistance": ["type": "number", "minimum": 0, "maximum": 2],
            "gazetteers": ["type": "array", "items": ["$ref": "#/$defs/HanlinNaturalLanguageGazetteer"]],
            "gazetteer": ["$ref": "#/$defs/HanlinNaturalLanguageGazetteer"],
            "gazetteerDataBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
            "modelIdentifier": nonempty, "script": nonempty, "languages": identifiers, "scripts": identifiers
        ]
        let labels: [HanlinNaturalLanguageOperation: (String, String)] = [
            .detectLanguage: ("Recognize language with native hypotheses and caller hints", "זיהוי שפה והשערות עם הנחיות שפה"),
            .tokenize: ("Tokenize words, sentences, paragraphs or documents", "חלוקה למילים, משפטים, פסקאות ומסמכים"),
            .tokenRange: ("Find a native token range at an index or range", "מציאת טווח יחידה בטקסט"),
            .tag: ("Tag grammar, names, lemmas, languages and sentiment", "תיוג דקדוק, שמות, שפות וסנטימנט"),
            .tagHypotheses: ("Inspect native tag hypotheses for a token", "בדיקת השערות תיוג ליחידת טקסט"),
            .availableTagSchemes: ("Discover tagging schemes available for a language and unit", "גילוי סכמות תיוג זמינות לשפה וליחידה"),
            .requestTagAssets: ("Request Apple's language tagging model assets", "בקשת משאבי מודל תיוג של Apple"),
            .embeddingInfo: ("Discover native word or sentence embedding model revisions", "גילוי גרסאות מודלי וקטורים למילים ומשפטים"),
            .embeddingVector: ("Compute a native word or sentence vector", "חישוב וקטור למילה או למשפט"),
            .embeddingDistance: ("Measure cosine distance using a native embedding model", "מדידת מרחק קוסינוס במודל וקטורים מקורי"),
            .embeddingNeighbors: ("Find native embedding neighbors of text or a vector", "מציאת שכנים סמנטיים לטקסט או לווקטור"),
            .gazetteerCompile: ("Compile a caller's labeled vocabulary into a native gazetteer", "הידור אוצר מילים מתויג למילון מקורי"),
            .gazetteerLookup: ("Look up exact native gazetteer labels", "חיפוש תוויות במילון מקורי"),
            .contextualModels: ("Discover contextual models, dimensions and installed assets", "גילוי מודלים הקשריים ומשאבים מותקנים"),
            .requestContextualAssets: ("Request a selected contextual model's native assets", "בקשת משאבים למודל הקשרי נבחר"),
            .contextualVectors: ("Compute contextual token vectors with explicit input coverage", "חישוב וקטורים הקשריים עם כיסוי טקסט מפורש")
        ]
        return HanlinNaturalLanguageOperation.allCases.map { operation in
            var required: [String] = []
            switch operation {
            case .detectLanguage, .tokenize, .tokenRange, .contextualVectors: required = ["text"]
            case .tag: required = ["text", "schemes"]
            case .tagHypotheses: required = ["text", "scheme", "indexUTF16", "maximumCount"]
            case .availableTagSchemes: required = ["language"]
            case .requestTagAssets: required = ["language", "scheme"]
            case .embeddingInfo: required = ["language", "embeddingKind"]
            case .embeddingVector: required = ["language", "embeddingKind", "text"]
            case .embeddingDistance: required = ["language", "embeddingKind", "text", "otherText"]
            case .embeddingNeighbors: required = ["language", "embeddingKind", "maximumCount"]
            case .gazetteerCompile: required = ["gazetteer"]
            case .gazetteerLookup: required = ["text"]
            case .contextualModels, .requestContextualAssets: break
            }
            var requestProperties = properties.filter { operation.requestKeys.contains($0.key) }
            if [.embeddingVector, .embeddingDistance, .embeddingNeighbors].contains(operation) {
                requestProperties["text"] = nonempty
            }
            var request = object(requestProperties, required: required)
            request["$defs"] = definitions
            let choices: [String]
            switch operation {
            case .tokenRange: choices = ["indexUTF16", "rangeUTF16"]
            case .embeddingNeighbors: choices = ["text", "vector"]
            case .gazetteerLookup: choices = ["gazetteer", "gazetteerDataBase64"]
            case .requestContextualAssets, .contextualVectors: choices = ["modelIdentifier", "language", "script"]
            default: choices = []
            }
            if !choices.isEmpty {
                request["oneOf"] = choices.map { selected -> [String: Any] in
                    ["required": [selected], "not": ["anyOf": choices.filter { $0 != selected }.map { ["required": [$0]] }]]
                }
            }
            let titles = labels[operation]!
            let example = naturalLanguageExample(operation)
            var descriptor = descriptor(
                operationID: "natural_language." + operation.rawValue, family: "natural_language", framework: "NaturalLanguage",
                english: titles.0, hebrew: titles.1, request: request, response: response,
                swiftSymbol: "HanlinAppleNaturalLanguageService.execute(_:)", sourceFile: "HanlinAppleNaturalLanguageService.swift",
                sideEffect: [.requestTagAssets, .requestContextualAssets].contains(operation) ? "modelAssetDownload" : "read",
                limitations: [
                    "All text offsets and lengths use UTF-16 and must align with valid boundaries in the original string.",
                    "Available languages, schemes, embedding revisions and contextual assets depend on Apple's installed models.",
                    "Missing vocabulary items or model assets have explicit notFound/unavailable/assetsUnavailable status; no fabricated vector or tag is substituted.",
                    "Apple owns admitted model downloads and exposes no cancellation API for the download itself.",
                    "Contextual models have a real native maximum sequence length. Coverage and possible truncation are returned explicitly.",
                    "No caller text-length, concurrency, neighbor-count or document-count quota is imposed by this service."
                ],
                examples: [
                    .init(consumer: "swift", language: "swift",
                          code: "let request = try HanlinNaturalLanguageRequest.decode(#\"\(example)\"#)\nlet result = try await HanlinAppleNaturalLanguageService().execute(request)",
                          verification: "sourceReviewed; native operation acceptance tracked separately")
                ])
            descriptor.presentation = [
                "activity": "nativeLanguageAnalysis", "result": "textTokensVectorsAndCoverage",
                "composer": "operationLanguageUnitAndModel", "nativeOpen": "notApplicable"
            ]
            descriptor.documentationURLs = [
                "https://developer.apple.com/documentation/naturallanguage",
                "https://developer.apple.com/documentation/naturallanguage/nltagger",
                "https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding"
            ]
            return descriptor
        }
    }

    static func naturalLanguageExample(_ operation: HanlinNaturalLanguageOperation) -> String {
        var fields: [String: Any] = ["operation": operation.rawValue]
        switch operation {
        case .detectLanguage: fields.merge(["text": "שלום עולם", "maximumCount": 3]) { _, new in new }
        case .tokenize: fields.merge(["text": "שלום עולם. Hello world.", "unit": "sentence"]) { _, new in new }
        case .tokenRange: fields.merge(["text": "Hello world", "indexUTF16": 1]) { _, new in new }
        case .tag: fields.merge(["text": "Apple is based in California.", "schemes": ["nameType", "lemma"], "options": ["omitWhitespace"]]) { _, new in new }
        case .tagHypotheses: fields.merge(["text": "Hello world", "scheme": "lexicalClass", "indexUTF16": 0, "maximumCount": 3]) { _, new in new }
        case .availableTagSchemes: fields["language"] = "he"
        case .requestTagAssets: fields.merge(["language": "he", "scheme": "nameType"]) { _, new in new }
        case .embeddingInfo: fields.merge(["language": "en", "embeddingKind": "word"]) { _, new in new }
        case .embeddingVector: fields.merge(["language": "en", "embeddingKind": "word", "text": "apple"]) { _, new in new }
        case .embeddingDistance: fields.merge(["language": "en", "embeddingKind": "word", "text": "apple", "otherText": "pear"]) { _, new in new }
        case .embeddingNeighbors: fields.merge(["language": "en", "embeddingKind": "word", "text": "apple", "maximumCount": 5]) { _, new in new }
        case .gazetteerCompile: fields["gazetteer"] = ["entries": ["Product": ["Hanlin"]], "language": "en"]
        case .gazetteerLookup: fields.merge(["text": "Hanlin", "gazetteer": ["entries": ["Product": ["Hanlin"]], "language": "en"]]) { _, new in new }
        case .contextualModels: fields["languages"] = ["he", "en"]
        case .requestContextualAssets: fields["language"] = "en"
        case .contextualVectors: fields.merge(["text": "The orchard is full of apples.", "language": "en"]) { _, new in new }
        }
        // A compact JSON literal fits the generated Swift example.
        let bytes = try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: bytes, as: UTF8.self)
    }
}
