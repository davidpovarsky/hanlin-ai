import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Media metadata policy schema")
struct HanlinAppleMediaMetadataPolicySchemaTests {
    @Test(arguments: [
        HanlinMediaOperation.exportCapabilities, .exportAsset, .extractAudio, .compose
    ])
    func metadataPolicyRulesMatchPublicRequest(_ operation: HanlinMediaOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "media." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let condition = try #require(schema["if"] as? [String: Any])
        let conditionProperties = try #require(condition["properties"] as? [String: Any])
        let policy = try #require(conditionProperties["metadataPolicy"] as? [String: Any])
        #expect(condition["required"] as? [String] == ["metadataPolicy"])
        #expect(policy["enum"] as? [String] == ["replace", "merge"])
        let selected = try #require(schema["then"] as? [String: Any])
        #expect(selected["required"] as? [String] == ["metadata"])
        let otherwise = try #require(schema["else"] as? [String: Any])
        let forbidden = try #require(otherwise["not"] as? [String: Any])
        #expect(forbidden["required"] as? [String] == ["metadata"])

        func json(_ request: HanlinMediaRequest) throws -> String {
            String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        }
        func decode(_ request: HanlinMediaRequest) throws -> HanlinMediaRequest {
            try HanlinMediaRequest.decode(json(request), externalInputCount: 1)
        }
        var request = HanlinMediaRequest(operation: operation)
        if operation == .compose { request.clips = [.init(inputIndex: 0)] }

        for selectedPolicy in [HanlinMediaMetadataPolicy.replace, .merge] {
            request.metadataPolicy = selectedPolicy
            request.metadata = nil
            let missingValues = try json(request)
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("media_metadata_values_required")) {
                try HanlinMediaRequest.decode(missingValues, externalInputCount: 1)
            }
            request.metadata = []
            let accepted = try decode(request)
            #expect(accepted.metadataPolicy == selectedPolicy)
            #expect(accepted.metadata?.isEmpty == true)
        }

        let otherPolicies: [HanlinMediaMetadataPolicy?] = [nil, .preserve, .removeAll, .removeUserData]
        for otherPolicy in otherPolicies {
            request.metadataPolicy = otherPolicy
            request.metadata = []
            let forbiddenValues = try json(request)
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("media_metadata_values_require_replace_or_merge")) {
                try HanlinMediaRequest.decode(forbiddenValues, externalInputCount: 1)
            }
            request.metadata = nil
            let accepted = try decode(request)
            #expect(accepted.metadataPolicy == otherPolicy)
            #expect(accepted.metadata == nil)
        }
    }
}
