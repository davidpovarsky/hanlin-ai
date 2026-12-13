#if canImport(CloudKit)
import Foundation
import CoreLocation
import CoreFoundation
@preconcurrency import CloudKit

enum HanlinAppleCloudRecordCodec {
    static func zoneID(_ collection: HanlinAppleCloudCollection) -> CKRecordZone.ID {
        guard let zone = collection.zone else { return CKRecordZone.default().zoneID }
        return .init(zoneName: zone.name, ownerName: zone.ownerName ?? CKCurrentUserDefaultName)
    }

    static func recordID(_ name: String, collection: HanlinAppleCloudCollection) -> CKRecord.ID {
        .init(recordName: name, zoneID: zoneID(collection))
    }

    static func nativeValue(_ value: HanlinAppleCloudValue, collection: HanlinAppleCloudCollection) throws -> CKRecordValue {
        try value.validate()
        switch value {
        case .string(let x): return x as NSString
        case .integer(let x): return NSNumber(value: x)
        case .number(let x): return NSNumber(value: x)
        case .boolean(let x): return NSNumber(value: x)
        case .date(let x): return x as NSDate
        case .bytes(let x): return x as NSData
        case .strings(let x): return x as NSArray
        case .reference(let x): return CKRecord.Reference(recordID: recordID(x, collection: collection), action: .none)
        }
    }

    static func predicate(_ filters: [HanlinAppleCloudFilter], collection: HanlinAppleCloudCollection, scope: HanlinAppleCloudScope = .privateDatabase) throws -> NSPredicate {
        try collection.validate(.init(operation: .query, collectionID: collection.id, scope: scope, filters: filters))
        let predicates = try filters.map { filter -> NSPredicate in
            // Both key and value are substituted arguments. No caller-supplied
            // predicate format, key path, function, selector or expression is run.
            let format: String = switch filter.comparison {
            case .equal: "%K == %@"
            case .notEqual: "%K != %@"
            case .lessThan: "%K < %@"
            case .lessThanOrEqual: "%K <= %@"
            case .greaterThan: "%K > %@"
            case .greaterThanOrEqual: "%K >= %@"
            case .beginsWith: "%K BEGINSWITH %@"
            case .contains: "ANY %K == %@"
            }
            return NSPredicate(format: format, argumentArray: [
                filter.field, try nativeValue(filter.value, collection: collection)
            ])
        }
        return predicates.isEmpty ? NSPredicate(value: true) : NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
    }

    static func query(_ request: HanlinAppleCloudRequest, collection: HanlinAppleCloudCollection) throws -> CKQuery {
        try collection.validate(request)
        let query = CKQuery(recordType: collection.recordType, predicate: try predicate(request.filters, collection: collection, scope: request.scope))
        query.sortDescriptors = request.sort.map { NSSortDescriptor(key: $0.field, ascending: $0.ascending) }
        return query
    }

    static func validateIdentity(_ record: CKRecord, collection: HanlinAppleCloudCollection) throws {
        guard record.recordType == collection.recordType, record.recordID.zoneID == zoneID(collection) else {
            throw HanlinAppleCloudError.recordTypeNotApproved
        }
    }

    static func snapshot(_ record: CKRecord, collection: HanlinAppleCloudCollection) throws -> HanlinAppleCloudRecord {
        try validateIdentity(record, collection: collection)
        var fields: [String: HanlinAppleCloudValue] = [:]
        var assets: [String: HanlinAppleCloudAssetMetadata] = [:]
        for (key, schema) in collection.fields where schema.readable {
            guard let native = record[key] else { continue }
            if schema.kind == .asset {
                guard let asset = native as? CKAsset else { throw HanlinAppleCloudError.invalidRequest("cloud_asset_type") }
                let values = try? asset.fileURL?.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                assets[key] = .init(byteCount: values?.fileSize, available: values?.isRegularFile == true)
                continue
            }
            let decoded: HanlinAppleCloudValue
            switch schema.kind {
            case .string:
                guard let value = native as? String else { throw wrongType() }; decoded = .string(value)
            case .integer:
                guard let value = native as? NSNumber,
                      CFGetTypeID(value) != CFBooleanGetTypeID(),
                      NSNumber(value: value.int64Value).compare(value) == .orderedSame else { throw wrongType() }
                decoded = .integer(value.int64Value)
            case .number:
                guard let value = native as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
                      value.doubleValue.isFinite else { throw wrongType() }
                decoded = .number(value.doubleValue)
            case .boolean:
                guard let value = native as? NSNumber, value == 0 || value == 1 else { throw wrongType() }
                decoded = .boolean(value.boolValue)
            case .date:
                guard let value = native as? Date else { throw wrongType() }; decoded = .date(value)
            case .bytes:
                guard let value = native as? Data else { throw wrongType() }; decoded = .bytes(value)
            case .strings:
                guard let value = native as? [String] else { throw wrongType() }; decoded = .strings(value)
            case .reference:
                guard let value = native as? CKRecord.Reference, value.recordID.zoneID == zoneID(collection) else { throw wrongType() }
                decoded = .reference(value.recordID.recordName)
            case .asset: throw wrongType()
            }
            try decoded.validate()
            fields[key] = decoded
        }
        return .init(collectionID: collection.id, recordName: record.recordID.recordName,
                     changeTag: record.recordChangeTag, createdAt: record.creationDate, modifiedAt: record.modificationDate,
                     fields: fields, assets: assets)
    }

    static func apply(_ mutation: HanlinAppleCloudMutation, to record: CKRecord,
                      collection: HanlinAppleCloudCollection, assets: [String: URL], scope: HanlinAppleCloudScope = .privateDatabase) throws {
        try collection.validate(.init(operation: .modify, collectionID: collection.id, scope: scope, mutations: [mutation]))
        try validateIdentity(record, collection: collection)
        guard record.recordID.recordName == mutation.recordName else {
            throw HanlinAppleCloudError.invalidRequest("cloud_record_identity")
        }
        for (key, value) in mutation.fields { record[key] = try nativeValue(value, collection: collection) }
        for (key, handle) in mutation.assets {
            guard let url = assets[handle] else { throw HanlinAppleCloudError.invalidRequest("cloud_authorized_asset_missing") }
            record[key] = CKAsset(fileURL: url)
        }
        for key in mutation.clearFields { record[key] = nil }
    }

    static func matchesChangeTag(expected: String, actual: String?) -> Bool {
        !expected.isEmpty && actual == expected
    }

    static func failure(_ error: any Error) -> HanlinAppleCloudFailure {
        if error is CancellationError { return .init(code: "cancelled") }
        guard let cloud = error as? CKError else {
            if let own = error as? HanlinAppleCloudError {
                let code: String = switch own {
                case .invalidRequest(let reason): reason
                case .recordTypeNotApproved: "cloud_record_type_not_approved"
                case .accountChanged: "cloud_account_changed"
                default: "cloud_request_rejected"
                }
                return .init(code: code)
            }
            return .init(code: "cloud_native_failure")
        }
        let code: String = switch cloud.code {
        case .networkUnavailable: "network_unavailable"
        case .networkFailure: "network_failure"
        case .serviceUnavailable: "service_unavailable"
        case .requestRateLimited: "rate_limited"
        case .quotaExceeded: "quota_exceeded"
        case .notAuthenticated: "not_authenticated"
        case .permissionFailure: "permission_denied"
        case .unknownItem: "not_found"
        case .serverRecordChanged: "change_tag_conflict"
        case .partialFailure: "partial_failure"
        case .operationCancelled: "cancelled"
        case .zoneNotFound: "zone_not_found"
        case .changeTokenExpired: "change_token_expired"
        case .limitExceeded: "limit_exceeded"
        default: "cloud_error_" + String(cloud.code.rawValue)
        }
        let retry = (cloud.userInfo[CKErrorRetryAfterKey] as? NSNumber)?.doubleValue
        return .init(code: code,
                     retryAfterSeconds: retry.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil },
                     mayRetryRead: [.networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited].contains(cloud.code))
    }

    private static func wrongType() -> HanlinAppleCloudError { .invalidRequest("cloud_record_field_type") }
}
#endif
