#if canImport(Darwin) && canImport(TabularData) && canImport(CloudKit)
import Foundation
import CryptoKit
import TabularData
import CloudKit
import Testing
@testable import HanlinScriptDeviceServices

/// Exercises the three original APPLE285-R1 callers with real local resources.
/// The qualified runner gives this process its own TMPDIR; no Cloud account,
/// record submission, shared user directory, or existing test cohort is used.
@Suite("APPLE285-R1 bounded Tabular and Cloud snapshots", .serialized)
struct HanlinAppleBoundedSnapshotRegressionTests {
    @Test
    func tabularExactLimitFileIsParsedByOriginalDataFrame() throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let maximum = HanlinTabularLimits.maximumInputBytes
        let header = (0..<8).map { "c\($0)" }.joined(separator: ",") + "\n"
        let payloadBytes = maximum - header.utf8.count - 8
        let width = payloadBytes / 8
        #expect(payloadBytes % 8 == 0 && width < HanlinTabularLimits.maximumScalarBytes)
        let row = Array(repeating: String(repeating: "x", count: width), count: 8).joined(separator: ",") + "\n"
        let data = Data((header + row).utf8)
        #expect(data.count == maximum)
        let url = root.appendingPathComponent("exact.csv")
        try data.write(to: url)
        let sourceHash = Self.hash(data)
        let frame = try HanlinAppleTabularService.frame(.init(), external: .fileURL(url))
        #expect(frame.shape.rows == 1 && frame.shape.columns == 8)
        #expect(frame["c0", String.self][0]?.utf8.count == width)
        #expect(try Self.hash(Data(contentsOf: url)) == sourceHash)
        #expect(try Self.snapshots() == before)
        try Self.receipt("tabular_exact_file", bytes: data.count, sourceHash: sourceHash,
                         extra: ["rows": frame.shape.rows, "columns": frame.shape.columns])
    }

    @Test(arguments: [false, true])
    func tabularOverflowRetainsFamilyErrorWithoutSnapshot(file: Bool) throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let data = Data(repeating: 0x78, count: HanlinTabularLimits.maximumInputBytes + 1)
        let url = root.appendingPathComponent("overflow.csv")
        try data.write(to: url)
        let input: HanlinAppleResourceInput = file ? .fileURL(url) : .data(data)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("tabular_input_byte_limit")) {
            _ = try HanlinAppleTabularService.frame(.init(), external: input)
        }
        #expect(try Data(contentsOf: url) == data)
        #expect(try Self.snapshots() == before)
        try Self.receipt(file ? "tabular_overflow_file" : "tabular_overflow_data", bytes: data.count,
                         sourceHash: Self.hash(data), extra: ["error": "tabular_input_byte_limit"])
    }

    @Test(arguments: [false, true])
    func tabularCancellationRemainsCancellation(file: Bool) async throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let data = Data("column\nvalue\n".utf8)
        let url = root.appendingPathComponent("cancel.csv")
        try data.write(to: url)
        let input: HanlinAppleResourceInput = file ? .fileURL(url) : .data(data)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try HanlinAppleTabularService.frame(.init(), external: input)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: url) == data)
        #expect(try Self.snapshots() == before)
    }

    @Test
    func tabularNonFileAuthorityErrorIsNotRelabeledAsSize() throws {
        let before = try Self.snapshots()
        let url = try #require(URL(string: "https://example.invalid/never-fetched.csv"))
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_authorized_file_url")) {
            _ = try HanlinAppleTabularService.frame(.init(), external: .fileURL(url))
        }
        #expect(try Self.snapshots() == before)
    }

    @Test(arguments: [false, true])
    func cloudStageExactLimitUsesOriginalCallOwnedSnapshot(file: Bool) throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let data = Data([0, 1, 2, 3, 4, 5, 6, 7])
        let url = root.appendingPathComponent("exact.asset")
        try data.write(to: url)
        let collection = try Self.collection(maximum: data.count)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture", assets: ["file": "asset"])
        let input: HanlinAppleResourceInput = file ? .fileURL(url) : .data(data)
        let staged = try HanlinAppleCloudService.stageAssets([mutation], collection: collection, authorized: ["asset": input])
        defer { staged.cleanup() }
        let readable = try #require(staged.urls["asset"])
        #expect(staged.snapshots.count == 1 && readable != url)
        #expect(try Data(contentsOf: readable) == data)
        #expect(try Self.snapshots().subtracting(before) == Set([readable.lastPathComponent]))
        staged.cleanup()
        #expect(!FileManager.default.fileExists(atPath: readable.path))
        #expect(try Self.snapshots() == before)
        #expect(try Data(contentsOf: url) == data)
        try Self.receipt(file ? "cloud_stage_exact_file" : "cloud_stage_exact_data", bytes: data.count,
                         sourceHash: Self.hash(data), extra: ["snapshotRemoved": true])
    }

    @Test(arguments: [false, true])
    func cloudStageOverflowRetainsFamilyErrorWithoutSnapshot(file: Bool) throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let data = Data(repeating: 0x42, count: 9)
        let url = root.appendingPathComponent("overflow.asset")
        try data.write(to: url)
        let collection = try Self.collection(maximum: 8)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture", assets: ["file": "asset"])
        let input: HanlinAppleResourceInput = file ? .fileURL(url) : .data(data)
        #expect(throws: HanlinAppleCloudError.invalidRequest("cloud_asset_size")) {
            _ = try HanlinAppleCloudService.stageAssets([mutation], collection: collection, authorized: ["asset": input])
        }
        #expect(try Data(contentsOf: url) == data)
        #expect(try Self.snapshots() == before)
        try Self.receipt(file ? "cloud_stage_overflow_file" : "cloud_stage_overflow_data", bytes: data.count,
                         sourceHash: Self.hash(data), extra: ["error": "cloud_asset_size"])
    }

    @Test
    func cloudStageMixedFailureLeavesNoCompletedOrPartialSnapshots() throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let valid = root.appendingPathComponent("valid.asset")
        let overflow = root.appendingPathComponent("overflow.asset")
        let validBytes = Data(repeating: 0x41, count: 8)
        let overflowBytes = Data(repeating: 0x42, count: 9)
        try validBytes.write(to: valid); try overflowBytes.write(to: overflow)
        let collection = try Self.collection(maximum: 8)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture",
                                               assets: ["file": "valid", "other": "overflow"])
        #expect(throws: HanlinAppleCloudError.invalidRequest("cloud_asset_size")) {
            _ = try HanlinAppleCloudService.stageAssets([mutation], collection: collection,
                authorized: ["valid": .fileURL(valid), "overflow": .fileURL(overflow)])
        }
        #expect(try Self.snapshots() == before)
        #expect(try Data(contentsOf: valid) == validBytes)
        #expect(try Data(contentsOf: overflow) == overflowBytes)
        // The original Set iteration order is deliberately not asserted.
    }

    @Test(arguments: [false, true])
    func cloudStageCancellationIsNotTranslatedIntoSize(file: Bool) async throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let data = Data([1, 2, 3])
        let url = root.appendingPathComponent("cancel.asset")
        try data.write(to: url)
        let collection = try Self.collection(maximum: 8)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture", assets: ["file": "asset"])
        let input: HanlinAppleResourceInput = file ? .fileURL(url) : .data(data)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            let staged = try HanlinAppleCloudService.stageAssets([mutation], collection: collection, authorized: ["asset": input])
            staged.cleanup()
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Self.snapshots() == before)
        #expect(try Data(contentsOf: url) == data)
    }

    @Test
    func cloudStageNonFileAuthorityErrorIsNotRelabeledAsSize() throws {
        let before = try Self.snapshots()
        let collection = try Self.collection(maximum: 8)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture", assets: ["file": "asset"])
        let url = try #require(URL(string: "https://example.invalid/never-fetched.asset"))
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_authorized_file_url")) {
            _ = try HanlinAppleCloudService.stageAssets([mutation], collection: collection, authorized: ["asset": .fileURL(url)])
        }
        #expect(try Self.snapshots() == before)
    }

    @Test(arguments: [0, 8])
    func nativeCKAssetExportsEmptyAndExactLimitFiles(bytes: Int) throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let source = root.appendingPathComponent("source.asset")
        let output = root.appendingPathComponent("export.asset")
        let data = Data(repeating: 0x43, count: bytes)
        try data.write(to: source)
        let asset = CKAsset(fileURL: source)
        #expect(asset.fileURL == source)
        let count = try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 8, to: output)
        #expect(count == bytes)
        #expect(try Data(contentsOf: output) == data)
        #expect(try Data(contentsOf: source) == data)
        #expect(try Self.snapshots() == before)
        #expect(try Self.children(root) == ["export.asset", "source.asset"])
        try Self.receipt("ckasset_export_\(bytes)", bytes: count, sourceHash: Self.hash(data),
                         extra: ["outputHash": Self.hash(Data(contentsOf: output)), "committed": true])
    }

    @Test
    func nativeCKAssetOverflowLeavesNoDestinationOrStaging() throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let source = root.appendingPathComponent("source.asset")
        let output = root.appendingPathComponent("export.asset")
        let data = Data(repeating: 0x44, count: 9)
        try data.write(to: source)
        let asset = CKAsset(fileURL: source)
        #expect(throws: HanlinAppleCloudError.invalidRequest("cloud_asset_size")) {
            _ = try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 8, to: output)
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try Self.children(root) == ["source.asset"])
        #expect(try Self.snapshots() == before)
        #expect(try Data(contentsOf: source) == data)
        try Self.receipt("ckasset_overflow_file", bytes: data.count, sourceHash: Self.hash(data),
                         extra: ["error": "cloud_asset_size", "outputExists": false])
    }

    @Test
    func nativeCKAssetCancellationLeavesNoPublishedFile() async throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let source = root.appendingPathComponent("source.asset")
        let output = root.appendingPathComponent("export.asset")
        let data = Data([1, 2, 3])
        try data.write(to: source)
        let task = Task {
            let asset = CKAsset(fileURL: source)
            withUnsafeCurrentTask { $0?.cancel() }
            return try HanlinAppleCloudAssetExportNative.copy(asset, maximumBytes: 8, to: output)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Self.children(root) == ["source.asset"])
        #expect(try Self.snapshots() == before)
        #expect(try Data(contentsOf: source) == data)
    }

    @Test
    func nativeCKAssetExistingDestinationRetainsBytesAndCleansSnapshot() throws {
        let root = try Self.fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try Self.snapshots()
        let source = root.appendingPathComponent("source.asset")
        let output = root.appendingPathComponent("existing.asset")
        let data = Data([1, 2, 3])
        let existing = Data([9, 8, 7])
        try data.write(to: source); try existing.write(to: output)
        do {
            _ = try HanlinAppleCloudAssetExportNative.copy(CKAsset(fileURL: source), maximumBytes: 8, to: output)
            Issue.record("Existing destination was unexpectedly replaced")
        } catch let error as CocoaError {
            #expect(error.code == .fileWriteFileExists)
        }
        #expect(try Data(contentsOf: output) == existing)
        #expect(try Data(contentsOf: source) == data)
        #expect(try Self.children(root) == ["existing.asset", "source.asset"])
        #expect(try Self.snapshots() == before)
    }

    private static func collection(maximum: Int) throws -> HanlinAppleCloudCollection {
        try .init(id: "bounded-assets", title: "Owned native fixtures", containerKey: "host",
                  recordType: "HanlinBoundedAsset", fields: ["file": .init(.asset, writable: true),
                    "other": .init(.asset, writable: true)], allowsWrites: true, maximumAssetBytes: maximum)
    }
    private static func fixtureDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-apple285-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }
    private static func snapshots() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
            .filter { $0.hasPrefix("hanlin-apple-snapshot-") || $0.hasPrefix(".hanlin-apple-output-") })
    }
    private static func children(_ root: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
    }
    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    private static func receipt(_ operation: String, bytes: Int, sourceHash: String, extra: [String: Any]) throws {
        var value: [String: Any] = ["operation": operation, "byteCount": bytes, "sourceSHA256": sourceHash,
                                   "residualResourceSnapshots": 0, "liveCloudCall": false]
        value.merge(extra) { _, new in new }
        let json = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        print("HANLIN_APPLE285_R1_NATIVE " + String(decoding: json, as: UTF8.self))
    }
}
#endif
