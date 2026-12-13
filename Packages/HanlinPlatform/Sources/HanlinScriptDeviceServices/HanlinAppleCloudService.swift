#if canImport(CloudKit)
import Foundation
@preconcurrency import CloudKit

struct HanlinAppleCloudAccountStamp: Equatable, Sendable {
    let status: Int
    let userRecordName: String?
    let revision: UInt64
}

struct HanlinAppleCloudCursorContext: Sendable {
    let collectionID: String
    let scope: HanlinAppleCloudScope
    let account: HanlinAppleCloudAccountStamp
    let expiresAt: Date

    func validate(collectionID: String, scope: HanlinAppleCloudScope,
                  account: HanlinAppleCloudAccountStamp, now: Date = .now) throws {
        guard expiresAt > now else { throw HanlinAppleCloudError.cursorExpiredOrUnknown }
        guard self.collectionID == collectionID, self.scope == scope else { throw HanlinAppleCloudError.cursorScopeMismatch }
        guard self.account == account else { throw HanlinAppleCloudError.accountChanged }
    }
}

/// A native API over containers and logical collections supplied by the host.
/// It does not configure SwiftData, migrate a schema, persist records, enqueue
/// offline writes, create a CKSyncEngine, or choose a container from model input.
public actor HanlinAppleCloudService {
    let containers: [String: CKContainer]
    let collections: [String: HanlinAppleCloudCollection]
    let accountRevision = HanlinAppleCloudAccountRevision()
    private struct Cursor {
        let native: CKQueryOperation.Cursor
        let context: HanlinAppleCloudCursorContext
    }
    private var cursors: [String: Cursor] = [:]
    var changeCursors: [String: HanlinAppleCloudChangeCursor] = [:]

    public init(containers: [String: CKContainer], collections: [HanlinAppleCloudCollection]) throws {
        guard Set(collections.map(\.id)).count == collections.count,
              collections.allSatisfy({ containers[$0.containerKey] != nil }) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_host_container_mapping")
        }
        self.containers = containers
        self.collections = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
    }

    public func execute(_ request: HanlinAppleCloudRequest,
                        authorizedAssets: [String: HanlinAppleResourceInput] = [:]) async throws -> HanlinAppleCloudResult {
        try Task.checkCancellation()
        try request.validate()
        if request.operation == .collections {
            var result = HanlinAppleCloudResult(operation: .collections)
            result.collections = collections.values.sorted { $0.id < $1.id }.map {
                .init(id: $0.id, title: $0.title, scopes: $0.allowedScopes.sorted { $0.rawValue < $1.rawValue },
                      allowsWrites: $0.allowsWrites, fields: $0.fields.mapValues(\.kind))
            }
            return result
        }
        let collection = try approvedCollection(request)
        guard let container = containers[collection.containerKey] else { throw HanlinAppleCloudError.collectionNotApproved }
        if request.operation == .status {
            let status = try await container.accountStatus()
            try Task.checkCancellation()
            var result = HanlinAppleCloudResult(operation: .status)
            result.accountStatus = Self.statusName(status)
            return result
        }
        // Unknown/expired handles fail before any native container access.
        let cursor: Cursor?
        if let handle = request.cursor {
            guard let found = cursors[handle], found.context.expiresAt > .now else {
                cursors.removeValue(forKey: handle)
                throw HanlinAppleCloudError.cursorExpiredOrUnknown
            }
            guard found.context.collectionID == collection.id, found.context.scope == request.scope else {
                throw HanlinAppleCloudError.cursorScopeMismatch
            }
            cursor = found
        } else { cursor = nil }
        let stamp = try await accountStamp(container: container)
        try requireAccount(stamp, scope: request.scope, writing: request.operation == .modify)
        let database = container.database(with: Self.nativeScope(request.scope))
        switch request.operation {
        case .collections, .status:
            preconditionFailure("Handled above")
        case .fetch:
            let ids = request.recordNames.map { HanlinAppleCloudRecordCodec.recordID($0, collection: collection) }
            let records = try await HanlinAppleCloudNativeOperations.fetch(ids, desiredKeys: readableKeys(collection), database: database)
            try await requireUnchangedAccount(stamp, container: container)
            var result = HanlinAppleCloudResult(operation: .fetch)
            result.items = ids.map { id in readItem(id: id, result: records[id], collection: collection) }
            return result
        case .query:
            if let cursor { try cursor.context.validate(collectionID: collection.id, scope: request.scope, account: stamp) }
            let query = cursor == nil ? try HanlinAppleCloudRecordCodec.query(request, collection: collection) : nil
            let page = try await HanlinAppleCloudNativeOperations.query(
                query, cursor: cursor?.native, zoneID: HanlinAppleCloudRecordCodec.zoneID(collection),
                desiredKeys: readableKeys(collection), limit: request.limit, database: database
            )
            try await requireUnchangedAccount(stamp, container: container)
            var result = HanlinAppleCloudResult(operation: .query)
            result.items = page.records.map { readItem(id: $0.0, result: $0.1, collection: collection) }
            result.terminalFailure = page.failure.map(HanlinAppleCloudRecordCodec.failure)
            if let next = page.cursor {
                result.cursor = retainCursor(next, collectionID: collection.id, scope: request.scope, account: stamp)
            }
            if let handle = request.cursor { cursors.removeValue(forKey: handle) }
            return result
        case .modify:
            return try await modify(request, collection: collection, container: container, database: database,
                                    stamp: stamp, authorizedAssets: authorizedAssets)
        }
    }

    func approvedCollection(_ request: HanlinAppleCloudRequest) throws -> HanlinAppleCloudCollection {
        guard let id = request.collectionID, let collection = collections[id] else {
            throw HanlinAppleCloudError.collectionNotApproved
        }
        try collection.validate(request)
        return collection
    }

    func accountStamp(container: CKContainer) async throws -> HanlinAppleCloudAccountStamp {
        try Task.checkCancellation()
        let revision = accountRevision.current
        let status = try await container.accountStatus()
        try Task.checkCancellation()
        let userID = status == .available ? try await container.userRecordID().recordName : nil
        try Task.checkCancellation()
        guard revision == accountRevision.current else { cursors.removeAll(); changeCursors.removeAll(); throw HanlinAppleCloudError.accountChanged }
        return .init(status: status.rawValue, userRecordName: userID, revision: revision)
    }

    func requireAccount(_ stamp: HanlinAppleCloudAccountStamp, scope: HanlinAppleCloudScope, writing: Bool) throws {
        // CloudKit supports anonymous public reads. That never grants public
        // writes, private/shared access, or access to a nonapproved collection.
        guard stamp.status == CKAccountStatus.available.rawValue ||
                (scope == .publicDatabase && !writing && stamp.status == CKAccountStatus.noAccount.rawValue) else {
            throw HanlinAppleCloudError.accountUnavailable(Self.statusName(CKAccountStatus(rawValue: stamp.status) ?? .couldNotDetermine))
        }
    }

    func requireUnchangedAccount(_ stamp: HanlinAppleCloudAccountStamp, container: CKContainer) async throws {
        guard try await accountStamp(container: container) == stamp else {
            cursors.removeAll(); changeCursors.removeAll()
            throw HanlinAppleCloudError.accountChanged
        }
    }

    static func nativeScope(_ scope: HanlinAppleCloudScope) -> CKDatabase.Scope {
        switch scope { case .privateDatabase: .private; case .publicDatabase: .public; case .sharedDatabase: .shared }
    }

    static func statusName(_ status: CKAccountStatus) -> String {
        switch status {
        case .available: "available"
        case .noAccount: "noAccount"
        case .restricted: "restricted"
        case .couldNotDetermine: "couldNotDetermine"
        case .temporarilyUnavailable: "temporarilyUnavailable"
        @unknown default: "unknown"
        }
    }

    func readableKeys(_ collection: HanlinAppleCloudCollection) -> [String] {
        collection.fields.filter { $0.value.readable }.keys.sorted()
    }

    private func retainCursor(_ native: CKQueryOperation.Cursor, collectionID: String, scope: HanlinAppleCloudScope,
                              account: HanlinAppleCloudAccountStamp) -> String {
        let now = Date.now
        cursors = cursors.filter { $0.value.context.expiresAt > now && $0.value.context.account == account }
        while cursors.count >= 64 {
            if let oldest = cursors.min(by: { $0.value.context.expiresAt < $1.value.context.expiresAt })?.key {
                cursors.removeValue(forKey: oldest)
            }
        }
        let handle = "ckcursor-" + UUID().uuidString
        cursors[handle] = .init(native: native, context: .init(collectionID: collectionID, scope: scope,
                                                            account: account, expiresAt: now.addingTimeInterval(900)))
        return handle
    }

    func readItem(id: CKRecord.ID, result: Result<CKRecord, any Error>?,
                  collection: HanlinAppleCloudCollection) -> HanlinAppleCloudItemResult {
        do {
            guard let result else { throw HanlinAppleCloudError.invalidRequest("cloud_missing_native_receipt") }
            let snapshot = try HanlinAppleCloudRecordCodec.snapshot(result.get(), collection: collection)
            return .init(recordName: id.recordName, outcome: .fetched, record: snapshot)
        } catch {
            return .init(recordName: id.recordName, outcome: .failed, failure: HanlinAppleCloudRecordCodec.failure(error))
        }
    }

    struct StagedAssets {
        var urls: [String: URL] = [:]
        var snapshots: [HanlinAppleResourceSnapshot] = []
        func cleanup() { snapshots.forEach { $0.cleanup() } }
    }

    static func stageAssets(_ mutations: [HanlinAppleCloudMutation], collection: HanlinAppleCloudCollection,
                             authorized: [String: HanlinAppleResourceInput]) throws -> StagedAssets {
        var staged = StagedAssets()
        do {
            for handle in Set(mutations.flatMap { $0.assets.values }) {
                guard let input = authorized[handle] else { throw HanlinAppleCloudError.invalidRequest("cloud_authorized_asset_missing") }
                if case .data(let data) = input, data.count > collection.maximumAssetBytes {
                    throw HanlinAppleCloudError.invalidRequest("cloud_asset_size")
                }
                let snapshot: HanlinAppleResourceSnapshot
                do {
                    snapshot = try HanlinAppleResourceAccess.fileSnapshot(input,
                        maximumByteCount: collection.maximumAssetBytes,
                        checkCancellation: { try Task.checkCancellation() })
                } catch HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded") {
                    throw HanlinAppleCloudError.invalidRequest("cloud_asset_size")
                }
                staged.snapshots.append(snapshot)
                guard case .fileURL(let url) = snapshot.input,
                      let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      size <= collection.maximumAssetBytes else { throw HanlinAppleCloudError.invalidRequest("cloud_asset_size") }
                staged.urls[handle] = url
            }
            return staged
        } catch { staged.cleanup(); throw error }
    }

    private func modify(_ request: HanlinAppleCloudRequest, collection: HanlinAppleCloudCollection,
                        container: CKContainer, database: CKDatabase, stamp: HanlinAppleCloudAccountStamp,
                        authorizedAssets: [String: HanlinAppleResourceInput]) async throws -> HanlinAppleCloudResult {
        let staged = try Self.stageAssets(request.mutations, collection: collection, authorized: authorizedAssets)
        defer { staged.cleanup() }
        let existingIDs = request.mutations.filter { $0.kind != .create }
            .map { HanlinAppleCloudRecordCodec.recordID($0.recordName, collection: collection) }
        // Fetch originals for update/delete identity checks. Unknown native fields
        // stay in the call-owned CKRecord and are never disclosed or overwritten.
        let originals = existingIDs.isEmpty ? [:] :
            try await HanlinAppleCloudNativeOperations.fetch(existingIDs, desiredKeys: nil, database: database)
        try await requireUnchangedAccount(stamp, container: container)
        var saving: [CKRecord] = []
        var deleting: [CKRecord.ID] = []
        var outcomes: [String: HanlinAppleCloudItemResult] = [:]
        for mutation in request.mutations {
            let id = HanlinAppleCloudRecordCodec.recordID(mutation.recordName, collection: collection)
            do {
                let record: CKRecord
                if mutation.kind == .create { record = CKRecord(recordType: collection.recordType, recordID: id) }
                else {
                    guard let original = originals[id] else { throw HanlinAppleCloudError.invalidRequest("cloud_missing_native_receipt") }
                    record = try original.get()
                    try HanlinAppleCloudRecordCodec.validateIdentity(record, collection: collection)
                }
                if mutation.kind == .delete { deleting.append(id); continue }
                if mutation.kind == .update {
                    guard let expected = mutation.expectedChangeTag,
                          HanlinAppleCloudRecordCodec.matchesChangeTag(expected: expected, actual: record.recordChangeTag) else {
                        outcomes[mutation.recordName] = .init(recordName: mutation.recordName, outcome: .failed,
                                                            failure: .init(code: "change_tag_conflict"))
                        continue
                    }
                }
                try HanlinAppleCloudRecordCodec.apply(mutation, to: record, collection: collection,
                                                      assets: staged.urls, scope: request.scope)
                saving.append(record)
            } catch {
                outcomes[mutation.recordName] = .init(recordName: mutation.recordName, outcome: .failed,
                                                     failure: HanlinAppleCloudRecordCodec.failure(error))
            }
        }
        try Task.checkCancellation()
        guard accountRevision.current == stamp.revision else { throw HanlinAppleCloudError.accountChanged }
        var result = HanlinAppleCloudResult(operation: .modify)
        if saving.isEmpty && deleting.isEmpty {
            result.items = request.mutations.compactMap { outcomes[$0.recordName] }
            return result
        }
        let native = try await HanlinAppleCloudNativeOperations.modify(saving: saving, deleting: deleting, database: database)
        // No throwing checks after submission: native receipts survive late cancellation.
        return HanlinAppleCloudMutationReceipts.result(
            mutations: request.mutations, preflight: outcomes, native: native, collection: collection,
            accountChanged: accountRevision.current != stamp.revision, taskCancelled: Task.isCancelled
        )
    }
}
#endif
