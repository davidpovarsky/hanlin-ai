#if os(iOS)
import Foundation
import HealthKit

public actor HanlinAppleHealthService {
    public static let shared = HanlinAppleHealthService()
    // Same actor's domain extensions share the original injected native store.
    let store: HKHealthStore

    public nonisolated static var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    public init(store: HKHealthStore = .init()) { self.store = store }

    public func requestReadAuthorization(for metrics: Set<HanlinScriptHealthMetric>) async throws {
        try Task.checkCancellation()
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HanlinAppleDeviceServiceError.unavailable(.health)
        }
        let types = Set(metrics.map { quantityType($0) })
        try Task.checkCancellation()
        try await store.requestAuthorization(toShare: [], read: Set(types))
        // Completion means the system's authorization flow finished. It does
        // not reveal which read permissions the person granted.
        try Task.checkCancellation()
    }

    public func sum(
        _ metric: HanlinScriptHealthMetric,
        from startDate: Date,
        to endDate: Date
    ) async throws -> HanlinScriptHealthQuantity {
        try Task.checkCancellation()
        try HanlinAppleHealthQueryValidation.dates(from: startDate, to: endDate)
        let type = quantityType(metric)
        let unit = unit(for: metric)
        let options = try HanlinAppleHealthQueryValidation.statisticsOptions(
            [.cumulativeSum], for: type, unit: unit
        )
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HanlinAppleDeviceServiceError.unavailable(.health)
        }
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate)
        let samples = HKSamplePredicate.quantitySample(type: type, predicate: predicate)
        try Task.checkCancellation()
        let statistics = try await HKStatisticsQueryDescriptor(
            predicate: samples,
            options: options
        ).result(for: store)
        try Task.checkCancellation()
        let value = try HanlinAppleHealthQueryValidation.requiredQuantityValue(statistics?.sumQuantity(), in: unit)
        return .init(
            metric: metric,
            value: value,
            unit: unit.unitString,
            startDate: startDate,
            endDate: endDate
        )
    }

    public func statistics(
        _ metric: HanlinScriptHealthMetric,
        from startDate: Date,
        to endDate: Date,
        options: Set<HanlinScriptHealthStatisticsOption>
    ) async throws -> HanlinScriptHealthStatistics? {
        try Task.checkCancellation()
        try HanlinAppleHealthQueryValidation.dates(from: startDate, to: endDate)
        let type = quantityType(metric)
        let unit = unit(for: metric)
        let nativeOptions = try HanlinAppleHealthQueryValidation.statisticsOptions(options, for: type, unit: unit)
        try await requestReadAuthorization(for: [metric])
        try Task.checkCancellation()
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate)
        let samples = HKSamplePredicate.quantitySample(type: type, predicate: predicate)
        try Task.checkCancellation()
        let statistics = try await HKStatisticsQueryDescriptor(
            predicate: samples,
            options: nativeOptions
        ).result(for: store)
        try Task.checkCancellation()
        let sum = try HanlinAppleHealthQueryValidation.quantityValue(
            options.contains(.cumulativeSum) ? statistics?.sumQuantity() : nil, in: unit
        )
        let average = try HanlinAppleHealthQueryValidation.quantityValue(
            options.contains(.discreteAverage) ? statistics?.averageQuantity() : nil, in: unit
        )
        guard sum != nil || average != nil else { return nil }
        return .init(
            metric: metric,
            unit: unit.unitString,
            startDate: startDate,
            endDate: endDate,
            sum: sum,
            average: average
        )
    }

    public func activitySummaries(
        from startComponents: DateComponents,
        to endComponents: DateComponents
    ) async throws -> [HanlinScriptHealthActivitySummary] {
        try Task.checkCancellation()
        let calendar = Calendar.current
        let days = try HanlinAppleHealthQueryValidation.activitySummaryDays(
            from: startComponents, to: endComponents, defaultCalendar: calendar
        )
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HanlinAppleDeviceServiceError.unavailable(.health)
        }
        try Task.checkCancellation()
        try await store.requestAuthorization(toShare: [], read: [HKObjectType.activitySummaryType()])
        try Task.checkCancellation()
        let predicate = HKQuery.predicate(
            forActivitySummariesBetweenStart: days.start,
            end: days.end
        )
        try Task.checkCancellation()
        let summaries = try await HKActivitySummaryQueryDescriptor(predicate: predicate).result(for: store)
        try Task.checkCancellation()
        return try summaries.map { summary in
            try Task.checkCancellation()
            let components = summary.dateComponents(for: calendar)
            var dateComponents: [String: Int] = [:]
            if let era = components.era { dateComponents["era"] = era }
            if let year = components.year { dateComponents["year"] = year }
            if let month = components.month { dateComponents["month"] = month }
            if let day = components.day { dateComponents["day"] = day }
            return .init(
                dateComponents: dateComponents,
                activityMoveMode: summary.activityMoveMode.rawValue,
                activeEnergyBurned: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.activeEnergyBurned, in: .kilocalorie()),
                activeEnergyBurnedGoal: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.activeEnergyBurnedGoal, in: .kilocalorie()),
                appleMoveTime: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleMoveTime, in: .minute()),
                appleMoveTimeGoal: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleMoveTimeGoal, in: .minute()),
                appleExerciseTime: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleExerciseTime, in: .minute()),
                appleExerciseTimeGoal: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleExerciseTimeGoal, in: .minute()),
                appleStandHours: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleStandHours, in: .count()),
                appleStandHoursGoal: try HanlinAppleHealthQueryValidation.requiredQuantityValue(summary.appleStandHoursGoal, in: .count())
            )
        }
    }

    public func workouts(
        from startDate: Date,
        to endDate: Date,
        limit: Int,
        reversed: Bool
    ) async throws -> [HanlinScriptHealthWorkout] {
        try Task.checkCancellation()
        try HanlinAppleHealthQueryValidation.dates(from: startDate, to: endDate, field: "health_workout_query")
        let nativeLimit = try HanlinAppleHealthQueryValidation.workoutLimit(limit)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HanlinAppleDeviceServiceError.unavailable(.health)
        }
        let workoutType = HKWorkoutType.workoutType()
        try Task.checkCancellation()
        try await store.requestAuthorization(toShare: [], read: [workoutType])
        try Task.checkCancellation()
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate)
        let order: SortOrder = reversed ? .reverse : .forward
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\HKWorkout.startDate, order: order)],
            limit: nativeLimit
        )
        try Task.checkCancellation()
        let values: [HKWorkout] = try await descriptor.result(for: store)
        try Task.checkCancellation()
        return try values.map { workout in
            try Task.checkCancellation()
            var statistics: [HanlinScriptHealthMetric: HanlinScriptHealthStatistics] = [:]
            for metric in HanlinScriptHealthMetric.allCases {
                let native = quantityType(metric)
                guard let value = workout.statistics(for: native),
                      let result = try healthStatistics(value, metric: metric) else { continue }
                statistics[metric] = result
            }
            return .init(
                uuid: workout.uuid.uuidString.lowercased(),
                workoutActivityType: workout.workoutActivityType.rawValue,
                startDate: workout.startDate,
                endDate: workout.endDate,
                duration: workout.duration,
                statistics: statistics
            )
        }
    }

    private func healthStatistics(
        _ statistics: HKStatistics,
        metric: HanlinScriptHealthMetric
    ) throws -> HanlinScriptHealthStatistics? {
        let unit = unit(for: metric)
        try HanlinAppleHealthQueryValidation.quantityUnit(unit, for: statistics.quantityType)
        let sum = try HanlinAppleHealthQueryValidation.quantityValue(statistics.sumQuantity(), in: unit)
        let average = try HanlinAppleHealthQueryValidation.quantityValue(statistics.averageQuantity(), in: unit)
        guard sum != nil || average != nil else { return nil }
        return .init(
            metric: metric,
            unit: unit.unitString,
            startDate: statistics.startDate,
            endDate: statistics.endDate,
            sum: sum,
            average: average
        )
    }

    private func quantityType(_ metric: HanlinScriptHealthMetric) -> HKQuantityType {
        let identifier: HKQuantityTypeIdentifier = switch metric {
        case .steps: .stepCount
        case .walkingRunningDistance: .distanceWalkingRunning
        case .activeEnergy: .activeEnergyBurned
        case .heartRate: .heartRate
        }
        return HKQuantityType(identifier)
    }

    private func unit(for metric: HanlinScriptHealthMetric) -> HKUnit {
        switch metric {
        case .steps: .count()
        case .walkingRunningDistance: .meter()
        case .activeEnergy: .kilocalorie()
        case .heartRate: .count().unitDivided(by: .minute())
        }
    }
}
#endif
