import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Original NaturalLanguage input admission")
struct HanlinAppleNaturalLanguageInputAdmissionTests {
    private func expectAdmission(_ reason: String, _ body: () throws -> Void) {
        do { try body(); Issue.record("Admission unexpectedly accepted the input.") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let actual) {
            #expect(actual == "natural_language:" + reason)
        } catch { Issue.record("Unexpected error: \(error)") }
    }

    @Test(arguments: 0..<6)
    func rejectsInvalidTrustedPoliciesBeforeAnyInput(_ field: Int) {
        var budget = HanlinAppleNaturalLanguageInputBudget.standard
        switch field {
        case 0: budget.maximumStringUTF8Bytes = 0
        case 1: budget.maximumTotalStringUTF8Bytes = -1
        case 2: budget.maximumGazetteerDataBytes = 0
        case 3: budget.maximumCollectionElements = 0
        case 4: budget.maximumRequestJSONBytes = 0
        default: budget.maximumGazetteerDataBytes = Int.max
        }
        expectAdmission(field == 5 ? "input_policy_encoded_byte_limit_overflow" : "input_policy_must_be_positive") {
            try budget.validateWireByteCount(0)
        }
    }

    @Test(arguments: [0, 32, 33, -1])
    func publicWireAdmissionHasAnExactNonnegativeBoundary(_ count: Int) throws {
        let budget = HanlinAppleNaturalLanguageInputBudget(maximumRequestJSONBytes: 32)
        if (0...32).contains(count) { try budget.validateWireByteCount(count) }
        else { expectAdmission("input_request_byte_limit_exceeded") { try budget.validateWireByteCount(count) } }
    }

    @Test(arguments: [String(repeating: "!", count: 33), String(repeating: "🌍", count: 9)])
    func oversizedInvalidWireIsRejectedBeforeJSONParsing(_ wire: String) {
        let budget = HanlinAppleNaturalLanguageInputBudget(maximumRequestJSONBytes: 32)
        expectAdmission("input_request_byte_limit_exceeded") {
            _ = try HanlinNaturalLanguageRequest.decode(wire, inputBudget: budget)
        }
    }

    @Test(arguments: ["שלום", "e\u{301}", "🌍"])
    func semanticStringsCountExactUTF8BytesWithoutChangingText(_ text: String) throws {
        var request = HanlinNaturalLanguageRequest(operation: .tokenize)
        request.text = text
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: text.utf8.count)
        try request.validate(inputBudget: budget)
        #expect(request.text == text)
        budget.maximumStringUTF8Bytes -= 1
        expectAdmission("input_string_byte_limit_exceeded") { try request.validate(inputBudget: budget) }
    }

    @Test(arguments: 0..<3)
    func repeatedValuesConsumeTheOriginalAggregateAllowance(_ fixture: Int) throws {
        var request: HanlinNaturalLanguageRequest
        let expected: Int
        switch fixture {
        case 0:
            request = .init(operation: .embeddingDistance)
            request.text = "same"; request.otherText = "same"
            request.language = "en"; request.embeddingKind = .word
            expected = 10
        case 1:
            request = .init(operation: .gazetteerCompile)
            request.gazetteer = .init(entries: ["T": ["same", "same"]], language: "en")
            expected = 11
        default:
            request = .init(operation: .tag)
            request.text = "x"; request.schemes = [.nameType]
            let entry = HanlinNaturalLanguageGazetteer(entries: ["Tag": ["repeated"]], language: "en")
            request.gazetteers = [entry, entry]
            expected = 27
        }
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumTotalStringUTF8Bytes: expected)
        try request.validate(inputBudget: budget)
        budget.maximumTotalStringUTF8Bytes -= 1
        expectAdmission("input_total_string_byte_limit_exceeded") { try request.validate(inputBudget: budget) }
    }

    @Test(arguments: 0..<6)
    func nestedCollectionsAndVectorsShareOneCumulativeCounter(_ fixture: Int) throws {
        var request: HanlinNaturalLanguageRequest
        let expected: Int
        switch fixture {
        case 0:
            request = .init(operation: .embeddingNeighbors)
            request.language = "en"; request.embeddingKind = .word
            request.vector = [0, 1, 2, 3]; request.maximumCount = 1
            expected = 4
        case 1:
            request = .init(operation: .gazetteerCompile)
            request.gazetteer = .init(entries: ["A": ["one", "two"], "B": ["three"]])
            expected = 5
        case 2:
            request = .init(operation: .detectLanguage)
            request.text = "x"; request.languageHints = ["en": 1, "he": 0]
            request.languageConstraints = ["en", "he"]
            expected = 4
        case 3:
            request = .init(operation: .tag)
            request.text = "x"; request.schemes = [.tokenType, .lexicalClass]
            request.options = [.omitWhitespace]
            request.gazetteers = [.init(entries: ["A": ["one"]])]
            expected = 6
        case 4:
            request = .init(operation: .contextualModels)
            request.languages = ["en", "he"]; request.scripts = ["Latn"]
            expected = 3
        default:
            request = .init(operation: .tagHypotheses)
            request.text = "x"; request.scheme = .nameType
            request.indexUTF16 = 0; request.maximumCount = 1
            let entry = HanlinNaturalLanguageGazetteer(entries: ["A": ["one"]])
            request.gazetteers = [entry, entry]
            expected = 6
        }
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumCollectionElements: expected)
        try request.validate(inputBudget: budget)
        budget.maximumCollectionElements -= 1
        expectAdmission("input_collection_limit_exceeded") { try request.validate(inputBudget: budget) }
    }

    @Test(arguments: 0..<2)
    func typedAdmissionPrecedesFoundationEncoderAllocationAndErrors(_ fixture: Int) {
        var request = HanlinNaturalLanguageRequest(operation: .embeddingNeighbors)
        request.language = "en"; request.embeddingKind = .word; request.maximumCount = 1
        request.vector = [.nan, 0, 1]
        var budget = HanlinAppleNaturalLanguageInputBudget.standard
        let reason: String
        if fixture == 0 {
            budget.maximumCollectionElements = 2
            reason = "input_collection_limit_exceeded"
        } else {
            request.text = String(repeating: "a", count: 5)
            budget.maximumStringUTF8Bytes = 4
            reason = "input_string_byte_limit_exceeded"
        }
        // JSONEncoder would throw invalidValue for NaN. The actual production
        // admission must report its resource rejection before invoking it.
        expectAdmission(reason) { try request.validate(inputBudget: budget) }
    }

    @Test(arguments: [2, 3, 4])
    func compiledGazetteerUsesBinaryAndExactDecodedByteBoundaries(_ byteCount: Int) throws {
        let encoded = Data(repeating: 255, count: byteCount).base64EncodedString()
        var request = HanlinNaturalLanguageRequest(operation: .gazetteerLookup)
        request.text = "x"; request.gazetteerDataBase64 = encoded
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: 1,
            maximumTotalStringUTF8Bytes: 1, maximumGazetteerDataBytes: byteCount)
        #expect(encoded.utf8.count > budget.maximumStringUTF8Bytes)
        try request.validate(inputBudget: budget)
        budget.maximumGazetteerDataBytes -= 1
        expectAdmission(byteCount == 4 ? "input_gazetteer_encoded_byte_limit_exceeded" : "input_gazetteer_byte_limit_exceeded") {
            try request.validate(inputBudget: budget)
        }
    }

    @Test(arguments: ["////", "AA==", "AAA=", "", "!", "YQ", "YQ==\n"])
    func admittedBase64RetainsActualFoundationValidityRules(_ encoded: String) throws {
        var request = HanlinNaturalLanguageRequest(operation: .gazetteerLookup)
        request.text = "x"; request.gazetteerDataBase64 = encoded
        let budget = HanlinAppleNaturalLanguageInputBudget(maximumGazetteerDataBytes: 16)
        if let decoded = Data(base64Encoded: encoded), !decoded.isEmpty {
            try request.validate(inputBudget: budget)
        } else {
            expectAdmission("invalid_gazetteer_data") { try request.validate(inputBudget: budget) }
        }
    }

    @Test func slashHeavyBinaryFitsTheExactCanonicalWireBoundary() throws {
        var request = HanlinNaturalLanguageRequest(operation: .gazetteerLookup)
        request.text = "x"; request.gazetteerDataBase64 = "////"
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        let bytes = try encoder.encode(request)
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: 1,
            maximumTotalStringUTF8Bytes: 1, maximumGazetteerDataBytes: 3,
            maximumRequestJSONBytes: bytes.count)
        try request.validate(inputBudget: budget)
        let wire = String(decoding: bytes, as: UTF8.self)
        let decoded = try HanlinNaturalLanguageRequest.decode(wire, inputBudget: budget)
        #expect(decoded.gazetteerDataBase64 == "////")
        budget.maximumRequestJSONBytes -= 1
        expectAdmission("input_request_byte_limit_exceeded") {
            _ = try HanlinNaturalLanguageRequest.decode(wire, inputBudget: budget)
        }
    }

    @Test func requestJSONCannotGrantItsOwnLargerBudget() {
        let wire = #"{"operation":"detect_language","text":"ok","inputBudget":{"maximumStringUTF8Bytes":999999999}}"#
        do { _ = try HanlinNaturalLanguageRequest.decode(wire); Issue.record("Serialized policy was accepted.") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            #expect(reason == "invalid_natural_language_operation_or_fields")
        } catch { Issue.record("Unexpected error: \(error)") }
    }

    @Test func originalPublicSymbolsForwardToTheTrustedDefault() throws {
        let decode: (String) throws -> HanlinNaturalLanguageRequest = HanlinNaturalLanguageRequest.decode
        let service = HanlinAppleNaturalLanguageService()
        let execute: (HanlinNaturalLanguageRequest) async throws -> HanlinNaturalLanguageResult = service.execute
        let recognize: (String) -> String? = HanlinAppleNaturalLanguageService.dominantLanguage
        _ = execute; _ = recognize
        let request = try decode(#"{"operation":"tokenize","text":"longer"}"#)
        try request.validate()
        let strict = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: 5)
        expectAdmission("input_string_byte_limit_exceeded") { try request.validate(inputBudget: strict) }
        try request.validate(inputBudget: .init(maximumStringUTF8Bytes: 6))
    }

    #if canImport(NaturalLanguage)
    @Test func actualTokenizerPreservesUTF16GeometryAtExactInputLimit() async throws {
        let text = "בדיקה 🧭 Hanlin"
        var request = HanlinNaturalLanguageRequest(operation: .tokenize)
        request.text = text; request.unit = .word
        let budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: text.utf8.count,
            maximumTotalStringUTF8Bytes: text.utf8.count)
        let result = try await HanlinAppleNaturalLanguageService().execute(request, inputBudget: budget)
        let tokens = try #require(result.tokens)
        #expect(tokens.contains { $0.text == "Hanlin" })
        #expect(tokens.contains { $0.text == "בדיקה" })
        for token in tokens {
            let original = try token.rangeUTF16.range(in: text)
            #expect(String(text[original]) == token.text)
        }
        #expect(request.text == text)
    }

    @Test func actualCompiledGazetteerReopensWithIndependentBinaryAllowance() async throws {
        var compile = HanlinNaturalLanguageRequest(operation: .gazetteerCompile)
        compile.gazetteer = .init(entries: ["Project": ["Hanlin", "הנלין"]], language: "he")
        let compiled = try await HanlinAppleNaturalLanguageService().execute(compile,
            inputBudget: .init(maximumCollectionElements: 3))
        let encoded = try #require(compiled.gazetteerDataBase64)
        let data = try #require(Data(base64Encoded: encoded))
        #expect(!data.isEmpty)
        var lookup = HanlinNaturalLanguageRequest(operation: .gazetteerLookup)
        lookup.text = "Hanlin"; lookup.gazetteerDataBase64 = encoded
        var budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: 6,
            maximumTotalStringUTF8Bytes: 6, maximumGazetteerDataBytes: data.count)
        #expect(encoded.utf8.count > budget.maximumStringUTF8Bytes)
        let found = try await HanlinAppleNaturalLanguageService().execute(lookup, inputBudget: budget)
        #expect(found.gazetteerLabel == "Project")
        budget.maximumGazetteerDataBytes -= 1
        do { try lookup.validate(inputBudget: budget); Issue.record("Oversized native bytes were accepted.") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            #expect(reason.hasPrefix("natural_language:input_gazetteer_"))
        }
    }

    @Test func legacyRecognizerRetainsAcceptedBehaviorAndReportsNewOverloadRejection() throws {
        let text = "This original native language recognizer still processes an admitted English sentence."
        let budget = HanlinAppleNaturalLanguageInputBudget(maximumStringUTF8Bytes: text.utf8.count,
            maximumTotalStringUTF8Bytes: text.utf8.count)
        let original = HanlinAppleNaturalLanguageService.dominantLanguage(in: text)
        let explicit = try HanlinAppleNaturalLanguageService.dominantLanguage(in: text, inputBudget: budget)
        #expect(original == "en")
        #expect(explicit == original)
        expectAdmission("input_string_byte_limit_exceeded") {
            _ = try HanlinAppleNaturalLanguageService.dominantLanguage(in: text,
                inputBudget: .init(maximumStringUTF8Bytes: 1))
        }
        let rejected = String(repeating: "a", count: HanlinAppleNaturalLanguageInputBudget.standard.maximumStringUTF8Bytes + 1)
        #expect(HanlinAppleNaturalLanguageService.dominantLanguage(in: rejected) == nil)
    }

    @Test func cancellationPrecedesPolicyValidationAndNativeEntry() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleNaturalLanguageService().execute(.init(operation: .tokenize),
                inputBudget: .init(maximumStringUTF8Bytes: 0))
        }
        do { _ = try await task.value; Issue.record("Cancelled owner produced a result.") }
        catch is CancellationError {}
    }
    #endif
}
