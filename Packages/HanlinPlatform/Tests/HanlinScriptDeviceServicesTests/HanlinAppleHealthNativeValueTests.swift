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

    @Test func knownNativeTypesExposeOnlyTheirImplementedOperations() throws {
        let names = [HKQuantityTypeIdentifier.stepCount.rawValue, HKQuantityTypeIdentifier.dietaryWater.rawValue,
            HKQuantityTypeIdentifier.heartRateVariabilityRMSSD.rawValue, HKCategoryTypeIdentifier.sleepAnalysis.rawValue,
            HKCategoryTypeIdentifier.menopausalState.rawValue, HKCharacteristicTypeIdentifier.dateOfBirth.rawValue]
        for identifier in names {
            let definition = try HanlinAppleHealthTypes.definition(identifier)
            let descriptor = try HanlinAppleHealthTypes.descriptor(definition)
            #expect(descriptor.identifier == definition.type.identifier)
            let writable = [HKQuantityTypeIdentifier.stepCount.rawValue, HKQuantityTypeIdentifier.dietaryWater.rawValue,
                HKCategoryTypeIdentifier.sleepAnalysis.rawValue].contains(identifier)
            #expect(descriptor.writesImplemented == writable && descriptor.deletionsImplemented == writable)
            #expect(descriptor.supportedOperations.contains("health.write_samples") == writable)
            #expect(descriptor.supportedOperations.contains("health.delete_own_samples") == writable)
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

private actor HealthMutationCompletionFixture {
    private var callback: (@Sendable (HanlinHealthNativeMutationCompletion) -> Void)?
    private var entered: CheckedContinuation<Void, Never>?
    private(set) var submissions = 0
    func register(_ callback: @escaping @Sendable (HanlinHealthNativeMutationCompletion) -> Void) {
        submissions += 1; self.callback = callback
        entered?.resume(); entered = nil
    }
    func waitForSubmission() async {
        if submissions > 0 { return }
        await withCheckedContinuation { entered = $0 }
    }
    func complete(_ completion: HanlinHealthNativeMutationCompletion) {
        let retained = callback; callback = nil; retained?(completion)
    }
}

/// Original native constructors plus the production callback-lifetime helper.
/// Controlled callbacks are explicitly fixtures, not Health-store acknowledgments.
/// No test in this suite prompts, queries records, saves or deletes Health data.
@Suite("Shared Health mutation values and completion lifetime")
struct HanlinAppleHealthMutationNativeValueTests {
    private func water() -> HanlinHealthWriteSample {
        .init(typeIdentifier: HKQuantityTypeIdentifier.dietaryWater.rawValue,
            startDate: Date(timeIntervalSince1970: 1_000.125), endDate: Date(timeIntervalSince1970: 1_060.625),
            value: 0, unitID: .milliliter,
            metadata: .init(wasUserEntered: true, foodType: "Water", timeZoneIdentifier: "UTC"))
    }

    @Test func actualNativeWaterSampleRetainsZeroDatesAndClosedMetadata() throws {
        let input = water()
        let actual = try #require(HanlinAppleHealthService.nativeWriteSample(input) as? HKQuantitySample)
        #expect(actual.quantity.doubleValue(for: .literUnit(with: .milli)) == 0)
        #expect(actual.startDate == input.startDate && actual.endDate == input.endDate)
        #expect(actual.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true)
        #expect(actual.metadata?[HKMetadataKeyFoodType] as? String == "Water")
        #expect(actual.metadata?[HKMetadataKeyTimeZone] as? String == "UTC")
        #expect(Set(actual.metadata?.keys.map { $0 } ?? []) == [HKMetadataKeyWasUserEntered, HKMetadataKeyFoodType, HKMetadataKeyTimeZone])
        // A native object UUID is not a saved-record receipt. Do not access its
        // sourceRevision or present it as actual store ownership.
    }

    @Test func everyAdvertisedWritableQuantityHasACompatibleNativeConstructor() throws {
        #expect(HanlinAppleHealthTypes.writableQuantityIdentifiers.count == 49)
        for identifier in HanlinAppleHealthTypes.writableQuantityIdentifiers.sorted(by: { $0.rawValue < $1.rawValue }) {
            let type = HKQuantityType(identifier)
            let unit = try #require(HanlinAppleHealthUnits.compatible(with: type).first)
            var input = water(); input.typeIdentifier = identifier.rawValue; input.unitID = unit.id; input.metadata = nil
            let actual = try #require(HanlinAppleHealthService.nativeWriteSample(input) as? HKQuantitySample)
            #expect(actual.quantityType == type)
            #expect(actual.quantity.doubleValue(for: try HanlinAppleHealthUnits.native(unit.id)) == 0)
        }
    }

    @Test(arguments: [HKCategoryValueSleepAnalysis.inBed.rawValue, HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
        HKCategoryValueSleepAnalysis.awake.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
        HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue])
    func sleepCategoriesUseActualNativeCodes(_ value: Int) throws {
        let input = HanlinHealthWriteSample(typeIdentifier: HKCategoryTypeIdentifier.sleepAnalysis.rawValue,
            startDate: Date(timeIntervalSince1970: 1_000), endDate: Date(timeIntervalSince1970: 4_600), categoryValue: value)
        let actual = try #require(HanlinAppleHealthService.nativeWriteSample(input) as? HKCategorySample)
        #expect(actual.value == value && actual.categoryType == HKCategoryType(.sleepAnalysis))
    }

    @Test func mindfulnessUsesNotApplicableAndInvalidTypesUnitsCodesFailEarly() throws {
        var input = HanlinHealthWriteSample(typeIdentifier: HKCategoryTypeIdentifier.mindfulSession.rawValue,
            startDate: Date(timeIntervalSince1970: 1_000), endDate: Date(timeIntervalSince1970: 1_060),
            categoryValue: HKCategoryValue.notApplicable.rawValue)
        let actual = try #require(HanlinAppleHealthService.nativeWriteSample(input) as? HKCategorySample)
        #expect(actual.value == HKCategoryValue.notApplicable.rawValue)
        input.categoryValue = 99
        #expect(throws: (any Error).self) { try HanlinAppleHealthService.validateWriteSample(input) }
        input = water(); input.unitID = .meter
        #expect(throws: HanlinAppleHealthError.unsupportedUnit("meter")) { try HanlinAppleHealthService.validateWriteSample(input) }
        input = water(); input.typeIdentifier = HKQuantityTypeIdentifier.stepCount.rawValue; input.unitID = .count
        #expect(throws: HanlinAppleHealthError.invalidRequest("food_type_metadata_requires_nutrition_sample")) {
            try HanlinAppleHealthService.validateWriteSample(input)
        }
        for identifier in [HKQuantityTypeIdentifier.appleExerciseTime.rawValue, HKCategoryTypeIdentifier.appleStandHour.rawValue,
                           HKCharacteristicTypeIdentifier.dateOfBirth.rawValue, HKObjectType.workoutType().identifier] {
            #expect(throws: (any Error).self) { _ = try HanlinAppleHealthTypes.writableDefinition(identifier) }
        }
    }

    @Test func sharingGuardRequiresEveryCurrentNativeTypeObservation() throws {
        let id = HKQuantityTypeIdentifier.dietaryWater.rawValue
        #expect(throws: Never.self) { try HanlinAppleHealthService.requireSharingAuthorization([id: .sharingAuthorized]) }
        for status in [HKAuthorizationStatus.notDetermined, .sharingDenied] {
            #expect(throws: HanlinAppleHealthError.sharingAuthorizationRequired([id])) {
                try HanlinAppleHealthService.requireSharingAuthorization([id: status, "other": .sharingAuthorized])
            }
        }
    }

    @Test func unresolvedOwnershipNeverBecomesAnUnscopedDeletion() {
        let id = UUID()
        #expect(throws: HanlinAppleHealthError.ownedSamplesNotResolved([id.uuidString])) {
            try HanlinAppleHealthService.validateOwnedSamples([], requested: [id],
                typeIdentifier: HKQuantityTypeIdentifier.dietaryWater.rawValue, source: HKSource.default())
        }
        // Positive/foreign-source ownership requires actual retrieved records;
        // an unsaved sample with a fabricated source is deliberately not used.
    }

    @Test func currentAppSourceUsesOnlyTheActualApplicationIdentity() throws {
        let bundle = Bundle.main
        let identifier = bundle.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["app", "appex"].contains(bundle.bundleURL.pathExtension.lowercased()),
           let identifier, !identifier.isEmpty {
            let source = try HanlinAppleHealthService.currentAppSource()
            #expect(source.bundleIdentifier == identifier)
        } else {
            #expect(throws: HanlinAppleHealthError.nativeValue("application_source_requires_application_bundle")) {
                _ = try HanlinAppleHealthService.currentAppSource()
            }
        }
    }

    @Test func matchingRecordIDsDoNotBypassSourceResolution() throws {
        let sample = try HanlinAppleHealthService.nativeWriteSample(water())
        let expected = HanlinAppleHealthError.nativeValue("controlled_source_unavailable")
        func unavailableSource() throws -> HKSource { throw expected }
        #expect(throws: expected) {
            try HanlinAppleHealthService.validateOwnedSamples([sample], requested: [sample.uuid],
                typeIdentifier: sample.sampleType.identifier, source: try unavailableSource())
        }
        // This is an unsaved native value. The throwing source resolver must
        // prevent reading its nonexistent sourceRevision; no source is forged.
    }

    @Test(arguments: [HanlinHealthOperation.writeSamples, .deleteOwnSamples])
    func preCancelledMutationDoesNotEnterTheNativeStore(_ operation: HanlinHealthOperation) async {
        let service = HanlinAppleHealthService()
        var request = HanlinHealthRequest(operation: operation)
        if operation == .writeSamples { request.samples = [water()] }
        else { request.typeIdentifier = HKQuantityTypeIdentifier.dietaryWater.rawValue; request.sampleIDs = [UUID().uuidString] }
        let input = request
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(input)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func preCancelledCompletionHandoffDoesNotInvokeItsSubmitClosure() async {
        let fixture = HealthMutationCompletionFixture()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleHealthService.awaitMutationCompletion(operation: .writeSamples, requestID: nil,
                submittedSampleIDs: [UUID().uuidString], requestedDeletionIDs: [], typeIdentifiers: [HKQuantityTypeIdentifier.dietaryWater.rawValue]) { callback in
                    Task { await fixture.register(callback) }
                }
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(await fixture.submissions == 0)
    }

    @Test func lateCancellationRetainsTheControlledCompletionAndNeverResubmits() async throws {
        let fixture = HealthMutationCompletionFixture()
        let id = UUID().uuidString
        let task = Task {
            try await HanlinAppleHealthService.awaitMutationCompletion(operation: .writeSamples, requestID: "correlation",
                submittedSampleIDs: [id], requestedDeletionIDs: [], typeIdentifiers: [HKQuantityTypeIdentifier.dietaryWater.rawValue]) { callback in
                    Task { await fixture.register(callback) }
                }
        }
        await fixture.waitForSubmission()
        task.cancel()
        let completion = HanlinHealthNativeMutationCompletion(success: true, deletionCount: nil, error: nil)
        await fixture.complete(completion)
        let receipt = try await task.value
        #expect(receipt.outcome == .committed && receipt.confirmedSavedSampleIDs == [id])
        #expect(receipt.cancellationRequestedAfterSubmission && !receipt.automaticRetryAllowed)
        #expect(receipt.requestID == "correlation" && receipt.nativeError == nil)
        #expect(await fixture.submissions == 1)
        #expect(receipt.completedAt.timestampSecondsSince1970 == completion.observedAt.timeIntervalSince1970)
        #expect(receipt.submittedAt.timestampSecondsSince1970.isFinite)
    }

    @Test(arguments: ["atomicSaveFailure", "contradictorySave", "failedDeletion", "invalidDeletionCount", "zeroDeletion"])
    func controlledNativeCallbackOutcomesStayDistinct(_ scenario: String) async throws {
        let deletion = scenario.contains("Deletion")
        let operation: HanlinHealthOperation = deletion ? .deleteOwnSamples : .writeSamples
        let id = UUID().uuidString
        let success = scenario != "atomicSaveFailure" && scenario != "failedDeletion"
        let count = scenario == "invalidDeletionCount" ? String(Int.max) : deletion ? "0" : nil
        let hasError = ["atomicSaveFailure", "contradictorySave", "failedDeletion"].contains(scenario)
        let error: NSError? = hasError ? NSError(domain: "ControlledNativeCompletionFixture", code: 17,
            userInfo: [NSLocalizedDescriptionKey: "Fixture callback error; no store call."]) : nil
        let receipt = try await HanlinAppleHealthService.awaitMutationCompletion(operation: operation, requestID: nil,
            submittedSampleIDs: deletion ? [] : [id], requestedDeletionIDs: deletion ? [id] : [],
            typeIdentifiers: [HKQuantityTypeIdentifier.dietaryWater.rawValue]) { callback in
                callback(.init(success: success, deletionCount: count, error: error))
            }
        let expected: HanlinHealthMutationOutcome = scenario == "atomicSaveFailure" ? .notCommitted
            : scenario == "zeroDeletion" ? .committed : .unconfirmed
        #expect(receipt.outcome == expected && receipt.nativeCompletionSucceeded == success)
        #expect(receipt.confirmedSavedSampleIDs.isEmpty && !receipt.automaticRetryAllowed)
        #expect(receipt.nativeReportedDeletionCount == count)
        #expect(receipt.confirmedDeletedCount == (scenario == "zeroDeletion" ? "0" : nil))
        #expect(receipt.nativeError?.domain == (hasError ? "ControlledNativeCompletionFixture" : nil))
        #expect(receipt.nativeError?.code == (hasError ? 17 : nil))
    }

    @Test func correlationDoesNotPretendToBeAnIdempotencyKey() async throws {
        let id = UUID().uuidString
        func fixtureReceipt() async throws -> HanlinHealthMutationReceipt {
            try await HanlinAppleHealthService.awaitMutationCompletion(operation: .writeSamples, requestID: "same-correlation",
                submittedSampleIDs: [id], requestedDeletionIDs: [], typeIdentifiers: [HKQuantityTypeIdentifier.dietaryWater.rawValue]) {
                    $0(.init(success: true, deletionCount: nil, error: nil))
                }
        }
        let first = try await fixtureReceipt(); let second = try await fixtureReceipt()
        #expect(first.requestID == second.requestID && first.attemptID != second.attemptID)
        #expect(!first.automaticRetryAllowed && !second.automaticRetryAllowed)
    }
}
#endif
