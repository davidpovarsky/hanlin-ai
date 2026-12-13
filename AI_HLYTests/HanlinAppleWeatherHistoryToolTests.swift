import Foundation
import Testing
import HanlinLocalization
import HanlinScriptDeviceServices
@testable import AI_Hanlin

/// Projection fixtures only; no live WeatherKit response, account or network
/// observation is claimed by these original App tests.
@MainActor
@Suite("Original Weather history Tool presentation")
struct HanlinAppleWeatherHistoryToolTests {
    @Test(arguments: ["current", "hourly", "daily", "minute", "alerts", "availability", "attribution", "forecast"])
    func originalForecastOperationsDoNotSynthesizeHistoricalCards(_ operation: String) throws {
        let result = try Self.result(operation)
        #expect(try AppleNativeTool.weatherHistoryDetailBlocks(result).isEmpty)
    }

    @Test func summaryArraysKeepIndependentOrderMeasurementsAndOccurrences() throws {
        let low = Self.measurement(-3.125, "°C"), high = Self.measurement(18.75, "°C")
        let first = "2024-03-02T00:00:00Z", second = "2024-03-01T00:00:00Z"
        let result = try Self.result("dailySummary", payload: [
            "temperature": [
                ["date": first, "lowTemperature": low, "highTemperature": high],
                ["date": second, "lowTemperature": low, "highTemperature": high],
                ["date": first, "lowTemperature": low, "highTemperature": high]
            ],
            "precipitation": [["date": "2024-03-03T00:00:00Z",
                "precipitationAmount": Self.measurement(25.4, "mm"),
                "snowfallAmount": Self.measurement(50.8, "mm")]]
        ])
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        #expect(blocks.count == 2)
        #expect(blocks[0].items.map(\.title) == [first, second, first])
        #expect(blocks[1].items.map(\.title) == ["2024-03-03T00:00:00Z"])
        #expect(Set(blocks[0].items.map(\.id)).count == 3)
        #expect(blocks[0].items[0].body?.contains("-3.125 °C") == true)
        #expect(blocks[0].items[0].body?.contains("18.75 °C") == true)
        #expect(blocks[1].items[0].body?.contains("25.4 mm") == true)
        #expect(blocks[1].items[0].body?.contains("50.8 mm") == true)
    }

    @Test(arguments: [("hourlyStatistics", "8784"), ("dailyStatistics", "366"), ("monthlyStatistics", "12")])
    func nativePeriodIndicesRemainIndicesInsteadOfInventedDates(_ operation: String, _ index: String) throws {
        let result = try Self.result(operation, payload: Self.populatedPayload(operation))
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        #expect(blocks[0].items[0].title.hasSuffix(": " + index))
        #expect(!blocks[0].items[0].title.contains("T00:"))
        if operation == "monthlyStatistics" {
            #expect(blocks[0].items[1].title.hasSuffix(": 1"))
        }
        if operation == "hourlyStatistics" {
            #expect(blocks[0].items[0].body?.contains("-10.0 °C") == true)
            #expect(blocks[0].items[0].body?.contains("0.0 °C") == true)
            #expect(blocks[0].items[0].body?.contains("20.0 °C") == true)
        } else {
            #expect(blocks[1].items[0].body?.contains("0.375") == true)
        }
    }

    @Test(arguments: ["dailyStatistics", "monthlyStatistics"])
    func nativeBaselinesStaySeparateAndKeepRepresentedFractionalDates(_ operation: String) throws {
        var payload = Self.populatedPayload(operation)
        payload["temperatureBaselineStartDate"] = "1961-01-01T00:00:00.123456Z"
        payload["precipitationBaselineStartDate"] = "1991-01-01T00:00:00.000001Z"
        let result = try Self.result(operation, payload: payload)
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        let temperature = operation == "dailyStatistics"
            ? result.dailyStatistics!.temperatureBaselineStartDate
            : result.monthlyStatistics!.temperatureBaselineStartDate
        let precipitation = operation == "dailyStatistics"
            ? result.dailyStatistics!.precipitationBaselineStartDate
            : result.monthlyStatistics!.precipitationBaselineStartDate
        let first = try Self.dateString(temperature), second = try Self.dateString(precipitation)
        #expect(first != second && first.contains(".") && second.contains("."))
        #expect(blocks[0].keyValues.contains { $0.value == first })
        #expect(!blocks[0].keyValues.contains { $0.value == second })
        #expect(blocks[1].keyValues.contains { $0.value == second })
    }

    @Test func metadataAndPageCountsBelongToTheirOwnNativeDataset() throws {
        let firstKey = "dailySummary.temperature", secondKey = "dailySummary.precipitation"
        let result = try Self.result("dailySummary", payload: Self.populatedPayload("dailySummary"),
            metadata: [
                firstKey: Self.metadata(date: "2024-03-01T01:00:00.123456Z", latitude: 31.778),
                secondKey: Self.metadata(date: "2024-03-02T02:00:00.125Z", latitude: 32.1)
            ], totalCounts: [firstKey: 127, secondKey: 9],
            truncated: [firstKey: true, secondKey: false])
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        let first = try #require(result.metadata[firstKey]), second = try #require(result.metadata[secondKey])
        #expect(blocks[0].keyValues.contains { $0.value == "127" })
        #expect(!blocks[0].keyValues.contains { $0.value == "9" })
        #expect(blocks[1].keyValues.contains { $0.value == "9" })
        #expect(blocks[0].keyValues.contains { $0.value == "31.778" })
        #expect(blocks[1].keyValues.contains { $0.value == "32.1" })
        let firstDate = try Self.dateString(first.date), secondDate = try Self.dateString(second.date)
        #expect(blocks[0].keyValues.contains { $0.value == firstDate })
        #expect(!blocks[0].keyValues.contains { $0.value == secondDate })
        #expect(blocks[1].keyValues.contains { $0.value == secondDate })
        let expiry = try Self.dateString(first.expirationDate)
        #expect(blocks[0].keyValues.contains { $0.value == expiry })
    }

    @Test(arguments: [false, true])
    func explicitNativeTruncationFlagIsPreserved(_ truncated: Bool) throws {
        let result = try Self.result("dailySummary", payload: Self.populatedPayload("dailySummary"),
            truncated: ["dailySummary.temperature": truncated])
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        let flag = blocks[0].keyValues.first { $0.key == RuntimeL10n.appleNative("weatherHistory.truncated") }
        #expect(flag?.value == RuntimeL10n.string(truncated ? "Yes" : "No"))
        #expect(blocks[1].keyValues.count == 1)
    }

    @Test func missingMetadataDoesNotInventTotalsFreshnessOrBaselines() throws {
        let result = try Self.result("dailySummary", payload: Self.populatedPayload("dailySummary"))
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        #expect(blocks.allSatisfy { $0.keyValues.count == 1 && $0.keyValues[0].value == "1" })
    }

    @Test(arguments: ["dailySummary", "hourlyStatistics", "dailyStatistics", "monthlyStatistics"])
    func emptyReturnedDatasetsStayExplicitWithoutSyntheticRecords(_ operation: String) throws {
        var payload = Self.populatedPayload(operation)
        payload["temperature"] = [[String: Any]]()
        if operation != "hourlyStatistics" { payload["precipitation"] = [[String: Any]]() }
        let result = try Self.result(operation, payload: payload)
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        #expect(blocks.count == (operation == "hourlyStatistics" ? 1 : 2))
        #expect(blocks.allSatisfy { $0.items.isEmpty && $0.keyValues[0].value == "0" })
    }

    @Test(arguments: ["dailySummary", "hourlyStatistics", "dailyStatistics", "monthlyStatistics"])
    func absentNativeHistoricalPayloadDoesNotInventDataset(_ operation: String) throws {
        let result = try Self.result(operation)
        #expect(try AppleNativeTool.weatherHistoryDetailBlocks(result).isEmpty)
    }

    @Test(arguments: ["dailySummary", "hourlyStatistics", "dailyStatistics", "monthlyStatistics"])
    func projectionPreservesResultAndIntroducesNoNativeActions(_ operation: String) throws {
        let result = try Self.result(operation, payload: Self.populatedPayload(operation))
        let before = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        let blocks = try AppleNativeTool.weatherHistoryDetailBlocks(result)
        let after = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        #expect(before == after)
        #expect(blocks.allSatisfy { $0.actions.isEmpty && $0.items.allSatisfy { $0.actions.isEmpty && $0.url == nil } })
        #expect(blocks.allSatisfy { $0.compactItemLimit == 3 && $0.allowsExpansion == true })
    }

    private static func measurement(_ value: Double, _ unit: String) -> [String: Any] {
        ["value": value, "unit": unit]
    }

    private static func metadata(date: String, latitude: Double) -> [String: Any] {
        ["date": date, "expirationDate": "2024-03-03T03:00:00.123456Z",
         "coordinate": ["latitude": latitude, "longitude": 35.235]]
    }

    private static func populatedPayload(_ operation: String) -> [String: Any] {
        let low = measurement(-3.125, "°C"), high = measurement(18.75, "°C")
        let temperature: [String: Any] = ["averageLowTemperature": low, "averageHighTemperature": high]
        let precipitation: [String: Any] = ["averagePrecipitationProbability": 0.375,
            "averagePrecipitationAmount": measurement(25.4, "mm"),
            "averageSnowfallAmount": measurement(50.8, "mm")]
        switch operation {
        case "dailySummary":
            return ["temperature": [["date": "2024-03-01T00:00:00Z", "lowTemperature": low, "highTemperature": high]],
                    "precipitation": [["date": "2024-03-02T00:00:00Z",
                        "precipitationAmount": measurement(25.4, "mm"), "snowfallAmount": measurement(50.8, "mm")]]]
        case "hourlyStatistics":
            return ["temperature": [["hour": 8784, "percentiles": [
                "p10": measurement(-10, "°C"), "p50": measurement(0, "°C"), "p90": measurement(20, "°C")]]],
                "baselineStartDate": "1961-01-01T00:00:00Z"]
        case "dailyStatistics":
            return ["temperature": [temperature.merging(["day": 366]) { _, new in new }],
                    "precipitation": [precipitation.merging(["day": 365]) { _, new in new }],
                    "temperatureBaselineStartDate": "1961-01-01T00:00:00Z",
                    "precipitationBaselineStartDate": "1991-01-01T00:00:00Z"]
        default:
            return ["temperature": [12, 1].map { month in temperature.merging(["month": month]) { _, new in new } },
                    "precipitation": [precipitation.merging(["month": 12]) { _, new in new }],
                    "temperatureBaselineStartDate": "1961-01-01T00:00:00Z",
                    "precipitationBaselineStartDate": "1991-01-01T00:00:00Z"]
        }
    }

    private static func result(_ operation: String, payload: [String: Any]? = nil,
        metadata: [String: Any] = [:], totalCounts: [String: Int] = [:], truncated: [String: Bool] = [:]
    ) throws -> HanlinWeatherOperationResult {
        var object: [String: Any] = [
            "operation": operation, "coordinate": ["latitude": 31.778, "longitude": 35.235],
            "units": "metric", "attribution": [
                "serviceName": "Explicit test fixture", "legalPageURL": "https://example.invalid/legal",
                "squareMarkURL": "https://example.invalid/square", "combinedMarkDarkURL": "https://example.invalid/dark",
                "combinedMarkLightURL": "https://example.invalid/light", "legalAttributionText": "Fixture only; not a provider observation."
            ], "metadata": metadata, "totalCounts": totalCounts, "truncated": truncated
        ]
        if let payload { object[operation] = payload }
        return try HanlinAppleJSONValueTransport.decodedDTOData(HanlinWeatherOperationResult.self,
            from: JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
    }

    private static func dateString(_ date: Date) throws -> String {
        try JSONDecoder().decode(String.self, from: HanlinAppleJSONValueTransport.encodedDTOData(date))
    }
}
