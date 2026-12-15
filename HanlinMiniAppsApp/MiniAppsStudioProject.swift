import Foundation
import HanlinPlatformContracts
import Observation

struct MiniAppsStudioSDK: Decodable, Sendable {
    struct Example: Decodable, Identifiable, Sendable {
        let id: String
        let engine: String
        let title: String
        let path: String
        let entry: String
    }
    struct Engine: Decodable, Sendable { let examples: [Example]? }
    let sdkRoot: String
    let engines: [String: Engine]
    var examples: [Example] {
        engines.values.flatMap { $0.examples ?? [] }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func load() async throws -> Self {
        let result = try await MiniAppAuthoringService.sdk()
        return try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(result))
    }
}

@MainActor @Observable
final class MiniAppsStudioProject {
    struct Authoring: Decodable {
        let engine: String?
        let entry: String?
        let sourceRoot: String?
    }

    let workspace: MiniAppsDeveloperWorkspace
    let authoringRoot: URL
    let engine: String
    private var draftID = UUID()
    private(set) var files: [MiniAppsDeveloperWorkspace.Entry] = []
    private(set) var document: MiniAppsDeveloperWorkspace.Document?
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    private(set) var version = 0
    private(set) var inspection: MiniAppsEditorInspection?
    private(set) var report: HanlinMiniAppAuthoringReport?
    private(set) var isBusy = false
    private(set) var helpError: String?
    var error: String?
    private(set) var conflict = false
    var selectedCompletion: String?
    var showsSuggestions = true
    var isDirty: Bool { document.map { !text.utf8.elementsEqual($0.text.utf8) } ?? false }
    var selectedPath: String? { document?.path }

    init(project: URL) throws {
        guard try project.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw MiniAppsDeveloperWorkspace.Failure.invalidPath
        }
        let outer = try MiniAppsDeveloperWorkspace(root: project)
        let outerAuthor = try JSONDecoder().decode(Authoring.self,
            from: outer.read("hanlin.authoring.json").original)
        workspace = try outerAuthor.sourceRoot.map {
            try MiniAppsDeveloperWorkspace(root: outer.url(for: $0, allowRoot: true))
        } ?? outer
        let hasInnerAuthor = FileManager.default.fileExists(atPath:
            workspace.root.appending(path: "hanlin.authoring.json").path)
        let innerAuthor = hasInnerAuthor ? try JSONDecoder().decode(Authoring.self,
            from: workspace.read("hanlin.authoring.json").original) : nil
        guard let selectedEngine = innerAuthor?.engine ?? outerAuthor.engine,
              ["expo", "nativescript", "scriptwidget"].contains(selectedEngine),
              let entry = innerAuthor?.entry ?? outerAuthor.entry else {
            throw MiniAppsDeveloperWorkspace.Failure.invalidPath
        }
        engine = selectedEngine
        // Retained original projects can build directly from their source root.
        // An outer-only descriptor must remain available to the canonical resolver.
        authoringRoot = innerAuthor?.entry != nil ? workspace.root : outer.root
        files = try workspace.sourceFiles()
        let initial = try workspace.read(entry)
        document = initial
        text = initial.text
    }

    func refreshFiles() throws { files = try workspace.sourceFiles() }

    func select(_ path: String) throws {
        try save()
        let next = try workspace.read(path)
        document = next
        text = next.text
        selection = NSRange(location: 0, length: 0)
        version += 1
        inspection = nil
        selectedCompletion = nil
        conflict = false
    }

    func moveSelectedFile(to destination: String) throws {
        try save()
        guard let original = document else { return }
        try workspace.move(original.path, to: destination)
        // Rebind immediately after the successful move. Calling select() here
        // would attempt a second save through the now-missing old path.
        document = .init(path: destination, text: original.text, original: original.original)
        inspection = nil
        report = nil
        selectedCompletion = nil
        conflict = false
        version += 1
        try refreshFiles()
    }

    func edited() {
        version += 1
        selectedCompletion = nil
        showsSuggestions = true
        report = nil
        guard let document else { return }
        do {
            if isDirty {
                try MiniAppsStudioDraft(id: draftID, projectPath: authoringRoot.path, path: document.path,
                    text: text, original: document.original, savedAt: .now).persist()
            } else {
                try MiniAppsStudioDraft.remove(draftID)
            }
        } catch { self.error = "The recovery draft could not be saved: " + error.localizedDescription }
    }

    func recover(_ draft: MiniAppsStudioDraft) throws {
        guard draft.projectPath == authoringRoot.path else { throw MiniAppsDeveloperWorkspace.Failure.invalidPath }
        let current = try workspace.read(draft.path)
        document = .init(path: draft.path, text: String(decoding: draft.original, as: UTF8.self), original: draft.original)
        text = draft.text
        draftID = draft.id
        conflict = current.original != draft.original
        selection = NSRange(location: 0, length: 0)
        version += 1
    }

    func save() throws {
        guard let document else { return }
        do {
            if isDirty {
                self.document = try workspace.save(text, document: document)
            } else if try workspace.read(document.path).original != document.original {
                throw MiniAppsDeveloperWorkspace.Failure.changedOnDisk
            }
            try MiniAppsStudioDraft.remove(draftID)
            conflict = false
        } catch MiniAppsDeveloperWorkspace.Failure.changedOnDisk {
            conflict = true
            throw MiniAppsDeveloperWorkspace.Failure.changedOnDisk
        }
    }

    func reloadAfterConflict(removeDraft: @MainActor (UUID) throws -> Void = MiniAppsStudioDraft.remove) throws {
        guard let path = document?.path else { return }
        let current = try workspace.read(path)
        document = current
        text = current.text
        report = nil
        version += 1
        try removeDraft(draftID)
        conflict = false
    }

    func saveConflictCopy() throws {
        guard let path = document?.path else { return }
        let ext = (path as NSString).pathExtension
        let relativeBase = (path as NSString).deletingPathExtension
        let copied = relativeBase + "-copy-" + UUID().uuidString.prefix(8)
            + (ext.isEmpty ? "" : "." + ext)
        try workspace.createFile(copied, text: text)
        document = try workspace.read(copied)
        try MiniAppsStudioDraft.remove(draftID)
        conflict = false
        try refreshFiles()
        version += 1
    }

    func inspect() async {
        guard let path = document?.path, ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains(URL(fileURLWithPath: path).pathExtension) else {
            inspection = nil
            return
        }
        let requestedVersion = version
        let source = text
        let position = min(selection.location, source.utf16.count)
        do {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: path, source: source,
                position: position, version: requestedVersion, completionName: selectedCompletion)
            let value = try JSONDecoder().decode(MiniAppsEditorInspection.self, from: JSONEncoder().encode(result))
            guard !Task.isCancelled, version == requestedVersion, document?.path == path else { return }
            inspection = value
            helpError = nil
        } catch is CancellationError {
        } catch {
            guard version == requestedVersion else { return }
            helpError = error.localizedDescription
        }
    }

    func apply(_ completion: MiniAppsEditorInspection.Completion) {
        guard let inspection, inspection.version == version, inspection.file == document?.path else { return }
        let source = text as NSString
        let position = min(selection.location, source.length)
        let range: NSRange
        if let start = completion.replacementStart, let length = completion.replacementLength,
           start >= 0, length >= 0, start + length <= source.length {
            range = NSRange(location: start, length: length)
        } else {
            range = MiniAppsEditorInspection.completionPrefixRange(in: source, at: position)
        }
        text = source.replacingCharacters(in: range, with: completion.insertText)
        selection = NSRange(location: range.location + completion.insertText.utf16.count, length: 0)
        edited()
        showsSuggestions = false
    }


    var visualInspection: MiniAppsEditorInspection? {
        guard let inspection, let path = selectedPath, inspection.version == version,
              inspection.file.utf8.elementsEqual(path.utf8) else { return nil }
        return inspection
    }

    func applyVisual(property: MiniAppsEditorInspection.VisualProperty,
                     value: RuntimeJSONValue, inspection snapshot: MiniAppsEditorInspection,
                     source original: String) async throws {
        guard !isBusy else { throw MiniAppsEditorInspection.VisualEditFailure.unsupported }
        guard let path = selectedPath, snapshot.file.utf8.elementsEqual(path.utf8), snapshot.version == version,
              text.utf8.elementsEqual(original.utf8) else {
            throw MiniAppsEditorInspection.VisualEditFailure.staleSource
        }
        let request = try snapshot.visualEditRequest(property: property, value: value,
                                                     source: original, engine: engine)
        let revision = version
        try await applyInspectedSourceEdit(file: path, source: original, version: revision, fetch: {
            // The same original language service rechecks the AST, declaration,
            // SDK identity and user value. It proposes an unsaved single-span edit.
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: path, source: original,
                position: property.start, version: revision, visualEdit: request)
            return try JSONDecoder().decode(MiniAppsEditorInspection.self,
                                            from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedVisualProposal(response, property: property,
                                                  source: original, engine: engine)
        })
    }

    /// Both visual consumers use the original source/version guards and the
    /// same recovery-draft, conflict and compare-before-save transaction.
    func applyInspectedSourceEdit<Response: Sendable>(
        file path: String, source original: String, version revision: Int,
        fetch: @MainActor () async throws -> Response,
        validate: @MainActor (Response) throws -> (source: String, caret: Int)
    ) async throws {
        guard !isBusy else { throw MiniAppsEditorInspection.VisualEditFailure.unsupported }
        guard version == revision, let currentPath = selectedPath,
              currentPath.utf8.elementsEqual(path.utf8), text.utf8.elementsEqual(original.utf8) else {
            throw MiniAppsEditorInspection.VisualEditFailure.staleSource
        }
        isBusy = true
        defer { isBusy = false }
        let response = try await fetch()
        try Task.checkCancellation()
        guard version == revision, let currentPath = selectedPath,
              currentPath.utf8.elementsEqual(path.utf8), text.utf8.elementsEqual(original.utf8) else {
            throw MiniAppsEditorInspection.VisualEditFailure.staleSource
        }
        let proposal = try validate(response)
        text = proposal.source
        selection = NSRange(location: proposal.caret, length: 0)
        edited()
        showsSuggestions = false
        // Preserve the original compare-before-save and recovery draft path.
        // A change on disk remains a recoverable conflict, never an overwrite.
        try save()
    }

    func validate() async {
        guard !isBusy else { return }
        isBusy = true
        report = nil
        defer { isBusy = false }
        do {
            try save()
            let revision = version
            let result = try await MiniAppAuthoringService.validate(project: authoringRoot, engine: engine)
            guard version == revision else {
                error = "The source changed during validation. Validate the current revision again."
                return
            }
            report = result
        } catch { self.error = error.localizedDescription }
    }

    func build() async -> URL? {
        guard !isBusy else { return nil }
        isBusy = true
        report = nil
        defer { isBusy = false }
        do {
            try save()
            let revision = version
            let result = try await MiniAppAuthoringService.build(project: authoringRoot, engine: engine)
            guard version == revision else {
                error = "The source changed during the build. Build the current revision before installing."
                return nil
            }
            report = result
            return result.succeeded ? result.archivePath.map { URL(fileURLWithPath: $0) } : nil
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }
}
