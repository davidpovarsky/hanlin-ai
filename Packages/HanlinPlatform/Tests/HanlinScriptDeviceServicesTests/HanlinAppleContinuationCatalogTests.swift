import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original global Apple continuation catalog")
struct HanlinAppleContinuationCatalogTests {
    @Test(arguments: ["message_compose", "speechSynthesis", "visionTracking"])
    func originalFamiliesResolveThroughTheGlobalCatalog(family: String) throws {
        let expectedIDs: Set<String>
        let original: [HanlinAppleCapabilityDescriptor]
        switch family {
        case "message_compose":
            expectedIDs = ["message_compose.capabilities", "message_compose.prepare_mail",
                           "message_compose.prepare_message"]
            original = HanlinAppleCapabilityCatalog.messageComposeDescriptors
        case "speechSynthesis":
            expectedIDs = ["speechSynthesis.capabilities", "speechSynthesis.voices",
                           "speechSynthesis.synthesize"]
            original = HanlinAppleCapabilityCatalog.speechSynthesisOperations
                .map(HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor)
        default:
            expectedIDs = ["vision.track_object"]
            original = HanlinAppleCapabilityCatalog.visionTrackingDescriptors
        }

        let all = HanlinAppleCapabilityCatalog.operations
        #expect(Set(all.map(\.operationID)).count == all.count)
        #expect(Set(original.map(\.operationID)) == expectedIDs)
        let resolved = all.filter { expectedIDs.contains($0.operationID) }
            .sorted { $0.operationID < $1.operationID }
        #expect(Set(resolved.map(\.operationID)) == expectedIDs)
        #expect(resolved.count == expectedIDs.count)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for native in original {
            let lookup = try #require(HanlinAppleCapabilityCatalog.descriptor(for: native.operationID))
            let nativeData = try encoder.encode(native)
            let lookupData = try encoder.encode(lookup)
            #expect(lookupData == nativeData)
            let discovered = HanlinAppleCapabilityCatalog.search(.init(family: native.family))
            #expect(discovered.filter { $0.operationID == native.operationID }.count == 1)
            #expect(lookup.implementationStatus == "implemented")
            #expect(lookup.runtimeAvailability == "unknown")
            #expect(lookup.runtimeObservation == nil)
            #expect(lookup.verification["device"] == "NOT_RUN")
            #expect(lookup.exposure["agent"] == "notExposed")
            #expect(lookup.exposure["expo"] == "notExposed")

            // The global response must include the original Host projection,
            // rather than exposing a native-only shape to generated consumers.
            if native.operationID == "speechSynthesis.synthesize" {
                let response = try #require(try JSONSerialization.jsonObject(
                    with: Data(lookup.responseSchemaJSON.utf8)) as? [String: Any])
                let properties = try #require(response["properties"] as? [String: Any])
                let hostOutputs = try #require(properties["hostOutputs"] as? [String: Any])
                let item = try #require(hostOutputs["items"] as? [String: Any])
                let fields = try #require(item["properties"] as? [String: Any])
                #expect(fields["nativeReceipt"] != nil)
                #expect(fields["file"] != nil)
                #expect(fields["artifactReceipt"] != nil)
                let retry = try #require(fields["automaticRetryAllowed"] as? [String: Any])
                #expect(retry["const"] as? Bool == false)
            }
        }

        // Export the actual globally resolved descriptors. This does not invoke
        // a native service, probe authorization, or grant a consumer exposure.
        if let destination = ProcessInfo.processInfo.environment["HANLIN_APPLE_CONTINUATION_OUTPUT_DIRECTORY"] {
            let url = URL(fileURLWithPath: destination, isDirectory: true)
                .appendingPathComponent(family + ".json")
            try encoder.encode(resolved).write(to: url, options: .atomic)
        }
    }
}
