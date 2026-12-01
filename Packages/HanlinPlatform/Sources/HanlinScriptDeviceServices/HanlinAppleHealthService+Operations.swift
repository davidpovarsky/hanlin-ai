#if os(iOS)
import Foundation
import HealthKit
import UIKit

extension HanlinAppleHealthService {
    public typealias ProgressHandler = @Sendable (HanlinHealthProgress) async -> Void

    public nonisolated static func capabilities() -> HanlinHealthCapabilities {
        let context = Bundle.main.bundleURL.pathExtension.lowercased()
        let description = Bundle.main.object(forInfoDictionaryKey: "NSHealthShareUsageDescription") as? String
        return .init(healthDataAvailable: HKHealthStore.isHealthDataAvailable(), platform: "iOS",
            applicationContext: context == "app" ? "application" : context == "appex" ? "extension" : "other",
            readUsageDescriptionPresent: !(description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true),
            readAuthorization: "notDisclosed",
            implementedOperations: HanlinHealthOperation.allCases.map { "health." + $0.rawValue },
            observedAt: .init(Date()))
    }

    /// New reads never call requestAuthorization. The original compatibility
    /// methods retain their existing authorization behavior and signatures.
    public func execute(
        _ request: HanlinHealthRequest,
        input: HanlinAppleResourceInput? = nil,
        outputURL: URL? = nil,
        progress: ProgressHandler? = nil
    ) async throws -> HanlinHealthResult {
        try Task.checkCancellation()
        try request.validate()
        guard input == nil && outputURL == nil else {
            throw HanlinAppleHealthError.invalidRequest("health_read_operations_accept_no_resources")
        }
        try Self.validateNativeRequest(request)
        var result = HanlinHealthResult(operation: request.operation)
        if request.operation == .capabilities {
            result.capabilities = Self.capabilities(); return result
        }
        if request.operation == .types {
            let selected = try request.typeIdentifiers.map { try $0.map(HanlinAppleHealthTypes.definition) }
                ?? HanlinAppleHealthTypes.definitions
            result.types = try selected.filter { request.kind == nil || $0.kind == request.kind }.map {
                try Task.checkCancellation()
                return try HanlinAppleHealthTypes.descriptor($0)
            }
            return result
        }
        guard Self.isHealthDataAvailable else { throw HanlinAppleDeviceServiceError.unavailable(.health) }
        try Task.checkCancellation()
        await progress?(.init(operation: request.operation, stage: "validated", observedRecordCount: "0", observedAt: .init(Date())))
        try Task.checkCancellation()
        switch request.operation {
        case .capabilities, .types: break
        case .authorizationStatus, .requestAuthorization:
            result.authorization = try await authorization(request)
            if result.authorization?.cancelledAfterRequestCompleted == true {
                result.completionStatus = "cancelledAfterAuthorizationCompleted"
            }
        case .units:
            let type = try HanlinAppleHealthTypes.quantityType(try request.requiredTypeIdentifier())
            let preferred = try await resolvedUnit(.preferred, for: type)
            result.units = .init(typeIdentifier: type.identifier,
                compatible: try HanlinAppleHealthUnits.compatible(with: type),
                preferredOrDefaultUnit: preferred.unitString, preferenceOrigin: "notDisclosed")
        case .sources:
            let type = try HanlinAppleHealthTypes.sampleType(try request.requiredTypeIdentifier())
            let predicate = try await samplePredicate(type: type, query: request.requiredQuery())
            let native = try await HKSourceQueryDescriptor(predicate: HKSamplePredicate<HKSample>.sample(type: type, predicate: predicate)).result(for: store)
            try Task.checkCancellation()
            result.sources = native.map(Self.source).sorted { $0.bundleIdentifier < $1.bundleIdentifier }
            if native.isEmpty { result.completionStatus = "noData" }
        case .querySamples, .workouts:
            result = try await querySamples(request)
        case .queryChanges:
            result = try await queryChanges(request)
        case .queryStatistics, .queryStatisticsCollection:
            result = try await queryStatistics(request)
        case .readCharacteristics:
            result = try readCharacteristics(request)
        case .activitySummaries:
            result = try await queryActivitySummaries(request)
        }
        // Preserve the completed system authorization flow if cancellation arrives
        // late. Completion does not disclose a read grant and cannot be replayed.
        if request.operation != .requestAuthorization { try Task.checkCancellation() }
        let count = result.samples.count + result.deletedSampleIDs.count + result.buckets.count
            + result.characteristics.count + result.activitySummaries.count + result.sources.count
        await progress?(.init(operation: request.operation, stage: result.completionStatus,
            observedRecordCount: String(count), observedAt: .init(Date())))
        if request.operation == .requestAuthorization, Task.isCancelled,
           let authorization = result.authorization, authorization.requestCompleted {
            // The progress consumer may suspend after the native receipt. Keep
            // that receipt even if cancellation arrives during its delivery.
            result.authorization = .init(requestedReadTypeIdentifiers: authorization.requestedReadTypeIdentifiers,
                requestedSharingTypeIdentifiers: authorization.requestedSharingTypeIdentifiers,
                requestStatus: authorization.requestStatus,
                requestStatusObservedPhase: authorization.requestStatusObservedPhase,
                requestCompleted: true, cancelledAfterRequestCompleted: true, types: authorization.types)
            result.completionStatus = "cancelledAfterAuthorizationCompleted"
        } else if request.operation != .requestAuthorization { try Task.checkCancellation() }
        return result
    }

    nonisolated static func validateNativeRequest(_ request: HanlinHealthRequest) throws {
        if let identifiers = request.typeIdentifiers {
            for identifier in identifiers {
                let definition = try HanlinAppleHealthTypes.definition(identifier)
                if request.operation == .readCharacteristics && definition.kind != .characteristic {
                    throw HanlinAppleHealthError.invalidRequest("characteristic_type_required")
                }
            }
        }
        if let identifier = request.typeIdentifier {
            let definition = try HanlinAppleHealthTypes.definition(identifier)
            if [.queryStatistics, .queryStatisticsCollection, .units].contains(request.operation) {
                let type = try HanlinAppleHealthTypes.quantityType(identifier)
                if let statistics = request.statistics { try HanlinAppleHealthUnits.validateStatistics(statistics, type: type) }
            } else if [.querySamples, .queryChanges, .sources].contains(request.operation) {
                _ = try HanlinAppleHealthTypes.sampleType(identifier)
            }
            if let unitID = request.unitID {
                guard let type = definition.type as? HKQuantityType else {
                    throw HanlinAppleHealthError.invalidRequest("units_apply_only_to_quantity_samples")
                }
                if unitID != .preferred && !(try type.is(compatibleWith: HanlinAppleHealthUnits.native(unitID))) {
                    throw HanlinAppleHealthError.unsupportedUnit(unitID.rawValue)
                }
            }
        }
        if request.operation == .queryChanges {
            // The malformed/scope-mismatched cursor must fail before source/unit
            // lookups or any store query. Its digest is consistency, not authority.
            _ = try HanlinHealthAnchorCodec.decode(request.anchor, request: request)
        }
    }

    private func authorization(_ request: HanlinHealthRequest) async throws -> HanlinHealthAuthorizationResult {
        let identifiers = request.typeIdentifiers ?? []
        let types = try identifiers.map { try HanlinAppleHealthTypes.definition($0).type }
        try Task.checkCancellation()
        let status = try await store.statusForAuthorizationRequest(toShare: [], read: Set(types))
        try Task.checkCancellation()
        let requested = request.operation == .requestAuthorization
        if requested {
            let capabilities = Self.capabilities()
            let foreground = await MainActor.run { UIApplication.shared.applicationState == .active }
            guard capabilities.applicationContext == "application", capabilities.readUsageDescriptionPresent, foreground else {
                throw HanlinAppleHealthError.authorizationPresentationUnavailable
            }
            try Task.checkCancellation()
            try await store.requestAuthorization(toShare: [], read: Set(types))
        }
        let observations = types.map { type -> HanlinHealthAuthorizationItem in
            let sharing: String
            if type is HKSampleType {
                switch store.authorizationStatus(for: type) {
                case .notDetermined: sharing = "notDetermined"
                case .sharingDenied: sharing = "sharingDenied"
                case .sharingAuthorized: sharing = "sharingAuthorized"
                @unknown default: sharing = "unknown"
                }
            } else { sharing = "notApplicable" }
            return .init(typeIdentifier: type.identifier, readAuthorization: "notDisclosed", sharingAuthorization: sharing)
        }
        let statusString: String
        switch status {
        case .unknown: statusString = "unknown"
        case .shouldRequest: statusString = "shouldRequest"
        case .unnecessary: statusString = "unnecessary"
        @unknown default: statusString = "unknown"
        }
        return .init(requestedReadTypeIdentifiers: identifiers, requestedSharingTypeIdentifiers: [],
            requestStatus: statusString, requestStatusObservedPhase: requested ? "beforeRequest" : "currentObservation",
            requestCompleted: requested, cancelledAfterRequestCompleted: requested && Task.isCancelled, types: observations)
    }

    func resolvedUnit(_ selection: HanlinHealthUnitID, for type: HKQuantityType) async throws -> HKUnit {
        let value: HKUnit
        if selection == .preferred {
            try Task.checkCancellation()
            let values = try await store.preferredUnits(for: [type])
            try Task.checkCancellation()
            guard let preferred = values[type] else { throw HanlinAppleHealthError.nativeValue("preferred_unit_missing") }
            value = preferred
        } else { value = try HanlinAppleHealthUnits.native(selection) }
        guard type.is(compatibleWith: value) else { throw HanlinAppleHealthError.unsupportedUnit(value.unitString) }
        return value
    }

    func samplePredicate(type: HKSampleType, query: HanlinHealthQuery) async throws -> NSPredicate {
        var options: HKQueryOptions = []
        if query.strictStartDate { options.insert(.strictStartDate) }
        if query.strictEndDate { options.insert(.strictEndDate) }
        var predicates = [HKQuery.predicateForSamples(withStart: query.startDate, end: query.endDate, options: options)]
        if query.onlyCurrentAppSource {
            predicates.append(HKQuery.predicateForObjects(from: HKSource.default()))
        } else if let identifiers = query.sourceBundleIdentifiers {
            try Task.checkCancellation()
            // Resolve real native identities across this type's readable history;
            // an empty requested date range must not fabricate a source object.
            let sources = try await HKSourceQueryDescriptor(predicate: HKSamplePredicate<HKSample>.sample(type: type)).result(for: store)
            try Task.checkCancellation()
            let selected = try identifiers.map { identifier -> HKSource in
                guard let source = sources.first(where: { $0.bundleIdentifier == identifier }) else {
                    throw HanlinAppleHealthError.sourceNotReadable(identifier)
                }
                return source
            }
            predicates.append(HKQuery.predicateForObjects(from: Set(selected)))
        }
        return NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
    }

    nonisolated static func source(_ value: HKSource) -> HanlinHealthSource {
        .init(name: value.name, bundleIdentifier: value.bundleIdentifier)
    }

    private func readCharacteristics(_ request: HanlinHealthRequest) throws -> HanlinHealthResult {
        var result = HanlinHealthResult(operation: request.operation)
        for identifier in request.typeIdentifiers ?? [] {
            try Task.checkCancellation()
            let native = HKCharacteristicTypeIdentifier(rawValue: identifier)
            let name: String
            let value: Int
            switch native {
            case .dateOfBirth:
                let components = try store.dateOfBirthComponents()
                var fields: [String: Int] = [:]
                if let era = components.era { fields["era"] = era }
                if let year = components.year { fields["year"] = year }
                if let month = components.month { fields["month"] = month }
                if let day = components.day { fields["day"] = day }
                result.characteristics.append(.init(typeIdentifier: identifier, nativeEnum: nil, rawValue: nil,
                    dateComponents: fields, calendar: "gregorian"))
                continue
            case .biologicalSex: name = "HKBiologicalSex"; value = try store.biologicalSex().biologicalSex.rawValue
            case .bloodType: name = "HKBloodType"; value = try store.bloodType().bloodType.rawValue
            case .fitzpatrickSkinType: name = "HKFitzpatrickSkinType"; value = try store.fitzpatrickSkinType().skinType.rawValue
            case .wheelchairUse: name = "HKWheelchairUse"; value = try store.wheelchairUse().wheelchairUse.rawValue
            case .activityMoveMode: name = "HKActivityMoveMode"; value = try store.activityMoveMode().activityMoveMode.rawValue
            default: throw HanlinAppleHealthError.unsupportedType(identifier)
            }
            result.characteristics.append(.init(typeIdentifier: identifier, nativeEnum: name,
                rawValue: value, dateComponents: nil, calendar: nil))
        }
        return result
    }
}

extension HanlinHealthRequest {
    func requiredTypeIdentifier() throws -> String {
        guard let typeIdentifier else { throw HanlinAppleHealthError.invalidRequest("type_identifier_required") }
        return typeIdentifier
    }
    func requiredQuery() throws -> HanlinHealthQuery {
        guard let query else { throw HanlinAppleHealthError.invalidRequest("query_required") }
        return query
    }
}
#endif
