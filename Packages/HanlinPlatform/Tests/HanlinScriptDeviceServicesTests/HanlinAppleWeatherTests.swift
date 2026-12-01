import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Apple Weather contracts")
struct HanlinAppleWeatherTests {
    @Test(arguments: [
        #"{"operation":"current"}"#,
        #"{"operation":"current","coordinate":{"latitude":91,"longitude":0}}"#,
        #"{"operation":"current","coordinate":{"latitude":0,"longitude":0},"units":"guessed"}"#,
        #"{"operation":"hourly","coordinate":{"latitude":0,"longitude":0},"limit":0}"#,
        #"{"operation":"daily","coordinate":{"latitude":0,"longitude":0},"offset":-1}"#,
        #"{"operation":"hourly","coordinate":{"latitude":0,"longitude":0},"startDate":"2026-12-01T00:00:00Z"}"#,
        #"{"operation":"hourly","coordinate":{"latitude":0,"longitude":0},"startDate":"2026-12-02T00:00:00Z","endDate":"2026-12-01T00:00:00Z"}"#,
        #"{"operation":"attribution","coordinate":{"latitude":0,"longitude":0}}"#,
        #"{"operation":"current","coordinate":{"latitude":0,"longitude":0},"ignored":1}"#
    ])
    func invalidWeatherRequestsFailBeforeProvider(json: String) {
        #expect(throws: (any Error).self) { try HanlinWeatherOperationRequest.decode(json) }
    }

    @Test
    func callerChoosesPageSizeAndNativeInterval() throws {
        let request = try HanlinWeatherOperationRequest.decode(
            #"{"operation":"hourly","coordinate":{"latitude":31.778,"longitude":35.235},"limit":5000,"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}"#
        )
        #expect(request.limit == 5000)
        #expect(try #require(request.endDate).timeIntervalSince(try #require(request.startDate)) == 86_400)
        for operation in HanlinWeatherOperation.allCases {
            let record = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "weather." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(record.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
        }
    }

    #if os(iOS)
    @Test
    func measurementConversionsPreserveDimensionsAndExplicitUnits() {
        let metric = HanlinAppleWeatherConverter(units: .metric)
        let imperial = HanlinAppleWeatherConverter(units: .imperial)
        let freezing = Measurement(value: 273.15, unit: UnitTemperature.kelvin)
        #expect(abs(metric.temperature(freezing).value) < 0.000_001)
        #expect(abs(imperial.temperature(freezing).value - 32) < 0.000_001)
        #expect(imperial.temperature(freezing).unit == "fahrenheit")
        #expect(abs(metric.speed(.init(value: 10, unit: .metersPerSecond)).value - 36) < 0.000_001)
        #expect(abs(metric.precipitationIntensity(.init(value: 0.000002, unit: .kilometersPerHour)).value - 2) < 0.000_001)
        #expect(abs(imperial.precipitationAmount(.init(value: 25.4, unit: .millimeters)).value - 1) < 0.000_001)
        #expect(abs(metric.speed(.init(value: 1, unit: .knots)).value - 1.852) < 0.000_001)
        #expect(abs(metric.speed(.init(value: 60, unit: .milesPerHour)).value - 96.56064) < 0.000_001)
        #expect(abs(imperial.precipitationIntensity(.init(value: 0.0000254, unit: .kilometersPerHour)).value - 1) < 0.000_001)
        let callerUnit = UnitSpeed(symbol: "custom", converter: UnitConverterLinear(coefficient: 2))
        #expect(abs(metric.speed(.init(value: 5, unit: callerUnit)).value - 36) < 0.000_001)
    }

    @Test
    func cancellationPreventsWeatherProviderCall() async throws {
        let service = HanlinAppleWeatherService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .attribution))
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled weather operation must not contact provider")
        } catch is CancellationError {}
    }
    #endif
}
