import Foundation

/// Only logical collections approved by the embedding host are addressable.
public enum HanlinAppleCloudScope: String, Codable, CaseIterable, Sendable {
    case privateDatabase = "private", publicDatabase = "public", sharedDatabase = "shared"
}

public enum HanlinAppleCloudOperation: String, Codable, CaseIterable, Sendable {
    case collections, status, fetch, query, modify
}

public enum HanlinAppleCloudFieldKind: String, Codable, Sendable {
    case string, integer, number, boolean, date, bytes, strings, reference, asset
}

public enum HanlinAppleCloudComparison: String, Codable, CaseIterable, Sendable {
    case equal, notEqual, lessThan, lessThanOrEqual, greaterThan, greaterThanOrEqual, beginsWith, contains
}

public enum HanlinAppleCloudError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case collectionNotApproved
    case scopeNotApproved
    case operationNotApproved
    case accountUnavailable(String)
    case accountChanged
    case cursorExpiredOrUnknown
    case cursorScopeMismatch
    case recordTypeNotApproved
}

/// Host configuration is deliberately not Codable: model arguments cannot install
/// a container, schema, zone, field, or permission grant.
public struct HanlinAppleCloudField: Sendable {
    public let kind: HanlinAppleCloudFieldKind
    public let readable: Bool
    public let writable: Bool
    public let requiredOnCreate: Bool
    public let comparisons: Set<HanlinAppleCloudComparison>
    public let sortable: Bool

    public init(_ kind: HanlinAppleCloudFieldKind, readable: Bool = true, writable: Bool = false,
                requiredOnCreate: Bool = false, comparisons: Set<HanlinAppleCloudComparison> = [],
                sortable: Bool = false) {
        self.kind = kind; self.readable = readable; self.writable = writable
        self.requiredOnCreate = requiredOnCreate; self.comparisons = comparisons; self.sortable = sortable
    }
}

public struct HanlinAppleCloudZone: Hashable, Sendable {
    public let name: String
    /// Nil selects CKCurrentUserDefaultName. Shared zones require an explicit,
    /// host-approved owner obtained from an accepted native share.
    public let ownerName: String?
    public init(name: String, ownerName: String? = nil) { self.name = name; self.ownerName = ownerName }
}

public struct HanlinAppleCloudCollection: Sendable {
    public let id: String
    public let title: String
    public let containerKey: String
    public let recordType: String
    public let zone: HanlinAppleCloudZone?
    public let fields: [String: HanlinAppleCloudField]
    public let allowedScopes: Set<HanlinAppleCloudScope>
    public let allowsWrites: Bool
    public let allowsZoneCreation: Bool
    public let allowsSharing: Bool
    public let subscriptionID: String?
    public let maximumAssetBytes: Int

    public init(id: String, title: String, containerKey: String, recordType: String,
                zone: HanlinAppleCloudZone? = nil, fields: [String: HanlinAppleCloudField],
                allowedScopes: Set<HanlinAppleCloudScope> = [.privateDatabase],
                allowsWrites: Bool = false, allowsZoneCreation: Bool = false,
                allowsSharing: Bool = false, subscriptionID: String? = nil,
                maximumAssetBytes: Int = 50 * 1_024 * 1_024) throws {
        try HanlinAppleCloudValidation.identifier(id)
        try HanlinAppleCloudValidation.identifier(containerKey)
        try HanlinAppleCloudValidation.schemaName(recordType)
        guard !recordType.hasPrefix("CD_"), !recordType.hasPrefix("CK"),
              !fields.isEmpty, fields.count <= 128, !allowedScopes.isEmpty,
              maximumAssetBytes > 0, maximumAssetBytes <= 1_024 * 1_024 * 1_024 else {
            throw HanlinAppleCloudError.invalidRequest("cloud_host_configuration")
        }
        if let zone {
            try HanlinAppleCloudValidation.recordName(zone.name)
            if let owner = zone.ownerName { try HanlinAppleCloudValidation.recordName(owner) }
            guard !zone.name.hasPrefix("com.apple.coredata"), !allowedScopes.contains(.publicDatabase) else {
                throw HanlinAppleCloudError.invalidRequest("cloud_zone_not_owned")
            }
        }
        if allowedScopes.contains(.sharedDatabase), zone?.ownerName == nil {
            throw HanlinAppleCloudError.invalidRequest("cloud_shared_zone_owner_required")
        }
        if allowsSharing || allowsZoneCreation {
            guard allowsWrites, zone != nil, zone?.ownerName == nil, allowedScopes.contains(.privateDatabase) else {
                throw HanlinAppleCloudError.invalidRequest("cloud_private_owned_zone_required")
            }
        }
        if let subscriptionID { try HanlinAppleCloudValidation.recordName(subscriptionID) }
        for (name, field) in fields {
            try HanlinAppleCloudValidation.schemaName(name)
            guard !name.hasPrefix("CD_"), field.readable || field.writable,
                  !field.requiredOnCreate || field.writable else {
                throw HanlinAppleCloudError.invalidRequest("cloud_host_field")
            }
            let scalar: Set<HanlinAppleCloudFieldKind> = [.string, .integer, .number, .boolean, .date]
            if field.sortable && (!field.readable || !scalar.contains(field.kind)) {
                throw HanlinAppleCloudError.invalidRequest("cloud_sort_field")
            }
            for comparison in field.comparisons {
                guard field.readable, Self.supports(comparison, kind: field.kind) else {
                    throw HanlinAppleCloudError.invalidRequest("cloud_filter_field")
                }
            }
        }
        self.id = id; self.title = title; self.containerKey = containerKey; self.recordType = recordType
        self.zone = zone; self.fields = fields; self.allowedScopes = allowedScopes
        self.allowsWrites = allowsWrites; self.allowsZoneCreation = allowsZoneCreation
        self.allowsSharing = allowsSharing; self.subscriptionID = subscriptionID
        self.maximumAssetBytes = maximumAssetBytes
    }

    static func supports(_ comparison: HanlinAppleCloudComparison, kind: HanlinAppleCloudFieldKind) -> Bool {
        switch comparison {
        case .beginsWith: return kind == .string
        case .contains: return kind == .strings
        case .equal, .notEqual: return [.string, .integer, .number, .boolean, .date, .reference].contains(kind)
        default: return [.string, .integer, .number, .date].contains(kind)
        }
    }

    public func validate(_ request: HanlinAppleCloudRequest) throws {
        try request.validate()
        guard request.collectionID == id else { throw HanlinAppleCloudError.collectionNotApproved }
        guard allowedScopes.contains(request.scope) else { throw HanlinAppleCloudError.scopeNotApproved }
        if request.operation == .modify && !allowsWrites { throw HanlinAppleCloudError.operationNotApproved }
        for filter in request.filters {
            guard let field = fields[filter.field], field.comparisons.contains(filter.comparison) else {
                throw HanlinAppleCloudError.invalidRequest("cloud_filter_not_approved")
            }
            try filter.value.validate()
            let expected: HanlinAppleCloudFieldKind = filter.comparison == .contains ? .string : field.kind
            guard filter.value.kind == expected else { throw HanlinAppleCloudError.invalidRequest("cloud_filter_type") }
        }
        for sort in request.sort {
            guard fields[sort.field]?.sortable == true else {
                throw HanlinAppleCloudError.invalidRequest("cloud_sort_not_approved")
            }
        }
        for mutation in request.mutations {
            for (name, value) in mutation.fields {
                guard let field = fields[name], field.writable, field.kind == value.kind else {
                    throw HanlinAppleCloudError.invalidRequest("cloud_write_field_not_approved")
                }
                try value.validate()
            }
            for name in mutation.assets.keys {
                guard let field = fields[name], field.writable, field.kind == .asset else {
                    throw HanlinAppleCloudError.invalidRequest("cloud_asset_field_not_approved")
                }
                try HanlinAppleCloudValidation.identifier(mutation.assets[name]!)
            }
            for name in mutation.clearFields {
                guard let field = fields[name], field.writable, !field.requiredOnCreate else {
                    throw HanlinAppleCloudError.invalidRequest("cloud_clear_field_not_approved")
                }
            }
            if mutation.kind == .create {
                let supplied = Set(mutation.fields.keys).union(mutation.assets.keys)
                guard fields.filter({ $0.value.requiredOnCreate }).keys.allSatisfy(supplied.contains) else {
                    throw HanlinAppleCloudError.invalidRequest("cloud_required_field_missing")
                }
            }
        }
    }
}

public enum HanlinAppleCloudValue: Hashable, Sendable, Codable {
    case string(String), integer(Int64), number(Double), boolean(Bool), date(Date), bytes(Data)
    case strings([String]), reference(String)

    public var kind: HanlinAppleCloudFieldKind {
        switch self {
        case .string: .string; case .integer: .integer; case .number: .number; case .boolean: .boolean
        case .date: .date; case .bytes: .bytes; case .strings: .strings; case .reference: .reference
        }
    }

    public func validate() throws {
        switch self {
        case .string(let value):
            guard value.utf8.count <= 64 * 1_024 else { throw HanlinAppleCloudError.invalidRequest("cloud_string_limit") }
        case .number(let value):
            guard value.isFinite else { throw HanlinAppleCloudError.invalidRequest("cloud_finite_number_required") }
        case .date(let value):
            guard value.timeIntervalSince1970.isFinite else { throw HanlinAppleCloudError.invalidRequest("cloud_finite_date_required") }
        case .bytes(let value):
            guard value.count <= 64 * 1_024 else { throw HanlinAppleCloudError.invalidRequest("cloud_use_asset_for_large_data") }
        case .strings(let values):
            guard values.count <= 256, values.allSatisfy({ $0.utf8.count <= 4_096 }) else {
                throw HanlinAppleCloudError.invalidRequest("cloud_string_array_limit")
            }
        case .reference(let value): try HanlinAppleCloudValidation.recordName(value)
        case .integer, .boolean: break
        }
    }

    private enum CodingKeys: String, CodingKey { case kind, value }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["kind", "value"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(HanlinAppleCloudFieldKind.self, forKey: .kind)
        switch kind {
        case .string: self = .string(try c.decode(String.self, forKey: .value))
        case .integer:
            // JSON numbers cannot carry every Int64 through JavaScript runtimes.
            // Use the original HanlinValue canonical decimal-string convention.
            let payload = try c.decode(String.self, forKey: .value)
            guard let value = Int64(payload), String(value) == payload else {
                throw HanlinAppleCloudError.invalidRequest("cloud_canonical_int64_string_required")
            }
            self = .integer(value)
        case .number: self = .number(try c.decode(Double.self, forKey: .value))
        case .boolean: self = .boolean(try c.decode(Bool.self, forKey: .value))
        case .date: self = .date(try c.decode(Date.self, forKey: .value))
        case .bytes: self = .bytes(try c.decode(Data.self, forKey: .value))
        case .strings: self = .strings(try c.decode([String].self, forKey: .value))
        case .reference: self = .reference(try c.decode(String.self, forKey: .value))
        case .asset: throw HanlinAppleCloudError.invalidRequest("cloud_assets_require_host_handles")
        }
        try validate()
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        switch self {
        case .string(let x), .reference(let x): try c.encode(x, forKey: .value)
        case .integer(let x): try c.encode(String(x), forKey: .value)
        case .number(let x): try c.encode(x, forKey: .value)
        case .boolean(let x): try c.encode(x, forKey: .value)
        case .date(let x): try c.encode(x, forKey: .value)
        case .bytes(let x): try c.encode(x, forKey: .value)
        case .strings(let x): try c.encode(x, forKey: .value)
        }
    }
}

public struct HanlinAppleCloudFilter: Codable, Hashable, Sendable {
    public let field: String
    public let comparison: HanlinAppleCloudComparison
    public let value: HanlinAppleCloudValue
    public init(field: String, comparison: HanlinAppleCloudComparison, value: HanlinAppleCloudValue) {
        self.field = field; self.comparison = comparison; self.value = value
    }
    private enum CodingKeys: String, CodingKey { case field, comparison, value }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["field", "comparison", "value"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(field: try c.decode(String.self, forKey: .field),
                  comparison: try c.decode(HanlinAppleCloudComparison.self, forKey: .comparison),
                  value: try c.decode(HanlinAppleCloudValue.self, forKey: .value))
    }
}

public struct HanlinAppleCloudSort: Codable, Hashable, Sendable {
    public let field: String
    public let ascending: Bool
    public init(field: String, ascending: Bool = true) { self.field = field; self.ascending = ascending }
    private enum CodingKeys: String, CodingKey { case field, ascending }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["field", "ascending"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(field: try c.decode(String.self, forKey: .field),
                  ascending: try c.decodeIfPresent(Bool.self, forKey: .ascending) ?? true)
    }
}

public struct HanlinAppleCloudMutation: Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case create, update, delete }
    public let kind: Kind
    public let recordName: String
    public let expectedChangeTag: String?
    public let fields: [String: HanlinAppleCloudValue]
    /// Field -> call-local host-authorized resource handle, never a filesystem path.
    public let assets: [String: String]
    public let clearFields: [String]

    public init(kind: Kind, recordName: String, expectedChangeTag: String? = nil,
                fields: [String: HanlinAppleCloudValue] = [:], assets: [String: String] = [:],
                clearFields: [String] = []) {
        self.kind = kind; self.recordName = recordName; self.expectedChangeTag = expectedChangeTag
        self.fields = fields; self.assets = assets; self.clearFields = clearFields
    }

    func validate() throws {
        try HanlinAppleCloudValidation.recordName(recordName)
        let written = Set(fields.keys).union(assets.keys)
        guard Set(fields.keys).isDisjoint(with: assets.keys),
              written.isDisjoint(with: clearFields), Set(clearFields).count == clearFields.count else {
            throw HanlinAppleCloudError.invalidRequest("cloud_conflicting_field_changes")
        }
        switch kind {
        case .create:
            guard expectedChangeTag == nil, clearFields.isEmpty else { throw HanlinAppleCloudError.invalidRequest("cloud_create_shape") }
        case .update:
            guard let expectedChangeTag, !expectedChangeTag.isEmpty, !written.isEmpty || !clearFields.isEmpty else {
                throw HanlinAppleCloudError.invalidRequest("cloud_update_change_tag_required")
            }
        case .delete:
            // CloudKit does not offer conditional delete-by-change-tag. Reject it
            // instead of presenting a racy preflight check as compare-and-delete.
            guard expectedChangeTag == nil, written.isEmpty, clearFields.isEmpty else {
                throw HanlinAppleCloudError.invalidRequest("cloud_delete_is_explicit_unconditional")
            }
        }
        for value in fields.values { try value.validate() }
    }

    private enum CodingKeys: String, CodingKey { case kind, recordName, expectedChangeTag, fields, assets, clearFields }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["kind", "recordName", "expectedChangeTag", "fields", "assets", "clearFields"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try c.decode(Kind.self, forKey: .kind), recordName: try c.decode(String.self, forKey: .recordName),
                  expectedChangeTag: try c.decodeIfPresent(String.self, forKey: .expectedChangeTag),
                  fields: try c.decodeIfPresent([String: HanlinAppleCloudValue].self, forKey: .fields) ?? [:],
                  assets: try c.decodeIfPresent([String: String].self, forKey: .assets) ?? [:],
                  clearFields: try c.decodeIfPresent([String].self, forKey: .clearFields) ?? [])
        try validate()
    }
}

public struct HanlinAppleCloudRequest: Codable, Sendable {
    public let operation: HanlinAppleCloudOperation
    public let collectionID: String?
    public let scope: HanlinAppleCloudScope
    public let recordNames: [String]
    public let filters: [HanlinAppleCloudFilter]
    public let sort: [HanlinAppleCloudSort]
    public let limit: Int
    public let cursor: String?
    public let mutations: [HanlinAppleCloudMutation]

    public init(operation: HanlinAppleCloudOperation, collectionID: String? = nil,
                scope: HanlinAppleCloudScope = .privateDatabase, recordNames: [String] = [],
                filters: [HanlinAppleCloudFilter] = [], sort: [HanlinAppleCloudSort] = [],
                limit: Int = 100, cursor: String? = nil, mutations: [HanlinAppleCloudMutation] = []) {
        self.operation = operation; self.collectionID = collectionID; self.scope = scope
        self.recordNames = recordNames; self.filters = filters; self.sort = sort
        self.limit = limit; self.cursor = cursor; self.mutations = mutations
    }

    public func validate() throws {
        if operation == .collections {
            guard collectionID == nil, scope == .privateDatabase else { throw HanlinAppleCloudError.invalidRequest("cloud_collections_shape") }
        } else {
            guard let collectionID else { throw HanlinAppleCloudError.invalidRequest("cloud_collection_required") }
            try HanlinAppleCloudValidation.identifier(collectionID)
        }
        guard operation == .fetch || recordNames.isEmpty,
              operation == .modify || mutations.isEmpty,
              operation == .query || (filters.isEmpty && sort.isEmpty && cursor == nil && limit == 100) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_operation_arguments")
        }
        if operation == .fetch {
            guard (1...200).contains(recordNames.count), Set(recordNames).count == recordNames.count else {
                throw HanlinAppleCloudError.invalidRequest("cloud_record_batch_limit")
            }
            for name in recordNames { try HanlinAppleCloudValidation.recordName(name) }
        }
        if operation == .query {
            guard (1...200).contains(limit), filters.count <= 8, sort.count <= 4,
                  Set(sort.map(\.field)).count == sort.count else { throw HanlinAppleCloudError.invalidRequest("cloud_query_limit") }
            if let cursor {
                try HanlinAppleCloudValidation.identifier(cursor)
                guard filters.isEmpty && sort.isEmpty else { throw HanlinAppleCloudError.invalidRequest("cloud_cursor_has_sealed_query") }
            }
        }
        if operation == .modify {
            guard (1...100).contains(mutations.count), Set(mutations.map(\.recordName)).count == mutations.count else {
                throw HanlinAppleCloudError.invalidRequest("cloud_mutation_batch_limit")
            }
            for mutation in mutations { try mutation.validate() }
        }
    }

    /// The original raw JSON ceiling, shared by native and Host decoders.
    public static let maximumRequestJSONBytes = 1_048_576

    /// Validate encoded UTF-8 length before allocating Data or parsing known
    /// Cloud parameters. This count grants no container or resource authority.
    public static func validateWireByteCount(_ count: Int) throws {
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleCloudError.invalidRequest("cloud_request_size")
        }
    }

    public static func decode(_ json: String) throws -> Self {
        try validateWireByteCount(json.utf8.count)
        return try HanlinAppleJSONValueTransport.decodedDTOData(Self.self, from: Data(json.utf8))
    }

    public func encode(to encoder: Encoder) throws {
        try validate()
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(operation, forKey: .operation)
        if operation != .collections {
            try c.encodeIfPresent(collectionID, forKey: .collectionID)
            try c.encode(scope, forKey: .scope)
        }
        switch operation {
        case .collections, .status: break
        case .fetch: try c.encode(recordNames, forKey: .recordNames)
        case .query:
            try c.encode(filters, forKey: .filters); try c.encode(sort, forKey: .sort)
            try c.encode(limit, forKey: .limit); try c.encodeIfPresent(cursor, forKey: .cursor)
        case .modify: try c.encode(mutations, forKey: .mutations)
        }
    }

    private enum CodingKeys: String, CodingKey { case operation, collectionID, scope, recordNames, filters, sort, limit, cursor, mutations }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let operation = try c.decode(HanlinAppleCloudOperation.self, forKey: .operation)
        var allowed: Set<String> = ["operation"]
        if operation != .collections { allowed.insert("collectionID") }
        switch operation {
        case .collections: break
        case .status: allowed.insert("scope")
        case .fetch: allowed.formUnion(["scope", "recordNames"])
        case .query: allowed.formUnion(["scope", "filters", "sort", "limit", "cursor"])
        case .modify: allowed.formUnion(["scope", "mutations"])
        }
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: allowed)
        self.init(operation: operation, collectionID: try c.decodeIfPresent(String.self, forKey: .collectionID),
                  scope: try c.decodeIfPresent(HanlinAppleCloudScope.self, forKey: .scope) ?? .privateDatabase,
                  recordNames: try c.decodeIfPresent([String].self, forKey: .recordNames) ?? [],
                  filters: try c.decodeIfPresent([HanlinAppleCloudFilter].self, forKey: .filters) ?? [],
                  sort: try c.decodeIfPresent([HanlinAppleCloudSort].self, forKey: .sort) ?? [],
                  limit: try c.decodeIfPresent(Int.self, forKey: .limit) ?? 100,
                  cursor: try c.decodeIfPresent(String.self, forKey: .cursor),
                  mutations: try c.decodeIfPresent([HanlinAppleCloudMutation].self, forKey: .mutations) ?? [])
        try validate()
    }
}

public struct HanlinAppleCloudFailure: Codable, Sendable {
    public let code: String
    public let retryAfterSeconds: Double?
    public let mayRetryRead: Bool
    public init(code: String, retryAfterSeconds: Double? = nil, mayRetryRead: Bool = false) {
        self.code = code; self.retryAfterSeconds = retryAfterSeconds; self.mayRetryRead = mayRetryRead
    }
}

public struct HanlinAppleCloudAssetMetadata: Codable, Sendable {
    public let byteCount: Int?
    public let available: Bool
}

public struct HanlinAppleCloudRecord: Codable, Sendable {
    public let collectionID: String
    public let recordName: String
    public let changeTag: String?
    public let createdAt: Date?
    public let modifiedAt: Date?
    public let fields: [String: HanlinAppleCloudValue]
    public let assets: [String: HanlinAppleCloudAssetMetadata]
}

public struct HanlinAppleCloudItemResult: Codable, Sendable {
    public enum Outcome: String, Codable, Sendable { case fetched, saved, deleted, failed, unknown }
    public let recordName: String
    public let outcome: Outcome
    public let record: HanlinAppleCloudRecord?
    public let failure: HanlinAppleCloudFailure?
    public init(recordName: String, outcome: Outcome, record: HanlinAppleCloudRecord? = nil,
                failure: HanlinAppleCloudFailure? = nil) {
        self.recordName = recordName; self.outcome = outcome; self.record = record; self.failure = failure
    }
}

public struct HanlinAppleCloudCollectionInfo: Codable, Sendable {
    public let id: String
    public let title: String
    public let scopes: [HanlinAppleCloudScope]
    public let allowsWrites: Bool
    public let fields: [String: HanlinAppleCloudFieldKind]
}

public struct HanlinAppleCloudResult: Codable, Sendable {
    public let operation: HanlinAppleCloudOperation
    public var collections: [HanlinAppleCloudCollectionInfo] = []
    public var items: [HanlinAppleCloudItemResult] = []
    public var accountStatus: String?
    public var cursor: String?
    public var terminalFailure: HanlinAppleCloudFailure?
    public var cancellationRequested = false
    public var accountChanged = false
    /// Never an offline write queue or a second synchronization owner.
    public let synchronizationOwner: String
    public init(operation: HanlinAppleCloudOperation) { self.operation = operation; self.synchronizationOwner = "host" }
}

enum HanlinAppleCloudValidation {
    static func identifier(_ value: String) throws {
        guard (1...128).contains(value.utf8.count),
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45, 46, 95].contains($0) }) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_identifier")
        }
    }
    static func schemaName(_ value: String) throws {
        guard (1...128).contains(value.utf8.count), let first = value.utf8.first,
              (65...90).contains(first) || (97...122).contains(first),
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95 }) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_schema_name")
        }
    }
    static func recordName(_ value: String) throws {
        guard (1...255).contains(value.utf8.count), !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_record_name")
        }
    }
}

enum HanlinAppleCloudWire {
    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    static func rejectUnknown(_ decoder: Decoder, allowed: Set<String>) throws {
        let c = try decoder.container(keyedBy: Key.self)
        for key in c.allKeys {
            guard allowed.contains(key.stringValue), try !c.decodeNil(forKey: key) else {
                throw HanlinAppleCloudError.invalidRequest("cloud_unknown_or_null_field")
            }
        }
    }
}
