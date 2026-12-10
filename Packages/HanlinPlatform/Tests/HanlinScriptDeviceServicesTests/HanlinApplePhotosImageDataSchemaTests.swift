import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("PhotoKit image options schema")
struct HanlinApplePhotosImageDataSchemaTests {
    @Test(arguments: [HanlinPhotosOperation.image, .imageData])
    func imageOptionsSchemaMatchesPublicAdmission(_ operation: HanlinPhotosOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "photos." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let optionsReference = try #require(properties["imageOptions"] as? [String: Any])
        #expect(optionsReference["$ref"] as? String == "#/$defs/HanlinPhotosImageOptions")
        let definitions = try #require(schema["$defs"] as? [String: Any])
        let optionsSchema = try #require(definitions["HanlinPhotosImageOptions"] as? [String: Any])
        let optionProperties = try #require(optionsSchema["properties"] as? [String: Any])
        let expectedKeys: Set<String> = operation == .imageData
            ? ["version", "networkAccessAllowed", "preferHDR"]
            : HanlinPhotosImageOptions.keys
        #expect(Set(optionProperties.keys) == expectedKeys)
        #expect(optionsSchema["additionalProperties"] as? Bool == false)
        let required = try #require(schema["required"] as? [String])
        #expect(required == ["assetID"])

        let response = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        let responseDefinitions = try #require(response["$defs"] as? [String: Any])
        let responseOptions = try #require(responseDefinitions["HanlinPhotosImageOptions"] as? [String: Any])
        let responseProperties = try #require(responseOptions["properties"] as? [String: Any])
        #expect(Set(responseProperties.keys) == HanlinPhotosImageOptions.keys)

        var options = HanlinPhotosImageOptions()
        options.version = .original
        options.networkAccessAllowed = false
        options.preferHDR = true
        var request = HanlinPhotosOperationRequest(operation: operation)
        request.assetID = "asset"
        request.imageOptions = options
        let supportedJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinPhotosOperationRequest.decode(supportedJSON)
        #expect(decoded.imageOptions?.version == .original)
        #expect(decoded.imageOptions?.networkAccessAllowed == false)
        #expect(decoded.imageOptions?.preferHDR == true)

        options.format = .jpeg
        request.imageOptions = options
        let renderJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        if operation == .imageData {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("photos:image_data_returns_native_bytes_without_render_options")) {
                try HanlinPhotosOperationRequest.decode(renderJSON)
            }
        } else {
            let rendered = try HanlinPhotosOperationRequest.decode(renderJSON)
            #expect(rendered.imageOptions?.format == .jpeg)
        }
    }
}
