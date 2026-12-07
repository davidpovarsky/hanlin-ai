import Foundation
import HanlinSchemaValidation
import Testing

@Suite("Original bounded schema plan without the agent runtime")
struct HanlinSchemaValidationTests {
    @Test func exactNumbersAndOriginalAssertionsRemainExact() throws {
        let plan = try HanlinSchemaValidation(schemaJSON: Data(#"{"type":"object","properties":{"n":{"const":9007199254740993},"text":{"type":"string"}},"required":["n","text"],"additionalProperties":false}"#.utf8))
        try plan.validate(argumentsJSON: Data(#"{"n":9007199254740993,"text":"שלום🙂"}"#.utf8))
        #expect(throws: HanlinSchemaValidation.Failure.invalidArguments) {
            try plan.validate(argumentsJSON: Data(#"{"n":9007199254740992,"text":"שלום🙂"}"#.utf8))
        }
        let decimal = try HanlinSchemaValidation(schemaJSON: Data(#"{"multipleOf":0.1}"#.utf8))
        try decimal.validate(argumentsJSON: Data("0.3".utf8))
        #expect(throws: HanlinSchemaValidation.Failure.invalidArguments) {
            try decimal.validate(argumentsJSON: Data("0.30000000000000000001".utf8))
        }
    }

    @Test(arguments: [#"{}"#, #"{"text":1}"#, #"{"text":"valid","extra":true}"#])
    func invalidResultsFailTheOriginalAssertions(json: String) throws {
        let plan = try HanlinSchemaValidation(schemaJSON: Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8))
        #expect(throws: HanlinSchemaValidation.Failure.invalidArguments) {
            try plan.validate(argumentsJSON: Data(json.utf8))
        }
    }

    @Test(arguments: [#"{"$ref":"https://unavailable.example/schema"}"#,
                       #"{"$schema":"https://unavailable.example/dialect","$vocabulary":{"https://unavailable.example/vocab":true}}"#])
    func originalOfflineRegistryDoesNotFetchOrWeakenUnsupportedSchemas(json: String) {
        #expect(throws: (any Error).self) { _ = try HanlinSchemaValidation(schemaJSON: Data(json.utf8)) }
    }

    @Test func originalByteLimitsRemainOnBothDocuments() throws {
        let oversized = Data(repeating: 32, count: 1_048_577)
        #expect(throws: HanlinSchemaValidation.Failure.inputTooLarge) {
            _ = try HanlinSchemaValidation(schemaJSON: oversized)
        }
        let plan = try HanlinSchemaValidation(schemaJSON: Data("true".utf8))
        #expect(throws: HanlinSchemaValidation.Failure.inputTooLarge) {
            try plan.validate(argumentsJSON: oversized)
        }
    }

    @Test func cancellationCannotProduceAValidationVerdict() async throws {
        let plan = try HanlinSchemaValidation(schemaJSON: Data("true".utf8))
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try plan.validate(argumentsJSON: Data("0".utf8))
        }
        do { try await task.value; Issue.record("Cancelled validation returned a verdict") }
        catch { #expect(error is CancellationError) }
    }
}
