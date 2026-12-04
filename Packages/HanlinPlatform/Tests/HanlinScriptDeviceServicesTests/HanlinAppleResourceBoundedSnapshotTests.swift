import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original resource snapshot byte admission", .serialized)
struct HanlinAppleResourceBoundedSnapshotTests {
    @Test(arguments: [0, 1, 65_537])
    func dataAcceptsExactBoundsAndRejectsOverflow(_ count: Int) throws {
        let input = Data(repeating: 0x61, count: count)
        let snapshot = try HanlinAppleResourceAccess.snapshot(.data(input), maximumByteCount: count)
        defer { snapshot.cleanup() }
        guard case let .data(actual) = snapshot.input else {
            Issue.record("A value snapshot must preserve the original data representation"); return
        }
        #expect(actual == input)
        if count > 0 {
            #expect(throws: (any Error).self) {
                try HanlinAppleResourceAccess.snapshot(.data(input), maximumByteCount: count - 1)
            }
        }
    }

    @Test func invalidBoundAndCancellationPrecedeAnyFileAccess() {
        let missing = URL(fileURLWithPath: "/unavailable-hanlin-resource-" + UUID().uuidString)
        do {
            _ = try HanlinAppleResourceAccess.snapshot(.fileURL(missing), maximumByteCount: -1)
            Issue.record("A negative budget must be rejected")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            #expect(reason == "apple_resource_invalid_byte_limit")
        } catch { Issue.record("The bound must fail before attempting file access: \(error)") }
        #expect(throws: CancellationError.self) {
            try HanlinAppleResourceAccess.snapshot(.fileURL(missing), maximumByteCount: 10,
                checkCancellation: { throw CancellationError() })
        }
    }

    #if canImport(Darwin)
    private func withFile(_ data: Data, body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-resource-bound-test-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("source.PDF")
        try data.write(to: file)
        try body(file)
    }

    @Test(arguments: [0, 65_537])
    func nativeFileSnapshotHasExactBytesPrivateModeAndOriginalSuffix(_ count: Int) throws {
        let data = Data(repeating: 0x62, count: count)
        try withFile(data) { file in
            let snapshot = try HanlinAppleResourceAccess.snapshot(.fileURL(file),
                preservingFileExtension: true, maximumByteCount: count)
            guard case let .fileURL(copy) = snapshot.input else {
                Issue.record("An authorized file must retain a file snapshot"); return
            }
            defer { snapshot.cleanup() }
            #expect(copy != file && copy.pathExtension == "PDF")
            #expect(try Data(contentsOf: copy) == data)
            let attributes = try FileManager.default.attributesOfItem(atPath: copy.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
            #expect(try Data(contentsOf: file) == data)
            snapshot.cleanup()
            #expect(!FileManager.default.fileExists(atPath: copy.path))
            #expect(FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func oversizeAndDirectoryInputsCannotBecomeSuccessfulSnapshots() throws {
        try withFile(Data(repeating: 1, count: 9)) { file in
            #expect(throws: (any Error).self) {
                try HanlinAppleResourceAccess.snapshot(.fileURL(file), maximumByteCount: 8)
            }
            #expect(throws: (any Error).self) {
                try HanlinAppleResourceAccess.snapshot(.fileURL(file.deletingLastPathComponent()), maximumByteCount: 8)
            }
            let preservedSource = try Data(contentsOf: file)
            #expect(preservedSource.count == 9)
        }
    }

    @Test func uncoordinatedGrowthAfterOpeningCannotCrossTheByteLimit() throws {
        let original = Data(repeating: 0x63, count: 65_536)
        try withFile(original) { file in
            var checks = 0
            var grew = false
            do {
                _ = try HanlinAppleResourceAccess.snapshot(.fileURL(file), maximumByteCount: original.count) {
                    checks += 1
                    // The fourth checkpoint is before the second bounded read,
                    // after the opened descriptor and first chunk were checked.
                    if checks == 4 {
                        let handle = try FileHandle(forWritingTo: file)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: Data(repeating: 0x64, count: 8))
                        grew = true
                    }
                }
                Issue.record("A growing source must not produce a snapshot above its bound")
            } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
                #expect(reason == "apple_resource_byte_limit_exceeded")
            }
            #expect(grew)
            #expect(try Data(contentsOf: file) == original + Data(repeating: 0x64, count: 8))
        }
    }

    @Test func cancellationDuringBoundedReadPreservesTheSource() throws {
        let data = Data(repeating: 0x65, count: 200_000)
        try withFile(data) { file in
            var checks = 0
            #expect(throws: CancellationError.self) {
                try HanlinAppleResourceAccess.snapshot(.fileURL(file), maximumByteCount: data.count) {
                    checks += 1
                    if checks == 4 { throw CancellationError() }
                }
            }
            #expect(checks == 4)
            let preservedSource = try Data(contentsOf: file)
            #expect(preservedSource == data)
        }
    }

    @Test func fileOnlyAnalyzerUsesSameBoundForDataAndLegacyCallsStillWork() throws {
        let bytes = Data([1, 2, 3])
        #expect(throws: (any Error).self) {
            try HanlinAppleResourceAccess.fileSnapshot(.data(bytes), maximumByteCount: 2)
        }
        let snapshot = try HanlinAppleResourceAccess.fileSnapshot(.data(bytes), maximumByteCount: 3)
        defer { snapshot.cleanup() }
        guard case let .fileURL(file) = snapshot.input else {
            Issue.record("A file analyzer needs an original file snapshot"); return
        }
        #expect(try Data(contentsOf: file) == bytes)
        try withFile(bytes) { original in
            let legacy = try HanlinAppleResourceAccess.snapshot(.fileURL(original))
            defer { legacy.cleanup() }
            guard case let .fileURL(copy) = legacy.input else {
                Issue.record("The existing no-budget call must retain its file result"); return
            }
            #expect(try Data(contentsOf: copy) == bytes)
            #expect(try Data(contentsOf: original) == bytes)
        }
    }
    #endif
}
