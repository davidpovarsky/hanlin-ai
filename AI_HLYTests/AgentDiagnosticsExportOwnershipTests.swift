import Darwin
import Foundation
import Testing
#if canImport(HanlinChatDiagnosticsProof)
@testable import HanlinChatDiagnosticsProof
#else
@testable import AI_Hanlin
#endif

@Suite("Diagnostic export cleanup preserves original directory ownership")
struct AgentDiagnosticsExportOwnershipTests {
    @Test func discardRemovesTheOriginalArchiveAndPreservesItsSource() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let source = try Data(contentsOf: fixture.source)
        #expect(!fixture.export.includedFiles.isEmpty)
        #expect(try Data(contentsOf: fixture.export.archive).count > 0)

        fixture.export.discard()

        #expect(!FileManager.default.fileExists(atPath: fixture.export.directory.path))
        #expect(try Data(contentsOf: fixture.source) == source)
        #expect(FileManager.default.fileExists(atPath: fixture.directory.path))
    }

    @Test(arguments: [false, true])
    func exportCopiesCannotDeleteAReplacementAfterTheFirstDiscard(discardCopyFirst: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.export
        let first = discardCopyFirst ? copy : fixture.export
        let later = discardCopyFirst ? fixture.export : copy
        first.discard()
        #expect(!FileManager.default.fileExists(atPath: first.directory.path))
        let replacement = try makeReplacement(at: first.directory)

        later.discard()
        first.discard()

        #expect(try Data(contentsOf: replacement) == replacementBytes)
    }

    @Test(arguments: [false, true])
    func staleExportPreservesAReplacementDirectory(removeMovedOriginal: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let bytes = try Data(contentsOf: fixture.export.archive)
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.export.directory, to: moved)
        if removeMovedOriginal { try FileManager.default.removeItem(at: moved) }
        let replacement = try makeReplacement(at: fixture.export.directory)

        fixture.export.discard()

        #expect(try Data(contentsOf: replacement) == replacementBytes)
        if removeMovedOriginal {
            #expect(!FileManager.default.fileExists(atPath: moved.path))
        } else {
            #expect(try Data(contentsOf: moved.appending(path: fixture.export.archive.lastPathComponent)) == bytes)
        }
    }

    @Test(arguments: [false, true])
    func staleExportPreservesReplacementSymlinksAndTheirTargets(targetExists: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.export.directory, to: moved)
        let target = fixture.directory.appending(path: "separate-target")
        let marker = target.appending(path: "replacement.txt")
        if targetExists { _ = try makeReplacement(at: target) }
        try FileManager.default.createSymbolicLink(at: fixture.export.directory, withDestinationURL: target)
        let originalLink = try FileManager.default.destinationOfSymbolicLink(atPath: fixture.export.directory.path)

        fixture.export.discard()

        var status = stat()
        #expect(lstat(fixture.export.directory.path, &status) == 0)
        #expect(status.st_mode & mode_t(S_IFMT) == mode_t(S_IFLNK))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.export.directory.path) == originalLink)
        if targetExists {
            #expect(try Data(contentsOf: marker) == replacementBytes)
        } else {
            #expect(!FileManager.default.fileExists(atPath: target.path))
        }
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: fixture.export.archive.lastPathComponent).path))
    }

    @Test func aMissingPathConsumesCleanupBeforeTheOriginalDirectoryReturns() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.export
        let bytes = try Data(contentsOf: fixture.export.archive)
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.export.directory, to: moved)

        copy.discard()
        try FileManager.default.moveItem(at: moved, to: fixture.export.directory)
        fixture.export.discard()

        #expect(try Data(contentsOf: fixture.export.archive) == bytes)
    }

    @Test func concurrentCopiesShareOneCleanupLifetime() async throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let export = fixture.export
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 { group.addTask { export.discard() } }
        }
        #expect(!FileManager.default.fileExists(atPath: export.directory.path))
        let replacement = try makeReplacement(at: export.directory)

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 { group.addTask { export.discard() } }
        }

        #expect(try Data(contentsOf: replacement) == replacementBytes)
    }

    @Test func releasingAnExportValueKeepsTheExistingExplicitCleanupPolicy() throws {
        let directory = try makeSourceDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        func prepareAndReturnOnlyThePath() throws -> URL {
            let export = try AgentDiagnosticsExporter.prepare(sessionJSON: directory.appending(path: "agent-session-owner.json"))
            return export.directory
        }
        let output = try prepareAndReturnOnlyThePath()
        defer { try? FileManager.default.removeItem(at: output) }

        #expect(FileManager.default.fileExists(atPath: output.appending(path: "diagnostics-sanitized.zip").path))
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "agent-session-owner.json").path))
    }

    private let replacementBytes = Data("Separate replacement שלום🙂".utf8)

    private struct Fixture {
        let directory: URL
        let source: URL
        let export: AgentDiagnosticsExport
    }

    private func makeSourceDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-export-owner-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        do {
            try Data(#"{"modelID":"ownership-fixture","rounds":[]}"#.utf8)
                .write(to: directory.appending(path: "agent-session-owner.json"))
            try Data("Original source שלום🙂".utf8)
                .write(to: directory.appending(path: "agent-session-owner.txt"))
            return directory
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func makeFixture() throws -> Fixture {
        let directory = try makeSourceDirectory()
        let source = directory.appending(path: "agent-session-owner.json")
        do {
            return Fixture(directory: directory, source: source,
                           export: try AgentDiagnosticsExporter.prepare(sessionJSON: source))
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
        fixture.export.discard()
        // Every moved directory, replacement and link here was created by this
        // exclusive fixture. Teardown does not depend on the behavior under test.
        try? FileManager.default.removeItem(at: fixture.export.directory)
        try? FileManager.default.removeItem(at: fixture.directory)
    }
}
