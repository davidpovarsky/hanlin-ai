import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original screen capture Host transport metadata")
struct HanlinAppleScreenCaptureTransportSchemaTests {
    @Test(arguments: ["capture_frame", "stop", "stop_recording", "export_clip", "cancel"])
    func originalOutputReceiptsAreDiscoverableInTheGeneratedCatalog(_ operation: String) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "screen_capture." + operation))
        let schema = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let outputs = try #require(properties["hostOutputs"] as? [String: Any])
        let item = try #require(outputs["items"] as? [String: Any])
        #expect(item["additionalProperties"] as? Bool == false)
        let fields = try #require(item["properties"] as? [String: Any])
        let native = try #require(fields["nativeReceipt"] as? [String: Any])
        let expected = operation == "capture_frame" ? "HanlinScreenCaptureFrame" : "HanlinScreenCaptureRecording"
        #expect(native["$ref"] as? String == "#/$defs/" + expected)
        let definitions = try #require(schema["$defs"] as? [String: Any])
        #expect(definitions[expected] != nil)
        let retry = try #require(fields["automaticRetryAllowed"] as? [String: Any])
        #expect(retry["const"] as? Bool == false)
        let file = try #require(fields["file"] as? [String: Any])
        #expect((file["required"] as? [String] ?? []).contains("sha256"))
    }

    @Test func sharedProjectionIsIdempotentAndDoesNotRewriteOtherNativeFamilies() throws {
        for original in HanlinAppleCapabilityCatalog.screenCaptureDescriptors {
            let once = HanlinAppleCapabilityCatalog.screenCaptureTransportDescriptor(original)
            let twice = HanlinAppleCapabilityCatalog.screenCaptureTransportDescriptor(once)
            #expect(once.responseSchemaJSON == twice.responseSchemaJSON)
            #expect(once.limitations == twice.limitations)
        }
        let music = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "music.authorization_status"))
        let projected = HanlinAppleCapabilityCatalog.screenCaptureTransportDescriptor(music)
        #expect(projected.responseSchemaJSON == music.responseSchemaJSON)
        #expect(projected.limitations == music.limitations)
    }
}
