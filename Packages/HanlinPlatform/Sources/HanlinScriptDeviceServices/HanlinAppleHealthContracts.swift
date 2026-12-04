import Foundation

/// Operation values are local to the original `health` Apple API family.
/// Supported sample mutations share the original native actor. WorkoutKit
/// scheduling is a separate implementation unit and is not exposed here.
public enum HanlinHealthOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, types, sources, units, workouts
    case authorizationStatus = "authorization_status"
    case requestAuthorization = "request_authorization"
    case querySamples = "query_samples"
    case queryChanges = "query_changes"
    case queryStatistics = "query_statistics"
    case queryStatisticsCollection = "query_statistics_collection"
    case readCharacteristics = "read_characteristics"
    case activitySummaries = "activity_summaries"
    case writeSamples = "write_samples"
    case deleteOwnSamples = "delete_own_samples"

    var isMutation: Bool { self == .writeSamples || self == .deleteOwnSamples }

    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .types: ["operation", "typeIdentifiers", "kind"]
        case .authorizationStatus, .requestAuthorization: ["operation", "typeIdentifiers", "writeTypeIdentifiers"]
        case .readCharacteristics: ["operation", "typeIdentifiers"]
        case .writeSamples: ["operation", "samples", "requestID"]
        case .deleteOwnSamples: ["operation", "typeIdentifier", "sampleIDs", "requestID"]
        case .units: ["operation", "typeIdentifier"]
        case .sources: ["operation", "typeIdentifier", "query"]
        case .querySamples: ["operation", "typeIdentifier", "query", "unitID"]
        case .queryChanges: ["operation", "typeIdentifier", "query", "unitID", "anchor"]
        case .queryStatistics: ["operation", "typeIdentifier", "query", "unitID", "statistics", "separateBySource"]
        case .queryStatisticsCollection:
            ["operation", "typeIdentifier", "query", "unitID", "statistics", "separateBySource", "collection"]
        case .activitySummaries: ["operation", "query", "calendar"]
        case .workouts: ["operation", "query"]
        }
    }
}

public enum HanlinHealthTypeKind: String, Codable, CaseIterable, Sendable {
    case quantity, category, characteristic, workout, activitySummary
}

public enum HanlinHealthSampleSort: String, Codable, CaseIterable, Sendable {
    case startAscending, startDescending, endAscending, endDescending
}

public enum HanlinHealthStatistic: String, Codable, CaseIterable, Sendable {
    case sum, average, minimum, maximum
}

public enum HanlinHealthCalendarIdentifier: String, Codable, CaseIterable, Sendable {
    case gregorian, buddhist, chinese, coptic, ethiopicAmeteMihret, ethiopicAmeteAlem
    case hebrew, iso8601, indian, islamic, islamicCivil, japanese, persian
    case republicOfChina, islamicTabular, islamicUmmAlQura

    var native: Calendar.Identifier {
        switch self {
        case .gregorian: .gregorian
        case .buddhist: .buddhist
        case .chinese: .chinese
        case .coptic: .coptic
        case .ethiopicAmeteMihret: .ethiopicAmeteMihret
        case .ethiopicAmeteAlem: .ethiopicAmeteAlem
        case .hebrew: .hebrew
        case .iso8601: .iso8601
        case .indian: .indian
        case .islamic: .islamic
        case .islamicCivil: .islamicCivil
        case .japanese: .japanese
        case .persian: .persian
        case .republicOfChina: .republicOfChina
        case .islamicTabular: .islamicTabular
        case .islamicUmmAlQura: .islamicUmmAlQura
        }
    }
}

public struct HanlinHealthCalendar: Codable, Equatable, Sendable {
    public var identifier: HanlinHealthCalendarIdentifier
    public var timeZoneIdentifier: String
    public init(identifier: HanlinHealthCalendarIdentifier = .gregorian, timeZoneIdentifier: String) {
        self.identifier = identifier; self.timeZoneIdentifier = timeZoneIdentifier
    }
    enum CodingKeys: String, CodingKey { case identifier, timeZoneIdentifier }
    public init(from decoder: Decoder) throws {
        try HanlinHealthStrictDecoding.keys(decoder, allowed: ["identifier", "timeZoneIdentifier"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        identifier = try values.decodeIfPresent(HanlinHealthCalendarIdentifier.self, forKey: .identifier) ?? .gregorian
        timeZoneIdentifier = try values.decode(String.self, forKey: .timeZoneIdentifier)
    }
    func native() throws -> Calendar {
        guard let zone = TimeZone(identifier: timeZoneIdentifier) else {
            throw HanlinAppleHealthError.invalidRequest("unknown_calendar_time_zone")
        }
        var calendar = Calendar(identifier: identifier.native); calendar.timeZone = zone
        return calendar
    }
}

public struct HanlinHealthQuery: Codable, Sendable {
    public var startDate: Date
    public var endDate: Date
    public var strictStartDate: Bool
    public var strictEndDate: Bool
    public var sourceBundleIdentifiers: [String]?
    public var onlyCurrentAppSource: Bool
    public var limit: Int?
    public var sort: HanlinHealthSampleSort?

    public init(startDate: Date, endDate: Date, limit: Int? = nil,
                sort: HanlinHealthSampleSort? = nil, strictStartDate: Bool = false,
                strictEndDate: Bool = false, sourceBundleIdentifiers: [String]? = nil,
                onlyCurrentAppSource: Bool = false) {
        self.startDate = startDate; self.endDate = endDate; self.limit = limit; self.sort = sort
        self.strictStartDate = strictStartDate; self.strictEndDate = strictEndDate
        self.sourceBundleIdentifiers = sourceBundleIdentifiers; self.onlyCurrentAppSource = onlyCurrentAppSource
    }
    enum CodingKeys: String, CodingKey {
        case startDate, endDate, strictStartDate, strictEndDate, sourceBundleIdentifiers, onlyCurrentAppSource, limit, sort
    }
    public init(from decoder: Decoder) throws {
        try HanlinHealthStrictDecoding.keys(decoder, allowed: ["startDate", "endDate", "strictStartDate", "strictEndDate",
            "sourceBundleIdentifiers", "onlyCurrentAppSource", "limit", "sort"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        startDate = try values.decode(Date.self, forKey: .startDate)
        endDate = try values.decode(Date.self, forKey: .endDate)
        strictStartDate = try values.decodeIfPresent(Bool.self, forKey: .strictStartDate) ?? false
        strictEndDate = try values.decodeIfPresent(Bool.self, forKey: .strictEndDate) ?? false
        sourceBundleIdentifiers = try values.decodeIfPresent([String].self, forKey: .sourceBundleIdentifiers)
        onlyCurrentAppSource = try values.decodeIfPresent(Bool.self, forKey: .onlyCurrentAppSource) ?? false
        limit = try values.decodeIfPresent(Int.self, forKey: .limit)
        sort = try values.decodeIfPresent(HanlinHealthSampleSort.self, forKey: .sort)
    }
    func validate() throws {
        try HanlinHealthRequest.validateDate(startDate); try HanlinHealthRequest.validateDate(endDate)
        guard startDate <= endDate else { throw HanlinAppleHealthError.invalidRequest("reversed_date_range") }
        if let limit { try HanlinHealthRequest.validateCount(limit) }
        if let sourceBundleIdentifiers {
            try HanlinHealthRequest.validateIdentifiers(sourceBundleIdentifiers)
            guard !onlyCurrentAppSource else {
                throw HanlinAppleHealthError.invalidRequest("choose_exact_sources_or_current_app_source")
            }
        }
    }
}

public enum HanlinHealthIntervalUnit: String, Codable, CaseIterable, Sendable {
    case second, minute, hour, day, weekOfYear, month, year
    var native: Calendar.Component {
        switch self {
        case .second: .second
        case .minute: .minute
        case .hour: .hour
        case .day: .day
        case .weekOfYear: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }
}

public struct HanlinHealthCollectionInterval: Codable, Sendable {
    public var anchorDate: Date
    public var calendar: HanlinHealthCalendar
    public var unit: HanlinHealthIntervalUnit
    public var count: Int
    public var maximumBucketCount: Int
    public init(anchorDate: Date, calendar: HanlinHealthCalendar, unit: HanlinHealthIntervalUnit,
                count: Int = 1, maximumBucketCount: Int) {
        self.anchorDate = anchorDate; self.calendar = calendar; self.unit = unit
        self.count = count; self.maximumBucketCount = maximumBucketCount
    }
    enum CodingKeys: String, CodingKey { case anchorDate, calendar, unit, count, maximumBucketCount }
    public init(from decoder: Decoder) throws {
        try HanlinHealthStrictDecoding.keys(decoder, allowed: ["anchorDate", "calendar", "unit", "count", "maximumBucketCount"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        anchorDate = try values.decode(Date.self, forKey: .anchorDate)
        calendar = try values.decode(HanlinHealthCalendar.self, forKey: .calendar)
        unit = try values.decode(HanlinHealthIntervalUnit.self, forKey: .unit)
        count = try values.decodeIfPresent(Int.self, forKey: .count) ?? 1
        maximumBucketCount = try values.decode(Int.self, forKey: .maximumBucketCount)
    }
    func validate() throws {
        try HanlinHealthRequest.validateDate(anchorDate)
        try HanlinHealthRequest.validateCount(count); try HanlinHealthRequest.validateCount(maximumBucketCount)
        let native = try calendar.native()
        guard let next = native.date(byAdding: unit.native, value: count, to: anchorDate), next > anchorDate else {
            throw HanlinAppleHealthError.invalidRequest("calendar_interval_must_advance")
        }
        try HanlinHealthRequest.validateDate(next)
    }
}

public struct HanlinHealthRequest: Codable, Sendable {
    public var operation: HanlinHealthOperation
    public var typeIdentifier: String?
    public var typeIdentifiers: [String]?
    public var writeTypeIdentifiers: [String]?
    public var kind: HanlinHealthTypeKind?
    public var query: HanlinHealthQuery?
    public var unitID: HanlinHealthUnitID?
    public var statistics: [HanlinHealthStatistic]?
    public var separateBySource: Bool?
    public var collection: HanlinHealthCollectionInterval?
    public var calendar: HanlinHealthCalendar?
    public var anchor: String?
    public var samples: [HanlinHealthWriteSample]?
    public var sampleIDs: [String]?
    /// Correlation only; this field does not provide idempotency or permission.
    public var requestID: String?

    public init(operation: HanlinHealthOperation) { self.operation = operation }
    enum CodingKeys: String, CodingKey {
        case operation, typeIdentifier, typeIdentifiers, writeTypeIdentifiers, kind, query, unitID, statistics, separateBySource, collection, calendar, anchor
        case samples, sampleIDs, requestID
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        operation = try values.decode(HanlinHealthOperation.self, forKey: .operation)
        try HanlinHealthStrictDecoding.keys(decoder, allowed: operation.requestKeys)
        typeIdentifier = try values.decodeIfPresent(String.self, forKey: .typeIdentifier)
        typeIdentifiers = try values.decodeIfPresent([String].self, forKey: .typeIdentifiers)
        writeTypeIdentifiers = try values.decodeIfPresent([String].self, forKey: .writeTypeIdentifiers)
        kind = try values.decodeIfPresent(HanlinHealthTypeKind.self, forKey: .kind)
        query = try values.decodeIfPresent(HanlinHealthQuery.self, forKey: .query)
        unitID = try values.decodeIfPresent(HanlinHealthUnitID.self, forKey: .unitID)
        statistics = try values.decodeIfPresent([HanlinHealthStatistic].self, forKey: .statistics)
        separateBySource = try values.decodeIfPresent(Bool.self, forKey: .separateBySource)
        collection = try values.decodeIfPresent(HanlinHealthCollectionInterval.self, forKey: .collection)
        calendar = try values.decodeIfPresent(HanlinHealthCalendar.self, forKey: .calendar)
        anchor = try values.decodeIfPresent(String.self, forKey: .anchor)
        samples = try values.decodeIfPresent([HanlinHealthWriteSample].self, forKey: .samples)
        sampleIDs = try values.decodeIfPresent([String].self, forKey: .sampleIDs)
        requestID = try values.decodeIfPresent(String.self, forKey: .requestID)
        try validate()
    }
    public static func decode(_ json: String) throws -> Self {
        let decoder = HanlinAppleWireRequest.decoder()
        // Keep the existing explicit-zone wire form while using Foundation's
        // native ISO parser for sub-millisecond input instead of a display
        // formatter. Results preserve the resulting native Date as an epoch.
        decoder.dateDecodingStrategy = .custom { input in
            let container = try input.singleValueContainer()
            let text = try container.decode(String.self)
            let pattern = #"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,9})?(?:Z|[+-][0-9]{2}:[0-9]{2})$"#
            guard text.range(of: pattern, options: .regularExpression) != nil else {
                throw DecodingError.dataCorruptedError(in: container,
                    debugDescription: "Expected an ISO 8601 timestamp with an explicit time zone and native fractional precision.")
            }
            return try Date.ISO8601FormatStyle(timeZoneSeparator: .colon,
                includingFractionalSeconds: text.contains(".")).parse(text)
        }
        return try decoder.decode(Self.self, from: Data(json.utf8))
    }
    public func validate() throws {
        let encoded = try JSONEncoder().encode(self)
        guard let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              Set(object.keys).isSubset(of: operation.requestKeys) else {
            throw HanlinAppleHealthError.invalidRequest("wrong_operation_parameter")
        }
        if let typeIdentifier { try Self.validateIdentifiers([typeIdentifier]) }
        if let typeIdentifiers { try Self.validateIdentifiers(typeIdentifiers) }
        if let writeTypeIdentifiers { try Self.validateIdentifiers(writeTypeIdentifiers) }
        if let requestID { try Self.validateIdentifiers([requestID]) }
        try query?.validate(); try collection?.validate(); _ = try calendar?.native()
        if let anchor, anchor.isEmpty || anchor.utf8.count > Self.maximumEncodedAnchorBytes {
            throw HanlinAppleHealthError.invalidAnchor("encoded_size")
        }
        switch operation {
        case .capabilities, .types: break
        case .authorizationStatus, .requestAuthorization:
            guard typeIdentifiers != nil || writeTypeIdentifiers != nil else {
                throw HanlinAppleHealthError.invalidRequest("explicit_read_or_write_type_identifiers_required")
            }
        case .readCharacteristics:
            guard typeIdentifiers != nil else { throw HanlinAppleHealthError.invalidRequest("type_identifiers_required") }
        case .writeSamples:
            guard let samples, !samples.isEmpty else { throw HanlinAppleHealthError.invalidRequest("nonempty_write_samples_required") }
            try Self.validateCount(samples.count)
            for sample in samples { try sample.validate() }
        case .deleteOwnSamples:
            guard typeIdentifier != nil, let sampleIDs else {
                throw HanlinAppleHealthError.invalidRequest("exact_type_and_sample_ids_required")
            }
            _ = try Self.canonicalSampleIDs(sampleIDs)
        case .units:
            guard typeIdentifier != nil else { throw HanlinAppleHealthError.invalidRequest("type_identifier_required") }
        default:
            guard let query else { throw HanlinAppleHealthError.invalidRequest("query_required") }
            if operation != .workouts && operation != .activitySummaries && typeIdentifier == nil {
                throw HanlinAppleHealthError.invalidRequest("type_identifier_required")
            }
            if [.querySamples, .queryChanges, .workouts].contains(operation) {
                guard query.limit != nil else { throw HanlinAppleHealthError.invalidRequest("explicit_sample_limit_required") }
            } else if query.limit != nil || query.sort != nil {
                throw HanlinAppleHealthError.invalidRequest("sample_limit_or_sort_for_non_sample_query")
            }
            if operation == .queryChanges && query.sort != nil {
                throw HanlinAppleHealthError.invalidRequest("native_changes_have_no_snapshot_sort")
            }
            if operation == .activitySummaries {
                guard calendar != nil, query.sourceBundleIdentifiers == nil, !query.onlyCurrentAppSource,
                      !query.strictStartDate, !query.strictEndDate else {
                    throw HanlinAppleHealthError.invalidRequest("activity_summary_requires_calendar_and_inclusive_days")
                }
            }
            if [.queryStatistics, .queryStatisticsCollection].contains(operation) {
                guard let statistics, !statistics.isEmpty, Set(statistics).count == statistics.count else {
                    throw HanlinAppleHealthError.invalidRequest("distinct_statistics_required")
                }
            }
            if operation == .queryStatisticsCollection && collection == nil {
                throw HanlinAppleHealthError.invalidRequest("collection_interval_and_bucket_limit_required")
            }
        }
    }

    /// Defensive cursor wire-format bounds, not a query duration/record quota.
    public static let maximumAnchorEnvelopeBytes = 65_536
    public static let maximumEncodedAnchorBytes = ((maximumAnchorEnvelopeBytes + 2) / 3) * 4
    static func validateDate(_ date: Date) throws {
        let value = date.timeIntervalSince1970
        // The wire date contract is ISO-8601 years 0001...9999.
        guard value.isFinite, value >= -62_135_596_800, value < 253_402_300_800 else {
            throw HanlinAppleHealthError.invalidRequest("date_outside_finite_iso8601_range")
        }
    }
    static func validateCount(_ value: Int) throws {
        guard value > 0 && value <= 9_007_199_254_740_991 else {
            throw HanlinAppleHealthError.invalidRequest("positive_exact_json_integer_required")
        }
    }
    static func validateIdentifiers(_ values: [String]) throws {
        guard !values.isEmpty, Set(values).count == values.count,
              values.allSatisfy({ !$0.isEmpty && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) }) else {
            throw HanlinAppleHealthError.invalidRequest("nonempty_distinct_exact_identifiers_required")
        }
    }
    static func canonicalSampleIDs(_ values: [String]) throws -> [UUID] {
        try validateIdentifiers(values)
        try validateCount(values.count)
        let identifiers = try values.map { value -> UUID in
            guard let identifier = UUID(uuidString: value) else {
                throw HanlinAppleHealthError.invalidRequest("native_sample_uuid_required")
            }
            return identifier
        }
        guard Set(identifiers).count == identifiers.count else {
            throw HanlinAppleHealthError.invalidRequest("distinct_native_sample_uuids_required")
        }
        return identifiers
    }
}

/// Only verified metadata keys are accepted. Native source/device/sync identity
/// cannot be supplied or replaced by a caller.
public struct HanlinHealthWriteMetadata: Codable, Sendable {
    public var wasUserEntered: Bool?
    public var foodType: String?
    public var timeZoneIdentifier: String?
    public init(wasUserEntered: Bool? = nil, foodType: String? = nil, timeZoneIdentifier: String? = nil) {
        self.wasUserEntered = wasUserEntered; self.foodType = foodType; self.timeZoneIdentifier = timeZoneIdentifier
    }
    enum CodingKeys: String, CodingKey { case wasUserEntered, foodType, timeZoneIdentifier }
    public init(from decoder: Decoder) throws {
        try HanlinHealthStrictDecoding.keys(decoder, allowed: ["wasUserEntered", "foodType", "timeZoneIdentifier"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        wasUserEntered = try values.decodeIfPresent(Bool.self, forKey: .wasUserEntered)
        foodType = try values.decodeIfPresent(String.self, forKey: .foodType)
        timeZoneIdentifier = try values.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
    }
    func validate() throws {
        if let foodType, foodType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw HanlinAppleHealthError.invalidRequest("food_type_must_be_nonempty")
        }
        if let timeZoneIdentifier, TimeZone(identifier: timeZoneIdentifier) == nil {
            throw HanlinAppleHealthError.invalidRequest("unknown_metadata_time_zone")
        }
    }
}

public struct HanlinHealthWriteSample: Codable, Sendable {
    public var typeIdentifier: String
    public var startDate: Date
    public var endDate: Date
    public var value: Double?
    public var unitID: HanlinHealthUnitID?
    public var categoryValue: Int?
    public var metadata: HanlinHealthWriteMetadata?
    public init(typeIdentifier: String, startDate: Date, endDate: Date,
                value: Double? = nil, unitID: HanlinHealthUnitID? = nil,
                categoryValue: Int? = nil, metadata: HanlinHealthWriteMetadata? = nil) {
        self.typeIdentifier = typeIdentifier; self.startDate = startDate; self.endDate = endDate
        self.value = value; self.unitID = unitID; self.categoryValue = categoryValue; self.metadata = metadata
    }
    enum CodingKeys: String, CodingKey { case typeIdentifier, startDate, endDate, value, unitID, categoryValue, metadata }
    public init(from decoder: Decoder) throws {
        try HanlinHealthStrictDecoding.keys(decoder, allowed: ["typeIdentifier", "startDate", "endDate", "value", "unitID", "categoryValue", "metadata"])
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        typeIdentifier = try fields.decode(String.self, forKey: .typeIdentifier)
        startDate = try fields.decode(Date.self, forKey: .startDate)
        endDate = try fields.decode(Date.self, forKey: .endDate)
        value = try fields.decodeIfPresent(Double.self, forKey: .value)
        unitID = try fields.decodeIfPresent(HanlinHealthUnitID.self, forKey: .unitID)
        categoryValue = try fields.decodeIfPresent(Int.self, forKey: .categoryValue)
        metadata = try fields.decodeIfPresent(HanlinHealthWriteMetadata.self, forKey: .metadata)
        try validate()
    }
    func validate() throws {
        try HanlinHealthRequest.validateIdentifiers([typeIdentifier])
        try HanlinHealthRequest.validateDate(startDate); try HanlinHealthRequest.validateDate(endDate)
        guard endDate >= startDate else { throw HanlinAppleHealthError.invalidRequest("reversed_sample_dates") }
        if let value {
            guard value.isFinite, let unitID, unitID != .preferred, categoryValue == nil else {
                throw HanlinAppleHealthError.invalidRequest("quantity_write_requires_finite_value_and_explicit_unit")
            }
        } else {
            guard categoryValue != nil, unitID == nil else {
                throw HanlinAppleHealthError.invalidRequest("choose_exactly_one_quantity_or_category_value")
            }
        }
        try metadata?.validate()
    }
}

public enum HanlinHealthMutationOutcome: String, Codable, Sendable {
    case committed, notCommitted, unconfirmed
}

public struct HanlinHealthNativeFailure: Codable, Sendable {
    public let domain: String
    public let code: Int
    public let message: String
    init(_ error: any Error) {
        let value = error as NSError
        domain = value.domain; code = value.code; message = value.localizedDescription
    }
}

public struct HanlinHealthMutationReceipt: Codable, Sendable {
    public let operation: HanlinHealthOperation
    public let attemptID: String
    public let requestID: String?
    public let submittedAt: HanlinHealthInstant
    public let completedAt: HanlinHealthInstant
    /// Actual IDs of constructed native objects; submission is not saving.
    public let submittedSampleIDs: [String]
    public let requestedDeletionIDs: [String]
    public let typeIdentifiers: [String]
    public let nativeCompletionSucceeded: Bool
    public let nativeReportedDeletionCount: String?
    public let outcome: HanlinHealthMutationOutcome
    public let confirmedSavedSampleIDs: [String]
    /// Native aggregate count on successful deletion; never invented deleted IDs.
    public let confirmedDeletedCount: String?
    public let nativeError: HanlinHealthNativeFailure?
    public internal(set) var cancellationRequestedAfterSubmission: Bool
    public let automaticRetryAllowed: Bool
}

enum HanlinHealthStrictDecoding {
    struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    static func keys(_ decoder: Decoder, allowed: Set<String>) throws {
        let values = try decoder.container(keyedBy: Key.self)
        for key in values.allKeys {
            guard allowed.contains(key.stringValue), try !values.decodeNil(forKey: key) else {
                throw HanlinAppleHealthError.invalidRequest("unknown_or_null_parameter_" + key.stringValue)
            }
        }
    }
}

/// Numeric native time retains precision through hosts whose Date encoder omits fractions.
public struct HanlinHealthInstant: Codable, Equatable, Sendable {
    public let iso8601: String
    public let timestampSecondsSince1970: Double
    init(_ date: Date) {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        iso8601 = formatter.string(from: date); timestampSecondsSince1970 = date.timeIntervalSince1970
    }
}

public struct HanlinHealthCategoryValue: Codable, Equatable, Sendable {
    public let value: Int
    public let nativeName: String
}
public struct HanlinHealthTypeDescriptor: Codable, Sendable {
    public let identifier: String
    public let kind: HanlinHealthTypeKind
    public let aggregationStyle: String?
    public let compatibleUnitIDs: [HanlinHealthUnitID]
    public let categoryValues: [HanlinHealthCategoryValue]
    public let supportedOperations: [String]
    public let writesImplemented: Bool
    public let deletionsImplemented: Bool
    public let minimumDurationSeconds: Double?
    public let maximumDurationSeconds: Double?
}
public struct HanlinHealthCapabilities: Codable, Sendable {
    public let healthDataAvailable: Bool
    public let platform: String
    public let applicationContext: String
    public let readUsageDescriptionPresent: Bool
    public let writeUsageDescriptionPresent: Bool?
    public let readAuthorization: String
    public let implementedOperations: [String]
    public let observedAt: HanlinHealthInstant
}
public struct HanlinHealthAuthorizationItem: Codable, Sendable {
    public let typeIdentifier: String
    public let readAuthorization: String
    public let sharingAuthorization: String
}
public struct HanlinHealthAuthorizationResult: Codable, Sendable {
    public let requestedReadTypeIdentifiers: [String]
    public let requestedSharingTypeIdentifiers: [String]
    public let requestStatus: String
    public let requestStatusObservedPhase: String
    public let requestCompleted: Bool
    public let cancelledAfterRequestCompleted: Bool
    public let types: [HanlinHealthAuthorizationItem]
}
public struct HanlinHealthSource: Codable, Equatable, Sendable {
    public let name: String
    public let bundleIdentifier: String
}
public struct HanlinHealthSourceRevision: Codable, Sendable {
    public let source: HanlinHealthSource
    public let version: String?
    public let productType: String?
    public let operatingSystemVersion: String
}
public struct HanlinHealthDevice: Codable, Sendable {
    public let name: String?
    public let manufacturer: String?
    public let model: String?
    public let hardwareVersion: String?
    public let firmwareVersion: String?
    public let softwareVersion: String?
    public let localIdentifier: String?
    public let udiDeviceIdentifier: String?
}
public struct HanlinHealthQuantity: Codable, Equatable, Sendable {
    public let value: Double
    public let unit: String
}
public struct HanlinHealthUnitDescriptor: Codable, Equatable, Sendable {
    public let id: HanlinHealthUnitID
    public let nativeUnit: String
}
public struct HanlinHealthUnits: Codable, Sendable {
    public let typeIdentifier: String
    public let compatible: [HanlinHealthUnitDescriptor]
    public let preferredOrDefaultUnit: String
    public let preferenceOrigin: String
}
public struct HanlinHealthMetadataValue: Codable, Sendable {
    public let kind: String
    public var string: String?
    public var number: Double?
    public var integer: String?
    public var boolean: Bool?
    public var date: HanlinHealthInstant?
}
public struct HanlinHealthWorkoutValue: Codable, Sendable {
    public let activityType: String
    public let durationSeconds: Double
    public let statistics: [HanlinHealthWorkoutStatistic]
    public let events: [HanlinHealthWorkoutEvent]
    public let activityCount: String
}
public struct HanlinHealthWorkoutEvent: Codable, Sendable {
    public let type: String
    public let startDate: HanlinHealthInstant
    public let endDate: HanlinHealthInstant
    public let metadata: [String: HanlinHealthMetadataValue]
    public let omittedMetadataKeys: [String]
}
public struct HanlinHealthWorkoutStatistic: Codable, Sendable {
    public let typeIdentifier: String
    public let sum: HanlinHealthQuantity?
    public let average: HanlinHealthQuantity?
    public let minimum: HanlinHealthQuantity?
    public let maximum: HanlinHealthQuantity?
}
public struct HanlinHealthSample: Codable, Sendable {
    public let id: String
    public let typeIdentifier: String
    public let kind: HanlinHealthTypeKind
    public let startDate: HanlinHealthInstant
    public let endDate: HanlinHealthInstant
    public let sourceRevision: HanlinHealthSourceRevision
    public let device: HanlinHealthDevice?
    public let metadata: [String: HanlinHealthMetadataValue]
    public let omittedMetadataKeys: [String]
    public var quantity: HanlinHealthQuantity?
    public var quantitySeriesObservationCount: String?
    public var categoryValue: Int?
    public var categoryValueName: String?
    public var workout: HanlinHealthWorkoutValue?
}
public struct HanlinHealthStatisticsValues: Codable, Sendable {
    public let sum: HanlinHealthQuantity?
    public let average: HanlinHealthQuantity?
    public let minimum: HanlinHealthQuantity?
    public let maximum: HanlinHealthQuantity?
    public var hasValues: Bool { sum != nil || average != nil || minimum != nil || maximum != nil }
}
public struct HanlinHealthSourceStatistics: Codable, Sendable {
    public let source: HanlinHealthSource
    public let values: HanlinHealthStatisticsValues
}
public struct HanlinHealthStatistics: Codable, Sendable {
    public let typeIdentifier: String
    public let startDate: HanlinHealthInstant
    public let endDate: HanlinHealthInstant
    public let values: HanlinHealthStatisticsValues
    public let sources: [HanlinHealthSourceStatistics]
    public let hasSamples: Bool
}
public struct HanlinHealthCharacteristic: Codable, Sendable {
    public let typeIdentifier: String
    public let nativeEnum: String?
    public let rawValue: Int?
    public let dateComponents: [String: Int]?
    public let calendar: String?
}
public struct HanlinHealthCollectionResult: Codable, Sendable {
    public let anchorDate: HanlinHealthInstant
    public let calendar: HanlinHealthCalendar
    public let unit: HanlinHealthIntervalUnit
    public let count: Int
    public let maximumBucketCount: Int
    init(_ value: HanlinHealthCollectionInterval) {
        anchorDate = .init(value.anchorDate); calendar = value.calendar; unit = value.unit
        count = value.count; maximumBucketCount = value.maximumBucketCount
    }
}
public struct HanlinHealthActivitySummary: Codable, Sendable {
    public let dateComponents: [String: Int]
    public let activityMoveMode: Int
    public let isPaused: Bool
    public let activeEnergyBurned: HanlinHealthQuantity
    public let activeEnergyBurnedGoal: HanlinHealthQuantity
    public let appleMoveTime: HanlinHealthQuantity
    public let appleMoveTimeGoal: HanlinHealthQuantity
    public let appleExerciseTime: HanlinHealthQuantity
    public let exerciseTimeGoal: HanlinHealthQuantity?
    public let appleStandHours: HanlinHealthQuantity
    public let standHoursGoal: HanlinHealthQuantity?
}
public struct HanlinHealthResult: Codable, Sendable {
    public let operation: HanlinHealthOperation
    public var completionStatus: String = "completed"
    public let readAuthorization: String
    public var capabilities: HanlinHealthCapabilities?
    public var types: [HanlinHealthTypeDescriptor] = []
    public var authorization: HanlinHealthAuthorizationResult?
    public var mutationReceipt: HanlinHealthMutationReceipt?
    public var sources: [HanlinHealthSource] = []
    public var units: HanlinHealthUnits?
    public var samples: [HanlinHealthSample] = []
    public var deletedSampleIDs: [String] = []
    public var anchor: String?
    /// unknown means the native API did not prove whether another page exists.
    public var continuation: String?
    public var statistics: HanlinHealthStatistics?
    public var buckets: [HanlinHealthStatistics] = []
    public var collection: HanlinHealthCollectionResult?
    public var characteristics: [HanlinHealthCharacteristic] = []
    public var activitySummaries: [HanlinHealthActivitySummary] = []
    public var calendar: HanlinHealthCalendar?
    public var notes: [String] = []
    init(operation: HanlinHealthOperation) { self.operation = operation; readAuthorization = "notDisclosed" }
}
public struct HanlinHealthProgress: Codable, Sendable {
    public let operation: HanlinHealthOperation
    public let stage: String
    public let observedRecordCount: String
    public let observedAt: HanlinHealthInstant
}
public enum HanlinAppleHealthError: Error, Equatable, Sendable, LocalizedError {
    case invalidRequest(String)
    case unsupportedType(String)
    case unsupportedUnit(String)
    case sourceNotReadable(String)
    case invalidAnchor(String)
    case nativeValue(String)
    case authorizationPresentationUnavailable
    case sharingAuthorizationRequired([String])
    case ownedSamplesNotResolved([String])
    public var errorDescription: String? {
        switch self {
        case .invalidRequest(let reason): "Invalid Health request: " + reason
        case .unsupportedType(let identifier): "Unsupported Health type: " + identifier
        case .unsupportedUnit(let identifier): "Incompatible Health unit: " + identifier
        case .sourceNotReadable(let identifier): "No readable Health source matches the exact identifier: " + identifier
        case .invalidAnchor(let reason): "Invalid Health change anchor: " + reason
        case .nativeValue(let reason): "The native Health response could not be represented: " + reason
        case .authorizationPresentationUnavailable: "Health authorization requires the original foreground application context and its Health usage description."
        case .sharingAuthorizationRequired(let identifiers): "Current HealthKit sharing authorization is required for: " + identifiers.joined(separator: ", ")
        case .ownedSamplesNotResolved(let identifiers): "Requested app-owned Health samples could not all be resolved: " + identifiers.joined(separator: ", ")
        }
    }
}
