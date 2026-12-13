import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Shazam catalog choice schema coherence")
struct HanlinAppleShazamCatalogChoiceSchemaTests {
    @Test(arguments: [
        HanlinShazamOperation.catalogInfo,
        .matchSignature,
        .matchAudio
    ])
    func catalogBytesFollowTheExplicitChoice(operation: HanlinShazamOperation) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "shazam." + operation.rawValue))
        let schema = try entry.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let catalog = try #require(properties["catalog"] as? [String: Any])
        #expect(catalog["enum"] as? [String] == ["shazam", "custom"])
        #expect(Set(properties.keys) == operation.requestKeys)
        let required = try #require(schema["required"] as? [String])
        #expect(required.contains("catalog"))
        #expect(!required.contains("customCatalogBase64"))

        let condition = try #require(schema["if"] as? [String: Any])
        let conditionProperties = try #require(condition["properties"] as? [String: Any])
        let catalogCondition = try #require(conditionProperties["catalog"] as? [String: Any])
        #expect(catalogCondition["const"] as? String == "custom")
        #expect(condition["required"] as? [String] == ["catalog"])
        let custom = try #require(schema["then"] as? [String: Any])
        #expect(custom["required"] as? [String] == ["customCatalogBase64"])
        let apple = try #require(schema["else"] as? [String: Any])
        let forbidden = try #require(apple["not"] as? [String: Any])
        #expect(forbidden["required"] as? [String] == ["customCatalogBase64"])

        // AA== is only a nonempty request-validation fixture. This test does not
        // construct a native signature/catalog, resolve audio or contact Shazam.
        func decode(_ catalog: String, customBytes: String? = nil) throws -> HanlinShazamRequest {
            var payload: [String: Any] = ["operation": operation.rawValue, "catalog": catalog]
            if operation == .matchSignature { payload["signatureBase64"] = "AA==" }
            if let customBytes { payload["customCatalogBase64"] = customBytes }
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            return try HanlinShazamRequest.decode(String(decoding: data, as: UTF8.self),
                externalAudioProvided: operation == .matchAudio)
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("shazam_custom_catalog_required")) {
            _ = try decode("custom")
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("shazam_custom_catalog_disallowed_for_shazam")) {
            _ = try decode("shazam", customBytes: "AA==")
        }
        let accepted = try decode("shazam")
        #expect(accepted.catalog == .shazam)
        #expect(accepted.customCatalogBase64 == nil)
    }
}
