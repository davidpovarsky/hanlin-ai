import Foundation

extension HanlinAppleCapabilityCatalog {
    static var weatherOperations: [HanlinAppleCapabilityDescriptor] {
        let timestamp: [String: Any] = ["type": "string", "format": "date-time"]
        var definitions: [String: Any] = [
            "HanlinAppleWeatherMeasurement": object(["value": number, "unit": string], required: ["value", "unit"]),
            "HanlinAppleWeatherMetadata": object(["date": timestamp, "expirationDate": timestamp, "coordinate": coordinateSchema], required: ["date", "expirationDate", "coordinate"]),
            "HanlinAppleWeatherAttribution": object(["serviceName": string, "legalPageURL": string, "squareMarkURL": string, "combinedMarkDarkURL": string, "combinedMarkLightURL": string, "legalAttributionText": string], required: ["serviceName", "legalPageURL", "squareMarkURL", "combinedMarkDarkURL", "combinedMarkLightURL", "legalAttributionText"]),
            "HanlinAppleWeatherAvailability": object(["minute": string, "alerts": string], required: ["minute", "alerts"]),
            "HanlinAppleWeatherCloudCover": object(["low": number, "medium": number, "high": number], required: ["low", "medium", "high"]),
            "HanlinAppleWeatherWind": object(["directionDegrees": number, "compassDirection": string, "speed": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "gust": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"]], required: ["directionDegrees", "compassDirection", "speed"]),
            "HanlinAppleWeatherUV": object(["value": integer, "category": string], required: ["value", "category"]),
            "HanlinAppleWeatherSnow": object(["amount": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "maximum": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "minimum": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "amountLiquidEquivalent": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "maximumLiquidEquivalent": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "minimumLiquidEquivalent": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"]], required: ["amount", "maximum", "minimum", "amountLiquidEquivalent", "maximumLiquidEquivalent", "minimumLiquidEquivalent"]),
            "HanlinAppleWeatherPrecipitation": object(["hail": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "mixed": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "rainfall": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "sleet": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "precipitation": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "snowfall": ["$ref": "#/$defs/HanlinAppleWeatherSnow"]], required: ["hail", "mixed", "rainfall", "sleet", "precipitation", "snowfall"]),
            "HanlinAppleWeatherSun": object(["astronomicalDawn": timestamp, "nauticalDawn": timestamp, "civilDawn": timestamp, "sunrise": timestamp, "solarNoon": timestamp, "sunset": timestamp, "civilDusk": timestamp, "nauticalDusk": timestamp, "astronomicalDusk": timestamp, "solarMidnight": timestamp], required: []),
            "HanlinAppleWeatherMoon": object(["phase": string, "moonrise": timestamp, "moonset": timestamp], required: ["phase"]),
            "HanlinAppleWeatherCurrent": object(["date": timestamp, "condition": string, "symbolName": string, "isDaylight": boolean, "temperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "apparentTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "dewPoint": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "humidity": number, "cloudCover": number, "cloudCoverByAltitude": ["$ref": "#/$defs/HanlinAppleWeatherCloudCover"], "precipitationIntensity": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "pressure": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "pressureTrend": string, "uvIndex": ["$ref": "#/$defs/HanlinAppleWeatherUV"], "visibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "wind": ["$ref": "#/$defs/HanlinAppleWeatherWind"]], required: ["date", "condition", "symbolName", "isDaylight", "temperature", "apparentTemperature", "dewPoint", "humidity", "cloudCover", "cloudCoverByAltitude", "precipitationIntensity", "pressure", "pressureTrend", "uvIndex", "visibility", "wind"]),
            "HanlinAppleWeatherHour": object(["date": timestamp, "condition": string, "symbolName": string, "isDaylight": boolean, "temperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "apparentTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "dewPoint": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "humidity": number, "cloudCover": number, "cloudCoverByAltitude": ["$ref": "#/$defs/HanlinAppleWeatherCloudCover"], "precipitation": string, "precipitationChance": number, "precipitationAmount": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "snowfallAmount": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "pressure": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "pressureTrend": string, "uvIndex": ["$ref": "#/$defs/HanlinAppleWeatherUV"], "visibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "wind": ["$ref": "#/$defs/HanlinAppleWeatherWind"]], required: ["date", "condition", "symbolName", "isDaylight", "temperature", "apparentTemperature", "dewPoint", "humidity", "cloudCover", "cloudCoverByAltitude", "precipitation", "precipitationChance", "precipitationAmount", "snowfallAmount", "pressure", "pressureTrend", "uvIndex", "visibility", "wind"]),
            "HanlinAppleWeatherDayPart": object(["condition": string, "cloudCover": number, "cloudCoverByAltitude": ["$ref": "#/$defs/HanlinAppleWeatherCloudCover"], "highTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "lowTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "precipitation": string, "precipitationChance": number, "precipitationAmountByType": ["$ref": "#/$defs/HanlinAppleWeatherPrecipitation"], "maximumHumidity": number, "minimumHumidity": number, "maximumVisibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "minimumVisibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "wind": ["$ref": "#/$defs/HanlinAppleWeatherWind"], "highWindSpeed": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"]], required: ["condition", "cloudCover", "cloudCoverByAltitude", "highTemperature", "lowTemperature", "precipitation", "precipitationChance", "precipitationAmountByType", "maximumHumidity", "minimumHumidity", "maximumVisibility", "minimumVisibility", "wind", "highWindSpeed"]),
            "HanlinAppleWeatherDay": object(["date": timestamp, "condition": string, "symbolName": string, "highTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "highTemperatureTime": timestamp, "lowTemperature": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "lowTemperatureTime": timestamp, "maximumHumidity": number, "minimumHumidity": number, "precipitation": string, "precipitationChance": number, "precipitationAmountByType": ["$ref": "#/$defs/HanlinAppleWeatherPrecipitation"], "sun": ["$ref": "#/$defs/HanlinAppleWeatherSun"], "moon": ["$ref": "#/$defs/HanlinAppleWeatherMoon"], "uvIndex": ["$ref": "#/$defs/HanlinAppleWeatherUV"], "maximumVisibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "minimumVisibility": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "wind": ["$ref": "#/$defs/HanlinAppleWeatherWind"], "highWindSpeed": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"], "daytimeForecast": ["$ref": "#/$defs/HanlinAppleWeatherDayPart"], "overnightForecast": ["$ref": "#/$defs/HanlinAppleWeatherDayPart"], "restOfDayForecast": ["$ref": "#/$defs/HanlinAppleWeatherDayPart"]], required: ["date", "condition", "symbolName", "highTemperature", "lowTemperature", "maximumHumidity", "minimumHumidity", "precipitation", "precipitationChance", "precipitationAmountByType", "sun", "moon", "uvIndex", "maximumVisibility", "minimumVisibility", "wind", "daytimeForecast", "overnightForecast"]),
            "HanlinAppleWeatherMinute": object(["date": timestamp, "precipitation": string, "precipitationChance": number, "precipitationIntensity": ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"]], required: ["date", "precipitation", "precipitationChance", "precipitationIntensity"]),
            "HanlinAppleWeatherAlert": object(["detailsURL": string, "source": string, "summary": string, "region": string, "severity": string, "metadata": ["$ref": "#/$defs/HanlinAppleWeatherMetadata"]], required: ["detailsURL", "source", "summary", "severity", "metadata"])
        ]
        let measurement: [String: Any] = ["$ref": "#/$defs/HanlinAppleWeatherMeasurement"]
        let dayIndex: [String: Any] = ["type": "integer", "description": "WeatherKit day-of-year index in UTC; no observation date is inferred."]
        let hourIndex: [String: Any] = ["type": "integer", "description": "WeatherKit hour-of-year index in UTC, including leap-year hours."]
        let monthIndex: [String: Any] = ["type": "integer", "description": "WeatherKit Gregorian calendar month index."]
        let historyDefinitions: [String: Any] = [
            "HanlinAppleWeatherDayTemperatureSummary": object(["date": timestamp, "lowTemperature": measurement, "highTemperature": measurement],
                required: ["date", "lowTemperature", "highTemperature"]),
            "HanlinAppleWeatherDayPrecipitationSummary": object(["date": timestamp, "precipitationAmount": measurement, "snowfallAmount": measurement],
                required: ["date", "precipitationAmount", "snowfallAmount"]),
            "HanlinAppleWeatherDayTemperatureStatistics": object(["day": dayIndex, "averageLowTemperature": measurement, "averageHighTemperature": measurement],
                required: ["day", "averageLowTemperature", "averageHighTemperature"]),
            "HanlinAppleWeatherDayPrecipitationStatistics": object(["day": dayIndex, "averagePrecipitationProbability": number, "averagePrecipitationAmount": measurement, "averageSnowfallAmount": measurement],
                required: ["day", "averagePrecipitationProbability", "averagePrecipitationAmount", "averageSnowfallAmount"]),
            "HanlinAppleWeatherTemperaturePercentiles": object(["p10": measurement, "p50": measurement, "p90": measurement],
                required: ["p10", "p50", "p90"]),
            "HanlinAppleWeatherHourTemperatureStatistics": object(["hour": hourIndex, "percentiles": ["$ref": "#/$defs/HanlinAppleWeatherTemperaturePercentiles"]],
                required: ["hour", "percentiles"]),
            "HanlinAppleWeatherMonthTemperatureStatistics": object(["month": monthIndex, "averageLowTemperature": measurement, "averageHighTemperature": measurement],
                required: ["month", "averageLowTemperature", "averageHighTemperature"]),
            "HanlinAppleWeatherMonthPrecipitationStatistics": object(["month": monthIndex, "averagePrecipitationProbability": number, "averagePrecipitationAmount": measurement, "averageSnowfallAmount": measurement],
                required: ["month", "averagePrecipitationProbability", "averagePrecipitationAmount", "averageSnowfallAmount"]),
            "HanlinAppleWeatherDailySummary": object([
                "temperature": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherDayTemperatureSummary"]],
                "precipitation": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherDayPrecipitationSummary"]]
            ], required: ["temperature", "precipitation"]),
            "HanlinAppleWeatherDailyStatistics": object([
                "temperature": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherDayTemperatureStatistics"]],
                "precipitation": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherDayPrecipitationStatistics"]],
                "temperatureBaselineStartDate": timestamp, "precipitationBaselineStartDate": timestamp
            ], required: ["temperature", "precipitation", "temperatureBaselineStartDate", "precipitationBaselineStartDate"]),
            "HanlinAppleWeatherHourlyStatistics": object([
                "temperature": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherHourTemperatureStatistics"]],
                "baselineStartDate": timestamp
            ], required: ["temperature", "baselineStartDate"]),
            "HanlinAppleWeatherMonthlyStatistics": object([
                "temperature": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherMonthTemperatureStatistics"]],
                "precipitation": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherMonthPrecipitationStatistics"]],
                "temperatureBaselineStartDate": timestamp, "precipitationBaselineStartDate": timestamp
            ], required: ["temperature", "precipitation", "temperatureBaselineStartDate", "precipitationBaselineStartDate"])
        ]
        definitions.merge(historyDefinitions) { original, _ in original }
        let response = object([
            "operation": string, "coordinate": coordinateSchema,
            "units": ["type": "string", "enum": HanlinAppleWeatherUnitSystem.allCases.map(\.rawValue)],
            "attribution": ["$ref": "#/$defs/HanlinAppleWeatherAttribution"], "current": ["$ref": "#/$defs/HanlinAppleWeatherCurrent"],
            "hourly": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherHour"]], "daily": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherDay"]],
            "minute": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherMinute"]], "alerts": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleWeatherAlert"]],
            "availability": ["$ref": "#/$defs/HanlinAppleWeatherAvailability"],
            "dailySummary": ["$ref": "#/$defs/HanlinAppleWeatherDailySummary"],
            "hourlyStatistics": ["$ref": "#/$defs/HanlinAppleWeatherHourlyStatistics"],
            "dailyStatistics": ["$ref": "#/$defs/HanlinAppleWeatherDailyStatistics"],
            "monthlyStatistics": ["$ref": "#/$defs/HanlinAppleWeatherMonthlyStatistics"],
            "metadata": ["type": "object", "additionalProperties": ["$ref": "#/$defs/HanlinAppleWeatherMetadata"]],
            "totalCounts": ["type": "object", "additionalProperties": integer],
            "truncated": ["type": "object", "additionalProperties": boolean]
        ], required: ["operation", "units", "attribution", "metadata", "totalCounts", "truncated"])
        let properties: [String: Any] = [
            "coordinate": coordinateSchema,
            "units": ["type": "string", "enum": HanlinAppleWeatherUnitSystem.allCases.map(\.rawValue), "default": "metric"],
            "startDate": timestamp, "endDate": timestamp,
            "limit": ["type": "integer", "minimum": 1,
                      "description": "Optional page size per forecast dataset; omitted returns every provider record. No Hanlin ceiling."],
            "offset": ["type": "integer", "minimum": 0, "default": 0]
        ]
        let specs: [(HanlinWeatherOperation, String, String)] = [
            (.current, "Read full current weather conditions", "תנאי מזג האוויר הנוכחיים המלאים"),
            (.hourly, "Read hourly forecasts for the requested interval", "תחזית שעתית לטווח המבוקש"),
            (.daily, "Read daily forecasts, day parts and sun/moon events", "תחזית יומית, חלקי היום ואירועי שמש וירח"),
            (.minute, "Read minute precipitation with regional availability", "תחזית משקעים לפי דקה וזמינות אזורית"),
            (.alerts, "Read unchanged official weather alerts and their sources", "התראות מזג אוויר רשמיות עם המקור והנוסח המקורי"),
            (.availability, "Read WeatherKit dataset availability", "בדיקת זמינות נתוני WeatherKit"),
            (.attribution, "Read Apple Weather attribution and legal links", "ייחוס Apple Weather וקישורי המקור"),
            (.forecast, "Read the full current, hourly, daily and minute forecast", "תחזית מלאה: מצב נוכחי, שעות, ימים ודקות"),
            (.dailySummary, "Read observed daily temperature and precipitation summaries", "סיכומים יומיים של טמפרטורה ומשקעים שנמדדו"),
            (.hourlyStatistics, "Read historical hourly temperature percentiles", "אחוזוני טמפרטורה היסטוריים לפי שעה"),
            (.dailyStatistics, "Read historical daily temperature and precipitation statistics", "סטטיסטיקה היסטורית יומית של טמפרטורה ומשקעים"),
            (.monthlyStatistics, "Read historical monthly temperature and precipitation statistics", "סטטיסטיקה היסטורית חודשית של טמפרטורה ומשקעים")
        ]
        return specs.map { operation, english, hebrew in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            let required = operation == .attribution ? ["operation"] : ["operation", "coordinate"]
            var operationResponse = response
            var responseFields: Set<String> = ["operation", "coordinate", "units", "attribution", "metadata", "totalCounts", "truncated"]
            switch operation {
            case .current: responseFields.insert("current")
            case .hourly: responseFields.insert("hourly")
            case .daily: responseFields.insert("daily")
            case .minute: responseFields.formUnion(["minute", "availability"])
            case .alerts: responseFields.formUnion(["alerts", "availability"])
            case .availability: responseFields.insert("availability")
            case .attribution: responseFields.remove("coordinate")
            case .forecast: responseFields.formUnion(["current", "hourly", "daily", "minute", "alerts", "availability"])
            case .dailySummary: responseFields.insert("dailySummary")
            case .hourlyStatistics: responseFields.insert("hourlyStatistics")
            case .dailyStatistics: responseFields.insert("dailyStatistics")
            case .monthlyStatistics: responseFields.insert("monthlyStatistics")
            }
            var responseProperties = (response["properties"] as? [String: Any] ?? [:]).filter { responseFields.contains($0.key) }
            responseProperties["operation"] = ["type": "string", "const": operation.rawValue]
            operationResponse["properties"] = responseProperties
            switch operation {
            case .dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics:
                var fields = operationResponse["required"] as? [String] ?? []
                fields.append(operation.rawValue)
                operationResponse["required"] = fields
            default: break
            }
            operationResponse["$defs"] = reachableDefinitions(in: operationResponse, definitions: definitions)
            var requestSchema = object(request, required: required)
            switch operation {
            case .hourly, .daily, .dailySummary, .hourlyStatistics, .dailyStatistics, .monthlyStatistics:
                requestSchema["dependentRequired"] = ["startDate": ["endDate"], "endDate": ["startDate"]]
            default: break
            }
            var record = descriptor(
                operationID: "weather." + operation.rawValue, family: "weather", framework: "WeatherKit",
                english: english, hebrew: hebrew, request: requestSchema, response: operationResponse,
                swiftSymbol: "HanlinAppleWeatherService.execute(_: HanlinWeatherOperationRequest) async throws -> HanlinWeatherOperationResult",
                sourceFile: "HanlinAppleWeatherService.swift",
                limitations: [
                    "WeatherKit requires the host entitlement and provider authorization; real service errors and provider horizons are preserved.",
                    "Coordinates are explicit; these operations do not request user location permission.",
                    "Minute forecasts and alerts may be unavailable by region. Missing datasets remain absent and availability explains their state.",
                    "Measurements include explicit stable unit identifiers. Probability, humidity and cloud fractions retain native values.",
                    "Hourly/daily interval parameters must be supplied as an ordered pair with explicit time zones.",
                    "An optional caller limit/offset applies independently to each forecast array; omitted returns all native data.",
                    "Present Apple Weather marks and legal attribution, and preserve complete alert text, source and detailsURL.",
                    "History operations use native WeatherKit summaries/statistics, not reconstructed forecasts. Daily/hourly statistics retain native UTC period indices; monthly statistics retain Gregorian month indices.",
                    "Statistical baselines are retained independently for temperature and precipitation; arrays are not joined or filled. Metadata, totalCounts and truncated use operation.dataset keys.",
                    "Optional history dates are passed unchanged to Apple's interval API. Without dates, Apple's native default query is used; provider horizons and regional/account limitations remain authoritative.",
                    "Apple caps explicit daily summaries, daily statistics and monthly statistics intervals at one year after the start. Pagination truncation describes the returned native records, not coverage outside the provider's range.",
                    "Weather changes and historical comparisons remain separate, unimplemented operations."
                ]
            )
            record.requiredEntitlements = ["com.apple.developer.weatherkit"]
            record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/weatherkit/weatherservice",
                "https://developer.apple.com/documentation/weatherkit/weather",
                "https://developer.apple.com/weatherkit/"
            ]
            record.presentation = ["activity": "weather",
                                   "result": operation == .alerts ? "weather alerts with source links" : "weather cards; forecast chart; day parts",
                                   "composer": operation == .attribution ? "notRequired" : "coordinates; units; dateRange",
                                   "open": "legalPageURL and alert detailsURL"]
            return record
        }
    }
}
