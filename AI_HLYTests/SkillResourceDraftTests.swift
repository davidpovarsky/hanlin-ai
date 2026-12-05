import Foundation
import Testing
#if canImport(AI_Hanlin)
import HanlinPlatformContracts
@testable import AI_Hanlin
#else
@testable import SkillResourceDraftAcceptance
#endif

@Suite("Skill resource drafts and original byte preservation")
struct SkillResourceDraftTests {
    private func fixture() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "skill-resource-draft-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func source(_ directory: URL, document: Data = Data("original SKILL.md".utf8),
                        override: Bool = false) -> SkillResourceDraft.SourceIdentity {
        .init(skillID: "resource-draft", directory: directory, isOverride: override, document: document)
    }

    private func target(_ request: SkillResourceDraft.Request, exists: Bool = true,
                        path: String? = nil, metadata: Bool = false) -> SkillResourceDraft.Target {
        .init(source: request.source, path: path ?? request.path ?? "references/new.txt",
              exists: exists, isMetadata: metadata)
    }

    @Test("A real file loads without changing empty, Unicode, BOM, NUL, newline or large text",
          arguments: [
            Data(), Data("שלום\n中文\ncafé / cafe\u{301}\n".utf8),
            Data([0xEF, 0xBB, 0xBF]) + Data("original".utf8),
            Data("before\0after".utf8), Data("first\r\nsecond\r\n".utf8),
            Data(String(repeating: "משאב🙂\n", count: 12_000).utf8)
          ])
    func actualTextReadPreservesEveryByte(_ bytes: Data) async throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "resource.txt")
        try bytes.write(to: file)
        let request = SkillResourceDraft.Request(source: source(directory), path: "resource.txt")
        let loaded = try await SkillResourceDraft.readAuthorizedText(request: request, path: "resource.txt", url: file)
        #expect(loaded.bytes == bytes && Data(loaded.text.utf8) == bytes)
        #expect(try Data(contentsOf: file) == bytes)
        try SkillResourceDraft.requireLoaded(loaded, for: request)
        try SkillResourceDraft.requireSave(request: request, loaded: loaded,
                                           target: target(request), currentBytes: bytes)
    }

    @Test("Invalid UTF-8 never creates an editable replacement",
          arguments: [Data([0xFF]), Data([0xC3]), Data([0xED, 0xA0, 0x80])])
    func invalidTextReadFailsAndPreservesOriginal(_ bytes: Data) async throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "invalid.txt")
        try bytes.write(to: file)
        let request = SkillResourceDraft.Request(source: source(directory), path: "invalid.txt")
        await #expect(throws: SkillResourceDraft.Failure.invalidUTF8) {
            try await SkillResourceDraft.readAuthorizedText(request: request, path: "invalid.txt", url: file)
        }
        #expect(try Data(contentsOf: file) == bytes)
        #expect(throws: SkillResourceDraft.Failure.changedSource) {
            try SkillResourceDraft.requireSave(request: request, loaded: nil,
                                               target: target(request), currentBytes: bytes)
        }
    }

    @Test("A missing file or directory cannot become empty editable text", arguments: ["missing", "directory"])
    func missingOrNonFileReadFails(_ kind: String) async throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = kind == "directory" ? directory : directory.appending(path: "missing.txt")
        let request = SkillResourceDraft.Request(source: source(directory), path: "resource.txt")
        await #expect(throws: Error.self) {
            try await SkillResourceDraft.readAuthorizedText(request: request, path: "resource.txt", url: path)
        }
    }

    @Test("A result from another presentation or path cannot authorize this editor",
          arguments: ["request", "path", "source"])
    func loadedResultMustMatchRetainedRequest(_ change: String) throws {
        let directory = URL(fileURLWithPath: "/temporary/skill-resource-draft")
        let request = SkillResourceDraft.Request(source: source(directory), path: "references/text.txt")
        let loaded = try SkillResourceDraft.Loaded(request: request, path: "references/text.txt", bytes: Data("old".utf8))
        let other = SkillResourceDraft.Request(
            id: change == "request" ? UUID() : request.id,
            source: change == "source" ? source(directory, document: Data("new".utf8)) : request.source,
            path: change == "path" ? "references/other.txt" : request.path
        )
        #expect(throws: SkillResourceDraft.Failure.changedSource) {
            try SkillResourceDraft.requireLoaded(loaded, for: other)
        }
    }

    @Test("Source checks include exact document bytes, directory and override identity",
          arguments: ["document", "directory", "override", "skillID"])
    func currentSourceMustRemainExact(_ change: String) throws {
        let directory = URL(fileURLWithPath: "/temporary/skill-resource-draft")
        let opening = source(directory, document: Data("café".utf8))
        let current = SkillResourceDraft.SourceIdentity(
            skillID: change == "skillID" ? "other-skill" : opening.skillID,
            directory: change == "directory" ? directory.appending(path: "replaced") : directory,
            isOverride: change == "override",
            document: change == "document" ? Data("cafe\u{301}".utf8) : opening.document
        )
        #expect(throws: SkillResourceDraft.Failure.changedSource) {
            try SkillResourceDraft.requireSource(opening, current: current)
        }
    }

    @Test("A changed or missing edit target cannot overwrite the retained draft",
          arguments: ["bytes", "missing", "unreadable", "unloaded", "path"])
    func editRequiresSuccessfulLoadAndUnchangedBytes(_ change: String) throws {
        let request = SkillResourceDraft.Request(
            source: source(URL(fileURLWithPath: "/temporary/skill-resource-draft")),
            path: "references/text.txt"
        )
        let bytes = Data("café".utf8)
        let loaded = try SkillResourceDraft.Loaded(request: request, path: "references/text.txt", bytes: bytes)
        let current = change == "unreadable" ? nil : (change == "bytes" ? Data("cafe\u{301}".utf8) : bytes)
        #expect(throws: Error.self) {
            try SkillResourceDraft.requireSave(
                request: request, loaded: change == "unloaded" ? nil : loaded,
                target: target(request, exists: change != "missing",
                               path: change == "path" ? "references/other.txt" : nil),
                currentBytes: current
            )
        }
        #expect(loaded.bytes == bytes && Data(loaded.text.utf8) == bytes)
    }

    @Test("Creation accepts an absent resource and refuses an existing destination")
    func createDoesNotReplaceExistingResource() throws {
        let request = SkillResourceDraft.Request(
            source: source(URL(fileURLWithPath: "/temporary/skill-resource-draft")), path: nil
        )
        try SkillResourceDraft.requireSave(request: request, loaded: nil,
                                           target: target(request, exists: false), currentBytes: nil)
        #expect(throws: SkillResourceDraft.Failure.existingResource) {
            try SkillResourceDraft.requireSave(request: request, loaded: nil,
                                               target: target(request), currentBytes: nil)
        }
    }

    @Test("Original metadata paths are not text-resource creation targets", arguments: ["SKILL.md", "hanlin.json"])
    func canonicalMetadataPathsAreProtected(_ path: String) throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let metadata = try SkillResourceDraft.isPackageMetadata(normalizedPath: path, safeURL: nil, directory: directory)
        #expect(metadata)
        let request = SkillResourceDraft.Request(source: source(directory), path: nil)
        #expect(throws: SkillResourceDraft.Failure.packageMetadata) {
            try SkillResourceDraft.requireSave(request: request, loaded: nil,
                target: target(request, exists: false, path: path, metadata: metadata), currentBytes: nil)
        }
    }

    @Test("Real symlinks and hard links to package metadata cannot bypass metadata protection",
          arguments: ["symlink", "hardlink"])
    func actualMetadataAliasesAreProtected(_ kind: String) throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let metadata = directory.appending(path: "SKILL.md")
        let alias = directory.appending(path: "alias.txt")
        try Data("original metadata".utf8).write(to: metadata)
        if kind == "symlink" {
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: metadata)
        } else {
            try FileManager.default.linkItem(at: metadata, to: alias)
        }
        #expect(try SkillResourceDraft.isPackageMetadata(normalizedPath: "alias.txt",
                                                          safeURL: alias, directory: directory))
        #expect(try Data(contentsOf: metadata) == Data("original metadata".utf8))
    }

    @Test("An independent resource is not metadata merely because its bytes match")
    func equalContentIsNotFileIdentity() throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data("same content".utf8)
        let metadata = directory.appending(path: "hanlin.json")
        let resource = directory.appending(path: "resource.txt")
        try bytes.write(to: metadata)
        try bytes.write(to: resource)
        #expect(try !SkillResourceDraft.isPackageMetadata(normalizedPath: "resource.txt",
                                                           safeURL: resource, directory: directory))
    }

    @Test("Reload explicitly advances bytes and text together after a real resource replacement")
    func reloadRetainsOldDraftUntilSuccessfulRead() async throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "resource.txt")
        let request = SkillResourceDraft.Request(source: source(directory), path: "resource.txt")
        let original = Data("original\nשלום".utf8), latest = Data("latest\n中文".utf8)
        try original.write(to: file)
        let first = try await SkillResourceDraft.readAuthorizedText(request: request, path: "resource.txt", url: file)
        try latest.write(to: file, options: .atomic)
        #expect(throws: SkillResourceDraft.Failure.changedSource) {
            try SkillResourceDraft.requireSave(request: request, loaded: first,
                                               target: target(request), currentBytes: try Data(contentsOf: file))
        }
        #expect(first.bytes == original && Data(first.text.utf8) == original)
        let reloaded = try await SkillResourceDraft.readAuthorizedText(request: request, path: "resource.txt", url: file)
        #expect(reloaded.bytes == latest && Data(reloaded.text.utf8) == latest)
        try SkillResourceDraft.requireSave(request: request, loaded: reloaded,
                                           target: target(request), currentBytes: latest)
    }

    private actor ReadGate {
        private var opened = false
        private var continuation: CheckedContinuation<Void, Never>?
        func wait() async {
            if opened { return }
            await withCheckedContinuation { continuation = $0 }
        }
        func open() { opened = true; continuation?.resume(); continuation = nil }
    }

    @Test("A cancelled consumer cannot accept an otherwise valid filesystem result")
    func cancelledReadDoesNotReturnEditableBytes() async throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "resource.txt")
        let bytes = Data("unchanged".utf8)
        try bytes.write(to: file)
        let request = SkillResourceDraft.Request(source: source(directory), path: "resource.txt")
        let gate = ReadGate()
        let task = Task {
            await gate.wait()
            return try await SkillResourceDraft.readAuthorizedText(request: request, path: "resource.txt", url: file)
        }
        task.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: file) == bytes)
    }

    #if canImport(AI_Hanlin)
    @MainActor
    @Test("Original Store normalization cannot turn a resource-create request into a metadata write",
          arguments: ["references/../SKILL.md", "./hanlin.json", "references\\..\\SKILL.md"])
    func originalNormalizerMetadataAliasesStayBlocked(_ raw: String) throws {
        let directory = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = try #require(SkillStore.normalizeRelativePath(raw))
        #expect(try SkillResourceDraft.isPackageMetadata(normalizedPath: path, safeURL: nil, directory: directory))
    }

    @MainActor
    @Test("A real reopened Store keeps a disabled Skill, rejects a stale resource draft and accepts an explicit reload")
    func originalStoreReopenEditPreservesResourceAndMetadata() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "resource-draft")
        let path = "references/guide.txt"
        try store.saveCustomSkill(id: id, title: "Resource", description: "Resource", instructions: "Original instructions")
        try store.addOrUpdateTextResource(for: id, relativePath: path, content: "original\nשלום")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let directory = try #require(reopened.directoryURL(for: id))
        let document = try #require(reopened.markdownDocument(for: id))
        let identity = source(directory.standardizedFileURL.resolvingSymlinksInPath(), document: document.originalSource)
        let request = SkillResourceDraft.Request(source: identity, path: path)
        let url = try #require(reopened.safeResourceURL(for: id, relativePath: path))
        let initial = try await SkillResourceDraft.readAuthorizedText(request: request, path: path, url: url)
        try reopened.addOrUpdateTextResource(for: id, relativePath: path, content: "changed elsewhere")
        let changedURL = try #require(reopened.safeResourceURL(for: id, relativePath: path))
        #expect(throws: SkillResourceDraft.Failure.changedSource) {
            try SkillResourceDraft.requireSave(request: request, loaded: initial,
                target: target(request), currentBytes: try Data(contentsOf: changedURL))
        }
        #expect(try Data(contentsOf: changedURL) == Data("changed elsewhere".utf8))
        let reloaded = try await SkillResourceDraft.readAuthorizedText(request: request, path: path, url: changedURL)
        let currentDocument = try #require(reopened.markdownDocument(for: id))
        try SkillResourceDraft.requireSource(identity, current: source(
            directory.standardizedFileURL.resolvingSymlinksInPath(), document: currentDocument.originalSource
        ))
        try SkillResourceDraft.requireSave(request: request, loaded: reloaded,
            target: target(request), currentBytes: try Data(contentsOf: changedURL))
        try reopened.addOrUpdateTextResource(for: id, relativePath: path, content: "explicit saved draft\n中文")
        let final = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(!final.isSkillEnabled(id: id))
        #expect(final.markdownDocument(for: id)?.originalSource == document.originalSource)
        #expect(try Data(contentsOf: #require(final.safeResourceURL(for: id, relativePath: path)))
                == Data("explicit saved draft\n中文".utf8))
    }
    #endif
}
