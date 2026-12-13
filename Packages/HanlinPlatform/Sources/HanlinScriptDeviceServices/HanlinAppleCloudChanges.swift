import Foundation

public struct HanlinAppleCloudChangesRequest: Codable, Sendable {
    public let collectionID: String
    public let scope: HanlinAppleCloudScope
    public let limit: Int
    public let changeToken: String?
    public init(collectionID: String, scope: HanlinAppleCloudScope = .privateDatabase,
                limit: Int = 100, changeToken: String? = nil) {
        self.collectionID = collectionID; self.scope = scope; self.limit = limit; self.changeToken = changeToken
    }
    public func validate() throws {
        try HanlinAppleCloudValidation.identifier(collectionID)
        guard scope != .publicDatabase, (1...200).contains(limit) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_changes_private_or_shared_bounded")
        }
        if let changeToken { try HanlinAppleCloudValidation.identifier(changeToken) }
    }
    private enum CodingKeys: String, CodingKey { case collectionID, scope, limit, changeToken }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["collectionID", "scope", "limit", "changeToken"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(collectionID: try c.decode(String.self, forKey: .collectionID),
                  scope: try c.decodeIfPresent(HanlinAppleCloudScope.self, forKey: .scope) ?? .privateDatabase,
                  limit: try c.decodeIfPresent(Int.self, forKey: .limit) ?? 100,
                  changeToken: try c.decodeIfPresent(String.self, forKey: .changeToken))
        try validate()
    }
}

public struct HanlinAppleCloudChangesPage: Codable, Sendable {
    public let collectionID: String
    public var items: [HanlinAppleCloudItemResult] = []
    public var deletedRecordNames: [String] = []
    public var changeToken: String?
    public var moreComing = false
    public var terminalFailure: HanlinAppleCloudFailure?
    public var needsReconciliation = false
}

#if canImport(CloudKit)
@preconcurrency import CloudKit

struct HanlinAppleCloudChangeCursor: Sendable {
    let native: CKServerChangeToken
    let context: HanlinAppleCloudCursorContext
}

struct HanlinAppleCloudNativeChanges: Sendable {
    var records: [(CKRecord.ID, Result<CKRecord, any Error>)] = []
    var deleted: [(CKRecord.ID, String)] = []
    var token: CKServerChangeToken?
    var moreComing = false
    var failure: (any Error)?
}

extension HanlinAppleCloudNativeOperations {
    static func changesOperation(zoneID: CKRecordZone.ID, token: CKServerChangeToken?,
                                 desiredKeys: [String], limit: Int) -> CKFetchRecordZoneChangesOperation {
        let configuration = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        configuration.previousServerChangeToken = token
        configuration.desiredKeys = desiredKeys
        configuration.resultsLimit = limit
        let operation = CKFetchRecordZoneChangesOperation(recordZoneIDs: [zoneID],
                                                           configurationsByRecordZoneID: [zoneID: configuration])
        operation.fetchAllChanges = false
        return operation
    }

    static func changes(zoneID: CKRecordZone.ID, token: CKServerChangeToken?, desiredKeys: [String],
                        limit: Int, database: CKDatabase) async throws -> HanlinAppleCloudNativeChanges {
        let operation = changesOperation(zoneID: zoneID, token: token, desiredKeys: desiredKeys, limit: limit)
        let receipts = HanlinAppleCloudLocked(HanlinAppleCloudNativeChanges())
        return try await run(operation, database: database) { continuation in
            operation.recordWasChangedBlock = { id, result in
                receipts.withValue { $0.records.append((id, result)) }
            }
            operation.recordWithIDWasDeletedBlock = { id, type in
                receipts.withValue { $0.deleted.append((id, type)) }
            }
            operation.recordZoneFetchResultBlock = { id, result in
                receipts.withValue { state in
                    guard id == zoneID else {
                        state.failure = HanlinAppleCloudError.cursorScopeMismatch
                        return
                    }
                    switch result {
                    case .success(let value):
                        state.token = value.serverChangeToken; state.moreComing = value.moreComing
                    case .failure(let error): state.failure = error
                    }
                }
            }
            operation.fetchRecordZoneChangesResultBlock = { result in
                if operation.isCancelled { continuation.resume(throwing: CancellationError()); return }
                var state = receipts.withValue { $0 }
                if case .failure(let error) = result { state.failure = state.failure ?? error }
                if state.token == nil && state.failure == nil {
                    state.failure = HanlinAppleCloudError.invalidRequest("cloud_missing_native_change_token")
                }
                continuation.resume(returning: state)
            }
        }
    }
}

enum HanlinAppleCloudChangeReceipts {
    static func page(_ native: HanlinAppleCloudNativeChanges, collection: HanlinAppleCloudCollection) -> HanlinAppleCloudChangesPage {
        var result = HanlinAppleCloudChangesPage(collectionID: collection.id)
        result.moreComing = native.moreComing
        result.terminalFailure = native.failure.map(HanlinAppleCloudRecordCodec.failure)
        result.needsReconciliation = native.failure != nil
        for (_, receipt) in native.records {
            switch receipt {
            case .success(let record):
                // A zone may contain other host-owned logical collections.
                // Neither their values nor identifiers cross this boundary.
                guard record.recordType == collection.recordType else { continue }
                do {
                    let snapshot = try HanlinAppleCloudRecordCodec.snapshot(record, collection: collection)
                    result.items.append(.init(recordName: snapshot.recordName, outcome: .fetched, record: snapshot))
                } catch {
                    result.needsReconciliation = true
                    result.terminalFailure = result.terminalFailure ?? HanlinAppleCloudRecordCodec.failure(error)
                }
            case .failure(let error):
                // The record type is unavailable for a failed fetch. Do not leak
                // its ID or advance the token past an unresolved record.
                result.needsReconciliation = true
                result.terminalFailure = result.terminalFailure ?? HanlinAppleCloudRecordCodec.failure(error)
            }
        }
        let zone = HanlinAppleCloudRecordCodec.zoneID(collection)
        result.deletedRecordNames = native.deleted.filter { $0.1 == collection.recordType && $0.0.zoneID == zone }
            .map { $0.0.recordName }
        return result
    }
}

extension HanlinAppleCloudService {
    /// One explicit native page. No polling, caching of records, background
    /// synchronization, automatic token reset, or offline write queue is created.
    /// Nil changeToken requests a native refresh from the beginning of zone history.
    public func changes(_ request: HanlinAppleCloudChangesRequest) async throws -> HanlinAppleCloudChangesPage {
        try Task.checkCancellation()
        try request.validate()
        let collection = try approvedCollection(.init(operation: .query, collectionID: request.collectionID, scope: request.scope))
        guard collection.zone != nil, let container = containers[collection.containerKey] else {
            throw HanlinAppleCloudError.invalidRequest("cloud_custom_zone_required")
        }
        let cursor: HanlinAppleCloudChangeCursor?
        if let handle = request.changeToken {
            guard let value = changeCursors[handle], value.context.expiresAt > .now else {
                changeCursors.removeValue(forKey: handle)
                throw HanlinAppleCloudError.cursorExpiredOrUnknown
            }
            guard value.context.collectionID == collection.id, value.context.scope == request.scope else {
                throw HanlinAppleCloudError.cursorScopeMismatch
            }
            cursor = value
        } else { cursor = nil }
        let account = try await accountStamp(container: container)
        try requireAccount(account, scope: request.scope, writing: false)
        if let cursor { try cursor.context.validate(collectionID: collection.id, scope: request.scope, account: account) }
        let native = try await HanlinAppleCloudNativeOperations.changes(
            zoneID: HanlinAppleCloudRecordCodec.zoneID(collection), token: cursor?.native,
            desiredKeys: readableKeys(collection), limit: request.limit,
            database: container.database(with: Self.nativeScope(request.scope))
        )
        try await requireUnchangedAccount(account, container: container)
        var result = HanlinAppleCloudChangeReceipts.page(native, collection: collection)
        if !result.needsReconciliation, let token = native.token {
            let now = Date.now
            changeCursors = changeCursors.filter { $0.value.context.expiresAt > now && $0.value.context.account == account }
            while changeCursors.count >= 64 {
                if let oldest = changeCursors.min(by: { $0.value.context.expiresAt < $1.value.context.expiresAt })?.key {
                    changeCursors.removeValue(forKey: oldest)
                }
            }
            let handle = "ckchange-" + UUID().uuidString
            changeCursors[handle] = .init(native: token, context: .init(collectionID: collection.id, scope: request.scope,
                                                                      account: account, expiresAt: now.addingTimeInterval(900)))
            result.changeToken = handle
            if let old = request.changeToken { changeCursors.removeValue(forKey: old) }
        }
        return result
    }
}
#endif
