import Foundation
import Testing
#if canImport(Darwin)
import Darwin
@testable import HanlinScriptDeviceServices

@Suite("Data snapshot failures retain their original file owner", .serialized)
struct HanlinAppleResourceDataSnapshotFailureTests {
    @Test(arguments: [0, 65_537])
    func postWriteFailureRemovesOnlyTheCreatedDataFile(_ count: Int) throws {
        try withDirectory { directory in
            let destination = directory.appending(path: "snapshot")
            let bytes = Data(repeating: 0x63, count: count)
            let failure = ExpectedFailure()
            var checks = 0
            try expect(failure) {
                try HanlinAppleResourceAccess.dataFileSnapshot(bytes, to: destination) {
                    checks += 1
                    if checks == 1 {
                        #expect(!FileManager.default.fileExists(atPath: destination.path))
                    } else {
                        #expect(try Data(contentsOf: destination) == bytes)
                        throw failure
                    }
                }
            }
            #expect(checks == 2)
            #expect(!FileManager.default.fileExists(atPath: destination.path))
        }
    }

    @Test(arguments: [false, true])
    func postWriteFailurePreservesAReplacementFile(removeMovedOriginal: Bool) throws {
        try withDirectory { directory in
            let destination = directory.appending(path: "snapshot")
            let moved = directory.appending(path: "moved-original")
            let failure = ExpectedFailure()
            var checks = 0
            var replacementIdentity: FileIdentity?
            try expect(failure) {
                try HanlinAppleResourceAccess.dataFileSnapshot(originalBytes, to: destination) {
                    checks += 1
                    guard checks == 2 else { return }
                    #expect(try Data(contentsOf: destination) == originalBytes)
                    try FileManager.default.moveItem(at: destination, to: moved)
                    if removeMovedOriginal { try FileManager.default.removeItem(at: moved) }
                    try replacementBytes.write(to: destination)
                    replacementIdentity = try identity(destination)
                    throw failure
                }
            }
            let originalReplacement = try #require(replacementIdentity)
            #expect(checks == 2)
            #expect(try identity(destination) == originalReplacement)
            #expect(try Data(contentsOf: destination) == replacementBytes)
            if removeMovedOriginal {
                #expect(!FileManager.default.fileExists(atPath: moved.path))
            } else {
                #expect(try Data(contentsOf: moved) == originalBytes)
            }
        }
    }

    @Test func postWriteFailurePreservesAReplacementDirectory() throws {
        try withDirectory { directory in
            let destination = directory.appending(path: "snapshot")
            let moved = directory.appending(path: "moved-original")
            let marker = destination.appending(path: "another-owner.txt")
            let failure = ExpectedFailure()
            var checks = 0
            var replacementIdentity: FileIdentity?
            try expect(failure) {
                try HanlinAppleResourceAccess.dataFileSnapshot(originalBytes, to: destination) {
                    checks += 1
                    guard checks == 2 else { return }
                    try FileManager.default.moveItem(at: destination, to: moved)
                    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
                    try replacementBytes.write(to: marker)
                    replacementIdentity = try identity(destination)
                    throw failure
                }
            }
            let originalReplacement = try #require(replacementIdentity)
            #expect(checks == 2)
            #expect(try identity(destination) == originalReplacement)
            #expect(try Data(contentsOf: marker) == replacementBytes)
            #expect(try Data(contentsOf: moved) == originalBytes)
        }
    }

    @Test(arguments: [false, true])
    func postWriteFailurePreservesASymlinkAndItsTarget(targetExists: Bool) throws {
        try withDirectory { directory in
            let destination = directory.appending(path: "snapshot")
            let moved = directory.appending(path: "moved-original")
            let target = directory.appending(path: "separate-target")
            if targetExists { try replacementBytes.write(to: target) }
            let failure = ExpectedFailure()
            var checks = 0
            var replacementIdentity: FileIdentity?
            var linkDestination: String?
            try expect(failure) {
                try HanlinAppleResourceAccess.dataFileSnapshot(originalBytes, to: destination) {
                    checks += 1
                    guard checks == 2 else { return }
                    try FileManager.default.moveItem(at: destination, to: moved)
                    try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: target)
                    replacementIdentity = try identity(destination)
                    linkDestination = try FileManager.default.destinationOfSymbolicLink(atPath: destination.path)
                    throw failure
                }
            }
            let originalReplacement = try #require(replacementIdentity)
            let originalLink = try #require(linkDestination)
            #expect(checks == 2)
            #expect(originalReplacement.kind == mode_t(S_IFLNK))
            #expect(try identity(destination) == originalReplacement)
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: destination.path) == originalLink)
            if targetExists {
                #expect(try Data(contentsOf: target) == replacementBytes)
            } else {
                #expect(!FileManager.default.fileExists(atPath: target.path))
            }
            #expect(try Data(contentsOf: moved) == originalBytes)
        }
    }

    @Test func postWriteFailureDoesNotRemoveAMovedOriginal() throws {
        try withDirectory { directory in
            let destination = directory.appending(path: "snapshot")
            let moved = directory.appending(path: "moved-original")
            let failure = ExpectedFailure()
            var checks = 0
            try expect(failure) {
                try HanlinAppleResourceAccess.dataFileSnapshot(originalBytes, to: destination) {
                    checks += 1
                    guard checks == 2 else { return }
                    try FileManager.default.moveItem(at: destination, to: moved)
                    throw failure
                }
            }
            #expect(checks == 2)
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            #expect(try Data(contentsOf: moved) == originalBytes)
        }
    }

    @Test func originalFileSnapshotEntryKeepsItsPostWriteCancellationBoundary() throws {
        var checks = 0
        do {
            let unexpected = try HanlinAppleResourceAccess.fileSnapshot(.data(originalBytes),
                maximumByteCount: originalBytes.count) {
                checks += 1
                if checks == 3 { throw CancellationError() }
            }
            unexpected.cleanup()
            Issue.record("The original post-write cancellation must propagate")
        } catch is CancellationError {
            #expect(checks == 3)
        }
        #expect(checks == 3)
    }

    private let originalBytes = Data("authorized data snapshot".utf8)
    private let replacementBytes = Data("another writer's bytes".utf8)

    private struct ExpectedFailure: Error, Equatable {
        let identity = UUID()
    }

    private struct FileIdentity: Equatable {
        let device: dev_t
        let inode: ino_t
        let kind: mode_t
    }

    private func identity(_ url: URL) throws -> FileIdentity {
        var value = stat()
        try #require(lstat(url.path, &value) == 0)
        return .init(device: value.st_dev, inode: value.st_ino, kind: value.st_mode & mode_t(S_IFMT))
    }

    private func expect(_ expected: ExpectedFailure,
                        body: () throws -> HanlinAppleResourceSnapshot) throws {
        do {
            let unexpected = try body()
            unexpected.cleanup()
            Issue.record("The original post-write error must propagate")
        } catch let actual as ExpectedFailure {
            #expect(actual == expected)
        }
    }

    private func withDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-data-snapshot-failure-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory)
    }
}
#endif
