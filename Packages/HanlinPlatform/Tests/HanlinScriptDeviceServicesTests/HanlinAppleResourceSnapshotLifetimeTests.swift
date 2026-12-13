import Foundation
import Testing
#if canImport(Darwin)
import Darwin
@testable import HanlinScriptDeviceServices

@Suite("Apple input snapshots retain one cleanup lifetime", .serialized)
struct HanlinAppleResourceSnapshotLifetimeTests {
    enum Route: CaseIterable, Sendable {
        case dataFile, boundedFile, unboundedFile
    }

    enum UnownedPath: CaseIterable, Sendable {
        case missing, directory, symbolicLink
    }

    @Test(arguments: Route.allCases.filter {
        if case .dataFile = $0 { return false }
        return true
    }, [false, true])
    func snapshotCopiesCannotDeleteAReplacementAfterCleanup(route: Route, cleanCopyFirst: Bool) throws {
        let fixture = try makeFixture(route: route)
        defer { cleanFixture(fixture) }
        let copy = fixture.snapshot
        let first = cleanCopyFirst ? copy : fixture.snapshot
        let later = cleanCopyFirst ? fixture.snapshot : copy
        #expect(try Data(contentsOf: fixture.url) == originalBytes)

        first.cleanup()
        #expect(!FileManager.default.fileExists(atPath: fixture.url.path))
        try replacementBytes.write(to: fixture.url)
        later.cleanup()
        first.cleanup()

        #expect(try Data(contentsOf: fixture.url) == replacementBytes)
        #expect(try Data(contentsOf: fixture.source) == originalBytes)
    }

    @Test func dataFileSnapshotOriginalFirstPreservesReplacement() throws {
        try snapshotCopiesCannotDeleteAReplacementAfterCleanup(route: .dataFile, cleanCopyFirst: false)
    }

    @Test func dataFileSnapshotCopyFirstPreservesReplacement() throws {
        try snapshotCopiesCannotDeleteAReplacementAfterCleanup(route: .dataFile, cleanCopyFirst: true)
    }

    @Test(arguments: [false, true])
    func staleSnapshotPreservesAReplacementFile(removeMovedOriginal: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.url, to: moved)
        if removeMovedOriginal { try FileManager.default.removeItem(at: moved) }
        try replacementBytes.write(to: fixture.url)

        fixture.snapshot.cleanup()

        #expect(try Data(contentsOf: fixture.url) == replacementBytes)
        #expect(try Data(contentsOf: fixture.source) == originalBytes)
        if removeMovedOriginal {
            #expect(!FileManager.default.fileExists(atPath: moved.path))
        } else {
            #expect(try Data(contentsOf: moved) == originalBytes)
        }
    }

    @Test func staleSnapshotPreservesAReplacementDirectory() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.url, to: moved)
        try FileManager.default.createDirectory(at: fixture.url, withIntermediateDirectories: false)
        let marker = fixture.url.appending(path: "foreign.txt")
        try replacementBytes.write(to: marker)

        fixture.snapshot.cleanup()

        #expect(try Data(contentsOf: marker) == replacementBytes)
        #expect(try Data(contentsOf: moved) == originalBytes)
        #expect(try Data(contentsOf: fixture.source) == originalBytes)
    }

    @Test(arguments: [false, true])
    func staleSnapshotPreservesReplacementSymlinksAndTargets(targetExists: Bool) throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.url, to: moved)
        let target = fixture.directory.appending(path: "separate-target")
        if targetExists { try replacementBytes.write(to: target) }
        try FileManager.default.createSymbolicLink(at: fixture.url, withDestinationURL: target)
        let link = try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url.path)

        fixture.snapshot.cleanup()

        var status = stat()
        #expect(lstat(fixture.url.path, &status) == 0)
        #expect(status.st_mode & mode_t(S_IFMT) == mode_t(S_IFLNK))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url.path) == link)
        if targetExists {
            #expect(try Data(contentsOf: target) == replacementBytes)
        } else {
            #expect(!FileManager.default.fileExists(atPath: target.path))
        }
        #expect(try Data(contentsOf: moved) == originalBytes)
    }

    @Test func aMissingPathConsumesCleanupBeforeTheOriginalReturns() throws {
        let fixture = try makeFixture()
        defer { cleanFixture(fixture) }
        let copy = fixture.snapshot
        let moved = fixture.directory.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.url, to: moved)

        copy.cleanup()
        try FileManager.default.moveItem(at: moved, to: fixture.url)
        fixture.snapshot.cleanup()

        #expect(try Data(contentsOf: fixture.url) == originalBytes)
        #expect(try Data(contentsOf: fixture.source) == originalBytes)
    }

    @Test(arguments: UnownedPath.allCases)
    func anUncapturedPathCannotAcquireCleanupAuthority(kind: UnownedPath) throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appending(path: "not-an-owned-file")
        let target = directory.appending(path: "separate-target")
        try replacementBytes.write(to: target)
        switch kind {
        case .missing: break
        case .directory:
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false)
        case .symbolicLink:
            try FileManager.default.createSymbolicLink(at: path, withDestinationURL: target)
        }
        // Preserve the original nonthrowing initializer while refusing to
        // adopt a file that appears only after this value was constructed.
        let snapshot = HanlinAppleResourceSnapshot(temporaryURL: path)
        let copy = snapshot
        if kind != .missing { try FileManager.default.removeItem(at: path) }
        try originalBytes.write(to: path)

        copy.cleanup()
        snapshot.cleanup()

        #expect(try Data(contentsOf: path) == originalBytes)
        #expect(try Data(contentsOf: target) == replacementBytes)
    }

    @Test func releasingASnapshotKeepsExplicitFileCleanup() throws {
        func prepareAndReturnOnlyThePath() throws -> URL {
            let snapshot = try HanlinAppleResourceAccess.fileSnapshot(.data(originalBytes))
            return try fileURL(snapshot)
        }
        let path = try prepareAndReturnOnlyThePath()
        defer { try? FileManager.default.removeItem(at: path) }

        #expect(try Data(contentsOf: path) == originalBytes)
    }

    #if canImport(CloudKit)
    @Test(arguments: [true])
    func copiedCloudStagingCannotDeleteAReplacement(fileInput: Bool) throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appending(path: "authorized-source")
        try originalBytes.write(to: source)
        let collection = try HanlinAppleCloudCollection(
            id: "snapshot-lifetime", title: "Owned local asset fixture", containerKey: "host",
            recordType: "HanlinSnapshotLifetime",
            fields: ["file": .init(.asset, writable: true)],
            allowsWrites: true, maximumAssetBytes: originalBytes.count)
        let mutation = HanlinAppleCloudMutation(kind: .create, recordName: "fixture", assets: ["file": "asset"])
        let input: HanlinAppleResourceInput = fileInput ? .fileURL(source) : .data(originalBytes)
        let staged = try HanlinAppleCloudService.stageAssets([mutation], collection: collection,
                                                            authorized: ["asset": input])
        defer { staged.cleanup() }
        let copy = staged
        let path = try #require(staged.urls["asset"])
        // This fixture creates any replacement at this exact returned path.
        defer { try? FileManager.default.removeItem(at: path) }
        #expect(staged.snapshots.count == 1)
        #expect(try Data(contentsOf: path) == originalBytes)

        staged.cleanup()
        #expect(!FileManager.default.fileExists(atPath: path.path))
        try replacementBytes.write(to: path)
        copy.cleanup()

        #expect(try Data(contentsOf: path) == replacementBytes)
        #expect(try Data(contentsOf: source) == originalBytes)
    }
    @Test func dataCloudStagingCopiesPreserveReplacement() throws {
        try copiedCloudStagingCannotDeleteAReplacement(fileInput: false)
    }
    #endif

    private let originalBytes = Data("authorized input".utf8)
    private let replacementBytes = Data("another writer".utf8)

    private struct Fixture {
        let directory: URL
        let source: URL
        let snapshot: HanlinAppleResourceSnapshot
        let url: URL
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-snapshot-lifetime-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        return directory
    }

    private func makeFixture(route: Route = .boundedFile) throws -> Fixture {
        let directory = try makeDirectory()
        do {
            let source = directory.appending(path: "authorized-source.txt")
            try originalBytes.write(to: source)
            let snapshot: HanlinAppleResourceSnapshot
            switch route {
            case .dataFile:
                snapshot = try HanlinAppleResourceAccess.fileSnapshot(.data(originalBytes),
                    maximumByteCount: originalBytes.count)
            case .boundedFile:
                snapshot = try HanlinAppleResourceAccess.snapshot(.fileURL(source),
                    maximumByteCount: originalBytes.count)
            case .unboundedFile:
                snapshot = try HanlinAppleResourceAccess.snapshot(.fileURL(source))
            }
            let url: URL
            do { url = try fileURL(snapshot) }
            catch { snapshot.cleanup(); throw error }
            return Fixture(directory: directory, source: source, snapshot: snapshot, url: url)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func fileURL(_ snapshot: HanlinAppleResourceSnapshot) throws -> URL {
        guard case .fileURL(let url) = snapshot.input else {
            throw CocoaError(.fileReadUnknown)
        }
        return url
    }

    private func cleanFixture(_ fixture: Fixture) {
        fixture.snapshot.cleanup()
        // Only this fixture moves or replaces the exact returned temporary
        // path. Production cleanup must not remove those replacement objects.
        try? FileManager.default.removeItem(at: fixture.url)
        try? FileManager.default.removeItem(at: fixture.directory)
    }
}
#endif
