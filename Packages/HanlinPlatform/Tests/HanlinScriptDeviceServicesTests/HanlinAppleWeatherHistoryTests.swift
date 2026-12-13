import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import WeatherKit
#endif

@Suite("Original WeatherKit historical summaries and statistics")
struct HanlinAppleWeatherHistoryTests {
    @Test(arguments: [HanlinWeatherOperation.dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics])
    func omittedDatesRetainTheNativeDefaultQuery(operation: HanlinWeatherOperation) throws {
        let json = #"{"operation":"\#(operation.rawValue)","coordinate":{"latitude":31.778,"longitude":35.235}}"#
        let value = try HanlinWeatherOperationRequest.decode(json)
        #expect(value.operation == operation && value.units == nil)
        #expect(value.startDate == nil && value.endDate == nil && value.limit == nil && value.offset == nil)
    }

    @Test(arguments: [HanlinWeatherOperation.dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics])
    func explicitIntervalsKeepTheirInstantsAndIndependentPaging(operation: HanlinWeatherOperation) throws {
        let json = #"{"operation":"\#(operation.rawValue)","coordinate":{"latitude":0,"longitude":0},"units":"imperial","startDate":"2024-02-29T02:00:00.125+02:00","endDate":"2024-03-01T00:00:00.125Z","limit":5000,"offset":1}"#
        let value = try HanlinWeatherOperationRequest.decode(json)
        let start = try #require(value.startDate), end = try #require(value.endDate)
        #expect(start == Date(timeIntervalSince1970: 1_709_164_800.125))
        #expect(end.timeIntervalSince(start) == 86_400)
        #expect(value.units == .imperial && value.limit == 5000 && value.offset == 1)
    }

    @Test(arguments: [
        #"{"operation":"dailySummary"}"#,
        #"{"operation":"hourlyStatistics"}"#,
        #"{"operation":"dailyStatistics"}"#,
        #"{"operation":"monthlyStatistics"}"#,
        #"{"operation":"dailySummary","coordinate":{"latitude":91,"longitude":0}}"#,
        #"{"operation":"dailyStatistics","coordinate":{"latitude":0,"longitude":181}}"#,
        #"{"operation":"monthlyStatistics","coordinate":{"latitude":0,"longitude":0,"scope":"granted"}}"#,
        #"{"operation":"dailySummary","coordinate":{"latitude":0,"longitude":0},"startDate":"2024-02-01T00:00:00Z"}"#,
        #"{"operation":"hourlyStatistics","coordinate":{"latitude":0,"longitude":0},"endDate":"2024-02-01T00:00:00Z"}"#,
        #"{"operation":"dailyStatistics","coordinate":{"latitude":0,"longitude":0},"startDate":"2024-03-01T00:00:00Z","endDate":"2024-02-01T00:00:00Z"}"#,
        #"{"operation":"monthlyStatistics","coordinate":{"latitude":0,"longitude":0},"startDate":"2024-02-01T00:00:00Z","endDate":"2024-02-01T00:00:00Z"}"#,
        #"{"operation":"dailySummary","coordinate":{"latitude":0,"longitude":0},"startDate":"2024-02-01T00:00:00","endDate":"2024-03-01T00:00:00Z"}"#,
        #"{"operation":"hourlyStatistics","coordinate":{"latitude":0,"longitude":0},"limit":0}"#,
        #"{"operation":"dailyStatistics","coordinate":{"latitude":0,"longitude":0},"offset":-1}"#,
        #"{"operation":"monthlyStatistics","coordinate":{"latitude":0,"longitude":0},"canPresentUI":true}"#,
        #"{"operation":"dailySummary","coordinate":{"latitude":0,"longitude":0},"units":"nativeGuess"}"#
    ])
    func invalidHistoryRequestsFailBeforeProvider(json: String) {
        #expect(throws: (any Error).self) { try HanlinWeatherOperationRequest.decode(json) }
    }

    @Test(arguments: [HanlinWeatherOperation.dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics])
    func originalCatalogBindsEachHistoryRequestAndClosedResponse(operation: HanlinWeatherOperation) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "weather." + operation.rawValue))
        #expect(entry.requiredEntitlements == ["com.apple.developer.weatherkit"])
        let request = try entry.requestSchemaObject()
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys)
        #expect(request["additionalProperties"] as? Bool == false)
        let pairs = try #require(request["dependentRequired"] as? [String: [String]])
        #expect(pairs["startDate"] == ["endDate"] && pairs["endDate"] == ["startDate"])
        let response = try Self.object(entry.responseSchemaJSON)
        let fields = try #require(response["properties"] as? [String: Any])
        let required = try #require(response["required"] as? [String])
        #expect(fields[operation.rawValue] != nil && required.contains(operation.rawValue))
        #expect(fields["current"] == nil && fields["hourly"] == nil && fields["forecast"] == nil)
        #expect(response["additionalProperties"] as? Bool == false)
        let definitions = try #require(response["$defs"] as? [String: Any])
        #expect(definitions["HanlinAppleWeatherMeasurement"] != nil)
        #expect(definitions["HanlinAppleWeatherCurrent"] == nil)
    }

    @Test(arguments: [0.0, 0.125, 0.123456, 0.000001])
    func canonicalDTOCodecRetainsDistinctBaselinesAndFractionalDates(fraction: Double) throws {
        let baseline = Date(timeIntervalSince1970: 1_709_164_800).addingTimeInterval(fraction)
        let measurement = HanlinAppleWeatherMeasurement(value: 1, unit: "millimeters")
        let result = HanlinAppleWeatherDailyStatistics(
            temperature: [],
            precipitation: [.init(day: 366, averagePrecipitationProbability: 0.375,
                                   averagePrecipitationAmount: measurement, averageSnowfallAmount: measurement)],
            temperatureBaselineStartDate: baseline,
            precipitationBaselineStartDate: baseline.addingTimeInterval(-86_400)
        )
        let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        let replay = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleWeatherDailyStatistics.self, from: bytes)
        #expect(replay == result)
        #expect(replay.temperature.isEmpty && replay.precipitation.count == 1)
        #expect(replay.temperatureBaselineStartDate != replay.precipitationBaselineStartDate)
        let summary = HanlinAppleWeatherDailySummary(
            temperature: [.init(date: baseline, lowTemperature: measurement, highTemperature: measurement)],
            precipitation: []
        )
        let summaryBytes = try HanlinAppleJSONValueTransport.encodedDTOData(summary)
        let summaryReplay = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleWeatherDailySummary.self, from: summaryBytes)
        #expect(summaryReplay == summary && summaryReplay.precipitation.isEmpty)
    }

    @Test
    func unrelatedForecastEncodingDoesNotAcquireOptionalHistoryFields() throws {
        let value = Self.result(.forecast)
        let encoded = try Self.json(value)
        #expect(encoded["dailySummary"] == nil && encoded["hourlyStatistics"] == nil)
        #expect(encoded["dailyStatistics"] == nil && encoded["monthlyStatistics"] == nil)
    }

    #if os(iOS)
    @Test(arguments: [HanlinAppleWeatherUnitSystem.metric, .imperial])
    func nativeSummaryProjectionKeepsDatesAndOriginalUnitConversions(units: HanlinAppleWeatherUnitSystem) throws {
        let converter = HanlinAppleWeatherConverter(units: units)
        let nativeTemperature = try Self.dayTemperatureSummary()
        let nativePrecipitation = try Self.dayPrecipitationSummary()
        let temperature = converter.dayTemperatureSummary(nativeTemperature)
        let precipitation = converter.dayPrecipitationSummary(nativePrecipitation)
        #expect(temperature.date == nativeTemperature.date && precipitation.date == nativePrecipitation.date)
        #expect(abs(temperature.lowTemperature.value - (units == .metric ? 0 : 32)) < 0.000_001)
        #expect(abs(temperature.highTemperature.value - (units == .metric ? 20 : 68)) < 0.000_001)
        #expect(abs(precipitation.precipitationAmount.value - (units == .metric ? 25.4 : 1)) < 0.000_001)
        #expect(abs(precipitation.snowfallAmount.value - (units == .metric ? 50.8 : 2)) < 0.000_001)
        #expect(temperature.lowTemperature.unit == (units == .metric ? "celsius" : "fahrenheit"))
        #expect(precipitation.precipitationAmount.unit == (units == .metric ? "millimeters" : "inches"))
    }

    @Test(arguments: [HanlinAppleWeatherUnitSystem.metric, .imperial])
    func nativeDailyStatisticsRetainLeapYearPeriodAndProbability(units: HanlinAppleWeatherUnitSystem) throws {
        let converter = HanlinAppleWeatherConverter(units: units)
        let temperature = converter.dayTemperatureStatistics(try Self.dayTemperatureStatistics())
        let precipitation = converter.dayPrecipitationStatistics(try Self.dayPrecipitationStatistics())
        #expect(temperature.day == 366 && precipitation.day == 366)
        #expect(precipitation.averagePrecipitationProbability == 0.375)
        #expect(abs(temperature.averageLowTemperature.value - (units == .metric ? 0 : 32)) < 0.000_001)
        #expect(abs(precipitation.averageSnowfallAmount.value - (units == .metric ? 50.8 : 2)) < 0.000_001)
    }

    @Test(arguments: [HanlinAppleWeatherUnitSystem.metric, .imperial])
    func nativeHourlyStatisticsRetainLeapHourAndEveryPercentile(units: HanlinAppleWeatherUnitSystem) throws {
        let value = HanlinAppleWeatherConverter(units: units).hourTemperatureStatistics(try Self.hourTemperatureStatistics())
        #expect(value.hour == 8784)
        #expect(abs(value.percentiles.p10.value - (units == .metric ? -10 : 14)) < 0.000_001)
        #expect(abs(value.percentiles.p50.value - (units == .metric ? 0 : 32)) < 0.000_001)
        #expect(abs(value.percentiles.p90.value - (units == .metric ? 20 : 68)) < 0.000_001)
    }

    @Test(arguments: [HanlinAppleWeatherUnitSystem.metric, .imperial])
    func nativeMonthlyStatisticsKeepGregorianWrapOrder(units: HanlinAppleWeatherUnitSystem) throws {
        let converter = HanlinAppleWeatherConverter(units: units)
        let native = try [12, 1, 2].map(Self.monthTemperatureStatistics)
        let values = native.map(converter.monthTemperatureStatistics)
        let precipitation = converter.monthPrecipitationStatistics(try Self.monthPrecipitationStatistics())
        #expect(values.map(\.month) == [12, 1, 2])
        #expect(precipitation.month == 12 && precipitation.averagePrecipitationProbability == 0.375)
        #expect(abs(values[0].averageHighTemperature.value - (units == .metric ? 20 : 68)) < 0.000_001)
        #expect(abs(precipitation.averagePrecipitationAmount.value - (units == .metric ? 25.4 : 1)) < 0.000_001)
    }

    @Test(arguments: [0, 1, 3, Int.max])
    func historyUsesOriginalPagingWithoutJoiningUnequalNativeDatasets(offset: Int) throws {
        let temperatures = try [12, 1, 2].map(Self.monthTemperatureStatistics)
        let precipitation = [try Self.monthPrecipitationStatistics()]
        let request = HanlinWeatherOperationRequest(operation: .monthlyStatistics,
            coordinate: .init(latitude: 0, longitude: 0), limit: 1, offset: offset)
        try request.validate()
        let a = HanlinAppleWeatherService.page(temperatures, request: request)
        let b = HanlinAppleWeatherService.page(precipitation, request: request)
        #expect(a.total == 3 && b.total == 1)
        #expect(a.items.map(\.month) == (offset < 3 ? [temperatures[offset].month] : []))
        #expect(b.items.map(\.month) == (offset == 0 ? [12] : []))
        #expect(a.truncated)
        #expect(b.truncated == (offset != 0))
        let unbounded = HanlinAppleWeatherService.page(temperatures, request: .init(
            operation: .monthlyStatistics, coordinate: .init(latitude: 0, longitude: 0)))
        #expect(unbounded.items == temperatures && unbounded.total == 3 && !unbounded.truncated)
    }

    @Test(arguments: [HanlinWeatherOperation.dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics])
    func cancellationPreventsEachNewNativeProviderRequest(operation: HanlinWeatherOperation) async throws {
        let service = HanlinAppleWeatherService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: operation, coordinate: .init(latitude: 0, longitude: 0)))
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled history operation must not request attribution or WeatherKit data.")
        } catch is CancellationError {}
    }

    @Test
    func exportsOriginalSchemasAndActualNativeValueProjections() throws {
        var schemas: [String: Any] = [:], valid: [[String: Any]] = [], invalid: [[String: Any]] = []
        let descriptors = try Self.historyOperations.map {
            try #require(HanlinAppleCapabilityCatalog.descriptor(for: "weather." + $0.rawValue))
        }
        for entry in descriptors {
            schemas[entry.operationID] = ["request": try entry.requestSchemaObject(),
                                          "response": try Self.object(entry.responseSchemaJSON)]
        }
        let converted = try Self.projectedNativeResults()
        for operation in Self.historyOperations {
            let id = "weather." + operation.rawValue
            let request = HanlinWeatherOperationRequest(operation: operation, coordinate: .init(latitude: 31.778, longitude: 35.235))
            let requestJSON = try Self.json(request)
            valid.append(Self.fixture(id, "request", requestJSON))
            let interval = HanlinWeatherOperationRequest(operation: operation, coordinate: request.coordinate,
                units: .imperial, startDate: Self.date, endDate: Self.date.addingTimeInterval(86_400), limit: 1, offset: 1)
            valid.append(Self.fixture(id, "request", try Self.json(interval)))
            let response = try Self.json(try #require(converted[operation]))
            valid.append(Self.fixture(id, "response", response))
            let empty = try Self.json(Self.emptyResult(operation))
            valid.append(Self.fixture(id, "response", empty))
            var missing = response; missing.removeValue(forKey: operation.rawValue)
            invalid.append(Self.fixture(id, "response", missing))
            var wrongRequest = requestJSON; wrongRequest["operation"] = "forecast"
            invalid.append(Self.fixture(id, "request", wrongRequest))
            var extra = requestJSON; extra["canPresentUI"] = true
            invalid.append(Self.fixture(id, "request", extra))
            var missingCoordinate = requestJSON; missingCoordinate.removeValue(forKey: "coordinate")
            invalid.append(Self.fixture(id, "request", missingCoordinate))
            var halfInterval = requestJSON; halfInterval["startDate"] = "2024-02-29T00:00:00Z"
            invalid.append(Self.fixture(id, "request", halfInterval))
            var malformed = response
            var body = try #require(malformed[operation.rawValue] as? [String: Any])
            body["temperature"] = "not_native_values"
            malformed[operation.rawValue] = body
            invalid.append(Self.fixture(id, "response", malformed))
        }
        #expect(schemas.count == 4 && valid.count == 16 && invalid.count == 24)
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: descriptors)
        #expect(declarations.contains("\"weather.dailySummary\"") && declarations.contains("HanlinAppleWeatherTemperaturePercentiles"))
        if let output = ProcessInfo.processInfo.environment["HANLIN_WEATHER_HISTORY_OUTPUT"] {
            let directory = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: [
                "schemas": schemas, "valid": valid, "invalid": invalid,
                "provenance": "Native WeatherKit Codable fixtures projected by the original converter; no live WeatherService request."
            ], options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try data.write(to: directory.appendingPathComponent("weather-history-fixtures.json"), options: .atomic)
            try declarations.write(to: directory.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
            var ts = "import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';\n"
            for (index, item) in valid.enumerated() {
                let type = item["kind"] as? String == "request" ? "HanlinAppleParameters" : "HanlinAppleResult"
                let id = try #require(item["operationID"] as? String)
                ts += "const valid\(index): \(type)<\"\(id)\"> = \(try Self.literal(try #require(item["payload"])));\n"
            }
            for (index, item) in invalid.enumerated() where item["kind"] as? String == "response" {
                let id = try #require(item["operationID"] as? String)
                ts += "// @ts-expect-error malformed or missing native historical response\n"
                ts += "const invalid\(index): HanlinAppleResult<\"\(id)\"> = \(try Self.literal(try #require(item["payload"])));\n"
            }
            try ts.write(to: directory.appendingPathComponent("weather-history-acceptance.ts"), atomically: true, encoding: .utf8)
        }
    }

    // Explicit test data decoded into Apple's actual public Codable types.
    // These values are not live observations and are never presented as provider evidence.
    private static func native<T: Decodable>(_ type: T.Type, _ object: [String: Any]) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(type, from: data)
    }

    private static func measurement<D: Dimension>(_ value: Double, _ unit: D) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(Measurement(value: value, unit: unit)))
    }

    private static func dayTemperatureSummary() throws -> DayTemperatureSummary {
        try native(DayTemperatureSummary.self, ["date": date.timeIntervalSince1970,
            "lowTemperature": measurement(273.15, UnitTemperature.kelvin),
            "highTemperature": measurement(293.15, UnitTemperature.kelvin)])
    }
    private static func dayPrecipitationSummary() throws -> DayPrecipitationSummary {
        try native(DayPrecipitationSummary.self, ["date": date.timeIntervalSince1970,
            "precipitationAmount": measurement(25.4, UnitLength.millimeters),
            "snowfallAmount": measurement(50.8, UnitLength.millimeters)])
    }
    private static func dayTemperatureStatistics() throws -> DayTemperatureStatistics {
        try native(DayTemperatureStatistics.self, ["day": 366,
            "averageLowTemperature": measurement(273.15, UnitTemperature.kelvin),
            "averageHighTemperature": measurement(293.15, UnitTemperature.kelvin)])
    }
    private static func dayPrecipitationStatistics() throws -> DayPrecipitationStatistics {
        try native(DayPrecipitationStatistics.self, ["day": 366, "averagePrecipitationProbability": 0.375,
            "averagePrecipitationAmount": measurement(25.4, UnitLength.millimeters),
            "averageSnowfallAmount": measurement(50.8, UnitLength.millimeters)])
    }
    private static func hourTemperatureStatistics() throws -> HourTemperatureStatistics {
        try native(HourTemperatureStatistics.self, ["hour": 8784, "percentiles": [
            "p10": measurement(263.15, UnitTemperature.kelvin),
            "p50": measurement(273.15, UnitTemperature.kelvin),
            "p90": measurement(293.15, UnitTemperature.kelvin)]])
    }
    private static func monthTemperatureStatistics(_ month: Int) throws -> MonthTemperatureStatistics {
        try native(MonthTemperatureStatistics.self, ["month": month,
            "averageLowTemperature": measurement(273.15, UnitTemperature.kelvin),
            "averageHighTemperature": measurement(293.15, UnitTemperature.kelvin)])
    }
    private static func monthPrecipitationStatistics() throws -> MonthPrecipitationStatistics {
        try native(MonthPrecipitationStatistics.self, ["month": 12, "averagePrecipitationProbability": 0.375,
            "averagePrecipitationAmount": measurement(25.4, UnitLength.millimeters),
            "averageSnowfallAmount": measurement(50.8, UnitLength.millimeters)])
    }

    private static func projectedNativeResults() throws -> [HanlinWeatherOperation: HanlinWeatherOperationResult] {
        let converter = HanlinAppleWeatherConverter(units: .metric)
        var summary = result(.dailySummary)
        summary.dailySummary = .init(
            temperature: [converter.dayTemperatureSummary(try dayTemperatureSummary())],
            precipitation: [converter.dayPrecipitationSummary(try dayPrecipitationSummary())])
        var hourly = result(.hourlyStatistics)
        hourly.hourlyStatistics = .init(
            temperature: [converter.hourTemperatureStatistics(try hourTemperatureStatistics())], baselineStartDate: date)
        var daily = result(.dailyStatistics)
        daily.dailyStatistics = .init(
            temperature: [converter.dayTemperatureStatistics(try dayTemperatureStatistics())],
            precipitation: [converter.dayPrecipitationStatistics(try dayPrecipitationStatistics())],
            temperatureBaselineStartDate: date, precipitationBaselineStartDate: date.addingTimeInterval(-86_400))
        var monthly = result(.monthlyStatistics)
        monthly.monthlyStatistics = .init(
            temperature: try [12, 1].map(monthTemperatureStatistics).map(converter.monthTemperatureStatistics),
            precipitation: [converter.monthPrecipitationStatistics(try monthPrecipitationStatistics())],
            temperatureBaselineStartDate: date, precipitationBaselineStartDate: date.addingTimeInterval(-86_400))
        return [.dailySummary: summary, .hourlyStatistics: hourly, .dailyStatistics: daily, .monthlyStatistics: monthly]
    }

    private static func fixture(_ id: String, _ kind: String, _ payload: [String: Any]) -> [String: Any] {
        ["operationID": id, "kind": kind, "payload": payload]
    }
    private static func literal(_ object: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes]), as: UTF8.self)
    }
    #endif

    private static let date = Date(timeIntervalSince1970: 1_709_164_800)
    private static let historyOperations: [HanlinWeatherOperation] = [.dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics]

    private static func result(_ operation: HanlinWeatherOperation) -> HanlinWeatherOperationResult {
        .init(operation: operation, coordinate: .init(latitude: 31.778, longitude: 35.235), units: .metric,
              attribution: .init(serviceName: "Explicit test attribution fixture",
                legalPageURL: "https://example.invalid/legal", squareMarkURL: "https://example.invalid/square",
                combinedMarkDarkURL: "https://example.invalid/dark", combinedMarkLightURL: "https://example.invalid/light",
                legalAttributionText: "Fixture only; no signed WeatherKit response was requested."))
    }

    private static func emptyResult(_ operation: HanlinWeatherOperation) -> HanlinWeatherOperationResult {
        var result = result(operation)
        switch operation {
        case .dailySummary: result.dailySummary = .init(temperature: [], precipitation: [])
        case .hourlyStatistics: result.hourlyStatistics = .init(temperature: [], baselineStartDate: date)
        case .dailyStatistics:
            result.dailyStatistics = .init(temperature: [], precipitation: [], temperatureBaselineStartDate: date,
                                            precipitationBaselineStartDate: date.addingTimeInterval(-86_400))
        case .monthlyStatistics:
            result.monthlyStatistics = .init(temperature: [], precipitation: [], temperatureBaselineStartDate: date,
                                              precipitationBaselineStartDate: date.addingTimeInterval(-86_400))
        default: break
        }
        return result
    }

    private static func object(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }
    private static func json<T: Encodable>(_ value: T) throws -> [String: Any] {
        let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(value)
        return try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }
}
