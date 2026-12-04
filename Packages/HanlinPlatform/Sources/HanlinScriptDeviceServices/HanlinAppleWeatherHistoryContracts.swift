import Foundation

/// Observed daily temperatures returned by WeatherKit's summaries API.
/// The native date is retained; it is not reconstructed from a forecast.
public struct HanlinAppleWeatherDayTemperatureSummary: Codable, Hashable, Sendable {
    public let date: Date
    public let lowTemperature: HanlinAppleWeatherMeasurement
    public let highTemperature: HanlinAppleWeatherMeasurement

    public init(date: Date, lowTemperature: HanlinAppleWeatherMeasurement,
                highTemperature: HanlinAppleWeatherMeasurement) {
        self.date = date; self.lowTemperature = lowTemperature; self.highTemperature = highTemperature
    }
}

public struct HanlinAppleWeatherDayPrecipitationSummary: Codable, Hashable, Sendable {
    public let date: Date
    public let precipitationAmount: HanlinAppleWeatherMeasurement
    public let snowfallAmount: HanlinAppleWeatherMeasurement

    public init(date: Date, precipitationAmount: HanlinAppleWeatherMeasurement,
                snowfallAmount: HanlinAppleWeatherMeasurement) {
        self.date = date; self.precipitationAmount = precipitationAmount; self.snowfallAmount = snowfallAmount
    }
}

/// Statistics describe a native UTC day-of-year index, not an observation date.
public struct HanlinAppleWeatherDayTemperatureStatistics: Codable, Hashable, Sendable {
    public let day: Int
    public let averageLowTemperature: HanlinAppleWeatherMeasurement
    public let averageHighTemperature: HanlinAppleWeatherMeasurement

    public init(day: Int, averageLowTemperature: HanlinAppleWeatherMeasurement,
                averageHighTemperature: HanlinAppleWeatherMeasurement) {
        self.day = day; self.averageLowTemperature = averageLowTemperature
        self.averageHighTemperature = averageHighTemperature
    }
}

public struct HanlinAppleWeatherDayPrecipitationStatistics: Codable, Hashable, Sendable {
    public let day: Int
    public let averagePrecipitationProbability: Double
    public let averagePrecipitationAmount: HanlinAppleWeatherMeasurement
    public let averageSnowfallAmount: HanlinAppleWeatherMeasurement

    public init(day: Int, averagePrecipitationProbability: Double,
                averagePrecipitationAmount: HanlinAppleWeatherMeasurement,
                averageSnowfallAmount: HanlinAppleWeatherMeasurement) {
        self.day = day; self.averagePrecipitationProbability = averagePrecipitationProbability
        self.averagePrecipitationAmount = averagePrecipitationAmount; self.averageSnowfallAmount = averageSnowfallAmount
    }
}

public struct HanlinAppleWeatherTemperaturePercentiles: Codable, Hashable, Sendable {
    public let p10: HanlinAppleWeatherMeasurement
    public let p50: HanlinAppleWeatherMeasurement
    public let p90: HanlinAppleWeatherMeasurement

    public init(p10: HanlinAppleWeatherMeasurement, p50: HanlinAppleWeatherMeasurement,
                p90: HanlinAppleWeatherMeasurement) {
        self.p10 = p10; self.p50 = p50; self.p90 = p90
    }
}

/// The hour is WeatherKit's UTC hour-of-year index, including leap-year hours.
public struct HanlinAppleWeatherHourTemperatureStatistics: Codable, Hashable, Sendable {
    public let hour: Int
    public let percentiles: HanlinAppleWeatherTemperaturePercentiles

    public init(hour: Int, percentiles: HanlinAppleWeatherTemperaturePercentiles) {
        self.hour = hour; self.percentiles = percentiles
    }
}

/// The month is the native Gregorian month index; no calendar or date is invented.
public struct HanlinAppleWeatherMonthTemperatureStatistics: Codable, Hashable, Sendable {
    public let month: Int
    public let averageLowTemperature: HanlinAppleWeatherMeasurement
    public let averageHighTemperature: HanlinAppleWeatherMeasurement

    public init(month: Int, averageLowTemperature: HanlinAppleWeatherMeasurement,
                averageHighTemperature: HanlinAppleWeatherMeasurement) {
        self.month = month; self.averageLowTemperature = averageLowTemperature
        self.averageHighTemperature = averageHighTemperature
    }
}

public struct HanlinAppleWeatherMonthPrecipitationStatistics: Codable, Hashable, Sendable {
    public let month: Int
    public let averagePrecipitationProbability: Double
    public let averagePrecipitationAmount: HanlinAppleWeatherMeasurement
    public let averageSnowfallAmount: HanlinAppleWeatherMeasurement

    public init(month: Int, averagePrecipitationProbability: Double,
                averagePrecipitationAmount: HanlinAppleWeatherMeasurement,
                averageSnowfallAmount: HanlinAppleWeatherMeasurement) {
        self.month = month; self.averagePrecipitationProbability = averagePrecipitationProbability
        self.averagePrecipitationAmount = averagePrecipitationAmount; self.averageSnowfallAmount = averageSnowfallAmount
    }
}

/// Arrays remain independent and in the order supplied by Apple. A missing day
/// in one dataset is never filled, joined, or inferred from the other dataset.
public struct HanlinAppleWeatherDailySummary: Codable, Hashable, Sendable {
    public let temperature: [HanlinAppleWeatherDayTemperatureSummary]
    public let precipitation: [HanlinAppleWeatherDayPrecipitationSummary]

    public init(temperature: [HanlinAppleWeatherDayTemperatureSummary],
                precipitation: [HanlinAppleWeatherDayPrecipitationSummary]) {
        self.temperature = temperature; self.precipitation = precipitation
    }
}

public struct HanlinAppleWeatherDailyStatistics: Codable, Hashable, Sendable {
    public let temperature: [HanlinAppleWeatherDayTemperatureStatistics]
    public let precipitation: [HanlinAppleWeatherDayPrecipitationStatistics]
    public let temperatureBaselineStartDate: Date
    public let precipitationBaselineStartDate: Date

    public init(temperature: [HanlinAppleWeatherDayTemperatureStatistics],
                precipitation: [HanlinAppleWeatherDayPrecipitationStatistics],
                temperatureBaselineStartDate: Date, precipitationBaselineStartDate: Date) {
        self.temperature = temperature; self.precipitation = precipitation
        self.temperatureBaselineStartDate = temperatureBaselineStartDate
        self.precipitationBaselineStartDate = precipitationBaselineStartDate
    }
}

public struct HanlinAppleWeatherHourlyStatistics: Codable, Hashable, Sendable {
    public let temperature: [HanlinAppleWeatherHourTemperatureStatistics]
    public let baselineStartDate: Date

    public init(temperature: [HanlinAppleWeatherHourTemperatureStatistics], baselineStartDate: Date) {
        self.temperature = temperature; self.baselineStartDate = baselineStartDate
    }
}

public struct HanlinAppleWeatherMonthlyStatistics: Codable, Hashable, Sendable {
    public let temperature: [HanlinAppleWeatherMonthTemperatureStatistics]
    public let precipitation: [HanlinAppleWeatherMonthPrecipitationStatistics]
    public let temperatureBaselineStartDate: Date
    public let precipitationBaselineStartDate: Date

    public init(temperature: [HanlinAppleWeatherMonthTemperatureStatistics],
                precipitation: [HanlinAppleWeatherMonthPrecipitationStatistics],
                temperatureBaselineStartDate: Date, precipitationBaselineStartDate: Date) {
        self.temperature = temperature; self.precipitation = precipitation
        self.temperatureBaselineStartDate = temperatureBaselineStartDate
        self.precipitationBaselineStartDate = precipitationBaselineStartDate
    }
}
