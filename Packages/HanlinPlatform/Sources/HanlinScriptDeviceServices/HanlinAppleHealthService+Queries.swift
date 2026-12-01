#if os(iOS)
import Foundation
import CoreFoundation
import CryptoKit
import HealthKit

extension HanlinAppleHealthService {
    func querySamples(_ request: HanlinHealthRequest) async throws -> HanlinHealthResult {
        let query = try request.requiredQuery()
        guard let limit = query.limit else { throw HanlinAppleHealthError.invalidRequest("sample_limit_required") }
        let type: HKSampleType
        if request.operation == .workouts { type = HKObjectType.workoutType() }
        else { type = try HanlinAppleHealthTypes.sampleType(request.requiredTypeIdentifier()) }
        let unit: HKUnit?
        if let quantityType = type as? HKQuantityType {
            unit = try await resolvedUnit(request.unitID ?? .preferred, for: quantityType)
        } else { unit = nil }
        let predicate = try await samplePredicate(type: type, query: query)
        let sort: SortDescriptor<HKSample>
        switch query.sort ?? .endDescending {
        case .startAscending: sort = SortDescriptor(\HKSample.startDate, order: .forward)
        case .startDescending: sort = SortDescriptor(\HKSample.startDate, order: .reverse)
        case .endAscending: sort = SortDescriptor(\HKSample.endDate, order: .forward)
        case .endDescending: sort = SortDescriptor(\HKSample.endDate, order: .reverse)
        }
        try Task.checkCancellation()
        // One real lookahead record proves truncation. Never manufacture offsets.
        let values = try await HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate<HKSample>.sample(type: type, predicate: predicate)],
            sortDescriptors: [sort], limit: limit + 1).result(for: store)
        try Task.checkCancellation()
        var result = HanlinHealthResult(operation: request.operation)
        result.samples = try values.prefix(limit).map { value in
            try Task.checkCancellation(); return try Self.sample(value, quantityUnit: unit)
        }
        result.continuation = values.count > limit ? "moreAvailable" : "exhausted"
        if values.isEmpty { result.completionStatus = "noData" }
        return result
    }

    func queryChanges(_ request: HanlinHealthRequest) async throws -> HanlinHealthResult {
        let query = try request.requiredQuery()
        let type = try HanlinAppleHealthTypes.sampleType(request.requiredTypeIdentifier())
        let anchor = try HanlinHealthAnchorCodec.decode(request.anchor, request: request)
        let unit: HKUnit?
        if let quantityType = type as? HKQuantityType {
            unit = try await resolvedUnit(request.unitID ?? .preferred, for: quantityType)
        } else { unit = nil }
        let predicate = try await samplePredicate(type: type, query: query)
        try Task.checkCancellation()
        let response = try await HKAnchoredObjectQueryDescriptor(
            predicates: [HKSamplePredicate<HKSample>.sample(type: type, predicate: predicate)],
            anchor: anchor, limit: query.limit).result(for: store)
        try Task.checkCancellation()
        var result = HanlinHealthResult(operation: request.operation)
        result.samples = try response.addedSamples.map { value in
            try Task.checkCancellation(); return try Self.sample(value, quantityUnit: unit)
        }
        result.deletedSampleIDs = response.deletedObjects.map { $0.uuid.uuidString }
        result.anchor = try HanlinHealthAnchorCodec.encode(response.newAnchor, request: request)
        // Do not fetch then drop lookahead records: newAnchor would skip them.
        let empty = result.samples.isEmpty && result.deletedSampleIDs.isEmpty
        result.continuation = empty ? "exhausted" : "unknown"
        if empty { result.completionStatus = "noData" }
        result.notes = ["The anchor tracks native additions/deletions for this exact scope. It is not a sorted snapshot cursor, a permission grant, or a promise that no future changes will arrive."]
        return result
    }

    func queryStatistics(_ request: HanlinHealthRequest) async throws -> HanlinHealthResult {
        let query = try request.requiredQuery()
        let type = try HanlinAppleHealthTypes.quantityType(request.requiredTypeIdentifier())
        let unit = try await resolvedUnit(request.unitID ?? .preferred, for: type)
        let selections = request.statistics ?? []
        let options = try HanlinAppleHealthUnits.options(selections, type: type, unit: unit,
            separateBySource: request.separateBySource ?? false)
        let predicate = try await samplePredicate(type: type, query: query)
        let samples = HKSamplePredicate.quantitySample(type: type, predicate: predicate)
        var result = HanlinHealthResult(operation: request.operation)
        try Task.checkCancellation()
        if request.operation == .queryStatistics {
            let value = try await HKStatisticsQueryDescriptor(predicate: samples, options: options).result(for: store)
            try Task.checkCancellation()
            if let value { result.statistics = try Self.statistics(value, unit: unit, selections: selections,
                separateBySource: request.separateBySource ?? false) }
            if result.statistics?.hasSamples != true { result.completionStatus = "noData" }
            return result
        }
        guard let interval = request.collection else { throw HanlinAppleHealthError.invalidRequest("collection_required") }
        var components = DateComponents()
        components.calendar = try interval.calendar.native()
        components.timeZone = components.calendar?.timeZone
        components.setValue(interval.count, for: interval.unit.native)
        let collection = try await HKStatisticsCollectionQueryDescriptor(predicate: samples, options: options,
            anchorDate: interval.anchorDate, intervalComponents: components).result(for: store)
        try Task.checkCancellation()
        var nativeBuckets: [HKStatistics] = []
        var moreAvailable = false
        collection.enumerateStatistics(from: query.startDate, to: query.endDate) { value, stop in
            if Task.isCancelled { stop.pointee = true; return }
            if nativeBuckets.count == interval.maximumBucketCount {
                moreAvailable = true; stop.pointee = true; return
            }
            nativeBuckets.append(value)
        }
        try Task.checkCancellation()
        result.buckets = try nativeBuckets.map { value in
            try Task.checkCancellation()
            return try Self.statistics(value, unit: unit, selections: selections,
                separateBySource: request.separateBySource ?? false)
        }
        result.collection = .init(interval)
        result.continuation = moreAvailable ? "moreAvailable" : "exhausted"
        if !result.buckets.contains(where: \.hasSamples) { result.completionStatus = "noData" }
        return result
    }

    func queryActivitySummaries(_ request: HanlinHealthRequest) async throws -> HanlinHealthResult {
        let query = try request.requiredQuery()
        guard let calendarRequest = request.calendar else { throw HanlinAppleHealthError.invalidRequest("calendar_required") }
        let calendar = try calendarRequest.native()
        var start = calendar.dateComponents([.era, .year, .month, .day], from: query.startDate)
        var end = calendar.dateComponents([.era, .year, .month, .day], from: query.endDate)
        start.calendar = calendar; start.timeZone = calendar.timeZone
        end.calendar = calendar; end.timeZone = calendar.timeZone
        let days = try HanlinAppleHealthQueryValidation.activitySummaryDays(from: start, to: end, defaultCalendar: calendar)
        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: days.start, end: days.end)
        try Task.checkCancellation()
        let values = try await HKActivitySummaryQueryDescriptor(predicate: predicate).result(for: store)
        try Task.checkCancellation()
        var result = HanlinHealthResult(operation: request.operation)
        result.activitySummaries = try values.map { value in
            try Task.checkCancellation(); return try Self.activitySummary(value, calendar: calendar)
        }
        result.calendar = calendarRequest
        if values.isEmpty { result.completionStatus = "noData" }
        return result
    }

    nonisolated static func sample(_ value: HKSample, quantityUnit: HKUnit?) throws -> HanlinHealthSample {
        let definition = try HanlinAppleHealthTypes.definition(value.sampleType.identifier)
        // Only native query results reach this projection. Apple supplies a
        // sourceRevision after retrieval; newly constructed unsaved samples
        // intentionally cannot establish a stored source identity.
        let revision = value.sourceRevision
        let version = revision.operatingSystemVersion
        let metadata = Self.metadata(value.metadata)
        var result = HanlinHealthSample(id: value.uuid.uuidString, typeIdentifier: value.sampleType.identifier,
            kind: definition.kind, startDate: .init(value.startDate), endDate: .init(value.endDate),
            sourceRevision: .init(source: source(revision.source), version: revision.version,
                productType: revision.productType,
                operatingSystemVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"),
            device: value.device.map { .init(name: $0.name, manufacturer: $0.manufacturer, model: $0.model,
                hardwareVersion: $0.hardwareVersion, firmwareVersion: $0.firmwareVersion,
                softwareVersion: $0.softwareVersion, localIdentifier: $0.localIdentifier,
                udiDeviceIdentifier: $0.udiDeviceIdentifier) },
            metadata: metadata.values, omittedMetadataKeys: metadata.omitted)
        if let quantity = value as? HKQuantitySample {
            guard let quantityUnit else { throw HanlinAppleHealthError.nativeValue("quantity_unit_missing") }
            result.quantity = try HanlinAppleHealthUnits.value(quantity.quantity, in: quantityUnit)
            result.quantitySeriesObservationCount = String(quantity.count)
        } else if let category = value as? HKCategorySample {
            result.categoryValue = category.value
            result.categoryValueName = definition.categoryValues.first { $0.value == category.value }?.nativeName
        } else if let workout = value as? HKWorkout {
            let statistics = try workout.allStatistics.sorted { $0.key.identifier < $1.key.identifier }.map { type, native in
                try Task.checkCancellation()
                guard let unitID = try HanlinAppleHealthUnits.compatible(with: type).first?.id else {
                    throw HanlinAppleHealthError.nativeValue("workout_statistic_unit_" + type.identifier)
                }
                let unit = try HanlinAppleHealthUnits.native(unitID)
                // Native getters return nil when the statistic is absent. This
                // does not substitute deprecated workout total properties.
                return try HanlinHealthWorkoutStatistic(typeIdentifier: type.identifier,
                    sum: HanlinAppleHealthUnits.value(native.sumQuantity(), in: unit),
                    average: HanlinAppleHealthUnits.value(native.averageQuantity(), in: unit),
                    minimum: HanlinAppleHealthUnits.value(native.minimumQuantity(), in: unit),
                    maximum: HanlinAppleHealthUnits.value(native.maximumQuantity(), in: unit))
            }
            let events = (workout.workoutEvents ?? []).map { event in
                let metadata = Self.metadata(event.metadata)
                return HanlinHealthWorkoutEvent(type: String(event.type.rawValue),
                    startDate: .init(event.dateInterval.start), endDate: .init(event.dateInterval.end),
                    metadata: metadata.values, omittedMetadataKeys: metadata.omitted)
            }
            result.workout = .init(activityType: String(workout.workoutActivityType.rawValue),
                durationSeconds: workout.duration, statistics: statistics, events: events,
                activityCount: String(workout.workoutActivities.count))
        } else { throw HanlinAppleHealthError.nativeValue("unexpected_native_sample_class") }
        return result
    }

    nonisolated static func metadata(_ native: [String: Any]?) -> (values: [String: HanlinHealthMetadataValue], omitted: [String]) {
        var values: [String: HanlinHealthMetadataValue] = [:]
        var omitted: [String] = []
        for (key, item) in native ?? [:] {
            if let number = item as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    values[key] = .init(kind: "boolean", boolean: number.boolValue)
                } else if ["f", "d"].contains(String(cString: number.objCType)), number.doubleValue.isFinite {
                    values[key] = .init(kind: "number", number: number.doubleValue)
                } else if !["f", "d"].contains(String(cString: number.objCType)) {
                    values[key] = .init(kind: "integer", integer: number.stringValue)
                } else { omitted.append(key) }
            } else if let value = item as? String { values[key] = .init(kind: "string", string: value) }
            else if let value = item as? Date { values[key] = .init(kind: "date", date: .init(value)) }
            else { omitted.append(key) }
        }
        return (values, omitted.sorted())
    }

    nonisolated static func statistics(_ value: HKStatistics, unit: HKUnit,
        selections: [HanlinHealthStatistic], separateBySource: Bool) throws -> HanlinHealthStatistics {
        func quantities(_ source: HKSource?) throws -> HanlinHealthStatisticsValues {
            try .init(
                sum: HanlinAppleHealthUnits.value(selections.contains(.sum) ? source.map { value.sumQuantity(for: $0) } ?? value.sumQuantity() : nil, in: unit),
                average: HanlinAppleHealthUnits.value(selections.contains(.average) ? source.map { value.averageQuantity(for: $0) } ?? value.averageQuantity() : nil, in: unit),
                minimum: HanlinAppleHealthUnits.value(selections.contains(.minimum) ? source.map { value.minimumQuantity(for: $0) } ?? value.minimumQuantity() : nil, in: unit),
                maximum: HanlinAppleHealthUnits.value(selections.contains(.maximum) ? source.map { value.maximumQuantity(for: $0) } ?? value.maximumQuantity() : nil, in: unit))
        }
        let aggregate = try quantities(nil)
        let sources: [HanlinHealthSourceStatistics]
        if separateBySource {
            sources = try (value.sources ?? []).sorted { $0.bundleIdentifier < $1.bundleIdentifier }.map {
                try .init(source: source($0), values: quantities($0))
            }
        } else { sources = [] }
        return .init(typeIdentifier: value.quantityType.identifier, startDate: .init(value.startDate),
            endDate: .init(value.endDate), values: aggregate, sources: sources,
            hasSamples: aggregate.hasValues || sources.contains { $0.values.hasValues })
    }

    nonisolated static func activitySummary(_ value: HKActivitySummary, calendar: Calendar) throws -> HanlinHealthActivitySummary {
        let day = value.dateComponents(for: calendar)
        var components: [String: Int] = [:]
        if let era = day.era { components["era"] = era }
        if let year = day.year { components["year"] = year }
        if let month = day.month { components["month"] = month }
        if let day = day.day { components["day"] = day }
        func required(_ quantity: HKQuantity, _ unit: HKUnit) throws -> HanlinHealthQuantity {
            guard let value = try HanlinAppleHealthUnits.value(quantity, in: unit) else {
                throw HanlinAppleHealthError.nativeValue("required_activity_quantity_missing")
            }
            return value
        }
        return try .init(dateComponents: components, activityMoveMode: value.activityMoveMode.rawValue,
            isPaused: value.isPaused,
            activeEnergyBurned: required(value.activeEnergyBurned, .kilocalorie()),
            activeEnergyBurnedGoal: required(value.activeEnergyBurnedGoal, .kilocalorie()),
            appleMoveTime: required(value.appleMoveTime, .minute()), appleMoveTimeGoal: required(value.appleMoveTimeGoal, .minute()),
            appleExerciseTime: required(value.appleExerciseTime, .minute()),
            exerciseTimeGoal: HanlinAppleHealthUnits.value(value.exerciseTimeGoal, in: .minute()),
            appleStandHours: required(value.appleStandHours, .count()),
            standHoursGoal: HanlinAppleHealthUnits.value(value.standHoursGoal, in: .count()))
    }
}

/// Secure class-restricted native decoding plus exact scope consistency. The
/// digest is caller-visible, not a signature or permission grant. Every invocation
/// independently checks Host authority and rebuilds the native query predicate.
enum HanlinHealthAnchorCodec {
    private struct Envelope: Codable {
        let version: Int
        let scopeDigest: String
        let archive: Data
    }
    private struct Scope: Encodable {
        let schema: Int
        let applicationIdentifier: String
        let typeIdentifier: String
        let start: Double
        let end: Double
        let strictStart: Bool
        let strictEnd: Bool
        let sourceBundleIdentifiers: [String]?
        let onlyCurrentAppSource: Bool
        let limit: Int?
        let unitID: HanlinHealthUnitID?
    }
    static func scopeDigest(_ request: HanlinHealthRequest) throws -> String {
        let query = try request.requiredQuery()
        let scope = Scope(schema: 1, applicationIdentifier: Bundle.main.bundleIdentifier ?? "",
            typeIdentifier: try request.requiredTypeIdentifier(), start: query.startDate.timeIntervalSince1970,
            end: query.endDate.timeIntervalSince1970, strictStart: query.strictStartDate, strictEnd: query.strictEndDate,
            sourceBundleIdentifiers: query.sourceBundleIdentifiers?.sorted(), onlyCurrentAppSource: query.onlyCurrentAppSource,
            limit: query.limit, unitID: request.unitID)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return SHA256.hash(data: try encoder.encode(scope)).map { String(format: "%02x", $0) }.joined()
    }
    static func decode(_ encoded: String?, request: HanlinHealthRequest) throws -> HKQueryAnchor? {
        guard let encoded else { return nil }
        guard encoded.utf8.count <= HanlinHealthRequest.maximumEncodedAnchorBytes,
              let data = Data(base64Encoded: encoded), data.count <= HanlinHealthRequest.maximumAnchorEnvelopeBytes else {
            throw HanlinAppleHealthError.invalidAnchor("size_or_base64")
        }
        do {
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  Set(object.keys) == ["version", "scopeDigest", "archive"] else {
                throw HanlinAppleHealthError.invalidAnchor("envelope_fields")
            }
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.version == 1, envelope.scopeDigest == (try scopeDigest(request)), !envelope.archive.isEmpty,
                  envelope.archive.count <= HanlinHealthRequest.maximumAnchorEnvelopeBytes else {
                throw HanlinAppleHealthError.invalidAnchor("schema_scope_or_archive_size")
            }
            guard let value = try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: envelope.archive) else {
                throw HanlinAppleHealthError.invalidAnchor("native_class")
            }
            return value
        } catch let error as HanlinAppleHealthError { throw error }
        catch { throw HanlinAppleHealthError.invalidAnchor("malformed_secure_archive") }
    }
    static func encode(_ anchor: HKQueryAnchor, request: HanlinHealthRequest) throws -> String {
        let archive = try NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(Envelope(version: 1, scopeDigest: scopeDigest(request), archive: archive))
        guard data.count <= HanlinHealthRequest.maximumAnchorEnvelopeBytes else {
            throw HanlinAppleHealthError.invalidAnchor("native_archive_exceeds_wire_bound")
        }
        return data.base64EncodedString()
    }
}
#endif
