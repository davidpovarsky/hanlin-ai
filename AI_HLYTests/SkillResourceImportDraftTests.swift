import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif
#if canImport(AI_Hanlin)
import HanlinPlatformContracts
@testable import AI_Hanlin
#else
@testable import SkillResourceImportAcceptance
#endif

@Suite("Skill resource import review and original byte custody")
struct SkillResourceImportDraftTests {
    typealias Draft = SkillResourceImportDraft

    private func fixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("skill-import-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func source(_ root: URL, id: String = "café", override: Bool = false,
                        document: Data = Data("original SKILL.md".utf8)) -> SkillResourceDraft.SourceIdentity {
        .init(skillID: id, directory: root, isOverride: override, document: document)
    }

    private func request(_ root: URL) -> Draft.Request { .init(source: source(root), path: nil) }

    private func target(_ request: Draft.Request, path: String = "references/resource",
                        exists: Bool = false, metadata: Bool = false) -> SkillResourceDraft.Target {
        .init(source: request.source, path: path, exists: exists, isMetadata: metadata)
    }

    private func file(_ root: URL, name: String = "chosen.bin", bytes: Data = Data([0, 255, 13, 10])) throws -> URL {
        let url = root.appendingPathComponent(name)
        try bytes.write(to: url)
        return url
    }

    @Test("Actual capture preserves arbitrary bytes without text conversion",
          arguments: [Data(), Data(0...255), Data("שלום\n中文\ncafé / cafe\u{301}\n😀".utf8),
                      Data([0, 0, 255, 0, 128]), Data([0xEF, 0xBB, 0xBF, 10]),
                      Data(repeating: 173, count: 1_048_577)])
    func capturesCompleteFileBytes(_ bytes: Data) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try file(root, bytes: bytes)
        let selected = try await Draft.capture(original)
        #expect(selected.name == "chosen.bin")
        #expect(selected.fingerprint.kind == .file)
        #expect(selected.fingerprint.byteCount == Int64(bytes.count))
        #expect(selected.fingerprint.entryCount == 1)
        #expect(try Data(contentsOf: selected.payloadURL) == bytes)
        #expect(try Draft.fingerprint(at: selected.payloadURL) == selected.fingerprint)
        #expect(try Data(contentsOf: original) == bytes)
    }

    @Test("Folders retain hidden bytes, nested Unicode names and empty directories")
    func capturesCompleteDirectory() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("תיקייה")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("空/empty"),
                                                 withIntermediateDirectories: true)
        try Data([0, 255, 0]).write(to: folder.appendingPathComponent(".hidden"))
        try Data("שלום 😀".utf8).write(to: folder.appendingPathComponent("空/guide.txt"))
        let selected = try await Draft.capture(folder)
        #expect(selected.fingerprint.kind == .directory)
        #expect(selected.fingerprint.entryCount == 5)
        #expect(selected.fingerprint.byteCount == 3 + Int64(Data("שלום 😀".utf8).count))
        #expect(try Data(contentsOf: selected.payloadURL.appendingPathComponent(".hidden")) == Data([0, 255, 0]))
        #expect(FileManager.default.fileExists(atPath: selected.payloadURL.appendingPathComponent("空/empty").path))
        #expect(try Draft.fingerprint(at: folder) == selected.fingerprint)
    }

    @Test("Witnesses include framed names, directories and exact binary content",
          arguments: ["name", "binary", "emptyDirectory", "hidden"])
    func distinctTreesDoNotShareAReview(_ change: String) throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("first"), second = root.appendingPathComponent("second")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: false)
        try Data([1, 2]).write(to: first.appendingPathComponent("a:\nשלום"))
        try Data([1, 2]).write(to: second.appendingPathComponent("a:\nשלום"))
        #expect(try Draft.fingerprint(at: first) == Draft.fingerprint(at: second))
        switch change {
        case "name":
            try FileManager.default.moveItem(at: second.appendingPathComponent("a:\nשלום"),
                                             to: second.appendingPathComponent("a:\n中文"))
        case "binary": try Data([2, 1]).write(to: second.appendingPathComponent("a:\nשלום"))
        case "emptyDirectory":
            try FileManager.default.createDirectory(at: second.appendingPathComponent("empty"), withIntermediateDirectories: false)
        default: try Data().write(to: second.appendingPathComponent(".hidden"))
        }
        #expect(try Draft.fingerprint(at: first) != Draft.fingerprint(at: second))
    }

    @Test("Directory enumeration order does not change the exact witness")
    func creationOrderDoesNotAffectFingerprint() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let names = ["z", "שלום", "a", ".hidden", "文"]
        let first = root.appendingPathComponent("first"), second = root.appendingPathComponent("second")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: false)
        for name in names { try Data(name.utf8).write(to: first.appendingPathComponent(name)) }
        for name in names.reversed() { try Data(name.utf8).write(to: second.appendingPathComponent(name)) }
        #expect(try Draft.fingerprint(at: first) == Draft.fingerprint(at: second))
    }

    @Test("Changing or removing the external selected file does not change reviewed captured bytes")
    func externalSourceMutationCannotReplaceCapturedContent() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try file(root)
        let selected = try await Draft.capture(original)
        try FileManager.default.removeItem(at: original)
        try Data("different external file".utf8).write(to: original)
        #expect(try Data(contentsOf: selected.payloadURL) == Data([0, 255, 13, 10]))
        #expect(try Draft.fingerprint(at: selected.payloadURL) == selected.fingerprint)
    }

    @Test("Selected links and special filesystem nodes are rejected without reading their targets",
          arguments: ["rootLink", "nestedLink", "brokenLink", "fifo"])
    func unsupportedNodesCannotBecomeCapturedResources(_ kind: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let external = try file(root, name: "untouched", bytes: Data("untouched".utf8))
        let chosen = root.appendingPathComponent("chosen")
        if kind == "nestedLink" {
            try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: false)
            try FileManager.default.createSymbolicLink(at: chosen.appendingPathComponent("link"), withDestinationURL: external)
        } else if kind == "fifo" {
            #if canImport(Darwin)
            #expect(chosen.path.withCString { mkfifo($0, 0o600) } == 0)
            #else
            Issue.record("The actual special-node case requires the native Darwin gate.")
            return
            #endif
        } else {
            try FileManager.default.createSymbolicLink(at: chosen, withDestinationURL:
                kind == "brokenLink" ? root.appendingPathComponent("missing") : external)
        }
        await #expect(throws: Draft.Failure.unsupportedNode) { try await Draft.capture(chosen) }
        #expect(try Data(contentsOf: external) == Data("untouched".utf8))
    }

    @Test("Review distinguishes a missing target, an existing file and an existing folder",
          arguments: ["absent", "file", "directory"])
    func reviewUsesTheActualDestinationKind(_ kind: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let selected = try await Draft.capture(file(root))
        let req = request(root), destination = root.appendingPathComponent("destination")
        if kind == "file" { try Data("existing".utf8).write(to: destination) }
        if kind == "directory" { try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false) }
        let current = target(req, exists: kind != "absent")
        let review = try await Draft.inspect(request: req, selection: selected, enteredPath: "./references/resource",
            target: current, safeURL: kind == "absent" ? nil : destination)
        #expect(review.replacesExisting == (kind != "absent"))
        #expect(review.normalizedPath == "references/resource")
        #expect(review.matches(request: req, selection: selected, enteredPath: "./references/resource"))
        if kind != "absent" { #expect(review.destination?.kind == (kind == "file" ? .file : .directory)) }
        try Draft.requireCommit(review, request: req, selection: selected, target: current,
                                safeURL: kind == "absent" ? nil : destination)
    }

    @Test("Exact destination changes invalidate replacement approval",
          arguments: ["fileBytes", "deleted", "createdFile", "createdDirectory", "hiddenBytes", "removedChild"])
    func destinationChangesRequireAnotherReview(_ change: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let selected = try await Draft.capture(file(root))
        let req = request(root), destination = root.appendingPathComponent("destination")
        let wasAbsent = change.hasPrefix("created")
        let wasDirectory = change == "hiddenBytes" || change == "removedChild"
        if wasDirectory {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
            try Data("old".utf8).write(to: destination.appendingPathComponent(".child"))
        } else if !wasAbsent { try Data("old".utf8).write(to: destination) }
        let review = try await Draft.inspect(request: req, selection: selected, enteredPath: "references/resource",
            target: target(req, exists: !wasAbsent), safeURL: wasAbsent ? nil : destination)
        switch change {
        case "deleted": try FileManager.default.removeItem(at: destination)
        case "createdDirectory": try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        case "hiddenBytes": try Data("new".utf8).write(to: destination.appendingPathComponent(".child"))
        case "removedChild": try FileManager.default.removeItem(at: destination.appendingPathComponent(".child"))
        default: try Data("new".utf8).write(to: destination, options: .atomic)
        }
        let exists = FileManager.default.fileExists(atPath: destination.path)
        #expect(throws: Draft.Failure.changedDestination) {
            try Draft.requireCommit(review, request: req, selection: selected,
                                    target: target(req, exists: exists), safeURL: exists ? destination : nil)
        }
    }

    @Test("The private captured snapshot is checked again before the original mutation",
          arguments: ["bytes", "deleted", "link"])
    func alteredPrivateSnapshotCannotBeImported(_ change: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let external = try file(root)
        let selected = try await Draft.capture(external), req = request(root)
        let review = try await Draft.inspect(request: req, selection: selected, enteredPath: "references/resource",
                                            target: target(req), safeURL: nil)
        if change == "bytes" { try Data([1, 2, 3, 4]).write(to: selected.payloadURL) }
        else {
            try FileManager.default.removeItem(at: selected.payloadURL)
            if change == "link" {
                try FileManager.default.createSymbolicLink(at: selected.payloadURL, withDestinationURL: external)
            }
        }
        #expect(throws: (any Error).self) {
            try Draft.requireCommit(review, request: req, selection: selected, target: target(req), safeURL: nil)
        }
        #expect(try Data(contentsOf: external) == Data([0, 255, 13, 10]))
    }

    @Test("Request, source, selected bytes and exact destination text cannot borrow an earlier review",
          arguments: ["request", "unicodeID", "directory", "override", "document", "normalizedPath", "selection", "enteredPath"])
    func reviewIdentityIsExact(_ change: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try file(root), selected = try await Draft.capture(original), req = request(root)
        let review = try await Draft.inspect(request: req, selection: selected, enteredPath: "references/café",
                                            target: target(req, path: "references/café"), safeURL: nil)
        if change == "enteredPath" {
            #expect(!review.matches(request: req, selection: selected, enteredPath: "references/cafe\u{301}"))
            return
        }
        var currentRequest = req
        var currentSelection = selected
        var currentTarget = target(req, path: "references/café")
        switch change {
        case "request": currentRequest = request(root)
        case "unicodeID": currentRequest = .init(id: req.id, source: source(root, id: "cafe\u{301}"), path: nil)
        case "directory": currentRequest = .init(id: req.id, source: source(root.appendingPathComponent("other")), path: nil)
        case "override": currentRequest = .init(id: req.id, source: source(root, override: true), path: nil)
        case "document": currentRequest = .init(id: req.id, source: source(root, document: Data("different".utf8)), path: nil)
        case "normalizedPath": currentTarget = target(req, path: "references/cafe\u{301}")
        default: currentSelection = try await Draft.capture(original)
        }
        #expect(throws: (any Error).self) {
            try Draft.requireCommit(review, request: currentRequest, selection: currentSelection,
                                    target: currentTarget, safeURL: nil)
        }
    }

    @Test("Original metadata identity protects both root paths and real aliases",
          arguments: ["SKILL.md", "hanlin.json", "hardlink", "symlink"])
    func originalMetadataAliasesCannotBeImportTargets(_ kind: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let selected = try await Draft.capture(file(root))
        let metadata = root.appendingPathComponent("SKILL.md")
        try Data("original metadata".utf8).write(to: metadata)
        let alias = root.appendingPathComponent("alias")
        let isAlias = kind == "hardlink" || kind == "symlink"
        if kind == "hardlink" { try FileManager.default.linkItem(at: metadata, to: alias) }
        if kind == "symlink" { try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: metadata) }
        let path = isAlias ? "alias" : kind
        let protected = try SkillResourceDraft.isPackageMetadata(
            normalizedPath: path, safeURL: isAlias ? alias : nil, directory: root)
        #expect(protected)
        let req = request(root)
        await #expect(throws: SkillResourceDraft.Failure.packageMetadata) {
            try await Draft.inspect(request: req, selection: selected, enteredPath: path,
                                    target: target(req, path: path, exists: isAlias, metadata: protected),
                                    safeURL: isAlias ? alias : nil)
        }
        #expect(try Data(contentsOf: metadata) == Data("original metadata".utf8))
    }

    @Test("Immutable picker tickets reject old completion while cancellation remains distinct",
          arguments: ["oldTicket", "newRequest", "retired", "cancellation"])
    func pickerAttemptsCannotReplaceEachOther(_ change: String) throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let req = request(root), ticket = Draft.PickerTicket(request: req)
        #expect(ticket.isCurrent(for: req, active: ticket))
        switch change {
        case "oldTicket":
            let newerTicket = Draft.PickerTicket(request: req)
            let oldTicketIsCurrent: Bool = ticket.isCurrent(for: req, active: newerTicket)
            #expect(!oldTicketIsCurrent)
        case "newRequest":
            #expect(!ticket.isCurrent(for: request(root), active: ticket))
        case "retired":
            #expect(!ticket.isCurrent(for: req, active: nil))
        default:
            #expect(Draft.isPickerCancellation(CocoaError(.userCancelled)))
            #expect(!Draft.isPickerCancellation(CocoaError(.fileReadNoSuchFile)))
            #expect(!Draft.isPickerCancellation(NSError(domain: "AnotherDomain", code: NSUserCancelledError)))
        }
    }

    private actor Gate {
        private var opened = false
        private var waiter: CheckedContinuation<Void, Never>?
        func wait() async {
            if opened { return }
            await withCheckedContinuation { waiter = $0 }
        }
        func open() { opened = true; waiter?.resume(); waiter = nil }
    }

    @Test("Cancelled capture returns no accepted selection and leaves the selected source untouched")
    func cancellationCannotProduceAnAcceptedSnapshot() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try file(root), gate = Gate()
        let task = Task {
            await gate.wait()
            return try await Draft.capture(original)
        }
        task.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: original) == Data([0, 255, 13, 10]))
    }

    @Test("A pending actual reader retains snapshot ownership after the UI releases its reference")
    func pendingReaderOwnsItsSnapshot() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        var selected: Draft.Selection? = try await Draft.capture(file(root))
        let payload = try #require(selected?.payloadURL)
        let expected = try #require(selected?.fingerprint)
        weak var weakSelection = selected
        let gate = Gate()
        let reader = pendingReader(selection: try #require(selected), gate: gate)
        selected = nil
        #expect(weakSelection != nil)
        #expect(FileManager.default.fileExists(atPath: payload.path))
        await gate.open()
        #expect(try await reader.value == expected)
        #expect(try Data(contentsOf: root.appendingPathComponent("chosen.bin")) == Data([0, 255, 13, 10]))
    }

    private func pendingReader(selection: Draft.Selection, gate: Gate) -> Task<Draft.Fingerprint, any Error> {
        Task.detached {
            await gate.wait()
            return try Draft.fingerprint(at: selection.payloadURL)
        }
    }

    @MainActor
    @Test("Original import presentation ignores late results and keeps failed installation retryable")
    func originalPresentationOwnsAttemptsAndRetry() {
        let state = SkillImportPresentationState()
        let first = state.beginInspection()
        state.inspectionCancelled(attempt: first)
        let second = state.beginInspection()
        #expect(!state.preparePreview(attempt: first))
        state.inspectionFailed(attempt: first, message: "old error")
        #expect(state.errorMessage == nil)
        #expect(state.preparePreview(attempt: second))
        #expect(state.beginInstallation() == second)
        state.installationFailed(attempt: second, message: "actual error")
        #expect(state.errorMessage == "actual error")
        #expect(state.beginInstallation() == second)
        #expect(state.finishInstallation(attempt: second, message: "saved"))
        state.invalidate()
        #expect(!state.finishInstallation(attempt: second, message: "late"))
        #expect(state.successMessage == nil)
    }

    @Test("An absent or unreadable target is never guessed from a contradictory resolver result",
          arguments: ["emptyPath", "existingWithoutURL", "missingWithURL", "editingRequest"])
    func invalidOriginalTargetResultsFailClosed(_ change: String) async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try file(root), selected = try await Draft.capture(original)
        var req = request(root)
        if change == "editingRequest" { req = .init(source: source(root), path: "references/resource") }
        let current = target(req, path: change == "emptyPath" ? "" : "references/resource",
                             exists: change == "existingWithoutURL")
        await #expect(throws: (any Error).self) {
            try await Draft.inspect(request: req, selection: selected, enteredPath: current.path,
                                    target: current, safeURL: change == "missingWithURL" ? original : nil)
        }
    }

    @Test("After a conflict, explicit review advances the destination while preserving captured input")
    func anotherReviewAcceptsTheCurrentTargetWithoutDiscardingSelection() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let selected = try await Draft.capture(file(root))
        let req = request(root), destination = try file(root, name: "destination", bytes: Data("old".utf8))
        let current = target(req, exists: true)
        let first = try await Draft.inspect(request: req, selection: selected, enteredPath: "references/resource",
                                           target: current, safeURL: destination)
        try Data("new".utf8).write(to: destination)
        #expect(throws: Draft.Failure.changedDestination) {
            try Draft.requireCommit(first, request: req, selection: selected, target: current, safeURL: destination)
        }
        let second = try await Draft.inspect(request: req, selection: selected, enteredPath: "references/resource",
                                            target: current, safeURL: destination)
        #expect(second.selectionID == first.selectionID)
        #expect(second.selectionFingerprint == first.selectionFingerprint)
        try Draft.requireCommit(second, request: req, selection: selected, target: current, safeURL: destination)
        #expect(try Data(contentsOf: destination) == Data("new".utf8))
    }

    #if canImport(AI_Hanlin)
    @MainActor
    @Test("Actual original Store reopen/import/replace preserves disabled Skill metadata and binary resource bytes",
          arguments: ["file", "directory"])
    func originalStoreImportsReopensAndReplacesOnlyAfterFreshReview(_ kind: String) async throws {
        let root = try fixture(), external = try fixture()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: external)
        }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "resource-import")
        try store.saveCustomSkill(id: id, title: "Import", description: "Import", instructions: "Original instructions")
        try store.setSkillEnabledPersisting(id: id, enabled: false)
        let chosen: URL
        if kind == "directory" {
            chosen = external.appendingPathComponent("folder")
            try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: false)
            try Data([0, 255, 1]).write(to: chosen.appendingPathComponent(".binary"))
        } else { chosen = try file(external, bytes: Data([0, 255, 1])) }
        let captured = try await Draft.capture(chosen)
        let reopened = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let directory = try #require(reopened.directoryURL(for: id)).standardizedFileURL.resolvingSymlinksInPath()
        let document = try #require(reopened.markdownDocument(for: id)).originalSource
        let identity = source(directory, id: id.rawValue, document: document)
        let req = Draft.Request(source: identity, path: nil)
        let path = try #require(SkillStore.normalizeRelativePath("./references/resource"))
        let emptyTarget = SkillResourceDraft.Target(source: identity, path: path, exists: false, isMetadata: false)
        let first = try await Draft.inspect(request: req, selection: captured, enteredPath: "./references/resource",
                                           target: emptyTarget, safeURL: reopened.safeResourceURL(for: id, relativePath: path))
        try Draft.requireCommit(first, request: req, selection: captured, target: emptyTarget, safeURL: nil)
        try reopened.addResourceFile(for: id, relativePath: path, sourceFileURL: captured.payloadURL)
        let installed = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let imported = try #require(installed.safeResourceURL(for: id, relativePath: path))
        #expect(try Draft.fingerprint(at: imported) == captured.fingerprint)
        #expect(!installed.isSkillEnabled(id: id))
        #expect(installed.markdownDocument(for: id)?.originalSource == document)
        let existing = SkillResourceDraft.Target(source: identity, path: path, exists: true, isMetadata: false)
        let replace = try await Draft.inspect(request: req, selection: captured, enteredPath: path,
                                             target: existing, safeURL: imported)
        let alteredPath = kind == "directory" ? path + "/.binary" : path
        try installed.addOrUpdateTextResource(for: id, relativePath: alteredPath, content: "changed elsewhere")
        let changed = try #require(installed.safeResourceURL(for: id, relativePath: path))
        #expect(throws: Draft.Failure.changedDestination) {
            try Draft.requireCommit(replace, request: req, selection: captured, target: existing, safeURL: changed)
        }
        let approved = try await Draft.inspect(request: req, selection: captured, enteredPath: path,
                                              target: existing, safeURL: changed)
        try Draft.requireCommit(approved, request: req, selection: captured, target: existing, safeURL: changed)
        try installed.addResourceFile(for: id, relativePath: path, sourceFileURL: captured.payloadURL)
        let final = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        #expect(try Draft.fingerprint(at: #require(final.safeResourceURL(for: id, relativePath: path))) == captured.fingerprint)
        #expect(final.markdownDocument(for: id)?.originalSource == document)
        #expect(!final.isSkillEnabled(id: id))
    }

    @MainActor
    @Test("Original normalization turns spelling aliases into an existing destination review",
          arguments: ["./references/data.bin", "references/x/../data.bin", "references\\data.bin"])
    func originalNormalizerPreservesCollisionReview(_ entered: String) async throws {
        let root = try fixture(), external = try fixture()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: external)
        }
        let store = SkillStore(rootDirectoryURL: root, onCatalogChange: {})
        let id = try HanlinSkillID(validating: "resource-import")
        try store.saveCustomSkill(id: id, title: "Import", description: "Import", instructions: "Original")
        try store.addOrUpdateTextResource(for: id, relativePath: "references/data.bin", content: "existing")
        let directory = try #require(store.directoryURL(for: id))
        let document = try #require(store.markdownDocument(for: id))
        let identity = source(directory.standardizedFileURL.resolvingSymlinksInPath(),
                              id: id.rawValue, document: document.originalSource)
        let req = Draft.Request(source: identity, path: nil)
        let normalized = try #require(SkillStore.normalizeRelativePath(entered))
        let existingURL = try #require(store.safeResourceURL(for: id, relativePath: normalized))
        let selected = try await Draft.capture(file(external))
        let current = SkillResourceDraft.Target(source: identity, path: normalized, exists: true,
            isMetadata: try SkillResourceDraft.isPackageMetadata(normalizedPath: normalized,
                                                                safeURL: existingURL, directory: directory))
        let review = try await Draft.inspect(request: req, selection: selected, enteredPath: entered,
                                            target: current, safeURL: existingURL)
        #expect(review.replacesExisting)
        #expect(review.normalizedPath == "references/data.bin")
        #expect(try Data(contentsOf: existingURL) == Data("existing".utf8))
    }
    #endif
}
