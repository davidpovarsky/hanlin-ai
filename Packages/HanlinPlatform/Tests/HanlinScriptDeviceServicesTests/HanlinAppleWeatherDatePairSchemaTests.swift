import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Apple Weather date-pair schema coherence")
struct HanlinAppleWeatherDatePairSchemaTests {
    @Test(arguments: [HanlinWeatherOperation.hourly, .daily])
    func forecastSchemasRequireTheMissingDateEndpoint(operation: HanlinWeatherOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "weather." + operation.rawValue
        ))
        let schema = try descriptor.requestSchemaObject()
        let required = try #require(schema["required"] as? [String])
        let dependencies = try #require(schema["dependentRequired"] as? [String: [String]])
        #expect(Set(required) == ["operation", "coordinate"])
        #expect(dependencies["startDate"] == ["endDate"])
        #expect(dependencies["endDate"] == ["startDate"])

        let payload: [String: Any] = [
            "operation": operation.rawValue,
            "coordinate": ["latitude": 31.778, "longitude": 35.235],
            "endDate": "2026-12-13T00:00:00+02:00"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let json = String(decoding: data, as: UTF8.self)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_date_interval_pair")) { try HanlinWeatherOperationRequest.decode(json) }
    }
}
