#if canImport(CloudKit)
import Foundation
@preconcurrency import CloudKit
#if canImport(UIKit)
import UIKit
#endif

/// The host resolves an output grant before calling exportAsset. This URL is a
/// Swift host result, not an unvalidated model-supplied file path or Drive link.
public struct HanlinAppleCloudAssetExport: Sendable {
    public let collectionID: String
    public let recordName: String
    public let field: String
    public let fileURL: URL
    public let byteCount: Int
}

/// A native share that the host may present with Apple's original sharing UI.
/// No email, invitation, public URL or participant change is sent automatically.
public struct HanlinAppleCloudSharingContext: Sendable {
    public let share: CKShare
    public let container: CKContainer

    #if canImport(UIKit)
    @MainActor public func makeSharingController() -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadOnly, .allowReadWrite]
        return controller
    }
    #endif
}

public struct HanlinAppleCloudSharePreparation: Sendable {
    public let context: HanlinAppleCloudSharingContext?
    public let receipts: [HanlinAppleCloudItemResult]
    public let terminalFailure: HanlinAppleCloudFailure?
    public let cancellationRequested: Bool
    public let accountChanged: Bool
}

extension HanlinAppleCloudService {
    /// Export an approved CKAsset through the original coordinated output helper.
    /// An existing destination is never replaced; a successful final rename is
    /// returned even if task cancellation arrives immediately afterwards.
    public func exportAsset(collectionID: String, scope: HanlinAppleCloudScope = .privateDatabase,
                            recordName: String, field: String, toNewFileURL outputURL: URL) async throws -> HanlinAppleCloudAssetExport {
        try Task.checkCancellation()
        let request = HanlinAppleCloudRequest(operation: .fetch, collectionID: collectionID, scope: scope, recordNames: [recordName])
        let collection = try approvedCollection(request)
        guard let definition = collection.fields[field], definition.kind == .asset, definition.readable else {
            throw HanlinAppleCloudError.invalidRequest("cloud_asset_read_not_approved")
        }
        let (record, _, _) = try await nativeRecord(recordName, collection: collection, scope: scope)
        guard let native = record[field] as? CKAsset else {
            throw HanlinAppleCloudError.invalidRequest("cloud_asset_unavailable")
        }
        let size = try HanlinAppleCloudAssetExportNative.copy(native, maximumBytes: collection.maximumAssetBytes, to: outputURL)
        return .init(collectionID: collectionID, recordName: recordName, field: field, fileURL: outputURL, byteCount: size)
    }

    /// The host's allowsSharing grant covers the native record hierarchy, not a
    /// redacted DTO. Participants and their permissions are managed by the
    /// UICloudSharingController returned from a successful preparation context.
    public func prepareShare(collectionID: String, recordName: String) async throws -> HanlinAppleCloudSharePreparation {
        try Task.checkCancellation()
        let request = HanlinAppleCloudRequest(operation: .fetch, collectionID: collectionID,
                                              scope: .privateDatabase, recordNames: [recordName])
        let collection = try approvedCollection(request)
        guard collection.allowsSharing, collection.allowsWrites, collection.zone != nil, collection.zone?.ownerName == nil else {
            throw HanlinAppleCloudError.operationNotApproved
        }
        let (record, container, stamp) = try await nativeRecord(recordName, collection: collection, scope: .privateDatabase)
        let database = container.privateCloudDatabase
        if let reference = record.share {
            guard reference.recordID.zoneID == HanlinAppleCloudRecordCodec.zoneID(collection) else {
                throw HanlinAppleCloudError.recordTypeNotApproved
            }
            let fetched = try await HanlinAppleCloudNativeOperations.fetch([reference.recordID], desiredKeys: nil, database: database)
            guard let receipt = fetched[reference.recordID], let share = try receipt.get() as? CKShare else {
                throw HanlinAppleCloudError.invalidRequest("cloud_linked_share_unavailable")
            }
            try await requireUnchangedAccount(stamp, container: container)
            return .init(context: .init(share: share, container: container),
                         receipts: [.init(recordName: share.recordID.recordName, outcome: .fetched)],
                         terminalFailure: nil, cancellationRequested: false, accountChanged: false)
        }
        let share = try Self.newPrivateShare(record: record, collection: collection)
        try Task.checkCancellation()
        guard accountRevision.current == stamp.revision else { throw HanlinAppleCloudError.accountChanged }
        let native = try await HanlinAppleCloudNativeOperations.modify(
            saving: [record, share], deleting: [], database: database, atomically: true
        )
        let changed = accountRevision.current != stamp.revision
        var receipts: [HanlinAppleCloudItemResult] = []
        var savedShare: CKShare?
        var rootSaved = false
        for id in [record.recordID, share.recordID] {
            switch native.saved[id] {
            case .success(let saved)?:
                receipts.append(.init(recordName: id.recordName, outcome: .saved))
                if id == record.recordID { rootSaved = true }
                if id == share.recordID { savedShare = saved as? CKShare }
            case .failure(let error)?:
                receipts.append(HanlinAppleCloudMutationReceipts.writeFailure(id.recordName, error: error))
            case nil:
                receipts.append(.init(recordName: id.recordName, outcome: .unknown,
                                      failure: .init(code: "cloud_share_outcome_unknown_reconcile")))
            }
        }
        let context = !changed && rootSaved ? savedShare.map { HanlinAppleCloudSharingContext(share: $0, container: container) } : nil
        return .init(context: context, receipts: receipts, terminalFailure: native.failure.map(HanlinAppleCloudRecordCodec.failure),
                     cancellationRequested: native.cancellationRequested || Task.isCancelled, accountChanged: changed)
    }

    static func newPrivateShare(record: CKRecord, collection: HanlinAppleCloudCollection) throws -> CKShare {
        try HanlinAppleCloudRecordCodec.validateIdentity(record, collection: collection)
        guard collection.allowsSharing, collection.allowsWrites, collection.zone != nil, collection.zone?.ownerName == nil else {
            throw HanlinAppleCloudError.operationNotApproved
        }
        // A hidden field is not silently disclosed by turning a redacted record
        // card into a server-side share of the whole native record.
        guard record.allKeys().allSatisfy({ collection.fields[$0]?.readable == true }) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_share_contains_unapproved_fields")
        }
        let share = CKShare(rootRecord: record)
        share.publicPermission = .none
        share[CKShare.SystemFieldKey.title] = collection.title as NSString
        return share
    }

    func nativeRecord(_ name: String, collection: HanlinAppleCloudCollection, scope: HanlinAppleCloudScope) async throws
        -> (CKRecord, CKContainer, HanlinAppleCloudAccountStamp) {
        try HanlinAppleCloudValidation.recordName(name)
        guard collection.allowedScopes.contains(scope), let container = containers[collection.containerKey] else {
            throw HanlinAppleCloudError.scopeNotApproved
        }
        let stamp = try await accountStamp(container: container)
        try requireAccount(stamp, scope: scope, writing: false)
        let id = HanlinAppleCloudRecordCodec.recordID(name, collection: collection)
        let fetched = try await HanlinAppleCloudNativeOperations.fetch(
            [id], desiredKeys: nil, database: container.database(with: Self.nativeScope(scope))
        )
        try await requireUnchangedAccount(stamp, container: container)
        guard let receipt = fetched[id] else { throw HanlinAppleCloudError.invalidRequest("cloud_missing_native_receipt") }
        let record = try receipt.get()
        try HanlinAppleCloudRecordCodec.validateIdentity(record, collection: collection)
        return (record, container, stamp)
    }
}

enum HanlinAppleCloudAssetExportNative {
    static func copy(_ asset: CKAsset, maximumBytes: Int, to outputURL: URL) throws -> Int {
        try Task.checkCancellation()
        guard let url = asset.fileURL else { throw HanlinAppleCloudError.invalidRequest("cloud_asset_unavailable") }
        let input: HanlinAppleResourceSnapshot
        do {
            input = try HanlinAppleResourceAccess.fileSnapshot(.fileURL(url),
                maximumByteCount: maximumBytes,
                checkCancellation: { try Task.checkCancellation() })
        } catch HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded") {
            throw HanlinAppleCloudError.invalidRequest("cloud_asset_size")
        }
        defer { input.cleanup() }
        guard case .fileURL(let readable) = input.input,
              let size = try readable.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= maximumBytes else { throw HanlinAppleCloudError.invalidRequest("cloud_asset_size") }
        let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
        defer { output.cleanup() }
        let staged = output.fileURL(extension: nil)
        try FileManager.default.copyItem(at: readable, to: staged)
        try output.commit(staged, checkCancellation: { try Task.checkCancellation() })
        return size
    }
}
#endif
