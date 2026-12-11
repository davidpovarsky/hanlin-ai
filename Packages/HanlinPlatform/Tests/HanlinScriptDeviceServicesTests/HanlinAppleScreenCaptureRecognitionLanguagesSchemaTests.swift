import Testing
import HanlinScriptDeviceServices

@Suite("Screen capture recognition language uniqueness")
struct HanlinAppleScreenCaptureRecognitionLanguagesSchemaTests {
    @Test
    func publicRecognitionLanguagesSchemaRequiresUniqueEntries() throws {
        let descriptor = try #require(
            HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture.recognize_text")
        )
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let languages = try #require(properties["recognitionLanguages"] as? [String: Any])
        #expect(languages["type"] as? String == "array")
        #expect(languages["minItems"] as? Int64 == 1)
        #expect(languages["uniqueItems"] as? Bool == true)

        let items = try #require(languages["items"] as? [String: Any])
        #expect(items["type"] as? String == "string")
        #expect(items["minLength"] as? Int64 == 1)
        let required = try #require(schema["required"] as? [String])
        #expect(Set(required) == Set(["operation", "sessionID"]))

        for operation in HanlinScreenCaptureOperation.allCases where operation != .recognizeText {
            let other = try #require(
                HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture." + operation.rawValue)
            )
            let otherSchema = try other.requestSchemaObject()
            let otherProperties = try #require(otherSchema["properties"] as? [String: Any])
            #expect(otherProperties["recognitionLanguages"] == nil)
        }
    }
}
