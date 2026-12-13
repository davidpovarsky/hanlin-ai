#if canImport(CloudKit)
import Foundation
import CloudKit
import Testing
@testable import HanlinScriptDeviceServices

@Suite("CloudKit explicit host assets and sharing")
struct HanlinAppleCloudHostBoundaryTests {
    @Test
    func nativeAssetExportCopiesBytesAndNeverReplacesDestination() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-export-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("source")
        let output = directory.appendingPathComponent("destination")
        let original = Data([0, 1, 2, 255])
        try original.write(to: input)
        let asset = CKAsset(fileURL: input)
        #expect(try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 4, to: output) == 4)
        #expect(try Data(contentsOf: output) == original)
        try Data([9]).write(to: input)
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 4, to: output)
        }
        #expect(try Data(contentsOf: output) == original)
        let tooSmall = directory.appendingPathComponent("too-small")
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 0, to: tooSmall)
        }
        #expect(!FileManager.default.fileExists(atPath: tooSmall.path))
    }

    @Test
    func nativeSharesStayPrivateAndRejectHiddenFieldsOrMissingHostGrant() throws {
        let collection = try HanlinAppleCloudCollection(
            id: "notes", title: "Approved note", containerKey: "host", recordType: "HanlinFixture",
            zone: .init(name: "HanlinIsolatedChecks"), fields: ["title": .init(.string, writable: true)],
            allowsWrites: true, allowsSharing: true
        )
        let record = CKRecord(recordType: collection.recordType,
                              recordID: HanlinAppleCloudRecordCodec.recordID("a", collection: collection))
        record["title"] = "native" as NSString
        let share = try HanlinAppleCloudService.newPrivateShare(record: record, collection: collection)
        #expect(share.publicPermission == .none)
        #expect(share.recordID.zoneID == record.recordID.zoneID)
        #expect(share[CKShare.SystemFieldKey.title] as? String == "Approved note")
        record["hidden"] = "not approved for sharing" as NSString
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudService.newPrivateShare(record: record, collection: collection)
        }
        #expect(throws: HanlinAppleCloudError.operationNotApproved) {
            try HanlinAppleCloudService.newPrivateShare(record: record, collection: HanlinAppleCloudContractTests.collection())
        }
    }

    @Test
    func cancelledNativeAssetExportDoesNotCreateAnOutput() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-cancel-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("source")
        let output = directory.appendingPathComponent("destination")
        try Data([1, 2, 3]).write(to: input)
        let asset = CKAsset(fileURL: input)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 4, to: output)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: input) == Data([1, 2, 3]))
    }

    @Test
    func catalogRequiresHostConfigurationAndExposesNoRawContainerOrPredicate() throws {
        let entries = HanlinAppleCapabilityCatalog.cloudOperations
        #expect(Set(entries.map(\.operationID)) == Set(HanlinAppleCloudOperation.allCases.map { "cloudkit." + $0.rawValue }))
        for entry in entries {
            #expect(entry.runtimeAvailability == "requiresHostConfiguration" && !entry.mayRequestSystemPermission)
            #expect(entry.exposure["agent"] == "notExposed" && entry.exposure["sdk"] == "requiresHostConfiguration")
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(properties["containerID"] == nil && properties["predicate"] == nil && properties["schema"] == nil)
        }
        #expect(entries.first { $0.operationID == "cloudkit.modify" }?.sideEffect == "write")
    }
}
#endif
