#if os(iOS)
import Foundation
import WeatherKit

extension HanlinAppleWeatherConverter {
    func dayTemperatureSummary(_ value: DayTemperatureSummary) -> HanlinAppleWeatherDayTemperatureSummary {
        .init(date: value.date, lowTemperature: temperature(value.lowTemperature),
              highTemperature: temperature(value.highTemperature))
    }

    func dayPrecipitationSummary(_ value: DayPrecipitationSummary) -> HanlinAppleWeatherDayPrecipitationSummary {
        .init(date: value.date, precipitationAmount: precipitationAmount(value.precipitationAmount),
              snowfallAmount: precipitationAmount(value.snowfallAmount))
    }

    func dayTemperatureStatistics(_ value: DayTemperatureStatistics) -> HanlinAppleWeatherDayTemperatureStatistics {
        .init(day: value.day, averageLowTemperature: temperature(value.averageLowTemperature),
              averageHighTemperature: temperature(value.averageHighTemperature))
    }

    func dayPrecipitationStatistics(_ value: DayPrecipitationStatistics) -> HanlinAppleWeatherDayPrecipitationStatistics {
        .init(day: value.day, averagePrecipitationProbability: value.averagePrecipitationProbability,
              averagePrecipitationAmount: precipitationAmount(value.averagePrecipitationAmount),
              averageSnowfallAmount: precipitationAmount(value.averageSnowfallAmount))
    }

    func hourTemperatureStatistics(_ value: HourTemperatureStatistics) -> HanlinAppleWeatherHourTemperatureStatistics {
        .init(hour: value.hour, percentiles: .init(p10: temperature(value.percentiles.p10),
                                                p50: temperature(value.percentiles.p50),
                                                p90: temperature(value.percentiles.p90)))
    }

    func monthTemperatureStatistics(_ value: MonthTemperatureStatistics) -> HanlinAppleWeatherMonthTemperatureStatistics {
        .init(month: value.month, averageLowTemperature: temperature(value.averageLowTemperature),
              averageHighTemperature: temperature(value.averageHighTemperature))
    }

    func monthPrecipitationStatistics(_ value: MonthPrecipitationStatistics) -> HanlinAppleWeatherMonthPrecipitationStatistics {
        .init(month: value.month, averagePrecipitationProbability: value.averagePrecipitationProbability,
              averagePrecipitationAmount: precipitationAmount(value.averagePrecipitationAmount),
              averageSnowfallAmount: precipitationAmount(value.averageSnowfallAmount))
    }

    func populateDailySummary(
        temperature: DailyWeatherSummary<DayTemperatureSummary>,
        precipitation: DailyWeatherSummary<DayPrecipitationSummary>,
        request: HanlinWeatherOperationRequest, into result: inout HanlinWeatherOperationResult
    ) {
        let temperatures = historyPage(temperature.days, key: "dailySummary.temperature",
                                       metadata: temperature.metadata, request: request, into: &result)
        let precipitations = historyPage(precipitation.days, key: "dailySummary.precipitation",
                                         metadata: precipitation.metadata, request: request, into: &result)
        result.dailySummary = .init(
            temperature: temperatures.map(dayTemperatureSummary),
            precipitation: precipitations.map(dayPrecipitationSummary)
        )
    }

    func populateDailyStatistics(
        temperature: DailyWeatherStatistics<DayTemperatureStatistics>,
        precipitation: DailyWeatherStatistics<DayPrecipitationStatistics>,
        request: HanlinWeatherOperationRequest, into result: inout HanlinWeatherOperationResult
    ) {
        let temperatures = historyPage(temperature.days, key: "dailyStatistics.temperature",
                                       metadata: temperature.metadata, request: request, into: &result)
        let precipitations = historyPage(precipitation.days, key: "dailyStatistics.precipitation",
                                         metadata: precipitation.metadata, request: request, into: &result)
        result.dailyStatistics = .init(
            temperature: temperatures.map(dayTemperatureStatistics),
            precipitation: precipitations.map(dayPrecipitationStatistics),
            temperatureBaselineStartDate: temperature.baselineStartDate,
            precipitationBaselineStartDate: precipitation.baselineStartDate
        )
    }

    func populateHourlyStatistics(
        _ temperature: HourlyWeatherStatistics<HourTemperatureStatistics>,
        request: HanlinWeatherOperationRequest, into result: inout HanlinWeatherOperationResult
    ) {
        let temperatures = historyPage(temperature.hours, key: "hourlyStatistics.temperature",
                                       metadata: temperature.metadata, request: request, into: &result)
        result.hourlyStatistics = .init(
            temperature: temperatures.map(hourTemperatureStatistics),
            baselineStartDate: temperature.baselineStartDate
        )
    }

    func populateMonthlyStatistics(
        temperature: MonthlyWeatherStatistics<MonthTemperatureStatistics>,
        precipitation: MonthlyWeatherStatistics<MonthPrecipitationStatistics>,
        request: HanlinWeatherOperationRequest, into result: inout HanlinWeatherOperationResult
    ) {
        let temperatures = historyPage(temperature.months, key: "monthlyStatistics.temperature",
                                       metadata: temperature.metadata, request: request, into: &result)
        let precipitations = historyPage(precipitation.months, key: "monthlyStatistics.precipitation",
                                         metadata: precipitation.metadata, request: request, into: &result)
        result.monthlyStatistics = .init(
            temperature: temperatures.map(monthTemperatureStatistics),
            precipitation: precipitations.map(monthPrecipitationStatistics),
            temperatureBaselineStartDate: temperature.baselineStartDate,
            precipitationBaselineStartDate: precipitation.baselineStartDate
        )
    }

    private func historyPage<T>(
        _ values: [T], key: String, metadata nativeMetadata: WeatherMetadata,
        request: HanlinWeatherOperationRequest, into result: inout HanlinWeatherOperationResult
    ) -> [T] {
        // The original forecast pagination is reused per independent native dataset.
        let page = HanlinAppleWeatherService.page(values, request: request)
        result.metadata[key] = metadata(nativeMetadata)
        result.totalCounts[key] = page.total
        result.truncated[key] = page.truncated
        return page.items
    }
}
#endif
