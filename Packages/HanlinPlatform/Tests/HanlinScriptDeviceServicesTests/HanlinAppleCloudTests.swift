import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(CloudKit)
import CloudKit
#endif

@Suite("CloudKit approved logical collection contracts")
struct HanlinAppleCloudContractTests {
    static func collection(scopes: Set<HanlinAppleCloudScope> = [.privateDatabase],
                           writable: Bool = true, zone: HanlinAppleCloudZone? = .init(name: "HanlinIsolatedChecks")) throws -> HanlinAppleCloudCollection {
        try .init(id: "notes", title: "Notes", containerKey: "host", recordType: "HanlinFixture", zone: zone,
                  fields: [
                    "title": .init(.string, writable: true, requiredOnCreate: true, comparisons: [.equal, .beginsWith], sortable: true),
                    "count": .init(.integer, writable: true, comparisons: [.greaterThan, .equal], sortable: true),
                    "ratio": .init(.number, writable: true),
                    "flag": .init(.boolean, writable: true),
                    "due": .init(.date, writable: true),
                    "bytes": .init(.bytes, writable: true),
                    "tags": .init(.strings, writable: true, comparisons: [.contains]),
                    "parent": .init(.reference, writable: true, comparisons: [.equal]),
                    "secret": .init(.string, readable: false, writable: true),
                    "file": .init(.asset, writable: true)
                  ], allowedScopes: scopes, allowsWrites: writable)
    }

    @Test(arguments: [
        #"{"operation":"query","collectionID":"notes","containerID":"iCloud.other"}"#,
        #"{"operation":"query","collectionID":"notes","predicate":"TRUEPREDICATE"}"#,
        #"{"operation":"query","collectionID":"notes","scope":null}"#,
        #"{"operation":"query","collectionID":null}"#,
        #"{"operation":"query","collectionID":"notes","filters":[{"field":"title","comparison":"equal","value":{"kind":"string","value":"x","extra":true}}]}"#,
        #"{"operation":"query","collectionID":"notes","filters":[{"field":"title","comparison":"equal","value":{"kind":"string","value":null}}]}"#,
        #"{"operation":"query","collectionID":"notes","sort":[{"field":"title","ascending":null}]}"#,
        #"{"operation":"fetch","collectionID":"notes","recordNames":[]}"#,
        #"{"operation":"fetch","collectionID":"notes","recordNames":["a","a"]}"#,
        #"{"operation":"collections","scope":"public"}"#,
        #"{"operation":"status","collectionID":"notes","mutations":[]}"#,
        #"{"operation":"query","collectionID":"notes","limit":0}"#,
        #"{"operation":"query","collectionID":"notes","cursor":"opaque","filters":[{"field":"title","comparison":"equal","value":{"kind":"string","value":"x"}}]}"#,
        #"{"operation":"modify","collectionID":"notes","mutations":[{"kind":"update","recordName":"a","fields":{"title":{"kind":"string","value":"x"}}}]}"#,
        #"{"operation":"modify","collectionID":"notes","mutations":[{"kind":"delete","recordName":"a","expectedChangeTag":"racy"}]}"#,
        #"{"operation":"modify","collectionID":"notes","mutations":[{"kind":"create","recordName":"a","assets":{"file":"/raw/file/path"}}]}"#
    ])
    func strictWireRejectsUntrustedAuthorityAndAmbiguity(json: String) throws {
        // Asset handles are also validated against the host schema.
        #expect(throws: (any Error).self) {
            let request = try HanlinAppleCloudRequest.decode(json)
            if request.operation != .collections { try Self.collection().validate(request) }
        }
    }

    @Test
    func privateDefaultAndExplicitPublicScopeRemainDistinct() throws {
        let request = try HanlinAppleCloudRequest.decode(#"{"operation":"query","collectionID":"notes"}"#)
        #expect(request.scope == .privateDatabase)
        let collection = try Self.collection(scopes: [.publicDatabase], zone: nil)
        #expect(throws: HanlinAppleCloudError.scopeNotApproved) { try collection.validate(request) }
        try collection.validate(.init(operation: .query, collectionID: "notes", scope: .publicDatabase))
        #expect(throws: HanlinAppleCloudError.scopeNotApproved) {
            try Self.collection().validate(.init(operation: .query, collectionID: "notes", scope: .sharedDatabase))
        }
    }

    @Test
    func hostSchemaAndPermissionsCannotBeExpandedByArguments() throws {
        let collection = try Self.collection(writable: false)
        #expect(throws: HanlinAppleCloudError.operationNotApproved) {
            try collection.validate(.init(operation: .modify, collectionID: "notes",
                                          mutations: [.init(kind: .create, recordName: "a", fields: ["title": .string("x")])]))
        }
        for filter in [
            HanlinAppleCloudFilter(field: "title.length", comparison: .equal, value: .integer(1)),
            .init(field: "secret", comparison: .equal, value: .string("hidden")),
            .init(field: "count", comparison: .greaterThan, value: .string("1")),
            .init(field: "title", comparison: .lessThan, value: .string("z"))
        ] {
            #expect(throws: (any Error).self) {
                try collection.validate(.init(operation: .query, collectionID: "notes", filters: [filter]))
            }
        }
        #expect(throws: (any Error).self) {
            try collection.validate(.init(operation: .query, collectionID: "notes", sort: [.init(field: "secret")]))
        }
    }

    @Test
    func nativeManagedSchemaAndUnownedZonesAreNotAccepted() throws {
        let fields: [String: HanlinAppleCloudField] = ["title": .init(.string)]
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudCollection(id: "notes", title: "", containerKey: "host", recordType: "CD_ChatRecords", fields: fields)
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudCollection(id: "notes", title: "", containerKey: "host", recordType: "Notes",
                                           zone: .init(name: "com.apple.coredata.cloudkit.zone"), fields: fields)
        }
        #expect(throws: (any Error).self) { try Self.collection(scopes: [.sharedDatabase]) }
        #expect(throws: (any Error).self) { try Self.collection(scopes: [.publicDatabase]) }
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudCollection(id: "notes", title: "", containerKey: "host", recordType: "Notes",
                                           fields: fields, allowsWrites: true, allowsSharing: true)
        }
    }

    @Test
    func directSwiftValidationMatchesWireAndRetainsImmutableConfiguration() throws {
        for value in [HanlinAppleCloudValue.number(.nan), .number(.infinity),
                      .date(Date(timeIntervalSince1970: .infinity)), .bytes(Data(count: 65_537)),
                      .reference("\n"), .strings(Array(repeating: "a", count: 257))] {
            #expect(throws: (any Error).self) { try value.validate() }
        }
        let collection = try Self.collection()
        #expect(throws: (any Error).self) {
            try collection.validate(.init(operation: .modify, collectionID: "notes", mutations: [
                .init(kind: .create, recordName: "a", fields: ["secret": .string("x")])
            ]))
        }
        #expect(throws: (any Error).self) {
            try collection.validate(.init(operation: .modify, collectionID: "notes", mutations: [
                .init(kind: .update, recordName: "a", expectedChangeTag: "tag",
                      fields: ["title": .string("x")], clearFields: ["title"])
            ]))
        }
        var fields: [String: HanlinAppleCloudField] = ["title": .init(.string)]
        let sealed = try HanlinAppleCloudCollection(id: "notes", title: "", containerKey: "host", recordType: "Notes", fields: fields)
        fields["secret"] = .init(.string, writable: true)
        #expect(sealed.fields["secret"] == nil)
    }

    @Test
    func typedValuesRoundTripDatesAndInt64WithoutPrecisionLoss() throws {
        let request = HanlinAppleCloudRequest(operation: .modify, collectionID: "notes", mutations: [
            .init(kind: .create, recordName: "a", fields: [
                "title": .string("שלום"), "count": .integer(.max), "due": .date(Date(timeIntervalSince1970: 1_800_000_000)),
                "tags": .strings(["one", "two"]), "bytes": .bytes(Data([1, 2, 3]))
            ])
        ])
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let json = String(decoding: try encoder.encode(request), as: UTF8.self)
        let decoded = try HanlinAppleCloudRequest.decode(json)
        #expect(decoded.mutations[0].fields == request.mutations[0].fields)
    }
}

#if canImport(CloudKit)
@Suite("Original CloudKit values and native receipt semantics")
struct HanlinAppleCloudNativeTests {
    @Test
    func nativeRecordRoundTripKeepsApprovedValuesAndRelationships() throws {
        let collection = try HanlinAppleCloudContractTests.collection()
        let record = CKRecord(recordType: collection.recordType,
                              recordID: HanlinAppleCloudRecordCodec.recordID("a", collection: collection))
        let values: [String: HanlinAppleCloudValue] = [
            "title": .string("native"), "count": .integer(.max), "ratio": .number(0.25), "flag": .boolean(true),
            "due": .date(Date(timeIntervalSince1970: 1_800_000_000)), "bytes": .bytes(Data([1, 2])),
            "tags": .strings(["a", "b"]), "parent": .reference("parent"), "secret": .string("hidden")
        ]
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "a", fields: values)
        try HanlinAppleCloudRecordCodec.apply(mutation, to: record, collection: collection, assets: [:])
        record["unapprovedNativeField"] = "not disclosed" as NSString
        let snapshot = try HanlinAppleCloudRecordCodec.snapshot(record, collection: collection)
        #expect(snapshot.fields == values.filter { $0.key != "secret" })
        #expect(snapshot.fields["unapprovedNativeField"] == nil && snapshot.fields["secret"] == nil)
        let reference = try #require(record["parent"] as? CKRecord.Reference)
        #expect(reference.recordID.zoneID == record.recordID.zoneID && reference.action == .none)
    }

    @Test
    func realNativePredicatesUseLiteralArgumentsAndApprovedSorts() throws {
        let collection = try HanlinAppleCloudContractTests.collection()
        let request = HanlinAppleCloudRequest(operation: .query, collectionID: "notes", filters: [
            .init(field: "title", comparison: .beginsWith, value: .string("real")),
            .init(field: "count", comparison: .greaterThan, value: .integer(2)),
            .init(field: "tags", comparison: .contains, value: .string("approved"))
        ], sort: [.init(field: "count", ascending: false)])
        let query = try HanlinAppleCloudRecordCodec.query(request, collection: collection)
        // CKQuery securely copies its predicate with local evaluation disabled.
        // Evaluate the original trusted construction independently, and inspect
        // the native query's metadata without enabling a decoded predicate.
        let original = try HanlinAppleCloudRecordCodec.predicate(request.filters, collection: collection)
        #expect(original.evaluate(with: ["title": "real text", "count": 3, "tags": ["approved"]] as [String: Any]))
        #expect(!original.evaluate(with: ["title": "real text", "count": 1, "tags": ["approved"]] as [String: Any]))
        #expect(query.recordType == collection.recordType)
        #expect(query.predicate.predicateFormat == original.predicateFormat)
        #expect(query.sortDescriptors?.first?.key == "count" && query.sortDescriptors?.first?.ascending == false)
        let injected = "' OR TRUEPREDICATE OR title == '"
        let predicate = try HanlinAppleCloudRecordCodec.predicate([
            .init(field: "title", comparison: .equal, value: .string(injected))
        ], collection: collection)
        #expect(predicate.evaluate(with: ["title": injected]))
        #expect(!predicate.evaluate(with: ["title": "unrelated"]))
        let publicCollection = try HanlinAppleCloudContractTests.collection(scopes: [.publicDatabase], zone: nil)
        _ = try HanlinAppleCloudRecordCodec.query(.init(operation: .query, collectionID: "notes", scope: .publicDatabase),
                                                collection: publicCollection)
    }

    @Test
    func wrongNativeTypesAndForeignRecordIdentitiesFailClosed() throws {
        let collection = try HanlinAppleCloudContractTests.collection()
        let record = CKRecord(recordType: collection.recordType,
                              recordID: HanlinAppleCloudRecordCodec.recordID("a", collection: collection))
        record["count"] = NSNumber(value: 1.5)
        #expect(throws: (any Error).self) { try HanlinAppleCloudRecordCodec.snapshot(record, collection: collection) }
        let foreign = CKRecord(recordType: "OtherType", recordID: record.recordID)
        #expect(throws: HanlinAppleCloudError.recordTypeNotApproved) {
            try HanlinAppleCloudRecordCodec.snapshot(foreign, collection: collection)
        }
        record["count"] = nil
        record["parent"] = CKRecord.Reference(recordID: .init(recordName: "other", zoneID: .init(zoneName: "foreign", ownerName: CKCurrentUserDefaultName)), action: .none)
        #expect(throws: (any Error).self) { try HanlinAppleCloudRecordCodec.snapshot(record, collection: collection) }
    }

    @Test
    func nativeAssetMetadataDoesNotExposeFilePathsAndPatchesPreserveUnknownFields() throws {
        let collection = try HanlinAppleCloudContractTests.collection()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-asset-" + UUID().uuidString)
        try Data([1, 2, 3]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let record = CKRecord(recordType: collection.recordType,
                              recordID: HanlinAppleCloudRecordCodec.recordID("a", collection: collection))
        record["unapproved"] = "preserved" as NSString
        try HanlinAppleCloudRecordCodec.apply(
            .init(kind: .create, recordName: "a", fields: ["title": .string("x")], assets: ["file": "host-token"]),
            to: record, collection: collection, assets: ["host-token": url]
        )
        let snapshot = try HanlinAppleCloudRecordCodec.snapshot(record, collection: collection)
        #expect(snapshot.assets["file"]?.byteCount == 3 && snapshot.assets["file"]?.available == true)
        #expect(record["unapproved"] as? String == "preserved")
        let wire = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        #expect(!wire.contains(url.path) && !wire.contains("host-token"))
        try HanlinAppleCloudRecordCodec.apply(
            .init(kind: .update, recordName: "a", expectedChangeTag: "host-observed", clearFields: ["file"]),
            to: record, collection: collection, assets: [:]
        )
        #expect(record["file"] == nil && record["unapproved"] as? String == "preserved")
    }

    @Test
    func cursorContextRejectsAccountScopeCollectionAndExpiryChanges() throws {
        let account = HanlinAppleCloudAccountStamp(status: CKAccountStatus.available.rawValue, userRecordName: "account-a", revision: 4)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let context = HanlinAppleCloudCursorContext(collectionID: "notes", scope: .privateDatabase, account: account, expiresAt: now.addingTimeInterval(60))
        try context.validate(collectionID: "notes", scope: .privateDatabase, account: account, now: now)
        #expect(throws: HanlinAppleCloudError.cursorScopeMismatch) {
            try context.validate(collectionID: "other", scope: .privateDatabase, account: account, now: now)
        }
        #expect(throws: HanlinAppleCloudError.cursorScopeMismatch) {
            try context.validate(collectionID: "notes", scope: .publicDatabase, account: account, now: now)
        }
        #expect(throws: HanlinAppleCloudError.accountChanged) {
            try context.validate(collectionID: "notes", scope: .privateDatabase,
                                 account: .init(status: account.status, userRecordName: "account-b", revision: 4), now: now)
        }
        #expect(throws: HanlinAppleCloudError.cursorExpiredOrUnknown) {
            try context.validate(collectionID: "notes", scope: .privateDatabase, account: account, now: now.addingTimeInterval(60))
        }
        let center = NotificationCenter()
        let revision = HanlinAppleCloudAccountRevision(center: center)
        #expect(revision.current == 0)
        center.post(name: .CKAccountChanged, object: nil)
        #expect(revision.current == 1)
    }

    @Test
    func partialNativeReceiptsKeepCommittedWritesAfterCancellation() throws {
        let collection = try HanlinAppleCloudContractTests.collection()
        let record = CKRecord(recordType: collection.recordType,
                              recordID: HanlinAppleCloudRecordCodec.recordID("saved", collection: collection))
        record["title"] = "committed" as NSString
        let deleted = HanlinAppleCloudRecordCodec.recordID("deleted", collection: collection)
        let conflict = HanlinAppleCloudRecordCodec.recordID("conflict", collection: collection)
        let mutations: [HanlinAppleCloudMutation] = [
            .init(kind: .create, recordName: "saved"),
            .init(kind: .delete, recordName: "deleted"),
            .init(kind: .update, recordName: "conflict", expectedChangeTag: "old"),
            .init(kind: .create, recordName: "unknown")
        ]
        let native = HanlinAppleCloudNativeModifyResult(
            saved: [record.recordID: .success(record), conflict: .failure(CKError(.serverRecordChanged))],
            deleted: [deleted: .success(())], failure: CKError(.operationCancelled), cancellationRequested: true
        )
        let result = HanlinAppleCloudMutationReceipts.result(mutations: mutations, preflight: [:], native: native,
                                                            collection: collection, accountChanged: false, taskCancelled: true)
        #expect(result.items.map(\.outcome) == [.saved, .deleted, .failed, .unknown])
        #expect(result.items[0].record?.fields["title"] == .string("committed"))
        #expect(result.cancellationRequested && result.terminalFailure?.code == "cancelled")
        let changed = HanlinAppleCloudMutationReceipts.result(mutations: mutations, preflight: [:], native: native,
                                                             collection: collection, accountChanged: true, taskCancelled: false)
        #expect(changed.items[0].outcome == .saved && changed.items[0].record == nil && changed.accountChanged)
        #expect(HanlinAppleCloudMutationReceipts.writeFailure("x", error: CKError(.networkFailure)).outcome == .unknown)
        #expect(HanlinAppleCloudMutationReceipts.writeFailure("x", error: CKError(.networkUnavailable)).outcome == .unknown)
        #expect(!HanlinAppleCloudRecordCodec.matchesChangeTag(expected: "expected", actual: nil))
        #expect(!HanlinAppleCloudRecordCodec.matchesChangeTag(expected: "expected", actual: "new"))
        #expect(HanlinAppleCloudRecordCodec.matchesChangeTag(expected: "expected", actual: "expected"))
    }

    @Test
    func rateLimitMetadataPermitsReadRetryWithoutImplyingWriteRetry() {
        let failure = HanlinAppleCloudRecordCodec.failure(CKError(.requestRateLimited, userInfo: [CKErrorRetryAfterKey: 7]))
        #expect(failure.code == "rate_limited" && failure.retryAfterSeconds == 7 && failure.mayRetryRead)
        let conflict = HanlinAppleCloudRecordCodec.failure(CKError(.serverRecordChanged))
        #expect(conflict.code == "change_tag_conflict" && !conflict.mayRetryRead)
    }

    @Test
    func unconfiguredAndCancelledServicesNeverAcquireDefaultContainer() async throws {
        let service = try HanlinAppleCloudService(containers: [:], collections: [])
        let result = try await service.execute(.init(operation: .collections))
        #expect(result.collections.isEmpty && result.synchronizationOwner == "host")
        await #expect(throws: HanlinAppleCloudError.collectionNotApproved) {
            try await service.execute(.init(operation: .query, collectionID: "not-approved"))
        }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .collections))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
#endif
