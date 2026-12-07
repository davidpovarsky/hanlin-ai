import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import Testing
@testable import HanlinMiniAppShareUI

struct HanlinMiniAppOutputSchemaValidationTests {
    @Test func theOriginalEngineValidatesTheExactSelectedOutput() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        try HanlinMiniAppOutputSchemaValidation.validate(schema, .object(["text": .string("שלום🙂")]))
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema, .object(["text": .integer(1)]))
        }
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema,
                .object(["text": .string("valid"), "private": .string("not permitted")]))
        }
    }

    @Test func unsupportedSchemasCannotBeConfirmedByIgnoringTheirAssertions() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"$schema":"https://unavailable.example/dialect","$vocabulary":{"https://unavailable.example/vocab":true}}"#.utf8))
        #expect(throws: HanlinNativePresentationError.outputSchemaUnavailable) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema, .string("plausible"))
        }
    }
}
