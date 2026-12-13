import Foundation
import HanlinScriptDeviceServices
import Testing

@Suite("Location locale schema matches public request admission")
struct HanlinAppleLocationLocaleSchemaTests {
    @Test(arguments: [HanlinLocationOperation.geocodeAddress, .reverseGeocode])
    func optionalLocaleMustNotBeEmpty(operation: HanlinLocationOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "location." + operation.rawValue
        ))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let locale = try #require(properties["localeIdentifier"] as? [String: Any])
        #expect(locale["type"] as? String == "string")
        // The public schema reader preserves integral JSON values as Int64.
        #expect(locale["minLength"] as? Int64 == 1)
        let required = try #require(schema["required"] as? [String])
        #expect(!required.contains("localeIdentifier"))

        let json: String
        switch operation {
        case .geocodeAddress:
            json = #"{"operation":"geocode_address","address":"Jerusalem","localeIdentifier":""}"#
        case .reverseGeocode:
            json = #"{"operation":"reverse_geocode","coordinate":{"latitude":0,"longitude":0},"localeIdentifier":""}"#
        default:
            Issue.record("Unexpected operation in the locale schema fixture")
            return
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("location_locale")) {
            _ = try HanlinLocationOperationRequest.decode(json)
        }
    }
}
