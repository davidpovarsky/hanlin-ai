import Foundation

extension HanlinAppleCapabilityCatalog {
    static var weatherOperations: [HanlinAppleCapabilityDescriptor] {
        let timestamp: [String: Any] = ["type": "string", "format": "date-time"]
        let measurement = object(["value": number, "unit": string], required: ["value", "unit"])
        let metadata = object(["date": timestamp, "expirationDate": timestamp, "coordinate": coordinateSchema], required: ["date", "expirationDate", "coordinate"])
        let attribution = object(["serviceName": string, "legalPageURL": string, "squareMarkURL": string, "combinedMarkDarkURL": string, "combinedMarkLightURL": string, "legalAttributionText": string], required: ["serviceName", "legalPageURL", "squareMarkURL", "combinedMarkDarkURL", "combinedMarkLightURL", "legalAttributionText"])
        let availability = object(["minute": string, "alerts": string], required: ["minute", "alerts"])
        let cloudCover = object(["low": number, "medium": number, "high": number], required: ["low", "medium", "high"])
        let wind = object(["directionDegrees": number, "compassDirection": string, "speed": measurement, "gust": measurement], required: ["directionDegrees", "compassDirection", "speed"])
        let uV = object(["value": integer, "category": string], required: ["value", "category"])
        let snow = object(["amount": measurement, "maximum": measurement, "minimum": measurement, "amountLiquidEquivalent": measurement, "maximumLiquidEquivalent": measurement, "minimumLiquidEquivalent": measurement], required: ["amount", "maximum", "minimum", "amountLiquidEquivalent", "maximumLiquidEquivalent", "minimumLiquidEquivalent"])
        let precipitation = object(["hail": measurement, "mixed": measurement, "rainfall": measurement, "sleet": measurement, "precipitation": measurement, "snowfall": snow], required: ["hail", "mixed", "rainfall", "sleet", "precipitation", "snowfall"])
        let sun = object(["astronomicalDawn": timestamp, "nauticalDawn": timestamp, "civilDawn": timestamp, "sunrise": timestamp, "solarNoon": timestamp, "sunset": timestamp, "civilDusk": timestamp, "nauticalDusk": timestamp, "astronomicalDusk": timestamp, "solarMidnight": timestamp], required: [])
        let moon = object(["phase": string, "moonrise": timestamp, "moonset": timestamp], required: ["phase"])
        let current = object(["date": timestamp, "condition": string, "symbolName": string, "isDaylight": boolean, "temperature": measurement, "apparentTemperature": measurement, "dewPoint": measurement, "humidity": number, "cloudCover": number, "cloudCoverByAltitude": cloudCover, "precipitationIntensity": measurement, "pressure": measurement, "pressureTrend": string, "uvIndex": uV, "visibility": measurement, "wind": wind], required: ["date", "condition", "symbolName", "isDaylight", "temperature", "apparentTemperature", "dewPoint", "humidity", "cloudCover", "cloudCoverByAltitude", "precipitationIntensity", "pressure", "pressureTrend", "uvIndex", "visibility", "wind"])
        let hour = object(["date": timestamp, "condition": string, "symbolName": string, "isDaylight": boolean, "temperature": measurement, "apparentTemperature": measurement, "dewPoint": measurement, "humidity": number, "cloudCover": number, "cloudCoverByAltitude": cloudCover, "precipitation": string, "precipitationChance": number, "precipitationAmount": measurement, "snowfallAmount": measurement, "pressure": measurement, "pressureTrend": string, "uvIndex": uV, "visibility": measurement, "wind": wind], required: ["date", "condition", "symbolName", "isDaylight", "temperature", "apparentTemperature", "dewPoint", "humidity", "cloudCover", "cloudCoverByAltitude", "precipitation", "precipitationChance", "precipitationAmount", "snowfallAmount", "pressure", "pressureTrend", "uvIndex", "visibility", "wind"])
        let dayPart = object(["condition": string, "cloudCover": number, "cloudCoverByAltitude": cloudCover, "highTemperature": measurement, "lowTemperature": measurement, "precipitation": string, "precipitationChance": number, "precipitationAmountByType": precipitation, "maximumHumidity": number, "minimumHumidity": number, "maximumVisibility": measurement, "minimumVisibility": measurement, "wind": wind, "highWindSpeed": measurement], required: ["condition", "cloudCover", "cloudCoverByAltitude", "highTemperature", "lowTemperature", "precipitation", "precipitationChance", "precipitationAmountByType", "maximumHumidity", "minimumHumidity", "maximumVisibility", "minimumVisibility", "wind", "highWindSpeed"])
        let day = object(["date": timestamp, "condition": string, "symbolName": string, "highTemperature": measurement, "highTemperatureTime": timestamp, "lowTemperature": measurement, "lowTemperatureTime": timestamp, "maximumHumidity": number, "minimumHumidity": number, "precipitation": string, "precipitationChance": number, "precipitationAmountByType": precipitation, "sun": sun, "moon": moon, "uvIndex": uV, "maximumVisibility": measurement, "minimumVisibility": measurement, "wind": wind, "highWindSpeed": measurement, "daytimeForecast": dayPart, "overnightForecast": dayPart, "restOfDayForecast": dayPart], required: ["date", "condition", "symbolName", "highTemperature", "lowTemperature", "maximumHumidity", "minimumHumidity", "precipitation", "precipitationChance", "precipitationAmountByType", "sun", "moon", "uvIndex", "maximumVisibility", "minimumVisibility", "wind", "daytimeForecast", "overnightForecast"])
        let minute = object(["date": timestamp, "precipitation": string, "precipitationChance": number, "precipitationIntensity": measurement], required: ["date", "precipitation", "precipitationChance", "precipitationIntensity"])
        let alert = object(["detailsURL": string, "source": string, "summary": string, "region": string, "severity": string, "metadata": metadata], required: ["detailsURL", "source", "summary", "severity", "metadata"])
        let response = object([
            "operation": string, "coordinate": coordinateSchema,
            "units": ["type": "string", "enum": HanlinAppleWeatherUnitSystem.allCases.map(\.rawValue)],
            "attribution": attribution, "current": current,
            "hourly": ["type": "array", "items": hour], "daily": ["type": "array", "items": day],
            "minute": ["type": "array", "items": minute], "alerts": ["type": "array", "items": alert],
            "availability": availability,
            "metadata": ["type": "object", "additionalProperties": metadata],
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
            (.forecast, "Read the full current, hourly, daily and minute forecast", "תחזית מלאה: מצב נוכחי, שעות, ימים ודקות")
        ]
        return specs.map { operation, english, hebrew in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            let required = operation == .attribution ? ["operation"] : ["operation", "coordinate"]
            var record = descriptor(
                operationID: "weather." + operation.rawValue, family: "weather", framework: "WeatherKit",
                english: english, hebrew: hebrew, request: object(request, required: required), response: response,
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
                    "Historical statistics, summaries, changes and trends are separate operations still to be implemented."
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
