#if os(iOS)
import Foundation
import HealthKit

extension HanlinAppleHealthService {
    nonisolated static func validateWriteSample(_ sample: HanlinHealthWriteSample) throws {
        try sample.validate()
        let definition = try HanlinAppleHealthTypes.writableDefinition(sample.typeIdentifier)
        guard let type = definition.type as? HKSampleType else {
            throw HanlinAppleHealthError.invalidRequest("writable_sample_type_required")
        }
        let duration = sample.endDate.timeIntervalSince(sample.startDate)
        if type.isMinimumDurationRestricted && duration < type.minimumAllowedDuration {
            throw HanlinAppleHealthError.invalidRequest("sample_below_native_minimum_duration")
        }
        if type.isMaximumDurationRestricted && duration > type.maximumAllowedDuration {
            throw HanlinAppleHealthError.invalidRequest("sample_above_native_maximum_duration")
        }
        if let quantityType = type as? HKQuantityType {
            guard sample.value != nil, let unitID = sample.unitID, sample.categoryValue == nil else {
                throw HanlinAppleHealthError.invalidRequest("quantity_type_requires_quantity_fields")
            }
            let unit = try HanlinAppleHealthUnits.native(unitID)
            guard quantityType.is(compatibleWith: unit) else { throw HanlinAppleHealthError.unsupportedUnit(unitID.rawValue) }
        } else if type is HKCategoryType {
            guard sample.value == nil, sample.unitID == nil, let categoryValue = sample.categoryValue,
                  definition.categoryValues.contains(where: { $0.value == categoryValue }) else {
                throw HanlinAppleHealthError.invalidRequest("unsupported_native_category_value")
            }
        } else { throw HanlinAppleHealthError.invalidRequest("unsupported_sample_constructor") }
        if sample.metadata?.foodType != nil && !sample.typeIdentifier.hasPrefix("HKQuantityTypeIdentifierDietary") {
            throw HanlinAppleHealthError.invalidRequest("food_type_metadata_requires_nutrition_sample")
        }
    }

    nonisolated static func nativeWriteSample(_ sample: HanlinHealthWriteSample) throws -> HKSample {
        try validateWriteSample(sample)
        let type = try HanlinAppleHealthTypes.writableDefinition(sample.typeIdentifier).type
        var metadata: [String: Any] = [:]
        if let value = sample.metadata?.wasUserEntered { metadata[HKMetadataKeyWasUserEntered] = value }
        if let value = sample.metadata?.foodType { metadata[HKMetadataKeyFoodType] = value }
        if let value = sample.metadata?.timeZoneIdentifier { metadata[HKMetadataKeyTimeZone] = value }
        if let type = type as? HKQuantityType, let value = sample.value, let unitID = sample.unitID {
            return HKQuantitySample(type: type, quantity: HKQuantity(unit: try HanlinAppleHealthUnits.native(unitID), doubleValue: value),
                start: sample.startDate, end: sample.endDate, metadata: metadata)
        }
        if let type = type as? HKCategoryType, let value = sample.categoryValue {
            return HKCategorySample(type: type, value: value, start: sample.startDate, end: sample.endDate, metadata: metadata)
        }
        throw HanlinAppleHealthError.invalidRequest("unsupported_sample_constructor")
    }

    nonisolated static func requireSharingAuthorization(_ observations: [String: HKAuthorizationStatus]) throws {
        let missing = observations.filter { $0.value != .sharingAuthorized }.keys.sorted()
        guard missing.isEmpty else { throw HanlinAppleHealthError.sharingAuthorizationRequired(missing) }
    }

    private func requireCurrentSharing(_ types: [HKSampleType]) throws {
        try Task.checkCancellation()
        let observations = Dictionary(uniqueKeysWithValues: Set(types).map {
            ($0.identifier, store.authorizationStatus(for: $0))
        })
        // This native status concerns saving only. A read result, completed
        // authorization request or the original health metadata cannot replace it.
        try Self.requireSharingAuthorization(observations)
    }

    func writeSamples(_ request: HanlinHealthRequest) async throws -> HanlinHealthMutationReceipt {
        guard let values = request.samples, !values.isEmpty else {
            throw HanlinAppleHealthError.invalidRequest("nonempty_write_samples_required")
        }
        let types = try values.map { value -> HKSampleType in
            try Self.validateWriteSample(value)
            return try HanlinAppleHealthTypes.sampleType(value.typeIdentifier)
        }
        try requireCurrentSharing(types)
        let earliest = store.earliestPermittedSampleDate()
        guard values.allSatisfy({ $0.endDate >= earliest }) else {
            throw HanlinAppleHealthError.invalidRequest("sample_precedes_native_earliest_permitted_date")
        }
        let samples = try values.map { value in
            try Task.checkCancellation(); return try Self.nativeWriteSample(value)
        }
        let ids = samples.map { $0.uuid.uuidString }
        let identifiers = Set(types.map(\.identifier)).sorted()
        let nativeStore = store
        return try await Self.awaitMutationCompletion(operation: .writeSamples, requestID: request.requestID,
            submittedSampleIDs: ids, requestedDeletionIDs: [], typeIdentifiers: identifiers) { completion in
                nativeStore.save(samples) { success, error in
                    completion(.init(success: success, deletionCount: nil, error: error))
                }
            }
    }

    func deleteOwnSamples(_ request: HanlinHealthRequest) async throws -> HanlinHealthMutationReceipt {
        let identifier = try request.requiredTypeIdentifier()
        let definition = try HanlinAppleHealthTypes.writableDefinition(identifier)
        guard let type = definition.type as? HKSampleType, let requested = request.sampleIDs else {
            throw HanlinAppleHealthError.invalidRequest("exact_type_and_sample_ids_required")
        }
        let ids = try HanlinHealthRequest.canonicalSampleIDs(requested)
        let ownSource = try Self.currentAppSource()
        try requireCurrentSharing([type])
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(with: Set(ids)), HKQuery.predicateForObjects(from: ownSource)
        ])
        try Task.checkCancellation()
        // Resolve only these exact IDs AND this application's actual source.
        // Missing, unreadable or foreign records never trigger an unscoped query.
        let actual = try await HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate<HKSample>.sample(type: type, predicate: predicate)],
            sortDescriptors: [], limit: ids.count + 1).result(for: store)
        try Task.checkCancellation()
        try Self.validateOwnedSamples(actual, requested: ids, typeIdentifier: identifier, source: ownSource)
        // The user can revoke sharing between awaits. HealthKit also enforces
        // ownership/authorization again when executing the native deletion.
        try requireCurrentSharing([type])
        let nativeStore = store
        return try await Self.awaitMutationCompletion(operation: .deleteOwnSamples, requestID: request.requestID,
            submittedSampleIDs: [], requestedDeletionIDs: ids.map(\.uuidString), typeIdentifiers: [identifier]) { completion in
                let exactOwnedPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                    HKQuery.predicateForObjects(with: Set(ids)), HKQuery.predicateForObjects(from: ownSource)
                ])
                nativeStore.deleteObjects(of: type, predicate: exactOwnedPredicate) { success, count, error in
                    completion(.init(success: success, deletionCount: String(count), error: error))
                }
            }
    }

    nonisolated static func validateOwnedSamples(_ samples: [HKSample], requested: [UUID],
        typeIdentifier: String, source: @autoclosure () throws -> HKSource) throws {
        let requestedIDs = Set(requested)
        let actualIDs = Set(samples.map(\.uuid))
        guard actualIDs == requestedIDs, samples.count == requestedIDs.count else {
            let unresolved = requestedIDs.subtracting(actualIDs).map(\.uuidString).sorted()
            throw HanlinAppleHealthError.ownedSamplesNotResolved(unresolved.isEmpty ? requested.map(\.uuidString).sorted() : unresolved)
        }
        // Resolve the native source only after the exact record set is known.
        // A missing record must fail without consulting application identity.
        let currentSource = try source()
        for sample in samples {
            // Only retrieved native query results reach this helper; unsaved
            // samples do not have a valid sourceRevision and are not fixtures.
            guard sample.sampleType.identifier == typeIdentifier, sample.sourceRevision.source == currentSource else {
                throw HanlinAppleHealthError.ownedSamplesNotResolved([sample.uuid.uuidString])
            }
        }
    }

    /// A per-call native completion handoff, not a registry or retry mechanism.
    /// Task cancellation before entry throws. After entry the actual native
    /// completion is awaited and reported; no cancellation timeout invents a
    /// not-written outcome or abandons a callback which may acknowledge a write.
    nonisolated static func awaitMutationCompletion(
        operation: HanlinHealthOperation, requestID: String?, submittedSampleIDs: [String],
        requestedDeletionIDs: [String], typeIdentifiers: [String],
        submit: @Sendable (@escaping @Sendable (HanlinHealthNativeMutationCompletion) -> Void) -> Void
    ) async throws -> HanlinHealthMutationReceipt {
        try Task.checkCancellation()
        guard operation.isMutation else { throw HanlinAppleHealthError.invalidRequest("native_mutation_operation_required") }
        let attemptID = UUID().uuidString
        let submittedAt = Date()
        let completion: HanlinHealthNativeMutationCompletion = try await withCheckedThrowingContinuation { continuation in
            guard !Task.isCancelled else {
                continuation.resume(throwing: CancellationError()); return
            }
            submit { value in continuation.resume(returning: value) }
        }
        let deletionCountIsConsistent = completion.deletionCount.flatMap(Int.init).map {
            $0 >= 0 && $0 <= requestedDeletionIDs.count
        } ?? false
        let confirmed = completion.success && completion.error == nil
            && (operation != .deleteOwnSamples || deletionCountIsConsistent)
        let outcome: HanlinHealthMutationOutcome
        if confirmed { outcome = .committed }
        else if operation == .writeSamples && !completion.success {
            // HKHealthStore.h specifies all-or-none for a saveObjects batch.
            outcome = .notCommitted
        } else { outcome = .unconfirmed }
        return .init(operation: operation, attemptID: attemptID, requestID: requestID,
            submittedAt: .init(submittedAt), completedAt: .init(completion.observedAt),
            submittedSampleIDs: submittedSampleIDs, requestedDeletionIDs: requestedDeletionIDs,
            typeIdentifiers: typeIdentifiers, nativeCompletionSucceeded: completion.success,
            nativeReportedDeletionCount: completion.deletionCount, outcome: outcome,
            confirmedSavedSampleIDs: confirmed && operation == .writeSamples ? submittedSampleIDs : [],
            confirmedDeletedCount: confirmed && operation == .deleteOwnSamples ? completion.deletionCount : nil,
            nativeError: completion.error, cancellationRequestedAfterSubmission: Task.isCancelled,
            automaticRetryAllowed: false)
    }
}

/// Native callback values are captured immediately on its actual delivery queue.
/// Controlled test callbacks validate lifetime only; they are not store evidence.
struct HanlinHealthNativeMutationCompletion: Sendable {
    let success: Bool
    let deletionCount: String?
    let error: HanlinHealthNativeFailure?
    let observedAt: Date
    init(success: Bool, deletionCount: String?, error: (any Error)?) {
        self.success = success; self.deletionCount = deletionCount
        self.error = error.map(HanlinHealthNativeFailure.init)
        observedAt = Date()
    }
}
#endif
