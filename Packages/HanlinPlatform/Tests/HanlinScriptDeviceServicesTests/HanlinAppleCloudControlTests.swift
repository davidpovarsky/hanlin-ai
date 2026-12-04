#if canImport(CloudKit)
import Foundation
import CloudKit
import Testing
@testable import HanlinScriptDeviceServices

@Suite("CloudKit configured zones subscriptions and change pages")
struct HanlinAppleCloudControlTests {
    static func collection(zoneCreation: Bool = true, subscriptionID: String? = "hanlin.notes.changes") throws -> HanlinAppleCloudCollection {
        try .init(id: "notes", title: "Notes", containerKey: "host", recordType: "HanlinFixture",
                  zone: .init(name: "HanlinIsolatedChecks"), fields: [
                    "title": .init(.string, writable: true), "secret": .init(.string, readable: false, writable: true)
                  ], allowsWrites: true, allowsZoneCreation: zoneCreation, subscriptionID: subscriptionID)
    }

    @Test(arguments: [
        #"{"collectionID":"notes","scope":"public"}"#,
        #"{"collectionID":"notes","limit":0}"#,
        #"{"collectionID":"notes","limit":201}"#,
        #"{"collectionID":"notes","changeToken":null}"#,
        #"{"collectionID":"notes","changeToken":"/native/archive"}"#,
        #"{"collectionID":"notes","zone":"another-zone"}"#,
        #"{"collectionID":"notes","containerID":"iCloud.other"}"#
    ])
    func changeRequestsRejectRawAuthorityUnsupportedScopesAndTokenShapes(json: String) {
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HanlinAppleCloudChangesRequest.self, from: Data(json.utf8))
        }
    }

    @Test
    func nativeChangeOperationIsOnePageInExactApprovedZone() throws {
        let collection = try Self.collection()
        let zone = HanlinAppleCloudRecordCodec.zoneID(collection)
        let operation = HanlinAppleCloudNativeOperations.changesOperation(zoneID: zone, token: nil, desiredKeys: ["title"], limit: 17)
        #expect(operation.recordZoneIDs == [zone] && !operation.fetchAllChanges)
        let configuration = try #require(operation.configurationsByRecordZoneID?[zone])
        #expect(configuration.resultsLimit == 17 && configuration.desiredKeys == ["title"])
        #expect(configuration.previousServerChangeToken == nil)
        operation.cancel()
        #expect(operation.isCancelled)
        let shared = try HanlinAppleCloudCollection(
            id: "accepted-share", title: "Accepted", containerKey: "host", recordType: "SharedNote",
            zone: .init(name: "AcceptedZone", ownerName: "HostVerifiedOwner"), fields: ["title": .init(.string)],
            allowedScopes: [.sharedDatabase]
        )
        let sharedID = HanlinAppleCloudRecordCodec.zoneID(shared)
        #expect(sharedID.zoneName == "AcceptedZone" && sharedID.ownerName == "HostVerifiedOwner")
    }

    @Test
    func changePagesFilterOtherCollectionsAndDoNotAdvancePastPartialFailures() throws {
        let collection = try Self.collection()
        let ownID = HanlinAppleCloudRecordCodec.recordID("owned", collection: collection)
        let own = CKRecord(recordType: collection.recordType, recordID: ownID)
        own["title"] = "visible" as NSString
        own["secret"] = "hidden" as NSString
        let otherID = HanlinAppleCloudRecordCodec.recordID("foreign", collection: collection)
        let other = CKRecord(recordType: "OtherCollection", recordID: otherID)
        var raw = HanlinAppleCloudNativeChanges()
        raw.records = [(ownID, .success(own)), (otherID, .success(other))]
        raw.deleted = [
            (HanlinAppleCloudRecordCodec.recordID("deleted-owned", collection: collection), collection.recordType),
            (otherID, "OtherCollection"),
            (.init(recordName: "other-zone", zoneID: .init(zoneName: "foreign", ownerName: CKCurrentUserDefaultName)), collection.recordType)
        ]
        let page = HanlinAppleCloudChangeReceipts.page(raw, collection: collection)
        #expect(page.items.map(\.recordName) == ["owned"] && page.deletedRecordNames == ["deleted-owned"])
        #expect(page.items[0].record?.fields["secret"] == nil)
        raw.records.append((HanlinAppleCloudRecordCodec.recordID("unknown-type", collection: collection), .failure(CKError(.networkFailure))))
        let partial = HanlinAppleCloudChangeReceipts.page(raw, collection: collection)
        #expect(partial.needsReconciliation && partial.changeToken == nil)
        #expect(partial.items.map(\.recordName) == ["owned"])
        #expect(partial.terminalFailure?.code == "network_failure")
    }

    @Test
    func nativeZoneAndSubscriptionFactoriesRequireExplicitHostOwnership() throws {
        let collection = try Self.collection()
        let zone = try HanlinAppleCloudControlPolicy.zone(collection)
        #expect(zone.zoneID == HanlinAppleCloudRecordCodec.zoneID(collection))
        #expect(throws: HanlinAppleCloudError.operationNotApproved) {
            try HanlinAppleCloudControlPolicy.zone(Self.collection(zoneCreation: false))
        }
        let subscription = try HanlinAppleCloudControlPolicy.subscription(collection)
        #expect(subscription.zoneID == zone.zoneID && subscription.recordType == collection.recordType)
        #expect(subscription.subscriptionID == "hanlin.notes.changes")
        #expect(subscription.notificationInfo?.shouldSendContentAvailable == true)
        #expect(subscription.notificationInfo?.alertBody == nil && subscription.notificationInfo?.soundName == nil)
        try HanlinAppleCloudControlPolicy.validateExisting(subscription, collection: collection)
        for id in [nil, "com.apple.coredata.subscription", "CD_Managed"] as [String?] {
            #expect(throws: HanlinAppleCloudError.operationNotApproved) {
                try HanlinAppleCloudControlPolicy.subscription(Self.collection(subscriptionID: id))
            }
        }
        let foreign = CKRecordZoneSubscription(zoneID: .init(zoneName: "foreign", ownerName: CKCurrentUserDefaultName),
                                               subscriptionID: subscription.subscriptionID)
        foreign.recordType = collection.recordType
        #expect(throws: (any Error).self) { try HanlinAppleCloudControlPolicy.validateExisting(foreign, collection: collection) }
        let wrongType = CKRecordZoneSubscription(zoneID: zone.zoneID, subscriptionID: subscription.subscriptionID)
        wrongType.recordType = "OtherCollection"
        #expect(throws: (any Error).self) { try HanlinAppleCloudControlPolicy.validateExisting(wrongType, collection: collection) }
    }

    @Test
    func controlReceiptsDistinguishAcknowledgedWritesAndUnknownCancellation() {
        let success = HanlinAppleCloudNativeControl(receipt: .success(()), failure: CKError(.operationCancelled), cancellationRequested: true)
        let saved = HanlinAppleCloudControlPolicy.receipt(success, operation: "zone", identifier: "owned", deleting: false, accountChanged: false)
        #expect(saved.outcome == .saved && saved.cancellationRequested)
        let deleted = HanlinAppleCloudControlPolicy.receipt(success, operation: "subscription", identifier: "owned", deleting: true, accountChanged: true)
        #expect(deleted.outcome == .deleted && deleted.accountChanged)
        let missing = HanlinAppleCloudNativeControl(receipt: nil, failure: CKError(.operationCancelled), cancellationRequested: true)
        #expect(HanlinAppleCloudControlPolicy.receipt(missing, operation: "zone", identifier: "owned", deleting: false, accountChanged: false).outcome == .unknown)
        let offline = HanlinAppleCloudNativeControl(receipt: .failure(CKError(.networkUnavailable)), failure: nil, cancellationRequested: false)
        #expect(HanlinAppleCloudControlPolicy.receipt(offline, operation: "zone", identifier: "owned", deleting: false, accountChanged: false).outcome == .unknown)
    }

    @Test
    func additionalDescriptorsMatchNativeHostEntrypointsWithoutImplicitExposure() {
        let descriptors = HanlinAppleCapabilityCatalog.cloudHostOperations
        #expect(Set(descriptors.map(\.operationID)) == Set([
            "cloudkit.export_asset", "cloudkit.prepare_share", "cloudkit.changes",
            "cloudkit.ensure_zone", "cloudkit.ensure_subscription", "cloudkit.remove_subscription"
        ]))
        #expect(descriptors.allSatisfy { $0.runtimeAvailability == "requiresHostConfiguration" && $0.exposure["agent"] == "notExposed" })
        #expect(descriptors.first { $0.operationID == "cloudkit.changes" }?.sideEffect == "read")
    }

    @Test
    func unconfiguredAdvancedCallsFailBeforeNativeContainerAccess() async throws {
        let service = try HanlinAppleCloudService(containers: [:], collections: [])
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) {
            try await service.changes(.init(collectionID: "unconfigured"))
        }
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) { try await service.ensureZone(collectionID: "unconfigured") }
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) { try await service.ensureSubscription(collectionID: "unconfigured") }
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) { try await service.removeSubscription(collectionID: "unconfigured") }
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) {
            try await service.prepareShare(collectionID: "unconfigured", recordName: "none")
        }
    }
}
#endif
