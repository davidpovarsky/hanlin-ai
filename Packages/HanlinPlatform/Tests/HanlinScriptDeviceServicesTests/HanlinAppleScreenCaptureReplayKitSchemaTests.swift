import Testing
import HanlinScriptDeviceServices

@Suite("Screen capture explicit ReplayKit request schema")
struct HanlinAppleScreenCaptureReplayKitSchemaTests {
    @Test
    func publicSelectionSchemaDescribesExistingReplayKitRestrictions() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture.request_selection"))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(schema["type"] as? String == "object")
        #expect(schema["additionalProperties"] as? Bool == false)
        #expect(schema["required"] as? [String] == ["operation", "source"])
        #expect(Set(properties.keys) == HanlinScreenCaptureOperation.requestSelection.requestKeys)

        let backend = try #require(properties["backend"] as? [String: Any])
        #expect(backend["type"] as? String == "string")
        #expect(backend["enum"] as? [String] == HanlinScreenCaptureBackend.allCases.map(\.rawValue))
        #expect(backend["default"] as? String == "automatic")
        let source = try #require(properties["source"] as? [String: Any])
        #expect(source["enum"] as? [String] == HanlinScreenCaptureSource.allCases.map(\.rawValue))

        let condition = try #require(schema["if"] as? [String: Any])
        #expect(Set(condition.keys) == ["properties", "required"])
        #expect(condition["required"] as? [String] == ["backend"])
        let conditionProperties = try #require(condition["properties"] as? [String: Any])
        #expect(Set(conditionProperties.keys) == ["backend"])
        #expect(conditionProperties["backend"] as? [String: String] == ["const": "replayKit"])

        let consequence = try #require(schema["then"] as? [String: Any])
        #expect(Set(consequence.keys) == ["properties", "not"])
        #expect(consequence["required"] == nil)
        let restricted = try #require(consequence["properties"] as? [String: Any])
        #expect(Set(restricted.keys) == ["source", "allowsBackgroundCapture", "capturesAudio", "showsMicrophoneControl"])
        #expect(restricted["source"] as? [String: String] == ["const": "currentApplication"])
        for name in ["allowsBackgroundCapture", "capturesAudio", "showsMicrophoneControl"] {
            let original = try #require(properties[name] as? [String: Any])
            #expect(original["type"] as? String == "boolean")
            #expect(original["default"] as? Bool == false)
            let restriction = try #require(restricted[name] as? [String: Any])
            #expect(Set(restriction.keys) == ["const"])
            #expect(restriction["const"] as? Bool == false)
        }

        let forbidden = try #require(consequence["not"] as? [String: Any])
        #expect(Set(forbidden.keys) == ["anyOf"])
        let alternatives = try #require(forbidden["anyOf"] as? [[String: Any]])
        try #require(alternatives.count == 2)
        for (alternative, name) in zip(alternatives, ["width", "height"]) {
            #expect(Set(alternative.keys) == ["required"])
            #expect(alternative["required"] as? [String] == [name])
            let original = try #require(properties[name] as? [String: Any])
            #expect(original["type"] as? String == "integer")
            #expect(original["minimum"] as? Int64 == 1)
        }
        let dependencies = try #require(schema["dependentRequired"] as? [String: Any])
        #expect(dependencies["width"] as? [String] == ["height"])
        #expect(dependencies["height"] as? [String] == ["width"])

        for operation in HanlinScreenCaptureOperation.allCases where operation != .requestSelection {
            let other = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture." + operation.rawValue))
            let otherSchema = try other.requestSchemaObject()
            #expect(otherSchema["if"] == nil)
            #expect(otherSchema["then"] == nil)
        }
    }
}
