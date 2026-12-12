import CoreFoundation
import Foundation

public enum HanlinScriptingHealthMetric: String, Sendable {
    case stepCount
    case distanceWalkingRunning
    case activeEnergyBurned
    case heartRate
}

public enum HanlinScriptingHealthStatisticsOption: String, Hashable, Sendable {
    case cumulativeSum
    case discreteAverage
}

public struct HanlinScriptingHealthStatisticsRequest: Sendable {
    public let metric: HanlinScriptingHealthMetric
    public let startDate: Date
    public let endDate: Date
    public let options: Set<HanlinScriptingHealthStatisticsOption>

    public init(
        metric: HanlinScriptingHealthMetric,
        startDate: Date,
        endDate: Date,
        options: Set<HanlinScriptingHealthStatisticsOption>
    ) {
        self.metric = metric
        self.startDate = startDate
        self.endDate = endDate
        self.options = options
    }
}

public struct HanlinScriptingHealthStatisticsResult: Sendable {
    public let metric: HanlinScriptingHealthMetric
    public let unit: String
    public let startDate: Date
    public let endDate: Date
    public let sum: Double?
    public let average: Double?

    public init(
        metric: HanlinScriptingHealthMetric,
        unit: String,
        startDate: Date,
        endDate: Date,
        sum: Double? = nil,
        average: Double? = nil
    ) {
        self.metric = metric
        self.unit = unit
        self.startDate = startDate
        self.endDate = endDate
        self.sum = sum
        self.average = average
    }

    var nativeObject: [String: Any] {
        var value: [String: Any] = [
            "quantityType": metric.rawValue,
            "unit": unit,
            "startDate": startDate.timeIntervalSince1970 * 1_000,
            "endDate": endDate.timeIntervalSince1970 * 1_000,
        ]
        value["sum"] = sum ?? NSNull()
        value["average"] = average ?? NSNull()
        return value
    }
}

public typealias HanlinScriptingHealthStatisticsLoader = @MainActor @Sendable (
    HanlinScriptingHealthStatisticsRequest
) async throws -> HanlinScriptingHealthStatisticsResult?

public enum HanlinScriptingUnavailableHealthStatisticsLoader {
    public static func load(
        _ request: HanlinScriptingHealthStatisticsRequest
    ) async throws -> HanlinScriptingHealthStatisticsResult? {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "health_unavailable",
            message: "Health data is unavailable."
        )
    }
}

public struct HanlinScriptingHealthActivitySummariesRequest: Sendable {
    public let startComponents: [String: Int]
    public let endComponents: [String: Int]

    public init(startComponents: [String: Int], endComponents: [String: Int]) {
        self.startComponents = startComponents
        self.endComponents = endComponents
    }
}

public struct HanlinScriptingHealthActivitySummaryResult: Sendable {
    public let dateComponents: [String: Int]
    public let activityMoveMode: Int
    public let activeEnergyBurned: Double
    public let activeEnergyBurnedGoal: Double
    public let appleMoveTime: Double
    public let appleMoveTimeGoal: Double
    public let appleExerciseTime: Double
    public let appleExerciseTimeGoal: Double
    public let appleStandHours: Double
    public let appleStandHoursGoal: Double

    public init(
        dateComponents: [String: Int],
        activityMoveMode: Int,
        activeEnergyBurned: Double,
        activeEnergyBurnedGoal: Double,
        appleMoveTime: Double,
        appleMoveTimeGoal: Double,
        appleExerciseTime: Double,
        appleExerciseTimeGoal: Double,
        appleStandHours: Double,
        appleStandHoursGoal: Double
    ) {
        self.dateComponents = dateComponents
        self.activityMoveMode = activityMoveMode
        self.activeEnergyBurned = activeEnergyBurned
        self.activeEnergyBurnedGoal = activeEnergyBurnedGoal
        self.appleMoveTime = appleMoveTime
        self.appleMoveTimeGoal = appleMoveTimeGoal
        self.appleExerciseTime = appleExerciseTime
        self.appleExerciseTimeGoal = appleExerciseTimeGoal
        self.appleStandHours = appleStandHours
        self.appleStandHoursGoal = appleStandHoursGoal
    }

    var nativeObject: [String: Any] {
        [
            "dateComponents": dateComponents,
            "activityMoveMode": activityMoveMode,
            "activeEnergyBurned": activeEnergyBurned,
            "activeEnergyBurnedGoal": activeEnergyBurnedGoal,
            "appleMoveTime": appleMoveTime,
            "appleMoveTimeGoal": appleMoveTimeGoal,
            "appleExerciseTime": appleExerciseTime,
            "appleExerciseTimeGoal": appleExerciseTimeGoal,
            "appleStandHours": appleStandHours,
            "appleStandHoursGoal": appleStandHoursGoal,
        ]
    }
}

public typealias HanlinScriptingHealthActivitySummariesLoader = @MainActor @Sendable (
    HanlinScriptingHealthActivitySummariesRequest
) async throws -> [HanlinScriptingHealthActivitySummaryResult]

public enum HanlinScriptingUnavailableHealthActivitySummariesLoader {
    public static func load(
        _ request: HanlinScriptingHealthActivitySummariesRequest
    ) async throws -> [HanlinScriptingHealthActivitySummaryResult] {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error", code: "health_unavailable", message: "Health data is unavailable."
        )
    }
}

public struct HanlinScriptingHealthWorkoutsRequest: Sendable {
    public let startDate: Date
    public let endDate: Date
    public let limit: Int
    public let reversed: Bool

    public init(startDate: Date, endDate: Date, limit: Int, reversed: Bool) {
        self.startDate = startDate
        self.endDate = endDate
        self.limit = limit
        self.reversed = reversed
    }
}

public struct HanlinScriptingHealthWorkoutResult: Sendable {
    public let uuid: String
    public let workoutActivityType: UInt
    public let startDate: Date
    public let endDate: Date
    public let duration: Double
    public let statistics: [HanlinScriptingHealthMetric: HanlinScriptingHealthStatisticsResult]

    public init(
        uuid: String,
        workoutActivityType: UInt,
        startDate: Date,
        endDate: Date,
        duration: Double,
        statistics: [HanlinScriptingHealthMetric: HanlinScriptingHealthStatisticsResult]
    ) {
        self.uuid = uuid
        self.workoutActivityType = workoutActivityType
        self.startDate = startDate
        self.endDate = endDate
        self.duration = duration
        self.statistics = statistics
    }

    var nativeObject: [String: Any] {
        [
            "uuid": uuid,
            "workoutActivityType": workoutActivityType,
            "startDate": startDate.timeIntervalSince1970 * 1_000,
            "endDate": endDate.timeIntervalSince1970 * 1_000,
            "duration": duration,
            "allStatistics": Dictionary(uniqueKeysWithValues: statistics.map {
                ($0.key.rawValue, $0.value.nativeObject)
            }),
        ]
    }
}

public typealias HanlinScriptingHealthWorkoutsLoader = @MainActor @Sendable (
    HanlinScriptingHealthWorkoutsRequest
) async throws -> [HanlinScriptingHealthWorkoutResult]

public enum HanlinScriptingUnavailableHealthWorkoutsLoader {
    public static func load(
        _ request: HanlinScriptingHealthWorkoutsRequest
    ) async throws -> [HanlinScriptingHealthWorkoutResult] {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error", code: "health_unavailable", message: "Health data is unavailable."
        )
    }
}

enum HanlinScriptingHealthPayloadDecoder {
    static func decodeStatistics(_ json: String) throws -> HanlinScriptingHealthStatisticsRequest {
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        guard let metricName = payload["quantityType"] as? String,
              let metric = HanlinScriptingHealthMetric(rawValue: metricName) else {
            throw invalid("The Health quantity type is unsupported.")
        }
        let startDate = try date(payload["startDate"], name: "startDate")
        let endDate = try date(payload["endDate"], name: "endDate")
        guard startDate <= endDate,
              endDate.timeIntervalSince(startDate) <= 366 * 24 * 60 * 60 else {
            throw invalid("The Health date range is invalid or exceeds one year.")
        }
        guard let names = payload["statisticsOptions"] as? [String],
              !names.isEmpty, names.count <= 2 else {
            throw invalid("Health statisticsOptions must be a non-empty bounded array.")
        }
        let options = Set(names.compactMap(HanlinScriptingHealthStatisticsOption.init(rawValue:)))
        guard options.count == Set(names).count else {
            throw invalid("A requested Health statistics option is unsupported.")
        }
        return .init(metric: metric, startDate: startDate, endDate: endDate, options: options)
    }

    static func decodeActivitySummaries(_ json: String) throws -> HanlinScriptingHealthActivitySummariesRequest {
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        let start = try dateComponents(payload["start"], name: "start")
        let end = try dateComponents(payload["end"], name: "end")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let startDate = calendar.date(from: DateComponents(
            year: start["year"], month: start["month"], day: start["day"]
        )), let endDate = calendar.date(from: DateComponents(
            year: end["year"], month: end["month"], day: end["day"]
        )), startDate <= endDate,
        endDate.timeIntervalSince(startDate) <= 366 * 24 * 60 * 60 else {
            throw invalid("The Health activity-summary range is invalid or exceeds one year.")
        }
        return .init(startComponents: start, endComponents: end)
    }

    static func decodeWorkouts(_ json: String) throws -> HanlinScriptingHealthWorkoutsRequest {
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        let now = Date()
        let start = try payload["startDate"].map { try date($0, name: "startDate") }
            ?? now.addingTimeInterval(-30 * 24 * 60 * 60)
        let end = try payload["endDate"].map { try date($0, name: "endDate") } ?? now
        guard start <= end, end.timeIntervalSince(start) <= 366 * 24 * 60 * 60 else {
            throw invalid("The Health workout range is invalid or exceeds one year.")
        }
        let limit = try payload["limit"].map { value -> Int in
            guard !(value is Bool), let number = value as? NSNumber,
                  number.doubleValue.rounded() == number.doubleValue,
                  (1 ... 500).contains(number.intValue) else {
                throw invalid("The Health workout limit is invalid.")
            }
            return number.intValue
        } ?? 100
        var reversed = false
        if let descriptors = payload["sortDescriptors"] as? [[String: Any]], let first = descriptors.first {
            guard descriptors.count == 1, first["key"] as? String == "startDate",
                  let order = first["order"] as? String, ["forward", "reverse"].contains(order) else {
                throw invalid("Only a startDate Health workout sort descriptor is currently supported.")
            }
            reversed = order == "reverse"
        } else if payload["sortDescriptors"] != nil {
            throw invalid("Health workout sortDescriptors are invalid.")
        }
        return .init(startDate: start, endDate: end, limit: limit, reversed: reversed)
    }

    private static func dateComponents(_ value: Any?, name: String) throws -> [String: Int] {
        guard let object = value as? [String: Any] else {
            throw invalid("Health \(name) must be DateComponents.")
        }
        var result: [String: Int] = [:]
        for key in ["era", "year", "month", "day"] where object[key] != nil {
            guard let number = object[key] as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.doubleValue.rounded() == number.doubleValue else {
                throw invalid("A Health date component is invalid.")
            }
            result[key] = number.intValue
        }
        guard result["year"] != nil, result["month"] != nil, result["day"] != nil else {
            throw invalid("Health DateComponents require year, month and day.")
        }
        return result
    }

    private static func date(_ value: Any?, name: String) throws -> Date {
        if !(value is Bool), let number = value as? NSNumber,
           number.doubleValue.isFinite {
            return Date(timeIntervalSince1970: number.doubleValue / 1_000)
        }
        if let string = value as? String {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let value = formatter.date(from: string) { return value }
            formatter.formatOptions = [.withInternetDateTime]
            if let value = formatter.date(from: string) { return value }
        }
        throw invalid("Health \(name) must be a valid date.")
    }

    private static func invalid(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_health_request", message: message)
    }
}
