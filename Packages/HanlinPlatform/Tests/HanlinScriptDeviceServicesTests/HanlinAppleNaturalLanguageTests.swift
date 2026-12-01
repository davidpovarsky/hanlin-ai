import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Natural Language native contracts and actual analysis")
struct HanlinAppleNaturalLanguageTests {
    @Test func rejectsForeignFieldsAndInvalidUTF16BeforeNativeWork() throws {
        for json in [
            #"{"operation":"detect_language","text":"Hello","vector":[1]}"#,
            #"{"operation":"tokenize","text":"🌍","rangeUTF16":{"location":1,"length":1}}"#,
            #"{"operation":"token_range","text":"🌍","indexUTF16":1}"#,
            #"{"operation":"tag","text":"Hello","schemes":[]}"#,
            #"{"operation":"tokenize","text":"Hello","unit":null}"#,
            #"{"operation":"tokenize","text":"Hello","rangeUTF16":null}"#,
            #"{"operation":"gazetteer_compile","gazetteer":{"entries":{"Name":["Hanlin"]},"language":null}}"#,
            #"{"operation":"embedding_neighbors","embeddingKind":"word","language":"en","text":"hello","vector":[1],"maximumCount":2}"#,
            #"{"operation":"contextual_vectors","language":"en","script":"Latn","text":"hello"}"#,
            #"{"operation":"gazetteer_lookup","text":"Hello","gazetteerDataBase64":"!"}"#,
            #"{"operation":"tokenize","text":"Hello","rangeUTF16":{"location":0,"length":2,"unexpected":true}}"#
        ] {
            #expect(throws: (any Error).self) { try HanlinNaturalLanguageRequest.decode(json) }
        }
    }

    @Test func directSwiftAndJSONUseTheSameOperationValidation() throws {
        var request = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        request.text = "Hello world"; request.vector = [1, 2]
        #expect(throws: (any Error).self) { try request.validate() }
        request.vector = nil; request.maximumCount = 0
        #expect(throws: (any Error).self) { try request.validate() }
        request.maximumCount = 3
        try request.validate()
    }

    #if canImport(NaturalLanguage)
    @Test func actualEnglishAndHebrewRecognitionRunIndependently() async throws {
        var english = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        english.text = "The native language service analyzes these complete English sentences on this device. Each independent request has its own language recognizer."
        english.maximumCount = 5
        var hebrew = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        hebrew.text = "שלום וברוכים הבאים. זהו משפט ארוך בעברית שמאפשר למערכת לזהות את השפה של הטקסט באופן מקומי, בלי לשלוח את המידע לשירות חיצוני."
        hebrew.maximumCount = 5
        async let en = HanlinAppleNaturalLanguageService().execute(english)
        async let he = HanlinAppleNaturalLanguageService().execute(hebrew)
        let (a, b) = try await (en, he)
        #expect(a.dominantLanguage == "en")
        #expect(b.dominantLanguage == "he")
        #expect(a.languageHypotheses?["en"] != nil)
        #expect(b.languageHypotheses?["he"] != nil)
        #expect(a.languageHypotheses?.values.allSatisfy { (0...1).contains($0) } == true)
        #expect(HanlinAppleNaturalLanguageService.dominantLanguage(in: english.text!) == a.dominantLanguage)
    }

    @Test func actualTokenRangesRoundTripHebrewEmojiAndCombiningMarks() async throws {
        let text = "שלום 🌍 עולם. Hello café e\u{301} world!"
        var request = HanlinNaturalLanguageRequest(operation: .tokenize)
        request.text = text; request.unit = .word
        let result = try await HanlinAppleNaturalLanguageService().execute(request)
        let tokens = try #require(result.tokens)
        #expect(!tokens.isEmpty)
        #expect(tokens.contains { $0.text == "Hello" })
        #expect(tokens.contains { $0.text == "שלום" })
        for token in tokens {
            #expect(String(text[try token.rangeUTF16.range(in: text)]) == token.text)
        }
        var rangeRequest = HanlinNaturalLanguageRequest(operation: .tokenRange)
        rangeRequest.text = text; rangeRequest.unit = .word
        rangeRequest.indexUTF16 = (text as NSString).range(of: "Hello").location + 2
        let range = try await HanlinAppleNaturalLanguageService().execute(rangeRequest)
        #expect(range.tokens?.first?.text == "Hello")
    }

    @Test func actualTagSchemesAndNativeTagRangesAreReportedWithoutInvention() async throws {
        var available = HanlinNaturalLanguageRequest(operation: .availableTagSchemes)
        available.language = "en"; available.unit = .word
        let schemes = try await HanlinAppleNaturalLanguageService().execute(available)
        #expect(schemes.availableSchemes?.isEmpty == false)
        var request = HanlinNaturalLanguageRequest(operation: .tag)
        request.text = "Alice runs quickly in London."; request.language = "en"
        request.schemes = [.tokenType, .lexicalClass, .lemma]
        request.options = [.omitWhitespace, .omitPunctuation]
        let result = try await HanlinAppleNaturalLanguageService().execute(request)
        let tokens = try #require(result.tokens)
        #expect(tokens.contains { $0.scheme == "tokenType" && $0.text == "Alice" && $0.tag != nil })
        for token in tokens {
            #expect(String(request.text![try token.rangeUTF16.range(in: request.text!)]) == token.text)
        }
        var hypothesis = HanlinNaturalLanguageRequest(operation: .tagHypotheses)
        hypothesis.text = request.text; hypothesis.language = "en"
        hypothesis.scheme = .lexicalClass; hypothesis.indexUTF16 = 6; hypothesis.maximumCount = 3
        let response = try await HanlinAppleNaturalLanguageService().execute(hypothesis)
        #expect(response.tokens?.first?.hypotheses?.isEmpty == false)
    }

    @Test func actualGazetteerBytesReopenAndFindHebrewAndEnglishSurfaceForms() async throws {
        let data = HanlinNaturalLanguageGazetteer(entries: ["Project": ["Hanlin", "הנלין"]],
                                                  language: "he")
        var compile = HanlinNaturalLanguageRequest(operation: .gazetteerCompile)
        compile.gazetteer = data
        let encoded = try await HanlinAppleNaturalLanguageService().execute(compile)
        let bytes = try #require(encoded.gazetteerDataBase64)
        #expect(Data(base64Encoded: bytes)?.isEmpty == false)
        for text in ["Hanlin", "הנלין"] {
            var lookup = HanlinNaturalLanguageRequest(operation: .gazetteerLookup)
            lookup.gazetteerDataBase64 = bytes; lookup.text = text
            let found = try await HanlinAppleNaturalLanguageService().execute(lookup)
            #expect(found.gazetteerLabel == "Project")
        }
    }

    @Test func embeddingAvailabilityUsesTheActualInstalledModel() async throws {
        var request = HanlinNaturalLanguageRequest(operation: .embeddingInfo)
        request.embeddingKind = .word; request.language = "en"
        let info = try await HanlinAppleNaturalLanguageService().execute(request)
        let model = try #require(info.embedding)
        if model.available {
            #expect((model.dimension ?? 0) > 0)
            request.operation = .embeddingVector; request.text = "language"
            let vector = try await HanlinAppleNaturalLanguageService().execute(request)
            #expect(vector.vector?.count == model.dimension)
            #expect(vector.vector?.allSatisfy(\.isFinite) == true)
            request.operation = .embeddingDistance; request.otherText = "language"
            let distance = try await HanlinAppleNaturalLanguageService().execute(request)
            #expect(abs(try #require(distance.distance)) < 0.0001)
            request.operation = .embeddingNeighbors; request.otherText = nil
            request.maximumCount = 3
            let neighbors = try await HanlinAppleNaturalLanguageService().execute(request)
            #expect((neighbors.neighbors?.count ?? 0) <= 3)
            #expect(neighbors.neighbors?.isEmpty == false)
        } else {
            #expect(info.status == "unavailable")
            #expect(model.dimension == nil)
        }
    }

    @Test func contextualDiscoveryDoesNotPretendMissingAssetsAreLoaded() async throws {
        let discovery = try await HanlinAppleNaturalLanguageService().execute(
            .init(operation: .contextualModels))
        let models = try #require(discovery.contextualModels)
        for model in models {
            #expect(!model.modelIdentifier.isEmpty)
            #expect(model.dimension > 0 && model.maximumSequenceLength > 0)
        }
        if let unavailable = models.first(where: { !$0.hasAvailableAssets }) {
            var request = HanlinNaturalLanguageRequest(operation: .contextualVectors)
            request.modelIdentifier = unavailable.modelIdentifier
            request.text = "The model assets have not been requested by this test."
            let response = try await HanlinAppleNaturalLanguageService().execute(request)
            #expect(response.status == "assetsUnavailable")
            #expect(response.tokens == nil)
            #expect(response.contextualModels?.first?.hasAvailableAssets == false)
        }
    }

    @Test func cancellationIsCheckedBeforeNativeAnalysis() async throws {
        let task = Task {
            // Exercise the service's actual entry with a cancelled owning task.
            withUnsafeCurrentTask { $0?.cancel() }
            var request = HanlinNaturalLanguageRequest(operation: .detectLanguage)
            request.text = "This analysis must never begin after its owner cancels."
            return try await HanlinAppleNaturalLanguageService().execute(request)
        }
        do { _ = try await task.value; Issue.record("Cancelled request returned a result.") }
        catch is CancellationError {}
    }
    #endif
}

@Suite("UTF-16 scalar boundaries survive Foundation bridging")
struct HanlinNaturalLanguageUTF16BoundaryTests {
    @Test func surrogateInteriorsAreRejectedForNativeBridgedAndJSONStrings() throws {
        for (source, interior) in [("🌍", 1), ("A😀B", 2), ("אָב🌍Z", 4)] {
            let decoded = try JSONDecoder().decode(String.self, from: JSONEncoder().encode(source))
            for text in [source, (source as NSString) as String, decoded] {
                for range in [
                    HanlinNaturalLanguageRange(location: interior, length: 0),
                    HanlinNaturalLanguageRange(location: interior, length: 1),
                    HanlinNaturalLanguageRange(location: interior - 1, length: 1)
                ] {
                    #expect(throws: (any Error).self) { try range.range(in: text) }
                }
                let full = try HanlinNaturalLanguageRange(location: interior - 1, length: 2).range(in: text)
                #expect(String(text[full]).unicodeScalars.count == 1)
                #expect(String(text[full]).utf16.count == 2)
                let end = try HanlinNaturalLanguageRange(location: text.utf16.count, length: 0).range(in: text)
                #expect(end.lowerBound == text.endIndex && end.upperBound == text.endIndex)
            }
        }
    }

    @Test func overflowingOffsetsAreRejectedBeforeIndexArithmetic() {
        for range in [
            HanlinNaturalLanguageRange(location: Int.max, length: 1),
            HanlinNaturalLanguageRange(location: 1, length: Int.max),
            HanlinNaturalLanguageRange(location: -1, length: 1),
            HanlinNaturalLanguageRange(location: 0, length: -1)
        ] {
            #expect(throws: (any Error).self) { try range.range(in: "🌍") }
        }
    }
}
