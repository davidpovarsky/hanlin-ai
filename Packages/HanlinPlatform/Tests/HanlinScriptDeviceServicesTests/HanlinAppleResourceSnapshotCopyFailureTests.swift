import Foundation
import Testing
#if canImport(Darwin)
import Darwin
@testable import HanlinScriptDeviceServices

@Suite("Bounded snapshot failure keeps destination ownership", .serialized)
struct HanlinAppleResourceSnapshotCopyFailureTests {
    enum Replacement: CaseIterable, Sendable {
        case file, directory, symbolicLink, danglingSymbolicLink
    }

    @Test(arguments: Replacement.allCases)
    func cancelledCopyPreservesAReplacement(kind: Replacement) throws {
        let original = Data(repeating: 0x61, count: 65_537)
        let fixture = try makeFixture(original)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        var checks = 0
        var copiedIdentity: Identity?
        var replacementIdentity: Identity?
        var linkDestination: String?

        #expect(throws: CancellationError.self) {
            try HanlinAppleResourceAccess.copyBoundedFile(fixture.source, to: fixture.destination,
                maximumByteCount: original.count) {
                checks += 1
                if checks == 2 {
                    copiedIdentity = try identity(fixture.destination)
                    try FileManager.default.moveItem(at: fixture.destination, to: fixture.moved)
                    switch kind {
                    case .file:
                        try replacementBytes.write(to: fixture.destination)
                    case .directory:
                        try FileManager.default.createDirectory(at: fixture.destination,
                                                               withIntermediateDirectories: false)
                        try replacementBytes.write(to: fixture.destination.appending(path: "sentinel"))
                    case .symbolicLink, .danglingSymbolicLink:
                        if kind == .symbolicLink { try replacementBytes.write(to: fixture.target) }
                        try FileManager.default.createSymbolicLink(at: fixture.destination,
                                                                   withDestinationURL: fixture.target)
                        linkDestination = try FileManager.default.destinationOfSymbolicLink(
                            atPath: fixture.destination.path)
                    }
                    replacementIdentity = try identity(fixture.destination)
                    throw CancellationError()
                }
            }
        }

        #expect(checks == 2)
        let expectedCopiedIdentity = try #require(copiedIdentity)
        let expectedReplacementIdentity = try #require(replacementIdentity)
        #expect(try identity(fixture.moved) == expectedCopiedIdentity)
        #expect(try identity(fixture.destination) == expectedReplacementIdentity)
        #expect(try Data(contentsOf: fixture.moved) == Data(original.prefix(65_536)))
        #expect(try Data(contentsOf: fixture.source) == original)
        switch kind {
        case .file:
            #expect(try Data(contentsOf: fixture.destination) == replacementBytes)
        case .directory:
            #expect(try Data(contentsOf: fixture.destination.appending(path: "sentinel")) == replacementBytes)
        case .symbolicLink, .danglingSymbolicLink:
            let expectedLink = try #require(linkDestination)
            #expect(expectedReplacementIdentity.mode & mode_t(S_IFMT) == mode_t(S_IFLNK))
            #expect(try FileManager.default.destinationOfSymbolicLink(
                atPath: fixture.destination.path) == expectedLink)
            if kind == .symbolicLink {
                #expect(try Data(contentsOf: fixture.target) == replacementBytes)
            } else {
                expectAbsent(fixture.target)
            }
        }
    }

    @Test(arguments: [1, 2, 4])
    func cancelledCopyRemovesOnlyItsUnreplacedPartialFile(checkpoint: Int) throws {
        let original = Data(repeating: 0x62, count: 65_537)
        let fixture = try makeFixture(original)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        var checks = 0

        #expect(throws: CancellationError.self) {
            try HanlinAppleResourceAccess.copyBoundedFile(fixture.source, to: fixture.destination,
                maximumByteCount: original.count) {
                checks += 1
                if checks == checkpoint { throw CancellationError() }
            }
        }

        #expect(checks == checkpoint)
        expectAbsent(fixture.destination)
        #expect(try Data(contentsOf: fixture.source) == original)
    }

    @Test func growingSourceFailurePreservesAReplacementDirectoryAndOriginalError() throws {
        let original = Data(repeating: 0x63, count: 65_536)
        let appended = Data([0x64])
        let fixture = try makeFixture(original)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        var checks = 0
        var replacementIdentity: Identity?

        do {
            try HanlinAppleResourceAccess.copyBoundedFile(fixture.source, to: fixture.destination,
                maximumByteCount: original.count) {
                checks += 1
                if checks == 2 {
                    try FileManager.default.moveItem(at: fixture.destination, to: fixture.moved)
                    try FileManager.default.createDirectory(at: fixture.destination,
                                                           withIntermediateDirectories: false)
                    try replacementBytes.write(to: fixture.destination.appending(path: "sentinel"))
                    replacementIdentity = try identity(fixture.destination)
                    let writer = try FileHandle(forWritingTo: fixture.source)
                    defer { try? writer.close() }
                    try writer.seekToEnd()
                    try writer.write(contentsOf: appended)
                }
            }
            Issue.record("The original bounded reader must reject growth past its byte limit")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            #expect(reason == "apple_resource_byte_limit_exceeded")
        }

        #expect(checks == 2)
        let expectedReplacementIdentity = try #require(replacementIdentity)
        #expect(try identity(fixture.destination) == expectedReplacementIdentity)
        #expect(try Data(contentsOf: fixture.destination.appending(path: "sentinel")) == replacementBytes)
        #expect(try Data(contentsOf: fixture.moved) == original)
        #expect(try Data(contentsOf: fixture.source) == original + appended)
    }

    @Test func callbackFailureKeepsItsErrorAndAReplacementFile() throws {
        let original = Data(repeating: 0x65, count: 65_537)
        let fixture = try makeFixture(original)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        var checks = 0
        var replacementIdentity: Identity?

        do {
            try HanlinAppleResourceAccess.copyBoundedFile(fixture.source, to: fixture.destination,
                maximumByteCount: original.count) {
                checks += 1
                if checks == 2 {
                    try FileManager.default.moveItem(at: fixture.destination, to: fixture.moved)
                    try replacementBytes.write(to: fixture.destination)
                    replacementIdentity = try identity(fixture.destination)
                    throw FixtureFailure.callback
                }
            }
            Issue.record("A failing callback must not produce a successful snapshot")
        } catch let error as FixtureFailure {
            #expect(error == .callback)
        }

        #expect(checks == 2)
        let expectedReplacementIdentity = try #require(replacementIdentity)
        #expect(try identity(fixture.destination) == expectedReplacementIdentity)
        #expect(try Data(contentsOf: fixture.destination) == replacementBytes)
        #expect(try Data(contentsOf: fixture.moved) == Data(original.prefix(65_536)))
        #expect(try Data(contentsOf: fixture.source) == original)
    }

    private enum FixtureFailure: Error, Equatable {
        case callback
    }

    private struct Identity: Equatable {
        let device: dev_t
        let inode: ino_t
        let mode: mode_t
    }

    private struct Fixture {
        let directory: URL
        let source: URL
        let destination: URL
        let moved: URL
        let target: URL
    }

    private let replacementBytes = Data("another owner's bytes".utf8)

    private func makeFixture(_ original: Data) throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-snapshot-copy-failure-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        do {
            let source = directory.appending(path: "source")
            try original.write(to: source)
            return Fixture(directory: directory, source: source,
                           destination: directory.appending(path: "destination"),
                           moved: directory.appending(path: "moved-original"),
                           target: directory.appending(path: "separate-target"))
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func identity(_ url: URL) throws -> Identity {
        var attributes = stat()
        guard lstat(url.path, &attributes) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return Identity(device: attributes.st_dev, inode: attributes.st_ino, mode: attributes.st_mode)
    }

    private func expectAbsent(_ url: URL) {
        var attributes = stat()
        let result = lstat(url.path, &attributes)
        let failure = errno
        #expect(result == -1)
        #expect(failure == ENOENT)
    }
}
#endif
