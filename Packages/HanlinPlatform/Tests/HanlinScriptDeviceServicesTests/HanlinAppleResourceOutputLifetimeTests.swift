import Foundation
import Testing
#if canImport(Darwin)
import Darwin
@testable import HanlinScriptDeviceServices

@Suite("Apple output cleanup retains its original directory ownership")
struct HanlinAppleResourceOutputLifetimeTests {
    @Test(arguments: [false, true])
    func cleanupRemovesOnlyOriginalStaging(fileDestination: Bool) throws {
        let fixture = try makeFixture(fileDestination: fileDestination)
        defer { cleanFixture(fixture) }
        let attributes = try FileManager.default.attributesOfItem(atPath: fixture.output.directory.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        #expect(try Data(contentsOf: fixture.staged) == originalBytes)
        // A different writer can create the requested destination after admission.
        // Cleanup still owns only this output's private staging.
        try replacementBytes.write(to: fixture.destination)

        fixture.output.cleanup()

        #expect(!FileManager.default.fileExists(atPath: fixture.output.directory.path))
        #expect(try Data(contentsOf: fixture.destination) == replacementBytes)
        #expect(try Data(contentsOf: fixture.source) == sourceBytes)
    }

    @Test(arguments: [false, true])
    func outputCopiesCannotDeleteAReplacementAfterCleanup(cleanCopyFirst: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.output
        let first = cleanCopyFirst ? copy : fixture.output
        let later = cleanCopyFirst ? fixture.output : copy
        first.cleanup()
        #expect(!FileManager.default.fileExists(atPath: first.directory.path))
        let replacement = try makeReplacement(at: first.directory)

        later.cleanup()
        first.cleanup()

        #expect(try Data(contentsOf: replacement) == replacementBytes)
        #expect(try Data(contentsOf: fixture.source) == sourceBytes)
    }

    @Test(arguments: [false, true])
    func staleOutputPreservesAReplacementDirectory(removeMovedOriginal: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.output.directory, to: moved)
        if removeMovedOriginal { try FileManager.default.removeItem(at: moved) }
        let replacement = try makeReplacement(at: fixture.output.directory)

        fixture.output.cleanup()

        #expect(try Data(contentsOf: replacement) == replacementBytes)
        if removeMovedOriginal {
            #expect(!FileManager.default.fileExists(atPath: moved.path))
        } else {
            #expect(try Data(contentsOf: moved.appending(path: fixture.staged.lastPathComponent)) == originalBytes)
        }
    }

    @Test(arguments: [false, true])
    func staleOutputPreservesReplacementSymlinksAndTargets(targetExists: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.output.directory, to: moved)
        let target = fixture.directory.appending(path: "separate-target")
        let marker = target.appending(path: "replacement.txt")
        if targetExists { _ = try makeReplacement(at: target) }
        try FileManager.default.createSymbolicLink(at: fixture.output.directory, withDestinationURL: target)
        let originalLink = try FileManager.default.destinationOfSymbolicLink(atPath: fixture.output.directory.path)

        fixture.output.cleanup()

        var status = stat()
        #expect(lstat(fixture.output.directory.path, &status) == 0)
        #expect(status.st_mode & mode_t(S_IFMT) == mode_t(S_IFLNK))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.output.directory.path) == originalLink)
        if targetExists {
            #expect(try Data(contentsOf: marker) == replacementBytes)
        } else {
            #expect(!FileManager.default.fileExists(atPath: target.path))
        }
        #expect(try Data(contentsOf: moved.appending(path: fixture.staged.lastPathComponent)) == originalBytes)
    }

    @Test func aMissingPathConsumesCleanupBeforeTheOriginalReturns() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.output
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.output.directory, to: moved)

        copy.cleanup()
        try FileManager.default.moveItem(at: moved, to: fixture.output.directory)
        fixture.output.cleanup()

        #expect(try Data(contentsOf: fixture.staged) == originalBytes)
    }

    @Test func aReplacementConsumesCleanupBeforeTheOriginalReturns() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.output
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.output.directory, to: moved)
        let replacement = try makeReplacement(at: fixture.output.directory)

        copy.cleanup()
        #expect(try Data(contentsOf: replacement) == replacementBytes)
        // This fixture owns both paths. Restore the original only after the
        // stale cleanup returned, then exercise the other value copy.
        try FileManager.default.removeItem(at: fixture.output.directory)
        try FileManager.default.moveItem(at: moved, to: fixture.output.directory)
        fixture.output.cleanup()

        #expect(try Data(contentsOf: fixture.staged) == originalBytes)
    }

    @Test func concurrentCopiesShareOneCleanupLifetime() async throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let output = fixture.output
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 { group.addTask { output.cleanup() } }
        }
        #expect(!FileManager.default.fileExists(atPath: output.directory.path))
        let replacement = try makeReplacement(at: output.directory)

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 { group.addTask { output.cleanup() } }
        }

        #expect(try Data(contentsOf: replacement) == replacementBytes)
        #expect(try Data(contentsOf: fixture.source) == sourceBytes)
    }

    @Test func releasingAnOutputKeepsExplicitFileCleanup() throws {
        let directory = try makeSourceDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        func prepareAndReturnOnlyThePath() throws -> URL {
            let output = try HanlinAppleResourceOutput(newFileURL: directory.appending(path: "final.bin"))
            try originalBytes.write(to: output.fileURL(extension: "bin"))
            return output.directory
        }
        let stagedDirectory = try prepareAndReturnOnlyThePath()

        #expect(try Data(contentsOf: stagedDirectory.appending(path: "export.bin")) == originalBytes)
        #expect(try Data(contentsOf: directory.appending(path: "source.txt")) == sourceBytes)
    }

    @Test func staleOutputPreservesARegularFileReplacement() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.output.directory, to: moved)
        let replacement = URL(fileURLWithPath: fixture.output.directory.path, isDirectory: false)
        try replacementBytes.write(to: replacement)

        fixture.output.cleanup()

        #expect(try Data(contentsOf: replacement) == replacementBytes)
        #expect(try Data(contentsOf: moved.appending(path: fixture.staged.lastPathComponent)) == originalBytes)
    }

    @Test(arguments: [false, true])
    func originalCommitBoundaryAndCleanupKeepTheirSeparateResults(cancelBeforeCommit: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        if cancelBeforeCommit {
            #expect(throws: CancellationError.self) {
                try fixture.output.commit(fixture.staged) { throw CancellationError() }
            }
            #expect(!FileManager.default.fileExists(atPath: fixture.destination.path))
            #expect(try Data(contentsOf: fixture.staged) == originalBytes)
        } else {
            try fixture.output.commit(fixture.staged, checkCancellation: {})
            #expect(try Data(contentsOf: fixture.destination) == originalBytes)
            #expect(!FileManager.default.fileExists(atPath: fixture.staged.path))
        }

        fixture.output.cleanup()

        #expect(!FileManager.default.fileExists(atPath: fixture.output.directory.path))
        #expect(try Data(contentsOf: fixture.source) == sourceBytes)
        if cancelBeforeCommit {
            #expect(!FileManager.default.fileExists(atPath: fixture.destination.path))
        } else {
            #expect(try Data(contentsOf: fixture.destination) == originalBytes)
        }
    }

    private let originalBytes = Data("Owned Apple output שלום🙂".utf8)
    private let replacementBytes = Data("Separate replacement עולם🙂".utf8)
    private let sourceBytes = Data("Original authorized source".utf8)

    private struct Fixture {
        let directory: URL
        let source: URL
        let destination: URL
        let output: HanlinAppleResourceOutput
        let staged: URL
    }

    private func makeSourceDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-apple-output-owner-test-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        do {
            try sourceBytes.write(to: directory.appending(path: "source.txt"))
            return directory
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func makeFixture(fileDestination: Bool = true) throws -> Fixture {
        let directory = try makeSourceDirectory()
        let source = directory.appending(path: "source.txt")
        let destination = directory.appending(path: "final.bin")
        do {
            let output = try HanlinAppleResourceOutput(newFileURL: fileDestination ? destination : nil)
            do {
                let staged = output.fileURL(extension: "bin")
                try originalBytes.write(to: staged)
                return Fixture(directory: directory, source: source, destination: destination,
                               output: output, staged: staged)
            } catch {
                output.cleanup()
                throw error
            }
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func makeReplacement(at directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let marker = directory.appending(path: "replacement.txt")
        try replacementBytes.write(to: marker)
        return marker
    }

    private func cleanFixture(_ fixture: Fixture) {
        fixture.output.cleanup()
        // All moved originals, replacements and links belong to this unique
        // fixture. Teardown does not rely on the cleanup behavior under test.
        try? FileManager.default.removeItem(at: fixture.output.directory)
        try? FileManager.default.removeItem(at: fixture.directory)
    }
}
#endif
