import Foundation
import Observation
import SwiftData
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts

/// Discovery only. The SDK issues and revalidates every workspace handle.
struct HanlinWorkspaceRunEntry: Identifiable, Hashable {
    let rootConversationID: UUID
    let conversationTitle: String
    let run: HanlinAgentWorkspaceRun
    let temporary: Bool
    var id: String { rootConversationID.uuidString + "/" + run.id.uuidString + (temporary ? "/temporary" : "/saved") }
}

@MainActor
struct HanlinWorkspaceConversationOrigin {
    let conversation: ChatRecords
    let conversationID: UUID
    let owner: HanlinAppAgentSessionOwner
    let modelContext: ModelContext
    let temporary: Bool
}

@MainActor @Observable
final class HanlinWorkspaceBrowserCenter {
    let application: HanlinApplicationContext
    let profileID: UUID?
    let original: HanlinWorkspaceConversationOrigin?
    private(set) var entries: [HanlinWorkspaceRunEntry] = []
    private(set) var shelves: [HanlinWorkspaceShelf] = []
    private(set) var warnings: [String] = []
    var error: String?

    init(application: HanlinApplicationContext, profileID: UUID? = nil,
         original: HanlinWorkspaceConversationOrigin? = nil) {
        self.application = application; self.profileID = profileID; self.original = original
    }

    private func requireApplication() throws {
        guard HanlinApplicationContextRegistry.context(for: application.modelContainer) === application else {
            throw HanlinHostError.staleContext
        }
    }

    func refresh() {
        do {
            try requireApplication()
            var found: [HanlinWorkspaceRunEntry] = [], failures: [String] = []
            if let original {
                guard original.modelContext.container === application.modelContainer else { throw HanlinHostError.staleContext }
                let choices = try original.owner.agentWorkspaceRuns(conversation: original.conversation,
                    conversationID: original.conversationID, modelContext: original.modelContext,
                    temporary: original.temporary)
                found = choices.map { .init(rootConversationID: original.conversationID,
                    conversationTitle: original.conversation.name ?? "", run: $0, temporary: original.temporary) }
            } else {
                for conversation in try application.conversations() {
                    do {
                        found += try application.agentWorkspaceRuns(conversationID: conversation.id)
                            .filter { profileID == nil || $0.profileID == profileID }
                            .map { .init(rootConversationID: conversation.id, conversationTitle: conversation.title,
                                         run: $0, temporary: false) }
                    } catch { failures.append(conversation.title + ": " + error.localizedDescription) }
                }
            }
            entries = found
            var loaded: [HanlinWorkspaceShelf] = []
            // Runs in the same canonical conversation share its namespace. Avoid
            // replaying the entire history once per turn. Only skip after a handle
            // has succeeded, and deduplicate across roots by the SDK identity below.
            struct Origin: Hashable {
                let root: UUID
                let conversation: UUID
                let profile: UUID?
            }
            var admitted = Set<Origin>()
            var seen = Set<String>()
            for entry in found {
                do {
                    let origin = Origin(root: entry.rootConversationID, conversation: entry.run.conversationID,
                        profile: entry.run.profileID)
                    guard !admitted.contains(origin) else { continue }
                    let handle = try open(entry)
                    let key = handle.identity.storageIdentifier
                    guard !seen.contains(key) else { admitted.insert(origin); continue }
                    var center = shelves.first { $0.id == key && $0.entry == entry }?.center
                        ?? HanlinWorkspaceArtifactCenter(handle: handle)
                    center.refresh()
                    if center.error != nil, center.handle !== handle {
                        center = HanlinWorkspaceArtifactCenter(handle: handle)
                        center.refresh()
                    }
                    guard center.error == nil else {
                        failures.append(HanlinWorkspaceText.value("workspace.unavailable"))
                        continue
                    }
                    admitted.insert(origin)
                    seen.insert(key)
                    loaded.append(.init(entry: entry, center: center))
                } catch { failures.append(error.localizedDescription) }
            }
            shelves = loaded
            warnings = failures
            error = nil
        } catch { entries = []; shelves = []; warnings = []; self.error = error.localizedDescription }
    }

    func open(_ entry: HanlinWorkspaceRunEntry) throws -> HanlinAgentWorkspaceAccess {
        try requireApplication()
        guard entries.contains(entry) else { throw HanlinHostError.staleContext }
        if let original {
            guard entry.rootConversationID == original.conversationID, entry.temporary == original.temporary else {
                throw HanlinHostError.staleContext
            }
            return try original.owner.agentWorkspace(conversation: original.conversation,
                conversationID: original.conversationID, modelContext: original.modelContext,
                temporary: original.temporary, runID: entry.run.id)
        }
        guard !entry.temporary else { throw HanlinHostError.staleContext }
        return try application.agentWorkspace(conversationID: entry.rootConversationID, runID: entry.run.id)
    }
}

struct HanlinWorkspaceShelf: Identifiable {
    let entry: HanlinWorkspaceRunEntry
    let center: HanlinWorkspaceArtifactCenter
    let id: String

    @MainActor init(entry: HanlinWorkspaceRunEntry, center: HanlinWorkspaceArtifactCenter) {
        self.entry = entry
        self.center = center
        id = center.handle.identity.storageIdentifier
    }
}

struct HanlinWorkspaceArtifactGroup: Identifiable {
    let id: UUID
    let versions: [HanlinAgentArtifactDescriptor]
    var latestAllocatedVersion: UInt64 { versions.map(\.version).max() ?? 0 }
}

enum HanlinWorkspaceArtifactPresentation {
    static func groups(_ artifacts: [HanlinAgentArtifactDescriptor]) -> [HanlinWorkspaceArtifactGroup] {
        Dictionary(grouping: artifacts, by: \.id).map { id, versions in
            HanlinWorkspaceArtifactGroup(id: id, versions: versions.sorted {
                if $0.version != $1.version { return $0.version > $1.version }
                return $0.referenceID < $1.referenceID
            })
        }.sorted {
            let lhs = $0.versions.map(\.updatedAt).max() ?? .distantPast
            let rhs = $1.versions.map(\.updatedAt).max() ?? .distantPast
            return lhs == rhs ? $0.id.uuidString < $1.id.uuidString : lhs > rhs
        }
    }

    static func visibleGroups(_ artifacts: [HanlinAgentArtifactDescriptor], search: String,
                              showsRemoved: Bool) -> [HanlinWorkspaceArtifactGroup] {
        groups(artifacts.filter { showsRemoved || $0.removedAt == nil }).filter { group in
            search.isEmpty || group.versions.contains { item in
                [displayTitle(item), item.mimeType].contains { $0.localizedCaseInsensitiveContains(search) }
            }
        }
    }

    static func failureMessage(_ error: Error) -> String {
        if case HanlinHostError.storeConflict = error {
            return HanlinWorkspaceText.value("workspace.changed")
        }
        return HanlinWorkspaceText.value("workspace.actionUnavailable")
    }

    static func exceptionalReceipts(imports: [HanlinAgentArtifactFileReceipt],
                                    exports: [HanlinWorkspaceExportReceipt]) -> [HanlinAgentArtifactFileReceipt] {
        (imports + exports.map(\.receipt)).filter { $0.registrationError != nil || $0.publicationDurable == false }
    }

    static func receiptTitle(_ receipt: HanlinAgentArtifactFileReceipt) -> String {
        safeTitle(receipt.file.fileName, reference: receipt.artifact?.referenceID)
            ?? HanlinWorkspaceText.value("workspace.file")
    }

    static func displayTitle(_ artifact: HanlinAgentArtifactDescriptor) -> String {
        for candidate in [artifact.title, artifact.source.file?.fileName ?? ""] {
            if let title = safeTitle(candidate, reference: artifact.referenceID) { return title }
        }
        return UTType(mimeType: artifact.mimeType)?.localizedDescription ?? HanlinWorkspaceText.value("workspace.file")
    }

    private static func safeTitle(_ candidate: String, reference: String?) -> String? {
        let title = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard validFileName(title), !title.contains("ref_"),
              title.range(of: "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
                  options: .regularExpression) == nil else { return nil }
        if let reference, title.contains(reference) { return nil }
        return title
    }

    static func icon(_ artifact: HanlinAgentArtifactDescriptor) -> String {
        guard let type = UTType(mimeType: artifact.mimeType) else { return "doc" }
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "film" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .sourceCode) || type.conforms(to: .json) { return "chevron.left.forwardslash.chevron.right" }
        return type.conforms(to: .text) || type.conforms(to: .pdf) ? "doc.text" : "doc"
    }

    /// Availability hint only. The sealed SDK handle verifies ownership, index
    /// state and the original retained-file resolver verifies the actual bytes.
    static func previewFile(_ artifact: HanlinAgentArtifactDescriptor) -> NativeUIFileReference? {
        guard artifact.removedAt == nil, let file = artifact.source.file,
              (try? NativeUIRetainedFileResolver.validateChatReference(file)) != nil,
              (try? NativeUIRetainedFileResolver.validateMetadata(file)) != nil else { return nil }
        return file
    }

    static func suggestedFileName(_ artifact: HanlinAgentArtifactDescriptor) -> String {
        let title = displayTitle(artifact)
        let base = validFileName(title) ? title : "artifact"
        if !(base as NSString).pathExtension.isEmpty { return base }
        return base + "." + (UTType(mimeType: artifact.mimeType)?.preferredFilenameExtension ?? "bin")
    }

    nonisolated static func validFileName(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".."
            && !value.contains("/") && !value.contains("\\") && !value.contains("\0")
    }
}

struct HanlinWorkspaceExportReceipt: Identifiable {
    let originalReference: String
    let receipt: HanlinAgentArtifactExport
    var id: String { receipt.file.virtualPath }
}

/// UI snapshots and outstanding requests for one immutable issued handle.
/// Canonical bytes, versions, metadata CAS and tombstones stay in the original SDK.
@MainActor @Observable
final class HanlinWorkspaceArtifactCenter {
    let handle: HanlinAgentWorkspaceAccess
    private(set) var artifacts: [HanlinAgentArtifactDescriptor] = []
    private(set) var exports: [HanlinWorkspaceExportReceipt] = []
    private(set) var imports: [HanlinAgentArtifactFileReceipt] = []
    private(set) var pendingExports = Set<String>()
    private(set) var lastCreated: HanlinAgentArtifactDescriptor?
    private(set) var lastForgotten: String?
    private(set) var lastCleanedReferences: [String]?
    var error: String?

    init(handle: HanlinAgentWorkspaceAccess) { self.handle = handle }

    func refresh() {
        error = nil
        do { artifacts = try handle.artifacts(includeAllVersions: true, includeRemoved: true) }
        catch { artifacts = []; self.error = error.localizedDescription }
    }

    func artifact(_ reference: String) -> HanlinAgentArtifactDescriptor? {
        artifacts.first { $0.referenceID == reference }
    }

    func latestVersion(_ id: UUID) -> UInt64? { artifacts.filter { $0.id == id }.map(\.version).max() }

    private func active(_ reviewed: HanlinAgentArtifactDescriptor) throws -> HanlinAgentArtifactDescriptor {
        guard let current = try handle.artifact(reference: reviewed.referenceID), current.removedAt == nil,
              current.versionReference == reviewed.versionReference else { throw HanlinHostError.staleContext }
        return current
    }

    func read(_ reviewed: HanlinAgentArtifactDescriptor, offset: Int, limit: Int) async throws -> HanlinAgentArtifactDataSlice {
        _ = try active(reviewed)
        let slice = try await handle.read(reference: reviewed.referenceID, offset: offset, limit: limit)
        _ = try active(reviewed)
        return slice
    }

    func previewCopy(_ reviewed: HanlinAgentArtifactDescriptor) async throws -> HanlinWorkspacePreviewCopy {
        let current = try active(reviewed)
        let stream = try await handle.stream(reference: current.referenceID)
        let copy = try await HanlinWorkspacePreviewCopy.write(stream,
            name: HanlinWorkspaceArtifactPresentation.suggestedFileName(current))
        _ = try active(reviewed)
        return copy
    }

    @discardableResult
    func export(_ reviewed: HanlinAgentArtifactDescriptor, fileName: String) async throws -> HanlinAgentArtifactExport {
        guard pendingExports.insert(reviewed.referenceID).inserted else { throw HanlinHostError.duplicateInvocation }
        defer { pendingExports.remove(reviewed.referenceID); refresh() }
        _ = try active(reviewed)
        let receipt = try await handle.export(reference: reviewed.referenceID, fileName: fileName)
        // A completed file write with a later index error remains a completed
        // export. Preserve that original receipt and do not retry it implicitly.
        exports.append(.init(originalReference: reviewed.referenceID, receipt: receipt))
        return receipt
    }

    func create(_ data: Data, title: String, mimeType: String,
                versionOf: HanlinAgentArtifactDescriptor?, expectedLatestVersion: UInt64?,
                retention: HanlinAgentArtifactDescriptor.Retention) async throws {
        let result = try await handle.create(data, title: title, mimeType: mimeType,
            artifactID: versionOf?.id, expectedLatestVersion: expectedLatestVersion,
            retention: retention, dependencies: versionOf.map { [$0.versionReference] } ?? [])
        lastCreated = result
        refresh()
    }

    @discardableResult
    func importFile(_ selected: HanlinWorkspaceImportedFile, title: String, mimeType: String,
                    versionOf: HanlinAgentArtifactDescriptor?, expectedLatestVersion: UInt64?,
                    retention: HanlinAgentArtifactDescriptor.Retention) async throws -> HanlinAgentArtifactFileReceipt {
        let receipt = try await handle.importFile(selected.url, title: title, mimeType: mimeType,
            artifactID: versionOf?.id, expectedLatestVersion: expectedLatestVersion,
            retention: retention, dependencies: versionOf.map { [$0.versionReference] } ?? [])
        // Publication is an effect receipt even when the index CAS fails afterwards.
        // Keep the actual file/ACK, never retry the copy or pretend a version was saved.
        imports.append(receipt)
        if let artifact = receipt.artifact { lastCreated = artifact }
        refresh()
        return receipt
    }

    func update(_ reviewed: HanlinAgentArtifactDescriptor, title: String,
                retention: HanlinAgentArtifactDescriptor.Retention) throws {
        _ = try handle.update(reference: reviewed.referenceID, expectedMetadataRevision: reviewed.metadataRevision,
            title: title, retention: retention)
        refresh()
    }

    func forget(_ reviewed: HanlinAgentArtifactDescriptor) throws {
        try handle.forget(reference: reviewed.referenceID, expectedMetadataRevision: reviewed.metadataRevision)
        lastForgotten = reviewed.referenceID
        refresh()
    }

    func cleanUpExpiredCache() throws {
        lastCleanedReferences = try handle.cleanUpExpiredCache()
        refresh()
    }
}

struct HanlinWorkspaceImportedFile: Sendable {
    let url: URL
    let name: String
    let mimeType: String
    let byteCount: Int?

    /// This URL comes only from the native file importer. Store ownership is
    /// supplied later by the already issued workspace handle, never by this URL.
    @concurrent static func metadata(_ url: URL) async throws -> Self {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        try Task.checkCancellation()
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw HanlinHostError.invalidArguments }
        try Task.checkCancellation()
        return .init(url: url, name: url.lastPathComponent,
            mimeType: values.contentType?.preferredMIMEType ?? "application/octet-stream",
            byteCount: values.fileSize)
    }
}


/// Only tool payloads need a temporary file for Quick Look. Never register a preview
/// as a new artifact or leave a partial copy after cancellation or lost authority.
nonisolated final class HanlinWorkspacePreviewCopy: Identifiable, Sendable {
    let url: URL
    private init(url: URL) { self.url = url }
    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    @concurrent static func write(_ stream: AsyncThrowingStream<Data, Error>, name: String) async throws -> HanlinWorkspacePreviewCopy {
        guard HanlinWorkspaceArtifactPresentation.validFileName(name) else { throw HanlinHostError.invalidArguments }
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        let copy = HanlinWorkspacePreviewCopy(url: directory.appendingPathComponent(name, isDirectory: false))
        try Data().write(to: copy.url, options: [.withoutOverwriting, .completeFileProtection])
        let file = try FileHandle(forWritingTo: copy.url)
        do {
            for try await bytes in stream {
                try Task.checkCancellation()
                try file.write(contentsOf: bytes)
            }
            try Task.checkCancellation()
            try file.close()
            return copy
        } catch {
            try? file.close()
            throw error
        }
    }
}
