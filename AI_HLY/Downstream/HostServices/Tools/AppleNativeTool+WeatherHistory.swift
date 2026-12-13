import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// Displays the original WeatherKit-derived datasets independently.
    /// Period indices are not converted into invented observation dates.
    static func weatherHistoryDetailBlocks(_ result: HanlinWeatherOperationResult) throws -> [NativeUIBlock] {
        switch result.operation {
        case .dailySummary:
            guard let summary = result.dailySummary else { return [] }
            return [
                try weatherHistoryDataset(result, key: "dailySummary.temperature",
                    titleKey: "weatherHistory.dailyTemperatureSummary", image: "thermometer",
                    items: weatherHistoryRows(summary.temperature, key: "dailySummary.temperature",
                        title: { try weatherHistoryDate($0.date) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.lowTemperature", weatherHistoryMeasurement($0.lowTemperature)),
                            ("weatherHistory.highTemperature", weatherHistoryMeasurement($0.highTemperature))
                        ]) })),
                try weatherHistoryDataset(result, key: "dailySummary.precipitation",
                    titleKey: "weatherHistory.dailyPrecipitationSummary", image: "cloud.rain",
                    items: weatherHistoryRows(summary.precipitation, key: "dailySummary.precipitation",
                        title: { try weatherHistoryDate($0.date) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.precipitationAmount", weatherHistoryMeasurement($0.precipitationAmount)),
                            ("weatherHistory.snowfallAmount", weatherHistoryMeasurement($0.snowfallAmount))
                        ]) }))
            ]
        case .hourlyStatistics:
            guard let statistics = result.hourlyStatistics else { return [] }
            return [
                try weatherHistoryDataset(result, key: "hourlyStatistics.temperature",
                    titleKey: "weatherHistory.hourlyTemperatureStatistics", image: "chart.line.uptrend.xyaxis",
                    items: weatherHistoryRows(statistics.temperature, key: "hourlyStatistics.temperature",
                        title: { weatherHistoryPeriod("weatherHistory.hourOfYear", $0.hour) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.percentile10", weatherHistoryMeasurement($0.percentiles.p10)),
                            ("weatherHistory.percentile50", weatherHistoryMeasurement($0.percentiles.p50)),
                            ("weatherHistory.percentile90", weatherHistoryMeasurement($0.percentiles.p90))
                        ]) }), baseline: statistics.baselineStartDate)
            ]
        case .dailyStatistics:
            guard let statistics = result.dailyStatistics else { return [] }
            return [
                try weatherHistoryDataset(result, key: "dailyStatistics.temperature",
                    titleKey: "weatherHistory.dailyTemperatureStatistics", image: "thermometer",
                    items: weatherHistoryRows(statistics.temperature, key: "dailyStatistics.temperature",
                        title: { weatherHistoryPeriod("weatherHistory.dayOfYear", $0.day) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.averageLowTemperature", weatherHistoryMeasurement($0.averageLowTemperature)),
                            ("weatherHistory.averageHighTemperature", weatherHistoryMeasurement($0.averageHighTemperature))
                        ]) }), baseline: statistics.temperatureBaselineStartDate),
                try weatherHistoryDataset(result, key: "dailyStatistics.precipitation",
                    titleKey: "weatherHistory.dailyPrecipitationStatistics", image: "cloud.rain",
                    items: weatherHistoryRows(statistics.precipitation, key: "dailyStatistics.precipitation",
                        title: { weatherHistoryPeriod("weatherHistory.dayOfYear", $0.day) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.precipitationProbability", String($0.averagePrecipitationProbability)),
                            ("weatherHistory.averagePrecipitation", weatherHistoryMeasurement($0.averagePrecipitationAmount)),
                            ("weatherHistory.averageSnowfall", weatherHistoryMeasurement($0.averageSnowfallAmount))
                        ]) }), baseline: statistics.precipitationBaselineStartDate)
            ]
        case .monthlyStatistics:
            guard let statistics = result.monthlyStatistics else { return [] }
            return [
                try weatherHistoryDataset(result, key: "monthlyStatistics.temperature",
                    titleKey: "weatherHistory.monthlyTemperatureStatistics", image: "thermometer",
                    items: weatherHistoryRows(statistics.temperature, key: "monthlyStatistics.temperature",
                        title: { weatherHistoryPeriod("weatherHistory.gregorianMonth", $0.month) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.averageLowTemperature", weatherHistoryMeasurement($0.averageLowTemperature)),
                            ("weatherHistory.averageHighTemperature", weatherHistoryMeasurement($0.averageHighTemperature))
                        ]) }), baseline: statistics.temperatureBaselineStartDate),
                try weatherHistoryDataset(result, key: "monthlyStatistics.precipitation",
                    titleKey: "weatherHistory.monthlyPrecipitationStatistics", image: "cloud.rain",
                    items: weatherHistoryRows(statistics.precipitation, key: "monthlyStatistics.precipitation",
                        title: { weatherHistoryPeriod("weatherHistory.gregorianMonth", $0.month) },
                        body: { weatherHistoryBody([
                            ("weatherHistory.precipitationProbability", String($0.averagePrecipitationProbability)),
                            ("weatherHistory.averagePrecipitation", weatherHistoryMeasurement($0.averagePrecipitationAmount)),
                            ("weatherHistory.averageSnowfall", weatherHistoryMeasurement($0.averageSnowfallAmount))
                        ]) }), baseline: statistics.precipitationBaselineStartDate)
            ]
        default:
            return []
        }
    }

    private static func weatherHistoryRows<Value>(
        _ values: [Value], key: String,
        title: (Value) throws -> String, body: (Value) -> String
    ) rethrows -> [NativeUIListItem] {
        try values.enumerated().map { index, value in
            // Source occurrence identity is local display identity, not a native
            // provider identifier, resource handle or action authority.
            .init(id: "\(key).\(index)", title: try title(value), body: body(value))
        }
    }

    private static func weatherHistoryDataset(
        _ result: HanlinWeatherOperationResult, key: String, titleKey: String,
        image: String, items: [NativeUIListItem], baseline: Date? = nil
    ) throws -> NativeUIBlock {
        var values: [(String, String)] = [("weatherHistory.returnedRecords", String(items.count))]
        if let total = result.totalCounts[key] {
            values.append(("weatherHistory.totalRecords", String(total)))
        }
        if let truncated = result.truncated[key] {
            values.append(("weatherHistory.truncated",
                RuntimeL10n.string(truncated ? "Yes" : "No")))
        }
        if let baseline {
            values.append(("weatherHistory.baselineStart", try weatherHistoryDate(baseline)))
        }
        if let metadata = result.metadata[key] {
            values.append(("weatherHistory.dataDate", try weatherHistoryDate(metadata.date)))
            values.append(("weatherHistory.expires", try weatherHistoryDate(metadata.expirationDate)))
            values.append(("weatherHistory.latitude", String(metadata.coordinate.latitude)))
            values.append(("weatherHistory.longitude", String(metadata.coordinate.longitude)))
        }
        return .init(type: .card, title: RuntimeL10n.appleNative(titleKey), systemImage: image,
            items: items, keyValues: values.map {
                .init(key: RuntimeL10n.appleNative($0.0), value: $0.1)
            }, compactItemLimit: 3, allowsExpansion: true)
    }

    private static func weatherHistoryBody(_ values: [(String, String)]) -> String {
        values.map { RuntimeL10n.appleNative($0.0) + ": " + $0.1 }.joined(separator: "\n")
    }

    private static func weatherHistoryMeasurement(_ value: HanlinAppleWeatherMeasurement) -> String {
        String(value.value) + " " + value.unit
    }

    private static func weatherHistoryPeriod(_ key: String, _ value: Int) -> String {
        RuntimeL10n.appleNative(key) + ": " + String(value)
    }

    private static func weatherHistoryDate(_ value: Date) throws -> String {
        // Share the original native DTO formatter, including represented
        // fractional seconds and UTC. No synthetic date or second formatter.
        try JSONDecoder().decode(String.self,
            from: HanlinAppleJSONValueTransport.encodedDTOData(value))
    }
}
