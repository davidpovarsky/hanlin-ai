#if os(iOS)
import Foundation
import HealthKit
import Testing
@testable import HanlinScriptDeviceServices

/// Uses real HealthKit quantity/type objects and the original service's rejected
/// call paths. It never authorizes access, executes a store query, or writes data.
/// These tests are not evidence of reading a person's HealthKit records.
@Suite("Apple Health query validation and absence semantics")
struct HanlinAppleHealthQueryValidationTests {
    @Test func nativeCumulativeTypesRejectDiscreteAndMixedAggregations() throws {
        let cases: [(HKQuantityType, HKUnit)] = [
            (HKQuantityType(.stepCount), .count()),
            (HKQuantityType(.distanceWalkingRunning), .meter()),
            (HKQuantityType(.activeEnergyBurned), .kilocalorie())
        ]
        for (type, unit) in cases {
            #expect(type.aggregationStyle == .cumulative)
            let options = try HanlinAppleHealthQueryValidation.statisticsOptions([.cumulativeSum], for: type, unit: unit)
            #expect(options == .cumulativeSum)
            let invalidOptions: [Set<HanlinScriptHealthStatisticsOption>] = [[.discreteAverage], [.discreteAverage, .cumulativeSum]]
            for invalid in invalidOptions {
                #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")) {
                    try HanlinAppleHealthQueryValidation.statisticsOptions(invalid, for: type, unit: unit)
                }
            }
        }
    }

    @Test func nativeHeartRateRejectsCumulativeAggregation() throws {
        let type = HKQuantityType(.heartRate)
        let unit = HKUnit.count().unitDivided(by: .minute())
        #expect(type.aggregationStyle != .cumulative)
        #expect(try HanlinAppleHealthQueryValidation.statisticsOptions([.discreteAverage], for: type, unit: unit) == .discreteAverage)
        let invalidOptions: [Set<HanlinScriptHealthStatisticsOption>] = [[.cumulativeSum], [.cumulativeSum, .discreteAverage]]
        for invalid in invalidOptions {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")) {
                try HanlinAppleHealthQueryValidation.statisticsOptions(invalid, for: type, unit: unit)
            }
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_statistics_options")) {
            try HanlinAppleHealthQueryValidation.statisticsOptions([], for: type, unit: unit)
        }
    }

    @Test func incompatibleNativeUnitsFailBeforeObjectiveCConversion() throws {
        let type = HKQuantityType(.stepCount)
        #expect(!type.is(compatibleWith: .meter()))
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_quantity_unit")) {
            try HanlinAppleHealthQueryValidation.statisticsOptions([.cumulativeSum], for: type, unit: .meter())
        }
        let count = HKQuantity(unit: .count(), doubleValue: 42)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_quantity_unit")) {
            try HanlinAppleHealthQueryValidation.quantityValue(count, in: .meter())
        }
        let hour = HKQuantity(unit: .hour(), doubleValue: 1)
        #expect(try HanlinAppleHealthQueryValidation.requiredQuantityValue(hour, in: .minute()) == 60)
    }

    @Test func actualNativeZeroRemainsZeroAndAbsenceRemainsAbsent() throws {
        let zero = HKQuantity(unit: .count(), doubleValue: 0)
        #expect(try HanlinAppleHealthQueryValidation.requiredQuantityValue(zero, in: .count()) == 0)
        #expect(try HanlinAppleHealthQueryValidation.quantityValue(zero, in: .count()) == 0)
        #expect(try HanlinAppleHealthQueryValidation.quantityValue(nil, in: .count()) == nil)
        #expect(throws: HanlinAppleDeviceServiceError.noData(.health)) {
            try HanlinAppleHealthQueryValidation.requiredQuantityValue(nil, in: .count())
        }
    }

    @Test func dateRangesRejectNonfiniteOrReversedInstants() throws {
        let start = Date(timeIntervalSince1970: 1_796_083_200)
        try HanlinAppleHealthQueryValidation.dates(from: start, to: start)
        try HanlinAppleHealthQueryValidation.dates(from: start, to: start.addingTimeInterval(1))
        for invalid in [Date(timeIntervalSince1970: .nan), Date(timeIntervalSince1970: .infinity), Date(timeIntervalSince1970: -.infinity)] {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_date_range")) {
                try HanlinAppleHealthQueryValidation.dates(from: invalid, to: start)
            }
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_date_range")) {
                try HanlinAppleHealthQueryValidation.dates(from: start, to: invalid)
            }
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_date_range")) {
            try HanlinAppleHealthQueryValidation.dates(from: start.addingTimeInterval(1), to: start)
        }
    }

    @Test func callerWorkoutLimitsAboveFiveHundredArePreservedExactly() throws {
        for limit in [1, 100, 500, 501, 10_000, Int.max] {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.workout(nil)],
                sortDescriptors: [],
                limit: try HanlinAppleHealthQueryValidation.workoutLimit(limit)
            )
            #expect(descriptor.limit == limit)
        }
        for invalid in [0, -1, Int.min] {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_workout_query")) {
                try HanlinAppleHealthQueryValidation.workoutLimit(invalid)
            }
        }
        // Native Swift no-limit representation is nil. This does not extend
        // the existing service's explicit, positive Int limit contract.
        let nativeUnlimited = HKSampleQueryDescriptor(predicates: [.workout(nil)], sortDescriptors: [], limit: nil)
        #expect(nativeUnlimited.limit == nil)
    }

    @Test func activitySummaryRangeKeepsTheInclusiveEndDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = DateComponents(year: 2026, month: 3, day: 7)
        let end = DateComponents(year: 2026, month: 3, day: 8)
        let result = try HanlinAppleHealthQueryValidation.activitySummaryDays(from: start, to: end, defaultCalendar: calendar)
        #expect(result.start.year == 2026 && result.start.month == 3 && result.start.day == 7)
        #expect(result.end.year == 2026 && result.end.month == 3 && result.end.day == 8)
        #expect(result.start.era != nil && result.end.era != nil)
        #expect(result.start.calendar?.identifier == .gregorian && result.end.calendar?.identifier == .gregorian)
        // A same-day request remains one inclusive day, including at DST change.
        let sameDay = try HanlinAppleHealthQueryValidation.activitySummaryDays(from: end, to: end, defaultCalendar: calendar)
        #expect(sameDay.start == sameDay.end)
    }

    @Test func activitySummaryDaysRejectInvalidDatesAndNormalizeTheInputCalendar() throws {
        let calendar = Calendar(identifier: .gregorian)
        let end = DateComponents(year: 2026, month: 12, day: 1)
        for invalid in [DateComponents(), DateComponents(year: 2026, month: 2, day: 29), DateComponents(year: 2026, month: 13, day: 1)] {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")) {
                try HanlinAppleHealthQueryValidation.activitySummaryDays(from: invalid, to: end, defaultCalendar: calendar)
            }
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")) {
            try HanlinAppleHealthQueryValidation.activitySummaryDays(from: end, to: DateComponents(year: 2026, month: 11, day: 30), defaultCalendar: calendar)
        }
        let leapDay = DateComponents(year: 2024, month: 2, day: 29)
        let leap = try HanlinAppleHealthQueryValidation.activitySummaryDays(from: leapDay, to: leapDay, defaultCalendar: calendar)
        #expect(leap.start.day == 29 && leap.end.day == 29)
        var buddhistDay = DateComponents(year: 2569, month: 12, day: 1)
        buddhistDay.calendar = Calendar(identifier: .buddhist)
        let normalized = try HanlinAppleHealthQueryValidation.activitySummaryDays(from: buddhistDay, to: buddhistDay, defaultCalendar: calendar)
        #expect(normalized.start.calendar?.identifier == .gregorian)
        #expect(normalized.start.year == 2026 && normalized.start.month == 12 && normalized.start.day == 1)
    }

    @Test func rejectedServiceRequestsNeverReachAuthorizationOrTheStore() async throws {
        let service = HanlinAppleHealthService()
        let date = Date(timeIntervalSince1970: 1_796_083_200)
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")) {
            try await service.sum(.heartRate, from: date, to: date)
        }
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_statistics_aggregation")) {
            try await service.statistics(.steps, from: date, to: date, options: [.discreteAverage])
        }
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_activity_summary_range")) {
            try await service.activitySummaries(from: DateComponents(), to: DateComponents())
        }
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_workout_query")) {
            try await service.workouts(from: date, to: date, limit: 0, reversed: false)
        }
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("health_date_range")) {
            try await service.sum(.steps, from: date, to: date.addingTimeInterval(-1))
        }
    }

    @Test(arguments: ["authorization", "sum", "statistics", "activity", "workouts"])
    func cancelledCallsExitBeforeAnyAuthorizationOrQuery(_ operation: String) async {
        let service = HanlinAppleHealthService()
        let task = Task {
            // Cancel from inside the task so cancellation is deterministic before
            // the actor call. No race with scheduling or an authorization prompt.
            withUnsafeCurrentTask { $0?.cancel() }
            let date = Date(timeIntervalSince1970: 1_796_083_200)
            switch operation {
            case "authorization": try await service.requestReadAuthorization(for: [.steps])
            case "sum": _ = try await service.sum(.steps, from: date, to: date)
            case "statistics": _ = try await service.statistics(.steps, from: date, to: date, options: [.cumulativeSum])
            case "activity":
                let day = DateComponents(year: 2026, month: 12, day: 1)
                _ = try await service.activitySummaries(from: day, to: day)
            default: _ = try await service.workouts(from: date, to: date, limit: 100, reversed: true)
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
#endif
