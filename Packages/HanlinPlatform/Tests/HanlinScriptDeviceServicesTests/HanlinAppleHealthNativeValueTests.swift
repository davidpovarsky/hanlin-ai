#if os(iOS)
import Foundation
import HealthKit
import Testing
@testable import HanlinScriptDeviceServices

/// Real native values/secure archives, with no store query, system prompt or write.
/// These tests cannot establish permission, real records or hardware acceptance.
@Suite("Shared Health native value and cursor validation")
struct HanlinAppleHealthNativeValueTests {
    private func changes() -> HanlinHealthRequest {
        var request = HanlinHealthRequest(operation: .queryChanges)
        request.typeIdentifier = HKQuantityTypeIdentifier.stepCount.rawValue
        request.unitID = .count
        request.query = .init(startDate: Date(timeIntervalSince1970: 1_000.125), endDate: Date(timeIntervalSince1970: 2_000.625), limit: 25)
        return request
    }

    @Test func knownNativeTypesExposeOnlyImplementedReadOperations() throws {
        let names = [HKQuantityTypeIdentifier.stepCount.rawValue, HKQuantityTypeIdentifier.dietaryWater.rawValue,
            HKQuantityTypeIdentifier.heartRateVariabilityRMSSD.rawValue, HKCategoryTypeIdentifier.sleepAnalysis.rawValue,
            HKCategoryTypeIdentifier.menopausalState.rawValue, HKCharacteristicTypeIdentifier.dateOfBirth.rawValue]
        for identifier in names {
            let definition = try HanlinAppleHealthTypes.definition(identifier)
            let descriptor = try HanlinAppleHealthTypes.descriptor(definition)
            #expect(descriptor.identifier == definition.type.identifier)
            #expect(!descriptor.writesImplemented && !descriptor.deletionsImplemented)
            #expect(descriptor.supportedOperations.allSatisfy { !$0.contains("write") && !$0.contains("delete") })
        }
        #expect(throws: HanlinAppleHealthError.unsupportedType("HKQuantityTypeIdentifierUnknown")) {
            _ = try HanlinAppleHealthTypes.definition("HKQuantityTypeIdentifierUnknown")
        }
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthTypes.quantityType(HKCategoryTypeIdentifier.sleepAnalysis.rawValue) }
    }

    @Test func unitFactoriesUseNativeCompatibilityAndPreserveAbsence() throws {
        let type = HKQuantityType(.stepCount)
        let units = try HanlinAppleHealthUnits.compatible(with: type)
        #expect(units.contains { $0.id == .count })
        #expect(!units.contains { $0.id == .meter })
        let zero = HKQuantity(unit: .count(), doubleValue: 0)
        #expect(try HanlinAppleHealthUnits.value(zero, in: .count())?.value == 0)
        #expect(try HanlinAppleHealthUnits.value(nil, in: .count()) == nil)
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthUnits.value(zero, in: .meter()) }
        let kilometers = try HanlinAppleHealthUnits.native(.kilometer)
        #expect(try HanlinAppleHealthUnits.value(HKQuantity(unit: .meter(), doubleValue: 1_000), in: kilometers)?.value == 1)
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthUnits.native(.preferred) }
    }

    @Test func nativeAggregationStyleRejectsInvalidAndMixedStatistics() throws {
        let count = HKQuantityType(.stepCount)
        let heartRate = HKQuantityType(.heartRate)
        #expect(try HanlinAppleHealthUnits.options([.sum], type: count, unit: .count(), separateBySource: true) == [.cumulativeSum, .separateBySource])
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthUnits.options([.average], type: count, unit: .count(), separateBySource: false) }
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthUnits.options([.sum], type: heartRate, unit: HKUnit.count().unitDivided(by: .minute()), separateBySource: false) }
        #expect(throws: (any Error).self) { _ = try HanlinAppleHealthUnits.options([.sum, .average], type: count, unit: .count(), separateBySource: false) }
        let valid = try HanlinAppleHealthUnits.options([.average, .minimum, .maximum], type: heartRate,
            unit: HKUnit.count().unitDivided(by: .minute()), separateBySource: false)
        #expect(valid == [.discreteAverage, .discreteMin, .discreteMax])
    }

    @Test func nativeSleepSampleRetainsItsKnownCategoryCodeAndDates() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let sample = HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            start: start, end: start.addingTimeInterval(3_600))
        let definition = try HanlinAppleHealthTypes.definition(sample.sampleType.identifier)
        let nativeValue = try #require(definition.categoryValues.first { $0.value == sample.value })
        #expect(definition.kind == .category && nativeValue.nativeName == "HKCategoryValueSleepAnalysisAsleepCore")
        #expect(sample.startDate == start && sample.endDate == start.addingTimeInterval(3_600))
        // Unsaved native samples have no sourceRevision. Full record projection
        // is exercised only with actual retrieved records in the store suite.
    }

    @Test func nativeQuantitySampleRetainsActualZeroAndObservationCount() throws {
        let start = Date(timeIntervalSince1970: 1_000.125)
        let sample = HKQuantitySample(type: HKQuantityType(.stepCount), quantity: HKQuantity(unit: .count(), doubleValue: 0),
            start: start, end: start.addingTimeInterval(60))
        let convertedValue = try HanlinAppleHealthUnits.value(sample.quantity, in: .count())
        let value = try #require(convertedValue)
        #expect(value.value == 0 && value.unit == "count")
        #expect(sample.count == 1)
        #expect(HanlinHealthInstant(sample.startDate).timestampSecondsSince1970 == start.timeIntervalSince1970)
    }

    @Test func metadataKeepsIntegerPrecisionAndDeclaresUnsupportedValues() {
        let projection = HanlinAppleHealthService.metadata([
            "integer": NSNumber(value: UInt64.max), "boolean": NSNumber(value: true), "number": NSNumber(value: 0.25),
            "nonfinite": NSNumber(value: Double.infinity), "nested": ["not": "flattened"]
        ])
        #expect(projection.values["integer"]?.integer == "18446744073709551615")
        #expect(projection.values["boolean"]?.boolean == true && projection.values["number"]?.number == 0.25)
        #expect(projection.omitted == ["nested", "nonfinite"])
    }

    @Test func secureNativeAnchorRoundTripsWithoutAProcessLifetimeKey() throws {
        let request = changes()
        let encoded = try HanlinHealthAnchorCodec.encode(HKQueryAnchor(fromValue: 0), request: request)
        #expect(try HanlinHealthAnchorCodec.decode(encoded, request: request) != nil)
        #expect(encoded.utf8.count <= HanlinHealthRequest.maximumEncodedAnchorBytes)
        #expect(try HanlinHealthAnchorCodec.scopeDigest(request) == HanlinHealthAnchorCodec.scopeDigest(changes()))
    }

    @Test(arguments: ["type", "start", "end", "strictStart", "strictEnd", "source", "owner", "unit", "limit"])
    func nativeAnchorRejectsEveryChangedQueryScope(_ field: String) throws {
        var request = changes()
        let encoded = try HanlinHealthAnchorCodec.encode(HKQueryAnchor(fromValue: 0), request: request)
        switch field {
        case "type": request.typeIdentifier = HKQuantityTypeIdentifier.heartRate.rawValue
        case "start": request.query?.startDate = Date(timeIntervalSince1970: 1_000.25)
        case "end": request.query?.endDate = Date(timeIntervalSince1970: 2_000.75)
        case "strictStart": request.query?.strictStartDate = true
        case "strictEnd": request.query?.strictEndDate = true
        case "source": request.query?.sourceBundleIdentifiers = ["com.example.fixture"]
        case "owner": request.query?.onlyCurrentAppSource = true
        case "unit": request.unitID = .preferred
        default: request.query?.limit = 26
        }
        #expect(throws: (any Error).self) { _ = try HanlinHealthAnchorCodec.decode(encoded, request: request) }
    }

    @Test func malformedOversizedAndWrongClassAnchorsAreRejected() throws {
        let request = changes()
        for encoded in ["not-base64", Data("{}".utf8).base64EncodedString(), String(repeating: "A", count: HanlinHealthRequest.maximumEncodedAnchorBytes + 1)] {
            #expect(throws: (any Error).self) { _ = try HanlinHealthAnchorCodec.decode(encoded, request: request) }
        }
        let wrong = try NSKeyedArchiver.archivedData(withRootObject: "not an anchor" as NSString, requiringSecureCoding: true)
        let payload: [String: Any] = ["version": 1, "scopeDigest": try HanlinHealthAnchorCodec.scopeDigest(request), "archive": wrong.base64EncodedString()]
        let encoded = try JSONSerialization.data(withJSONObject: payload).base64EncodedString()
        #expect(throws: (any Error).self) { _ = try HanlinHealthAnchorCodec.decode(encoded, request: request) }
    }

    @Test func nativeActivityGoalsKeepAbsenceSeparateFromActualZero() throws {
        let summary = HKActivitySummary()
        summary.activeEnergyBurned = HKQuantity(unit: .kilocalorie(), doubleValue: 0)
        summary.activeEnergyBurnedGoal = HKQuantity(unit: .kilocalorie(), doubleValue: 0)
        summary.appleMoveTime = HKQuantity(unit: .minute(), doubleValue: 0)
        summary.appleMoveTimeGoal = HKQuantity(unit: .minute(), doubleValue: 0)
        summary.appleExerciseTime = HKQuantity(unit: .minute(), doubleValue: 0)
        summary.appleStandHours = HKQuantity(unit: .count(), doubleValue: 0)
        summary.exerciseTimeGoal = nil; summary.standHoursGoal = nil
        #expect(try HanlinAppleHealthUnits.value(summary.activeEnergyBurned, in: .kilocalorie())?.value == 0)
        #expect(try HanlinAppleHealthUnits.value(summary.appleStandHours, in: .count())?.value == 0)
        #expect(try HanlinAppleHealthUnits.value(summary.exerciseTimeGoal, in: .minute()) == nil)
        #expect(try HanlinAppleHealthUnits.value(summary.standHoursGoal, in: .count()) == nil)
        // A locally created ring summary has no retrieved calendar-day identity.
        // Do not fabricate one to simulate the real activity-summary query.
    }

    @Test func invalidNativeRequestsFailBeforeAnyStoreQueryOrAuthorization() async throws {
        let service = HanlinAppleHealthService(store: HKHealthStore())
        var request = changes(); request.unitID = .meter
        await #expect(throws: (any Error).self) { _ = try await service.execute(request) }
        request = changes(); request.anchor = "malformed"
        await #expect(throws: (any Error).self) { _ = try await service.execute(request) }
        request = .init(operation: .requestAuthorization); request.typeIdentifiers = ["unknown"]
        await #expect(throws: HanlinAppleHealthError.unsupportedType("unknown")) { _ = try await service.execute(request) }
    }

    @Test(arguments: [HanlinHealthOperation.capabilities, .types, .requestAuthorization])
    func preCancelledCallsDoNotStartNativeWork(_ operation: HanlinHealthOperation) async {
        let service = HanlinAppleHealthService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var request = HanlinHealthRequest(operation: operation)
            if operation == .requestAuthorization { request.typeIdentifiers = [HKQuantityTypeIdentifier.stepCount.rawValue] }
            return try await service.execute(request)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
}
#endif
