import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Skill staged package cleanup ownership")
struct SkillStagedPackageCleanupTests {
    @Test("Successful original install and preview dismissal share one cleanup")
    func successfulInstallSharesCleanupWithRetainedPreview() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let staged = try stage(in: fixture)
        defer { try? FileManager.default.removeItem(at: staged.stagingDirectoryURL) }
        let preview = staged
        let markdown = try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md"))
        let store = SkillStore(rootDirectoryURL: fixture.appending(path: "store"), onCatalogChange: {})

        let descriptor = try SkillImporter().install(staged: staged, store: store)
        #expect(descriptor.id == staged.skillID)
        #expect(!FileManager.default.fileExists(atPath: staged.stagingDirectoryURL.path))
        let installed = try #require(store.directoryURL(for: descriptor.id))
        #expect(try Data(contentsOf: installed.appending(path: "SKILL.md")) == markdown)

        // SkillImportView still retains its preview value when installation
        // dismisses the sheet. That later cleanup must not own a new directory.
        let replacement = try putMarker(in: staged.stagingDirectoryURL)
        preview.cleanup()
        staged.cleanup()
        #expect(try Data(contentsOf: replacement) == markerBytes)
        #expect(try Data(contentsOf: installed.appending(path: "SKILL.md")) == markdown)
    }

    @Test("Original importer failure keeps staging and the same package can retry")
    func failedInstallPreservesStagingForOriginalRetry() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let staged = try stage(in: fixture)
        defer {
            staged.cleanup()
            try? FileManager.default.removeItem(at: staged.stagingDirectoryURL)
        }
        let preview = staged
        let markdown = try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md"))
        let root = fixture.appending(path: "store")
        var rejectWrite = false
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {}, writeState: { bytes, url in
            // Use the original store's real write seam: a regular state file
            // cannot be the parent of the requested write.
            try bytes.write(to: rejectWrite ? url.appending(path: "not-a-directory") : url, options: .atomic)
        })
        try store.saveCustomSkill(id: staged.skillID, title: "Original", description: "Original",
                                  instructions: "Original installed source")
        let state = root.appending(path: "state.json")
        let originalState = try Data(contentsOf: state)
        let installed = try #require(store.directoryURL(for: staged.skillID))
        let originalMarkdown = try Data(contentsOf: installed.appending(path: "SKILL.md"))
        let revision = store.revision

        rejectWrite = true
        #expect(throws: Error.self) {
            _ = try SkillImporter().install(staged: staged, store: store)
        }
        #expect(store.persistenceFailure != nil && store.revision == revision)
        #expect(try Data(contentsOf: state) == originalState)
        #expect(try Data(contentsOf: installed.appending(path: "SKILL.md")) == originalMarkdown)
        #expect(try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md")) == markdown)

        rejectWrite = false
        let descriptor = try SkillImporter().install(staged: preview, store: store)
        #expect(descriptor.id == staged.skillID && store.revision == revision + 1)
        #expect(try Data(contentsOf: installed.appending(path: "SKILL.md")) == markdown)
        #expect(!FileManager.default.fileExists(atPath: staged.stagingDirectoryURL.path))
        let replacement = try putMarker(in: staged.stagingDirectoryURL)
        staged.cleanup()
        #expect(try Data(contentsOf: replacement) == markerBytes)
    }

    @Test("Concurrent value copies share a single cleanup claim")
    func concurrentCopiesCannotCleanAReplacement() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let staged = try stage(in: fixture)
        defer { try? FileManager.default.removeItem(at: staged.stagingDirectoryURL) }
        let copies = Array(repeating: staged, count: 8)

        await withTaskGroup(of: Void.self) { group in
            for copy in copies { group.addTask { copy.cleanup() } }
        }
        #expect(!FileManager.default.fileExists(atPath: staged.stagingDirectoryURL.path))
        let replacement = try putMarker(in: staged.stagingDirectoryURL)
        await withTaskGroup(of: Void.self) { group in
            for copy in copies { group.addTask { copy.cleanup() } }
        }
        #expect(try Data(contentsOf: replacement) == markerBytes)
    }

    @Test("A missing path consumes cleanup even if the same original directory returns")
    func missingPathCannotReviveAConsumedCleanup() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let staged = try stage(in: fixture)
        defer { try? FileManager.default.removeItem(at: staged.stagingDirectoryURL) }
        let copy = staged
        let markdown = try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md"))
        let retained = fixture.appending(path: "retained")
        try FileManager.default.moveItem(at: staged.stagingDirectoryURL, to: retained)

        staged.cleanup()
        try FileManager.default.moveItem(at: retained, to: staged.stagingDirectoryURL)
        copy.cleanup()
        #expect(try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md")) == markdown)
    }

    @Test("Directory and symlink substitutions cannot acquire a stale package cleanup",
          arguments: ["directory", "symlink", "dangling-symlink", "ancestor-symlink"])
    func replacedPathPreservesBothOriginalAndReplacement(_ replacementKind: String) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let original = try stage(in: fixture)
        defer { original.cleanup() }
        let parent = fixture.appending(path: "parent")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        let staged = try relocate(original, to: parent.appending(path: "stage"))
        let copy = staged
        let markdown = try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md"))
        let foreignParent = fixture.appending(path: "foreign-parent")
        let foreignStage = foreignParent.appending(path: "stage")
        let foreignMarker = try putMarker(in: foreignStage)
        let retained = fixture.appending(path: "retained")
        let retainedStage: URL
        if replacementKind == "ancestor-symlink" {
            try FileManager.default.moveItem(at: parent, to: retained)
            retainedStage = retained.appending(path: "stage")
            try FileManager.default.createSymbolicLink(at: parent, withDestinationURL: foreignParent)
        } else {
            try FileManager.default.moveItem(at: staged.stagingDirectoryURL, to: retained)
            retainedStage = retained
            switch replacementKind {
            case "directory":
                _ = try putMarker(in: staged.stagingDirectoryURL)
            case "symlink":
                try FileManager.default.createSymbolicLink(at: staged.stagingDirectoryURL, withDestinationURL: foreignStage)
            default:
                try FileManager.default.createSymbolicLink(at: staged.stagingDirectoryURL,
                    withDestinationURL: fixture.appending(path: "absent-target"))
            }
        }

        staged.cleanup()
        #expect(try Data(contentsOf: foreignMarker) == markerBytes)
        #expect(try Data(contentsOf: retainedStage.appending(path: staged.skillID.rawValue).appending(path: "SKILL.md")) == markdown)
        if replacementKind == "directory" {
            #expect(try Data(contentsOf: staged.stagingDirectoryURL.appending(path: "replacement.txt")) == markerBytes)
        } else {
            let link = replacementKind == "ancestor-symlink" ? parent : staged.stagingDirectoryURL
            #expect(!(try FileManager.default.destinationOfSymbolicLink(atPath: link.path)).isEmpty)
        }

        // A rejected cleanup still consumes its claim. Putting the original
        // physical directory back does not reauthorize another copied value.
        if replacementKind == "ancestor-symlink" {
            try FileManager.default.removeItem(at: parent)
            try FileManager.default.moveItem(at: retained, to: parent)
        } else {
            try FileManager.default.removeItem(at: staged.stagingDirectoryURL)
            try FileManager.default.moveItem(at: retained, to: staged.stagingDirectoryURL)
        }
        copy.cleanup()
        #expect(try Data(contentsOf: staged.skillRootDirectoryURL.appending(path: "SKILL.md")) == markdown)
    }

    @Test("The nonthrowing public initializer never acquires an initially unowned path",
          arguments: ["absent", "regular-file", "symlink", "dangling-symlink"])
    func invalidInitialPathNeverAcquiresLaterDirectory(_ pathKind: String) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let original = try stage(in: fixture)
        defer { original.cleanup() }
        let path = fixture.appending(path: "unowned")
        switch pathKind {
        case "regular-file":
            try markerBytes.write(to: path)
        case "symlink":
            try FileManager.default.createSymbolicLink(at: path, withDestinationURL: original.stagingDirectoryURL)
        case "dangling-symlink":
            try FileManager.default.createSymbolicLink(at: path, withDestinationURL: fixture.appending(path: "absent-target"))
        default:
            break
        }
        let unowned = package(like: original, at: path)
        let copy = unowned
        if pathKind != "absent" { try FileManager.default.removeItem(at: path) }
        let replacement = try putMarker(in: path)

        unowned.cleanup()
        copy.cleanup()
        #expect(try Data(contentsOf: replacement) == markerBytes)
        #expect(FileManager.default.fileExists(atPath: original.skillRootDirectoryURL.appending(path: "SKILL.md").path))
    }

    @Test("An existing parent alias still permits cleanup of its captured physical directory")
    func capturedParentAliasKeepsOriginalCleanup() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let original = try stage(in: fixture)
        defer { original.cleanup() }
        let parent = fixture.appending(path: "physical-parent")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        let alias = fixture.appending(path: "alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: parent)
        let sibling = try putMarker(in: parent.appending(path: "sibling"))
        let staged = try relocate(original, to: alias.appending(path: "stage"))

        staged.cleanup()
        #expect(!FileManager.default.fileExists(atPath: parent.appending(path: "stage").path))
        #expect(try Data(contentsOf: sibling) == markerBytes)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: alias.path) == parent.path)
    }

    @Test("Releasing a value retains the original explicit-cleanup policy")
    func releasingValueDoesNotDeleteStaging() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture) }
        let directory = try stage(in: fixture).stagingDirectoryURL
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(try Data(contentsOf: directory.appending(path: "cleanup-owned/SKILL.md")) == markdownBytes)
    }

    private var markerBytes: Data { Data("Replacement owned by a later operation".utf8) }

    private var markdownBytes: Data {
        Data("---\nname: cleanup-owned\ndescription: Original cleanup fixture\n---\nKeep the original Skill source.\n".utf8)
    }

    private func makeFixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "skill-cleanup-owner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func stage(in fixture: URL) throws -> StagedSkillPackage {
        let input = fixture.appending(path: "original.md")
        try markdownBytes.write(to: input)
        return try SkillImporter().stageAndInspect(fileURL: input)
    }

    private func putMarker(in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let marker = directory.appending(path: "replacement.txt")
        try markerBytes.write(to: marker)
        return marker
    }

    private func relocate(_ original: StagedSkillPackage, to directory: URL) throws -> StagedSkillPackage {
        try FileManager.default.moveItem(at: original.stagingDirectoryURL, to: directory)
        return package(like: original, at: directory)
    }

    private func package(like original: StagedSkillPackage, at directory: URL) -> StagedSkillPackage {
        StagedSkillPackage(stagingDirectoryURL: directory,
            skillRootDirectoryURL: directory.appending(path: original.skillID.rawValue),
            skillID: original.skillID, parsedMarkdown: original.parsedMarkdown,
            metadata: original.metadata, resources: original.resources,
            sha256: original.sha256, originURL: original.originURL)
    }
}
