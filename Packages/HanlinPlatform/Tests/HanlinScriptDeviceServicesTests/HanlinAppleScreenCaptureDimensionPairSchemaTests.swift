import Testing
import HanlinScriptDeviceServices

@Suite("Screen capture selection dimension pairing")
struct HanlinAppleScreenCaptureDimensionPairSchemaTests {
    @Test
    func publicSelectionSchemaRequiresDimensionsTogether() throws {
        let descriptor = try #require(
            HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture.request_selection")
        )
        let schema = try descriptor.requestSchemaObject()
        let dependencies = try #require(schema["dependentRequired"] as? [String: Any])
        #expect(Set(dependencies.keys) == Set(["width", "height"]))
        #expect(dependencies["width"] as? [String] == ["height"])
        #expect(dependencies["height"] as? [String] == ["width"])

        let required = try #require(schema["required"] as? [String])
        #expect(Set(required) == Set(["operation", "source"]))
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(properties["width"] != nil)
        #expect(properties["height"] != nil)

        for operation in HanlinScreenCaptureOperation.allCases where operation != .requestSelection {
            let other = try #require(
                HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture." + operation.rawValue)
            )
            let otherSchema = try other.requestSchemaObject()
            #expect(otherSchema["dependentRequired"] == nil)
        }
    }
}
