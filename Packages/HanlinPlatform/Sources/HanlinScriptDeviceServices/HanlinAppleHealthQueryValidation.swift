#if os(iOS)
import Foundation
import HealthKit

/// Validation shared by the existing HealthKit service. None of these helpers
/// queries the store or determines whether the person granted read access.
enum HanlinAppleHealthQueryValidation {
    static func dates(
        from startDate: Date,
        to endDate: Date,
        field: String = "health_date_range"
    ) throws {
        guard startDate.timeIntervalSinceReferenceDate.isFinite,
              endDate.timeIntervalSinceReferenceDate.isFinite,
              startDate <= endDate else {
            throw HanlinAppleDeviceServiceError.invalidRequest(field)
        }
    }

    static func statisticsOptions(
        _ options: Set<HanlinScriptHealthStatisticsOption>,
        for type: HKQuantityType,
        unit: HKUnit
    ) throws -> HKStatisticsOptions {
        guard !options.isEmpty else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_statistics_options")
        }
        let allowed: Set<HanlinScriptHealthStatisticsOption>
        switch type.aggregationStyle {
        case .cumulative:
            allowed = [.cumulativeSum]
        case .discreteArithmetic, .discreteTemporallyWeighted, .discreteEquivalentContinuousLevel:
            allowed = [.discreteAverage]
        @unknown default:
            throw HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")
        }
        guard options.isSubset(of: allowed) else {
            // HealthKit raises an Objective-C exception for an incompatible
            // aggregation. Validate before constructing or executing the query.
            throw HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")
        }
        try quantityUnit(unit, for: type)
        var result: HKStatisticsOptions = []
        if options.contains(.cumulativeSum) { result.insert(.cumulativeSum) }
        if options.contains(.discreteAverage) { result.insert(.discreteAverage) }
        return result
    }

    static func quantityUnit(_ unit: HKUnit, for type: HKQuantityType) throws {
        guard type.is(compatibleWith: unit) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_quantity_unit")
        }
    }

    static func quantityValue(_ quantity: HKQuantity?, in unit: HKUnit) throws -> Double? {
        guard let quantity else { return nil }
        guard quantity.is(compatibleWith: unit) else {
            // doubleValue(for:) otherwise raises an Objective-C exception.
            throw HanlinAppleDeviceServiceError.invalidRequest("health_quantity_unit")
        }
        return quantity.doubleValue(for: unit)
    }

    static func requiredQuantityValue(_ quantity: HKQuantity?, in unit: HKUnit) throws -> Double {
        guard let value = try quantityValue(quantity, in: unit) else {
            // Absence cannot distinguish a missing measurement from data that
            // HealthKit did not disclose. It is never a measured zero.
            throw HanlinAppleDeviceServiceError.noData(.health)
        }
        return value
    }

    static func workoutLimit(_ limit: Int) throws -> Int {
        guard limit > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_workout_query")
        }
        // Preserve the caller's positive limit exactly. The Swift descriptor
        // represents no limit with nil, not with an invented product ceiling.
        return limit
    }

    static func activitySummaryDays(
        from start: DateComponents,
        to end: DateComponents,
        defaultCalendar: Calendar
    ) throws -> (start: DateComponents, end: DateComponents) {
        let startDay = try activitySummaryDay(start, defaultCalendar: defaultCalendar)
        let endDay = try activitySummaryDay(end, defaultCalendar: defaultCalendar)
        // Activity summaries identify calendar days, not 24-hour intervals.
        // Compare Gregorian day labels in one zone even when the input calendars
        // have different time zones. Preserve those labels in the native query.
        var orderingCalendar = Calendar(identifier: .gregorian)
        orderingCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var orderedStart = startDay
        var orderedEnd = endDay
        orderedStart.calendar = orderingCalendar
        orderedEnd.calendar = orderingCalendar
        orderedStart.timeZone = orderingCalendar.timeZone
        orderedEnd.timeZone = orderingCalendar.timeZone
        guard let startDate = orderingCalendar.date(from: orderedStart),
              let endDate = orderingCalendar.date(from: orderedEnd) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")
        }
        try dates(from: startDate, to: endDate, field: "health_activity_summary_range")
        // HKQuery's activity-summary range includes BOTH endpoint days.
        return (startDay, endDay)
    }

    private static func activitySummaryDay(
        _ components: DateComponents,
        defaultCalendar: Calendar
    ) throws -> DateComponents {
        guard let year = components.year,
              let month = components.month,
              let day = components.day else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")
        }
        var calendar = components.calendar ?? defaultCalendar
        if let timeZone = components.timeZone { calendar.timeZone = timeZone }
        var dayComponents = DateComponents()
        dayComponents.calendar = calendar
        dayComponents.timeZone = calendar.timeZone
        dayComponents.era = components.era
        dayComponents.year = year
        dayComponents.month = month
        dayComponents.day = day
        dayComponents.isLeapMonth = components.isLeapMonth
        guard dayComponents.isValidDate(in: calendar),
              let date = calendar.date(from: dayComponents),
              date.timeIntervalSinceReferenceDate.isFinite else {
            throw HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")
        }
        // The installed HealthKit header specifies Gregorian era/year/month/day.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        var result = gregorian.dateComponents([.era, .year, .month, .day], from: date)
        result.calendar = gregorian
        result.timeZone = gregorian.timeZone
        return result
    }
}
#endif
