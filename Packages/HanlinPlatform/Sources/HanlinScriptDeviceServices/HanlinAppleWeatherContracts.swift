import Foundation

public enum HanlinWeatherOperation: String, Codable, CaseIterable, Sendable {
    case current, hourly, daily, minute, alerts, availability, attribution, forecast
    case dailySummary, hourlyStatistics, dailyStatistics, monthlyStatistics

    var requestKeys: Set<String> {
        switch self {
        case .attribution: ["operation"]
        case .current, .alerts, .availability: ["operation", "coordinate", "units"]
        case .hourly, .daily, .dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics:
            ["operation", "coordinate", "units", "startDate", "endDate", "limit", "offset"]
        case .minute, .forecast: ["operation", "coordinate", "units", "limit", "offset"]
        }
    }
}

public enum HanlinAppleWeatherUnitSystem: String, Codable, CaseIterable, Sendable {
    case metric, imperial
}

public struct HanlinWeatherOperationRequest: Codable, Sendable {
    public var operation: HanlinWeatherOperation
    public var coordinate: HanlinAppleCoordinate?
    public var units: HanlinAppleWeatherUnitSystem?
    public var startDate: Date?
    public var endDate: Date?
    public var limit: Int?
    public var offset: Int?

    public init(operation: HanlinWeatherOperation, coordinate: HanlinAppleCoordinate? = nil,
                units: HanlinAppleWeatherUnitSystem? = nil, startDate: Date? = nil, endDate: Date? = nil,
                limit: Int? = nil, offset: Int? = nil) {
        self.operation = operation; self.coordinate = coordinate; self.units = units
        self.startDate = startDate; self.endDate = endDate; self.limit = limit; self.offset = offset
    }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, budget: .standard)
    }

    public static func decode(_ json: String, budget: HanlinAppleWeatherInputBudget) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let request = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try HanlinAppleWireRequest.validateObject(data, keys: request.operation.requestKeys)
        try request.validate()
        return request
    }

    public func validate() throws {
        try HanlinAppleWireRequest.validateObject(JSONEncoder().encode(self), keys: operation.requestKeys)
        if operation != .attribution && coordinate == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("weather_coordinate_required")
        }
        try coordinate?.validate()
        if let limit, limit < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_weather_limit") }
        if let offset, offset < 0 { throw HanlinAppleDeviceServiceError.invalidRequest("nonnegative_weather_offset") }
        guard (startDate == nil) == (endDate == nil) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("weather_date_interval_pair")
        }
        if let startDate, let endDate {
            guard startDate.timeIntervalSince1970.isFinite, endDate.timeIntervalSince1970.isFinite, startDate < endDate else {
                throw HanlinAppleDeviceServiceError.invalidRequest("ordered_weather_interval")
            }
        }
    }
}

public struct HanlinAppleWeatherMeasurement: Codable, Hashable, Sendable {
    public let value: Double
    public let unit: String
}

public struct HanlinAppleWeatherMetadata: Codable, Hashable, Sendable {
    public let date: Date
    public let expirationDate: Date
    public let coordinate: HanlinAppleCoordinate
}

public struct HanlinAppleWeatherAttribution: Codable, Hashable, Sendable {
    public let serviceName: String
    public let legalPageURL: String
    public let squareMarkURL: String
    public let combinedMarkDarkURL: String
    public let combinedMarkLightURL: String
    public let legalAttributionText: String
}

public struct HanlinAppleWeatherAvailability: Codable, Hashable, Sendable {
    public let minute: String
    public let alerts: String
}

public struct HanlinAppleWeatherCloudCover: Codable, Hashable, Sendable {
    public let low: Double
    public let medium: Double
    public let high: Double
}

public struct HanlinAppleWeatherWind: Codable, Hashable, Sendable {
    public let directionDegrees: Double
    public let compassDirection: String
    public let speed: HanlinAppleWeatherMeasurement
    public let gust: HanlinAppleWeatherMeasurement?
}

public struct HanlinAppleWeatherUV: Codable, Hashable, Sendable {
    public let value: Int
    public let category: String
}

public struct HanlinAppleWeatherSnow: Codable, Hashable, Sendable {
    public let amount: HanlinAppleWeatherMeasurement
    public let maximum: HanlinAppleWeatherMeasurement
    public let minimum: HanlinAppleWeatherMeasurement
    public let amountLiquidEquivalent: HanlinAppleWeatherMeasurement
    public let maximumLiquidEquivalent: HanlinAppleWeatherMeasurement
    public let minimumLiquidEquivalent: HanlinAppleWeatherMeasurement
}

public struct HanlinAppleWeatherPrecipitation: Codable, Hashable, Sendable {
    public let hail: HanlinAppleWeatherMeasurement
    public let mixed: HanlinAppleWeatherMeasurement
    public let rainfall: HanlinAppleWeatherMeasurement
    public let sleet: HanlinAppleWeatherMeasurement
    public let precipitation: HanlinAppleWeatherMeasurement
    public let snowfall: HanlinAppleWeatherSnow
}

public struct HanlinAppleWeatherSun: Codable, Hashable, Sendable {
    public let astronomicalDawn: Date?
    public let nauticalDawn: Date?
    public let civilDawn: Date?
    public let sunrise: Date?
    public let solarNoon: Date?
    public let sunset: Date?
    public let civilDusk: Date?
    public let nauticalDusk: Date?
    public let astronomicalDusk: Date?
    public let solarMidnight: Date?
}

public struct HanlinAppleWeatherMoon: Codable, Hashable, Sendable {
    public let phase: String
    public let moonrise: Date?
    public let moonset: Date?
}

public struct HanlinAppleWeatherCurrent: Codable, Hashable, Sendable {
    public let date: Date
    public let condition: String
    public let symbolName: String
    public let isDaylight: Bool
    public let temperature: HanlinAppleWeatherMeasurement
    public let apparentTemperature: HanlinAppleWeatherMeasurement
    public let dewPoint: HanlinAppleWeatherMeasurement
    public let humidity: Double
    public let cloudCover: Double
    public let cloudCoverByAltitude: HanlinAppleWeatherCloudCover
    public let precipitationIntensity: HanlinAppleWeatherMeasurement
    public let pressure: HanlinAppleWeatherMeasurement
    public let pressureTrend: String
    public let uvIndex: HanlinAppleWeatherUV
    public let visibility: HanlinAppleWeatherMeasurement
    public let wind: HanlinAppleWeatherWind
}

public struct HanlinAppleWeatherHour: Codable, Hashable, Sendable {
    public let date: Date
    public let condition: String
    public let symbolName: String
    public let isDaylight: Bool
    public let temperature: HanlinAppleWeatherMeasurement
    public let apparentTemperature: HanlinAppleWeatherMeasurement
    public let dewPoint: HanlinAppleWeatherMeasurement
    public let humidity: Double
    public let cloudCover: Double
    public let cloudCoverByAltitude: HanlinAppleWeatherCloudCover
    public let precipitation: String
    public let precipitationChance: Double
    public let precipitationAmount: HanlinAppleWeatherMeasurement
    public let snowfallAmount: HanlinAppleWeatherMeasurement
    public let pressure: HanlinAppleWeatherMeasurement
    public let pressureTrend: String
    public let uvIndex: HanlinAppleWeatherUV
    public let visibility: HanlinAppleWeatherMeasurement
    public let wind: HanlinAppleWeatherWind
}

public struct HanlinAppleWeatherDayPart: Codable, Hashable, Sendable {
    public let condition: String
    public let cloudCover: Double
    public let cloudCoverByAltitude: HanlinAppleWeatherCloudCover
    public let highTemperature: HanlinAppleWeatherMeasurement
    public let lowTemperature: HanlinAppleWeatherMeasurement
    public let precipitation: String
    public let precipitationChance: Double
    public let precipitationAmountByType: HanlinAppleWeatherPrecipitation
    public let maximumHumidity: Double
    public let minimumHumidity: Double
    public let maximumVisibility: HanlinAppleWeatherMeasurement
    public let minimumVisibility: HanlinAppleWeatherMeasurement
    public let wind: HanlinAppleWeatherWind
    public let highWindSpeed: HanlinAppleWeatherMeasurement
}

public struct HanlinAppleWeatherDay: Codable, Hashable, Sendable {
    public let date: Date
    public let condition: String
    public let symbolName: String
    public let highTemperature: HanlinAppleWeatherMeasurement
    public let highTemperatureTime: Date?
    public let lowTemperature: HanlinAppleWeatherMeasurement
    public let lowTemperatureTime: Date?
    public let maximumHumidity: Double
    public let minimumHumidity: Double
    public let precipitation: String
    public let precipitationChance: Double
    public let precipitationAmountByType: HanlinAppleWeatherPrecipitation
    public let sun: HanlinAppleWeatherSun
    public let moon: HanlinAppleWeatherMoon
    public let uvIndex: HanlinAppleWeatherUV
    public let maximumVisibility: HanlinAppleWeatherMeasurement
    public let minimumVisibility: HanlinAppleWeatherMeasurement
    public let wind: HanlinAppleWeatherWind
    public let highWindSpeed: HanlinAppleWeatherMeasurement?
    public let daytimeForecast: HanlinAppleWeatherDayPart
    public let overnightForecast: HanlinAppleWeatherDayPart
    public let restOfDayForecast: HanlinAppleWeatherDayPart?
}

public struct HanlinAppleWeatherMinute: Codable, Hashable, Sendable {
    public let date: Date
    public let precipitation: String
    public let precipitationChance: Double
    public let precipitationIntensity: HanlinAppleWeatherMeasurement
}

public struct HanlinAppleWeatherAlert: Codable, Hashable, Sendable {
    public let detailsURL: String
    public let source: String
    public let summary: String
    public let region: String?
    public let severity: String
    public let metadata: HanlinAppleWeatherMetadata
}

public struct HanlinWeatherOperationResult: Codable, Sendable {
    public let operation: HanlinWeatherOperation
    public let coordinate: HanlinAppleCoordinate?
    public let units: HanlinAppleWeatherUnitSystem
    public let attribution: HanlinAppleWeatherAttribution
    public var current: HanlinAppleWeatherCurrent?
    public var hourly: [HanlinAppleWeatherHour]?
    public var daily: [HanlinAppleWeatherDay]?
    public var minute: [HanlinAppleWeatherMinute]?
    public var alerts: [HanlinAppleWeatherAlert]?
    public var availability: HanlinAppleWeatherAvailability?
    public var dailySummary: HanlinAppleWeatherDailySummary?
    public var hourlyStatistics: HanlinAppleWeatherHourlyStatistics?
    public var dailyStatistics: HanlinAppleWeatherDailyStatistics?
    public var monthlyStatistics: HanlinAppleWeatherMonthlyStatistics?
    public var metadata: [String: HanlinAppleWeatherMetadata] = [:]
    public var totalCounts: [String: Int] = [:]
    public var truncated: [String: Bool] = [:]
}
