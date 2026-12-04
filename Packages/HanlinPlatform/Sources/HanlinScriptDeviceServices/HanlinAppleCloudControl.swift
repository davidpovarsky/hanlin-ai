import Foundation

public struct HanlinAppleCloudControlReceipt: Codable, Sendable {
    public enum Outcome: String, Codable, Sendable { case observedPresent, observedAbsent, saved, deleted, failed, unknown }
    public let operationID: String
    public let identifier: String
    public let outcome: Outcome
    public let failure: HanlinAppleCloudFailure?
    public let cancellationRequested: Bool
    public let accountChanged: Bool
}

#if canImport(CloudKit)
@preconcurrency import CloudKit

struct HanlinAppleCloudNativeControl: Sendable {
    let receipt: Result<Void, any Error>?
    let failure: (any Error)?
    let cancellationRequested: Bool
}

enum HanlinAppleCloudControlPolicy {
    static func zone(_ collection: HanlinAppleCloudCollection) throws -> CKRecordZone {
        guard collection.allowsZoneCreation, collection.allowsWrites,
              collection.allowedScopes.contains(.privateDatabase),
              collection.zone != nil, collection.zone?.ownerName == nil else {
            throw HanlinAppleCloudError.operationNotApproved
        }
        return CKRecordZone(zoneID: HanlinAppleCloudRecordCodec.zoneID(collection))
    }

    static func subscription(_ collection: HanlinAppleCloudCollection) throws -> CKRecordZoneSubscription {
        guard collection.allowedScopes.contains(.privateDatabase), collection.zone != nil,
              collection.zone?.ownerName == nil, let identifier = collection.subscriptionID,
              !identifier.hasPrefix("com.apple."), !identifier.hasPrefix("CD_") else {
            throw HanlinAppleCloudError.operationNotApproved
        }
        let subscription = CKRecordZoneSubscription(zoneID: HanlinAppleCloudRecordCodec.zoneID(collection),
                                                    subscriptionID: identifier)
        subscription.recordType = collection.recordType
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        return subscription
    }

    static func validateExisting(_ subscription: CKSubscription, collection: HanlinAppleCloudCollection) throws {
        let expected = try self.subscription(collection)
        guard let zone = subscription as? CKRecordZoneSubscription,
              zone.subscriptionID == expected.subscriptionID, zone.zoneID == expected.zoneID,
              zone.recordType == expected.recordType else {
            throw HanlinAppleCloudError.invalidRequest("cloud_subscription_owner_or_scope_collision")
        }
    }

    static func receipt(_ native: HanlinAppleCloudNativeControl, operation: String, identifier: String,
                        deleting: Bool, accountChanged: Bool) -> HanlinAppleCloudControlReceipt {
        let outcome: HanlinAppleCloudControlReceipt.Outcome
        var failure = native.failure.map(HanlinAppleCloudRecordCodec.failure)
        switch native.receipt {
        case .success?: outcome = deleting ? .deleted : .saved
        case .failure(let error)?:
            let failed = HanlinAppleCloudMutationReceipts.writeFailure(identifier, error: error)
            outcome = failed.outcome == .unknown ? .unknown : .failed
            failure = failed.failure
        case nil:
            outcome = .unknown
            failure = failure ?? .init(code: "cloud_control_outcome_unknown_reconcile")
        }
        return .init(operationID: operation, identifier: identifier, outcome: outcome, failure: failure,
                     cancellationRequested: native.cancellationRequested || Task.isCancelled, accountChanged: accountChanged)
    }
}

extension HanlinAppleCloudNativeOperations {
    static func saveZone(_ zone: CKRecordZone, database: CKDatabase) async throws -> HanlinAppleCloudNativeControl {
        let operation = CKModifyRecordZonesOperation(recordZonesToSave: [zone], recordZoneIDsToDelete: nil)
        let receipt = HanlinAppleCloudLocked<Result<Void, any Error>?>(nil)
        return try await run(operation, database: database) { continuation in
            operation.perRecordZoneSaveBlock = { id, value in
                receipt.withValue {
                    $0 = id == zone.zoneID ? value.map { _ in () } : .failure(HanlinAppleCloudError.cursorScopeMismatch)
                }
            }
            operation.modifyRecordZonesResultBlock = { result in
                let error: (any Error)?
                switch result { case .success: error = nil; case .failure(let value): error = value }
                continuation.resume(returning: .init(receipt: receipt.withValue { $0 }, failure: error,
                                                     cancellationRequested: operation.isCancelled))
            }
        }
    }

    static func subscription(_ subscription: CKRecordZoneSubscription, deleting: Bool,
                             database: CKDatabase) async throws -> HanlinAppleCloudNativeControl {
        let operation = CKModifySubscriptionsOperation(
            subscriptionsToSave: deleting ? nil : [subscription],
            subscriptionIDsToDelete: deleting ? [subscription.subscriptionID] : nil
        )
        let receipt = HanlinAppleCloudLocked<Result<Void, any Error>?>(nil)
        return try await run(operation, database: database) { continuation in
            operation.perSubscriptionSaveBlock = { id, value in
                receipt.withValue {
                    $0 = id == subscription.subscriptionID ? value.map { _ in () } : .failure(HanlinAppleCloudError.cursorScopeMismatch)
                }
            }
            operation.perSubscriptionDeleteBlock = { id, value in
                receipt.withValue {
                    $0 = id == subscription.subscriptionID ? value : .failure(HanlinAppleCloudError.cursorScopeMismatch)
                }
            }
            operation.modifySubscriptionsResultBlock = { result in
                let error: (any Error)?
                switch result { case .success: error = nil; case .failure(let value): error = value }
                continuation.resume(returning: .init(receipt: receipt.withValue { $0 }, failure: error,
                                                     cancellationRequested: operation.isCancelled))
            }
        }
    }
}

extension HanlinAppleCloudService {
    /// Only the fixed, host-owned private custom zone can be created, and only
    /// with a separate explicit configuration grant. No zone is created by CRUD.
    public func ensureZone(collectionID: String) async throws -> HanlinAppleCloudControlReceipt {
        try Task.checkCancellation()
        let collection = try approvedCollection(.init(operation: .query, collectionID: collectionID))
        let zone = try HanlinAppleCloudControlPolicy.zone(collection)
        guard let container = containers[collection.containerKey] else { throw HanlinAppleCloudError.collectionNotApproved }
        let account = try await accountStamp(container: container)
        try requireAccount(account, scope: .privateDatabase, writing: true)
        let database = container.privateCloudDatabase
        do {
            let existing = try await database.recordZone(for: zone.zoneID)
            try await requireUnchangedAccount(account, container: container)
            guard existing.zoneID == zone.zoneID else { throw HanlinAppleCloudError.cursorScopeMismatch }
            return .init(operationID: "cloudkit.ensure_zone", identifier: zone.zoneID.zoneName,
                         outcome: .observedPresent, failure: nil, cancellationRequested: false, accountChanged: false)
        } catch let error as CKError where [.unknownItem, .zoneNotFound].contains(error.code) {
            // This explicit operation alone may create the missing configured zone.
        }
        try await requireUnchangedAccount(account, container: container)
        let native = try await HanlinAppleCloudNativeOperations.saveZone(zone, database: database)
        return HanlinAppleCloudControlPolicy.receipt(native, operation: "cloudkit.ensure_zone", identifier: zone.zoneID.zoneName,
                                                     deleting: false, accountChanged: accountRevision.current != account.revision)
    }

    /// Installs a private, record-type-scoped silent zone subscription using a
    /// fixed host-owned identifier. Existing subscriptions are observed intact.
    public func ensureSubscription(collectionID: String) async throws -> HanlinAppleCloudControlReceipt {
        try await setSubscription(collectionID: collectionID, deleting: false)
    }

    /// Removes only the exact configured subscription after checking its native
    /// type, zone, record type and identifier; no unrelated subscription is touched.
    public func removeSubscription(collectionID: String) async throws -> HanlinAppleCloudControlReceipt {
        try await setSubscription(collectionID: collectionID, deleting: true)
    }

    private func setSubscription(collectionID: String, deleting: Bool) async throws -> HanlinAppleCloudControlReceipt {
        try Task.checkCancellation()
        let collection = try approvedCollection(.init(operation: .query, collectionID: collectionID))
        let subscription = try HanlinAppleCloudControlPolicy.subscription(collection)
        guard let container = containers[collection.containerKey] else { throw HanlinAppleCloudError.collectionNotApproved }
        let account = try await accountStamp(container: container)
        try requireAccount(account, scope: .privateDatabase, writing: true)
        let database = container.privateCloudDatabase
        let operation = deleting ? "cloudkit.remove_subscription" : "cloudkit.ensure_subscription"
        do {
            let existing = try await database.subscription(for: subscription.subscriptionID)
            try await requireUnchangedAccount(account, container: container)
            try HanlinAppleCloudControlPolicy.validateExisting(existing, collection: collection)
            if !deleting {
                return .init(operationID: operation, identifier: subscription.subscriptionID, outcome: .observedPresent,
                             failure: nil, cancellationRequested: false, accountChanged: false)
            }
        } catch let error as CKError where error.code == .unknownItem {
            if deleting {
                try await requireUnchangedAccount(account, container: container)
                return .init(operationID: operation, identifier: subscription.subscriptionID, outcome: .observedAbsent,
                             failure: nil, cancellationRequested: false, accountChanged: false)
            }
        }
        try await requireUnchangedAccount(account, container: container)
        let native = try await HanlinAppleCloudNativeOperations.subscription(subscription, deleting: deleting, database: database)
        return HanlinAppleCloudControlPolicy.receipt(native, operation: operation, identifier: subscription.subscriptionID,
                                                     deleting: deleting, accountChanged: accountRevision.current != account.revision)
    }
}
#endif
