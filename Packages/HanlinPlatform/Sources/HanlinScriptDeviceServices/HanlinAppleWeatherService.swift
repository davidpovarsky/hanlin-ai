#if os(iOS)
import CoreLocation
import Foundation
import WeatherKit

/// One native WeatherKit implementation for every Hanlin consumer. Provider
/// authorization, horizon, availability and errors remain visible to callers.
public actor HanlinAppleWeatherService {
    private let service: WeatherService
    public init(service: WeatherService = .shared) { self.service = service }

    public func execute(_ request: HanlinWeatherOperationRequest) async throws -> HanlinWeatherOperationResult {
        try Task.checkCancellation()
        try request.validate()
        let units = request.units ?? .metric
        let converter = HanlinAppleWeatherConverter(units: units)
        let attribution = try await service.attribution
        try Task.checkCancellation()
        var result = HanlinWeatherOperationResult(
            operation: request.operation, coordinate: request.coordinate, units: units,
            attribution: .init(serviceName: attribution.serviceName,
                               legalPageURL: attribution.legalPageURL.absoluteString,
                               squareMarkURL: attribution.squareMarkURL.absoluteString,
                               combinedMarkDarkURL: attribution.combinedMarkDarkURL.absoluteString,
                               combinedMarkLightURL: attribution.combinedMarkLightURL.absoluteString,
                               legalAttributionText: attribution.legalAttributionText)
        )
        if request.operation == .attribution { return result }
        guard let coordinate = request.coordinate else {
            throw HanlinAppleDeviceServiceError.invalidRequest("weather_coordinate_required")
        }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        switch request.operation {
        case .current:
            let current = try await service.weather(for: location, including: .current)
            result.current = converter.current(current)
            result.metadata["current"] = converter.metadata(current.metadata)
        case .hourly:
            let query: WeatherQuery<Forecast<HourWeather>>
            if let start = request.startDate, let end = request.endDate { query = .hourly(startDate: start, endDate: end) }
            else { query = .hourly }
            let forecast = try await service.weather(for: location, including: query)
            populateHourly(forecast, request: request, converter: converter, into: &result)
        case .daily:
            let query: WeatherQuery<Forecast<DayWeather>>
            if let start = request.startDate, let end = request.endDate { query = .daily(startDate: start, endDate: end) }
            else { query = .daily }
            let forecast = try await service.weather(for: location, including: query)
            populateDaily(forecast, request: request, converter: converter, into: &result)
        case .minute:
            let (forecast, availability) = try await service.weather(for: location, including: .minute, .availability)
            populateMinute(forecast, request: request, converter: converter, into: &result)
            result.availability = converter.availability(availability)
        case .alerts:
            let (alerts, availability) = try await service.weather(for: location, including: .alerts, .availability)
            result.alerts = alerts?.map(converter.alert)
            result.availability = converter.availability(availability)
        case .availability:
            result.availability = converter.availability(try await service.weather(for: location, including: .availability))
        case .forecast:
            let forecast = try await service.weather(for: location)
            result.current = converter.current(forecast.currentWeather)
            result.metadata["current"] = converter.metadata(forecast.currentWeather.metadata)
            populateHourly(forecast.hourlyForecast, request: request, converter: converter, into: &result)
            populateDaily(forecast.dailyForecast, request: request, converter: converter, into: &result)
            populateMinute(forecast.minuteForecast, request: request, converter: converter, into: &result)
            result.alerts = forecast.weatherAlerts?.map(converter.alert)
            result.availability = converter.availability(forecast.availability)
        case .dailySummary:
            let native: (DailyWeatherSummary<DayTemperatureSummary>, DailyWeatherSummary<DayPrecipitationSummary>)
            if let start = request.startDate, let end = request.endDate {
                native = try await service.dailySummary(for: location, forDaysIn: DateInterval(start: start, end: end),
                                                        including: .temperature, .precipitation)
            } else {
                native = try await service.dailySummary(for: location, including: .temperature, .precipitation)
            }
            try Task.checkCancellation()
            converter.populateDailySummary(temperature: native.0, precipitation: native.1,
                                           request: request, into: &result)
        case .hourlyStatistics:
            let native: HourlyWeatherStatistics<HourTemperatureStatistics>
            if let start = request.startDate, let end = request.endDate {
                native = try await service.hourlyStatistics(for: location, forHoursIn: DateInterval(start: start, end: end),
                                                            including: .temperature)
            } else {
                native = try await service.hourlyStatistics(for: location, including: .temperature)
            }
            try Task.checkCancellation()
            converter.populateHourlyStatistics(native, request: request, into: &result)
        case .dailyStatistics:
            let native: (DailyWeatherStatistics<DayTemperatureStatistics>, DailyWeatherStatistics<DayPrecipitationStatistics>)
            if let start = request.startDate, let end = request.endDate {
                native = try await service.dailyStatistics(for: location, forDaysIn: DateInterval(start: start, end: end),
                                                           including: .temperature, .precipitation)
            } else {
                native = try await service.dailyStatistics(for: location, including: .temperature, .precipitation)
            }
            try Task.checkCancellation()
            converter.populateDailyStatistics(temperature: native.0, precipitation: native.1,
                                              request: request, into: &result)
        case .monthlyStatistics:
            let native: (MonthlyWeatherStatistics<MonthTemperatureStatistics>, MonthlyWeatherStatistics<MonthPrecipitationStatistics>)
            if let start = request.startDate, let end = request.endDate {
                native = try await service.monthlyStatistics(for: location, forMonthsIn: DateInterval(start: start, end: end),
                                                             including: .temperature, .precipitation)
            } else {
                native = try await service.monthlyStatistics(for: location, including: .temperature, .precipitation)
            }
            try Task.checkCancellation()
            converter.populateMonthlyStatistics(temperature: native.0, precipitation: native.1,
                                                request: request, into: &result)
        case .attribution: break
        }
        try Task.checkCancellation()
        return result
    }

    private func populateHourly(_ forecast: Forecast<HourWeather>, request: HanlinWeatherOperationRequest,
                                converter: HanlinAppleWeatherConverter, into result: inout HanlinWeatherOperationResult) {
        let values = Self.page(forecast.forecast, request: request)
        result.hourly = values.items.map(converter.hour)
        result.metadata["hourly"] = converter.metadata(forecast.metadata)
        result.totalCounts["hourly"] = values.total
        result.truncated["hourly"] = values.truncated
    }
    private func populateDaily(_ forecast: Forecast<DayWeather>, request: HanlinWeatherOperationRequest,
                               converter: HanlinAppleWeatherConverter, into result: inout HanlinWeatherOperationResult) {
        let values = Self.page(forecast.forecast, request: request)
        result.daily = values.items.map(converter.day)
        result.metadata["daily"] = converter.metadata(forecast.metadata)
        result.totalCounts["daily"] = values.total
        result.truncated["daily"] = values.truncated
    }
    private func populateMinute(_ forecast: Forecast<MinuteWeather>?, request: HanlinWeatherOperationRequest,
                                converter: HanlinAppleWeatherConverter, into result: inout HanlinWeatherOperationResult) {
        guard let forecast else { return }
        let values = Self.page(forecast.forecast, request: request)
        result.minute = values.items.map(converter.minute)
        result.metadata["minute"] = converter.metadata(forecast.metadata)
        result.totalCounts["minute"] = values.total
        result.truncated["minute"] = values.truncated
    }

    static func page<T>(_ values: [T], request: HanlinWeatherOperationRequest) -> (items: [T], total: Int, truncated: Bool) {
        let offset = min(request.offset ?? 0, values.count)
        let remaining = values.dropFirst(offset)
        let items = Array(remaining.prefix(request.limit ?? remaining.count))
        return (items, values.count, offset > 0 || items.count < remaining.count)
    }
}

/// Pure unit conversion and DTO projection, shared by every WeatherKit operation.
struct HanlinAppleWeatherConverter {
    let units: HanlinAppleWeatherUnitSystem

    func temperature(_ value: Measurement<UnitTemperature>) -> HanlinAppleWeatherMeasurement {
        .init(value: value.converted(to: units == .metric ? .celsius : .fahrenheit).value,
              unit: units == .metric ? "celsius" : "fahrenheit")
    }
    // Foundation documents rounded predefined coefficients for km/h (0.277778)
    // and knots (0.514444). Normalize those known units to their exact physical
    // definitions before conversion; preserve custom units and their converters.
    private static let exactKilometersPerHour = UnitSpeed(symbol: "km/h",
        converter: UnitConverterLinear(coefficient: 1000.0 / 3600.0))
    private static let exactKnots = UnitSpeed(symbol: "kn",
        converter: UnitConverterLinear(coefficient: 1852.0 / 3600.0))

    private func exactSpeed(_ value: Measurement<UnitSpeed>) -> Measurement<UnitSpeed> {
        if value.unit == .kilometersPerHour { return .init(value: value.value, unit: Self.exactKilometersPerHour) }
        if value.unit == .knots { return .init(value: value.value, unit: Self.exactKnots) }
        return value
    }

    func speed(_ value: Measurement<UnitSpeed>) -> HanlinAppleWeatherMeasurement {
        .init(value: exactSpeed(value).converted(to: units == .metric ? Self.exactKilometersPerHour : .milesPerHour).value,
              unit: units == .metric ? "kilometersPerHour" : "milesPerHour")
    }
    func visibility(_ value: Measurement<UnitLength>) -> HanlinAppleWeatherMeasurement {
        .init(value: value.converted(to: units == .metric ? .meters : .miles).value,
              unit: units == .metric ? "meters" : "miles")
    }
    func precipitationAmount(_ value: Measurement<UnitLength>) -> HanlinAppleWeatherMeasurement {
        .init(value: value.converted(to: units == .metric ? .millimeters : .inches).value,
              unit: units == .metric ? "millimeters" : "inches")
    }
    func pressure(_ value: Measurement<UnitPressure>) -> HanlinAppleWeatherMeasurement {
        .init(value: value.converted(to: units == .metric ? .hectopascals : .inchesOfMercury).value,
              unit: units == .metric ? "hectopascals" : "inchesOfMercury")
    }
    func precipitationIntensity(_ value: Measurement<UnitSpeed>) -> HanlinAppleWeatherMeasurement {
        // UnitSpeed uses m/s as its base. Rainfall is expressed as depth/hour.
        let unit = UnitSpeed(symbol: units == .metric ? "mm/h" : "in/h",
                             converter: UnitConverterLinear(coefficient: units == .metric ? 0.001 / 3600 : 0.0254 / 3600))
        return .init(value: exactSpeed(value).converted(to: unit).value, unit: units == .metric ? "millimetersPerHour" : "inchesPerHour")
    }
    func metadata(_ value: WeatherMetadata) -> HanlinAppleWeatherMetadata {
        .init(date: value.date, expirationDate: value.expirationDate,
              coordinate: .init(latitude: value.location.coordinate.latitude, longitude: value.location.coordinate.longitude))
    }
    func availability(_ value: WeatherAvailability) -> HanlinAppleWeatherAvailability {
        .init(minute: value.minuteAvailability.rawValue, alerts: value.alertAvailability.rawValue)
    }
    func clouds(_ value: CloudCoverByAltitude) -> HanlinAppleWeatherCloudCover {
        .init(low: value.low, medium: value.medium, high: value.high)
    }
    func wind(_ value: Wind) -> HanlinAppleWeatherWind {
        .init(directionDegrees: value.direction.converted(to: .degrees).value,
              compassDirection: value.compassDirection.rawValue, speed: speed(value.speed), gust: value.gust.map(speed))
    }
    func uv(_ value: UVIndex) -> HanlinAppleWeatherUV { .init(value: value.value, category: value.category.rawValue) }
    func snow(_ value: SnowfallAmount) -> HanlinAppleWeatherSnow {
        .init(amount: precipitationAmount(value.amount), maximum: precipitationAmount(value.maximum),
              minimum: precipitationAmount(value.minimum), amountLiquidEquivalent: precipitationAmount(value.amountLiquidEquivalent),
              maximumLiquidEquivalent: precipitationAmount(value.maximumLiquidEquivalent),
              minimumLiquidEquivalent: precipitationAmount(value.minimumLiquidEquivalent))
    }
    func precipitation(_ value: PrecipitationAmountByType) -> HanlinAppleWeatherPrecipitation {
        .init(hail: precipitationAmount(value.hail), mixed: precipitationAmount(value.mixed),
              rainfall: precipitationAmount(value.rainfall), sleet: precipitationAmount(value.sleet),
              precipitation: precipitationAmount(value.precipitation), snowfall: snow(value.snowfallAmount))
    }
    func sun(_ value: SunEvents) -> HanlinAppleWeatherSun {
        .init(astronomicalDawn: value.astronomicalDawn, nauticalDawn: value.nauticalDawn, civilDawn: value.civilDawn,
              sunrise: value.sunrise, solarNoon: value.solarNoon, sunset: value.sunset, civilDusk: value.civilDusk,
              nauticalDusk: value.nauticalDusk, astronomicalDusk: value.astronomicalDusk, solarMidnight: value.solarMidnight)
    }
    func moon(_ value: MoonEvents) -> HanlinAppleWeatherMoon {
        .init(phase: value.phase.rawValue, moonrise: value.moonrise, moonset: value.moonset)
    }
    func current(_ value: CurrentWeather) -> HanlinAppleWeatherCurrent {
        .init(date: value.date, condition: value.condition.rawValue, symbolName: value.symbolName, isDaylight: value.isDaylight,
              temperature: temperature(value.temperature), apparentTemperature: temperature(value.apparentTemperature),
              dewPoint: temperature(value.dewPoint), humidity: value.humidity, cloudCover: value.cloudCover,
              cloudCoverByAltitude: clouds(value.cloudCoverByAltitude), precipitationIntensity: precipitationIntensity(value.precipitationIntensity),
              pressure: pressure(value.pressure), pressureTrend: value.pressureTrend.rawValue, uvIndex: uv(value.uvIndex),
              visibility: visibility(value.visibility), wind: wind(value.wind))
    }
    func hour(_ value: HourWeather) -> HanlinAppleWeatherHour {
        .init(date: value.date, condition: value.condition.rawValue, symbolName: value.symbolName, isDaylight: value.isDaylight,
              temperature: temperature(value.temperature), apparentTemperature: temperature(value.apparentTemperature),
              dewPoint: temperature(value.dewPoint), humidity: value.humidity, cloudCover: value.cloudCover,
              cloudCoverByAltitude: clouds(value.cloudCoverByAltitude), precipitation: value.precipitation.rawValue,
              precipitationChance: value.precipitationChance, precipitationAmount: precipitationAmount(value.precipitationAmount),
              snowfallAmount: precipitationAmount(value.snowfallAmount), pressure: pressure(value.pressure),
              pressureTrend: value.pressureTrend.rawValue, uvIndex: uv(value.uvIndex),
              visibility: visibility(value.visibility), wind: wind(value.wind))
    }
    func dayPart(_ value: DayPartForecast) -> HanlinAppleWeatherDayPart {
        .init(condition: value.condition.rawValue, cloudCover: value.cloudCover, cloudCoverByAltitude: clouds(value.cloudCoverByAltitude),
              highTemperature: temperature(value.highTemperature), lowTemperature: temperature(value.lowTemperature),
              precipitation: value.precipitation.rawValue, precipitationChance: value.precipitationChance,
              precipitationAmountByType: precipitation(value.precipitationAmountByType),
              maximumHumidity: value.maximumHumidity, minimumHumidity: value.minimumHumidity,
              maximumVisibility: visibility(value.maximumVisibility), minimumVisibility: visibility(value.minimumVisibility),
              wind: wind(value.wind), highWindSpeed: speed(value.highWindSpeed))
    }
    func day(_ value: DayWeather) -> HanlinAppleWeatherDay {
        .init(date: value.date, condition: value.condition.rawValue, symbolName: value.symbolName,
              highTemperature: temperature(value.highTemperature), highTemperatureTime: value.highTemperatureTime,
              lowTemperature: temperature(value.lowTemperature), lowTemperatureTime: value.lowTemperatureTime,
              maximumHumidity: value.maximumHumidity, minimumHumidity: value.minimumHumidity,
              precipitation: value.precipitation.rawValue, precipitationChance: value.precipitationChance,
              precipitationAmountByType: precipitation(value.precipitationAmountByType),
              sun: sun(value.sun), moon: moon(value.moon), uvIndex: uv(value.uvIndex),
              maximumVisibility: visibility(.init(value: value.maximumVisibility, unit: .meters)),
              minimumVisibility: visibility(.init(value: value.minimumVisibility, unit: .meters)),
              wind: wind(value.wind), highWindSpeed: value.highWindSpeed.map(speed),
              daytimeForecast: dayPart(value.daytimeForecast), overnightForecast: dayPart(value.overnightForecast),
              restOfDayForecast: value.restOfDayForecast.map(dayPart))
    }
    func minute(_ value: MinuteWeather) -> HanlinAppleWeatherMinute {
        .init(date: value.date, precipitation: value.precipitation.rawValue, precipitationChance: value.precipitationChance,
              precipitationIntensity: precipitationIntensity(value.precipitationIntensity))
    }
    func alert(_ value: WeatherAlert) -> HanlinAppleWeatherAlert {
        // Preserve the source and complete alert text exactly as returned by Apple.
        .init(detailsURL: value.detailsURL.absoluteString, source: value.source, summary: value.summary,
              region: value.region, severity: value.severity.rawValue, metadata: metadata(value.metadata))
    }
}
#endif
