import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("NaturalLanguage embedding text schema")
struct HanlinAppleNaturalLanguageEmbeddingTextSchemaTests {
    @Test(arguments: [
        HanlinNaturalLanguageOperation.embeddingVector,
        .embeddingDistance,
        .embeddingNeighbors
    ])
    func embeddingTextSchemaMatchesPublicAdmission(_ operation: HanlinNaturalLanguageOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "natural_language." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let text = try #require(properties["text"] as? [String: Any])
        #expect(text["type"] as? String == "string")
        #expect(text["minLength"] as? Int64 == 1)
        let required = try #require(schema["required"] as? [String])
        #expect(required.contains("text") == (operation != .embeddingNeighbors))

        var request = HanlinNaturalLanguageRequest(operation: operation)
        request.language = "en"
        request.embeddingKind = .word
        request.text = ""
        if operation == .embeddingDistance { request.otherText = "pear" }
        if operation == .embeddingNeighbors { request.maximumCount = 1 }

        let invalidJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("natural_language:embedding_text_required")) {
            _ = try HanlinNaturalLanguageRequest.decode(invalidJSON)
        }

        request.text = "apple"
        let validJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinNaturalLanguageRequest.decode(validJSON)
        #expect(decoded.operation == operation && decoded.text == "apple")

        if operation == .embeddingNeighbors {
            // This is public request admission, not native model or dimension validation.
            request.text = nil
            request.vector = [1]
            let vectorJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            let vectorRequest = try HanlinNaturalLanguageRequest.decode(vectorJSON)
            #expect(vectorRequest.text == nil && vectorRequest.vector == [1])
        }
    }
}
