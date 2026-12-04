import Foundation
import CryptoKit
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
private final class WorkspaceUIAuthorityFixture {
    let context: HanlinHostCallContext
    var active = true
    var validate: (@MainActor () throws -> Void)?
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        try validate?()
        return context
    }
}

/// Real original-store unit fixtures, not OS/UI screenshot or provider execution evidence.
@MainActor
@Suite("Workspace UI preserves version identity and original handle authority")
struct HanlinAgentWorkspaceUITests {
    private func fixture() throws -> (HanlinHostCallContext, ToolResultStore, WorkspaceUIAuthorityFixture, HanlinWorkspaceArtifactCenter) {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "workspace-ui-tests", account: UUID().uuidString,
                workspace: "test", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let store = ToolResultStore(workspace: try #require(context.agentWorkspace))
        let authority = WorkspaceUIAuthorityFixture(context)
        let handle = try HanlinAgentWorkspaceAccess(context: context, store: store) { try authority.resolve() }
        return (context, store, authority, HanlinWorkspaceArtifactCenter(handle: handle))
    }

    private func descriptor(owner: HanlinAgentWorkspaceIdentity, id: UUID = UUID(), version: UInt64 = 1,
                            reference: String = "ref_" + String(repeating: "a", count: 32),
                            title: String = "Report", removedAt: Date? = nil,
                            file: NativeUIFileReference? = nil) -> HanlinAgentArtifactDescriptor {
        .init(id: id, version: version, referenceID: reference, owner: owner, title: title,
            mimeType: file?.mimeType ?? "text/plain", byteCount: file?.byteCount ?? 0,
            sha256: file?.sha256 ?? String(repeating: "0", count: 64),
            source: file.map { .hostFile($0) } ?? .toolResult(reference), removedAt: removedAt)
    }

    @Test func versionsKeepDistinctReferencesAndRemovedAllocationOrder() throws {
        let (context, store, _, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace), id = UUID()
        let first = descriptor(owner: owner, id: id)
        let second = descriptor(owner: owner, id: id, version: 2,
            reference: "ref_" + String(repeating: "b", count: 32), removedAt: .now)
        let groups = HanlinWorkspaceArtifactPresentation.groups([first, second])
        #expect(groups.count == 1 && groups[0].latestAllocatedVersion == 2)
        #expect(groups[0].versions.map(\.referenceID) == [second.referenceID, first.referenceID])
        #expect(groups[0].versions.filter { $0.removedAt == nil }.map(\.version) == [1])
    }

    @Test func librarySearchKeepsVersionsAndNeverUsesInternalReferences() throws {
        let (context, store, _, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        let original = descriptor(owner: owner, title: "דו״ח")
        let later = descriptor(owner: owner, id: original.id, version: 2, reference: "ref_later", title: "Report")
        let removed = descriptor(owner: owner, id: original.id, version: 3, reference: "ref_removed", removedAt: .now)
        let all = [original, removed, later]
        let matches = HanlinWorkspaceArtifactPresentation.visibleGroups(all, search: "דו״ח", showsRemoved: false)
        #expect(matches.count == 1)
        #expect(matches.first?.versions.map(\.version) == [2, 1])
        #expect(HanlinWorkspaceArtifactPresentation.visibleGroups(all, search: "ref_later", showsRemoved: true).isEmpty)
        #expect(HanlinWorkspaceArtifactPresentation.visibleGroups(all, search: "", showsRemoved: true)
            .first?.versions.map(\.version) == [3, 2, 1])
        let internalName = "report-" + UUID().uuidString + ".txt"
        let opaque = descriptor(owner: owner, title: internalName)
        #expect(HanlinWorkspaceArtifactPresentation.displayTitle(opaque) != internalName)
        #expect(!HanlinWorkspaceArtifactPresentation.suggestedFileName(opaque).contains(internalName))
    }

    @Test func previewCopiesOriginalBytesWithoutRegisteringAnotherArtifact() async throws {
        let (_, store, authority, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let bytes = Data(repeating: 42, count: 131_073)
        try await center.create(bytes, title: "Report", mimeType: "application/octet-stream",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let artifact = try #require(center.lastCreated)
        let copy = try await center.previewCopy(artifact)
        #expect(try Data(contentsOf: copy.url) == bytes)
        #expect(try center.handle.artifacts().count == 1)
        #expect(center.exports.isEmpty)
        authority.active = false
        do { _ = try await center.previewCopy(artifact); Issue.record("Revoked preview succeeded") }
        catch HanlinHostError.staleContext { }
    }

    @Test func previewHintDoesNotExposeTombstonesOrUnmanagedPaths() throws {
        let (context, store, _, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        let file = NativeUIFileReference(virtualPath: "AgentArtifacts/" + UUID().uuidString + "/report.txt",
            fileName: "report.txt", mimeType: "text/plain", byteCount: 0,
            sha256: String(repeating: "0", count: 64), agentWorkspace: owner)
        #expect(HanlinWorkspaceArtifactPresentation.previewFile(descriptor(owner: owner, file: file)) == file)
        #expect(HanlinWorkspaceArtifactPresentation.previewFile(descriptor(owner: owner, removedAt: .now, file: file)) == nil)
        var unmanaged = file; unmanaged.virtualPath = "Other/report.txt"
        #expect(HanlinWorkspaceArtifactPresentation.previewFile(descriptor(owner: owner, file: unmanaged)) == nil)
        #expect(HanlinWorkspaceArtifactPresentation.previewFile(descriptor(owner: owner)) == nil)
    }

    @Test func suggestedExportNamesNeverSelectAnotherPath() throws {
        let (context, store, _, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        for value in ["../outside", "/absolute", "dir\\file", "\0", ".", "..", ""] {
            #expect(!HanlinWorkspaceArtifactPresentation.validFileName(value))
            let suggested = HanlinWorkspaceArtifactPresentation.suggestedFileName(descriptor(owner: owner, title: value))
            #expect(HanlinWorkspaceArtifactPresentation.validFileName(suggested))
        }
        #expect(HanlinWorkspaceArtifactPresentation.suggestedFileName(descriptor(owner: owner, title: "שלום.txt")) == "שלום.txt")
    }

    @Test func originalWriterEnforcesReviewedMetadataAndVersionCASAfterRemoval() async throws {
        let (_, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await center.create(Data("first".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let first = try #require(center.lastCreated)
        try await center.create(Data("second".utf8), title: "Original", mimeType: "text/plain",
            versionOf: first, expectedLatestVersion: 1, retention: .durable)
        let second = try #require(center.lastCreated)
        try center.update(first, title: "Renamed", retention: .durable)
        #expect(throws: HanlinHostError.storeConflict) {
            try center.update(first, title: "Stale edit", retention: .durable)
        }
        try center.forget(second)
        #expect(center.artifact(second.referenceID)?.removedAt != nil)
        #expect(center.latestVersion(first.id) == 2)
        try await center.create(Data("third".utf8), title: "Original", mimeType: "text/plain",
            versionOf: first, expectedLatestVersion: 2, retention: .durable)
        #expect(center.lastCreated?.version == 3 && center.artifacts.count == 3)
        #expect(store.fullPayload(for: first.referenceID) == "first")
    }

    @Test func originalPreviewBridgeRejectsForeignMetadataAndRevokedHandle() async throws {
        let (context, store, authority, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let (other, otherStore, _, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: otherStore.directory) }
        let access = NativeUIRetainedFileAccess.workspace(center.handle)
        var file = NativeUIFileReference(virtualPath: "AgentArtifacts/" + UUID().uuidString + "/fixture.txt",
            fileName: "fixture.txt", mimeType: "text/plain", byteCount: 0,
            sha256: String(repeating: "0", count: 64), agentWorkspace: other.agentWorkspace)
        do { _ = try await access.resolve(file); Issue.record("Foreign file metadata granted UI access") }
        catch NativeUIRetainedFileResolver.Failure.untrustedReference { }
        file.agentWorkspace = context.agentWorkspace
        authority.active = false
        do { _ = try await access.resolve(file); Issue.record("A revoked original handle granted preview access") }
        catch HanlinHostError.staleContext { }
    }

    @Test func byteReaderReportsActualRangeAndRejectsRemovedVersion() async throws {
        let (_, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let bytes = Data("שלום".utf8)
        try await center.create(bytes, title: "Hebrew", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let artifact = try #require(center.lastCreated)
        let partial = try await center.read(artifact, offset: 0, limit: 1)
        #expect(partial.data == bytes.prefix(1) && partial.totalBytes == bytes.count && partial.hasMore)
        #expect(String(data: partial.data, encoding: .utf8) == nil)
        let whole = try await center.read(artifact, offset: 0, limit: Int.max)
        #expect(String(data: whole.data, encoding: .utf8) == "שלום" && !whole.hasMore)
        try center.forget(artifact)
        do { _ = try await center.read(artifact, offset: 0, limit: 1); Issue.record("Removed version was read by UI") }
        catch HanlinHostError.staleContext { }
    }

    @Test func restoreCreatesNewVersionAndRejectsStaleReviewWithoutLosingReceipt() async throws {
        let (context, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await center.create(Data("original".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let first = try #require(center.lastCreated)
        try await center.create(Data("newer".utf8), title: "Newer", mimeType: "text/plain",
            versionOf: first, expectedLatestVersion: 1, retention: .durable)
        let receipt = try await center.restore(first, expectedLatestVersion: 2)
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        let restored = try #require(receipt.artifact)
        #expect(center.lastCreated == restored && restored.id == first.id && restored.version == 3)
        #expect(center.restores.count == 1 && center.restores.first?.originalReference == first.referenceID)
        #expect(center.restores.first?.receipt == receipt && center.pendingRestores.isEmpty)
        #expect(try await center.read(restored, offset: 0, limit: Int.max).data == Data("original".utf8))
        do {
            _ = try await center.restore(first, expectedLatestVersion: 2)
            Issue.record("A repeated stale restore created another version")
        } catch HanlinHostError.storeConflict { }
        center.refresh()
        #expect(center.restores.count == 1 && center.artifacts.count == 3 && center.pendingRestores.isEmpty)
        try center.forget(first)
        do {
            _ = try await center.restore(first, expectedLatestVersion: 3)
            Issue.record("UI restored a removed source")
        } catch HanlinHostError.staleContext { }
        #expect(center.restores.first?.receipt == receipt && center.latestVersion(first.id) == 3)
    }

    @Test func publishedRestoreRemainsInLibraryWarningsAfterAuthorityRetires() async throws {
        let (context, store, authority, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await center.create(Data("real restored bytes".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let first = try #require(center.lastCreated)
        let root = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents, scope: .agent, context: context)
        let leaf = HanlinWorkspaceArtifactPresentation.suggestedFileName(first)
        authority.validate = {
            if let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
                for case let url as URL in files where url.lastPathComponent == leaf {
                    if FileManager.default.fileExists(atPath: url.path) { throw HanlinHostError.staleContext }
                }
            }
        }
        let receipt = try await center.restore(first, expectedLatestVersion: 1)
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        center.refresh()
        #expect(receipt.artifact == nil && receipt.registrationError != nil)
        #expect(center.artifacts.isEmpty && center.lastCreated == first && center.pendingRestores.isEmpty)
        let warnings = HanlinWorkspaceArtifactPresentation.exceptionalReceipts(
            imports: center.imports, exports: center.exports, restores: center.restores)
        #expect(warnings == [receipt] && center.restores.first?.receipt == receipt)
        #expect(try Data(contentsOf: published) == Data("real restored bytes".utf8))
        #expect(try store.artifacts().count == 1)
    }

    @Test(arguments: ["import", "export", "restore"])
    func browserRefreshPreservesPublicationWarningsAcrossRenameAndReissue(operation: String) async throws {
        let (context, store, authority, initial) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        let run = HanlinAgentWorkspaceRun(id: UUID(), conversationID: owner.conversationID,
            profileID: nil, profileName: nil, rowID: nil, isDelegated: false)
        var entry = HanlinWorkspaceRunEntry(rootConversationID: owner.conversationID,
            conversationTitle: "Original conversation", run: run, temporary: true)
        var current = initial.handle
        var applicationActive = true, discoveryAvailable = true, openingAvailable = true
        let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {
            guard applicationActive else { throw HanlinHostError.staleContext }
        }, discoveringEntries: {
            guard discoveryAvailable else { throw HanlinHostError.staleContext }
            return ([entry], [])
        }, openingEntry: { _ in
            guard openingAvailable else { throw HanlinHostError.staleContext }
            return current
        })
        browser.refresh()
        let center = try #require(browser.shelves.first?.center)
        try await center.create(Data("retained source".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let original = try #require(center.lastCreated)
        let source = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: source) }
        try Data("imported bytes".utf8).write(to: source)
        let leaf = operation == "restore" ? HanlinWorkspaceArtifactPresentation.suggestedFileName(original)
            : operation == "import" ? source.lastPathComponent : "exported.txt"
        let root = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents, scope: .agent, context: context)
        authority.validate = {
            if let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
                for case let url as URL in files where url.lastPathComponent == leaf {
                    if FileManager.default.fileExists(atPath: url.path) { throw HanlinHostError.staleContext }
                }
            }
        }
        let receipt: HanlinAgentArtifactFileReceipt
        switch operation {
        case "import":
            let selected = try await HanlinWorkspaceImportedFile.metadata(source)
            receipt = try await center.importFile(selected,
                title: "Imported", mimeType: "text/plain", versionOf: nil,
                expectedLatestVersion: nil, retention: .durable)
        case "export": receipt = try await center.export(original, fileName: leaf)
        default: receipt = try await center.restore(original, expectedLatestVersion: 1)
        }
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        #expect(receipt.artifact == nil && receipt.registrationError != nil)
        #expect(browser.publicationWarnings.map(\.receipt) == [receipt])
        #expect(browser.publicationWarnings.allSatisfy { $0.handle == nil })
        let originalHandle = current
        authority.validate = nil; authority.active = false
        current = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        entry = .init(rootConversationID: entry.rootConversationID, conversationTitle: "Renamed conversation",
            run: run, temporary: true)
        browser.refresh()
        #expect(browser.shelves.first?.center === center && browser.shelves.first?.entry.conversationTitle == "Renamed conversation")
        #expect(center.handle === current && center.handle !== originalHandle)
        #expect(browser.publicationWarnings.map(\.receipt) == [receipt])
        #expect(browser.publicationWarnings.allSatisfy { $0.handle === current })
        #expect(throws: HanlinHostError.staleContext) { _ = try originalHandle.artifacts() }
        #expect(try await center.read(original, offset: 0, limit: Int.max).data == Data("retained source".utf8))
        openingAvailable = false
        browser.refresh()
        #expect(browser.shelves.isEmpty && browser.publicationWarnings.map(\.receipt) == [receipt])
        #expect(browser.publicationWarnings.allSatisfy { $0.handle == nil })
        discoveryAvailable = false
        browser.refresh()
        #expect(browser.publicationWarnings.map(\.receipt) == [receipt] && browser.error != nil)
        #expect(browser.publicationWarnings.allSatisfy { $0.handle == nil })
        discoveryAvailable = true; openingAvailable = true
        current = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        browser.refresh()
        #expect(browser.shelves.first?.center === center && browser.publicationWarnings.allSatisfy { $0.handle === current })
        let (_, foreignStore, _, foreignCenter) = try fixture()
        defer { try? FileManager.default.removeItem(at: foreignStore.directory) }
        #expect(throws: HanlinHostError.staleContext) { try center.reissue(foreignCenter.handle) }
        #expect(center.handle === current && browser.publicationWarnings.map(\.receipt) == [receipt])
        applicationActive = false
        browser.refresh()
        #expect(browser.shelves.isEmpty && browser.publicationWarnings.isEmpty)
        applicationActive = true
        browser.refresh()
        #expect(browser.shelves.first?.center !== center && browser.publicationWarnings.isEmpty)
        let expected = Data((operation == "import" ? "imported bytes" : "retained source").utf8)
        #expect(try Data(contentsOf: published) == expected)
        #expect(try store.artifacts().count == 1)
    }

    @Test func inFlightReadKeepsItsOriginalAuthorityWhenCenterIsReissued() async throws {
        let (context, store, authority, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await center.create(Data("original authority".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let original = try #require(center.lastCreated)
        let replacement = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        authority.validate = {
            authority.validate = nil
            try center.reissue(replacement)
            authority.active = false
        }
        do {
            _ = try await center.read(original, offset: 0, limit: Int.max)
            Issue.record("Reissuing the center authorized a read started with a retired handle")
        } catch HanlinHostError.staleContext { }
        #expect(center.handle === replacement)
        #expect(try await center.read(original, offset: 0, limit: Int.max).data == Data("original authority".utf8))
    }

    @Test func publishedRestoreReceiptArrivesAfterActualBrowserReissue() async throws {
        let (context, store, authority, initial) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        let run = HanlinAgentWorkspaceRun(id: UUID(), conversationID: owner.conversationID,
            profileID: nil, profileName: nil, rowID: nil, isDelegated: false)
        let entry = HanlinWorkspaceRunEntry(rootConversationID: owner.conversationID,
            conversationTitle: "Original", run: run, temporary: true)
        var current = initial.handle
        let replacement = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
            discoveringEntries: { ([entry], []) }, openingEntry: { _ in current })
        browser.refresh()
        let center = try #require(browser.shelves.first?.center)
        try await center.create(Data("real restored bytes".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let original = try #require(center.lastCreated)
        let root = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents, scope: .agent, context: context)
        let leaf = HanlinWorkspaceArtifactPresentation.suggestedFileName(original)
        authority.validate = {
            if let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
                for case let url as URL in files where url.lastPathComponent == leaf {
                    if FileManager.default.fileExists(atPath: url.path) {
                        authority.validate = nil; authority.active = false
                        current = replacement
                        browser.refresh()
                        throw HanlinHostError.staleContext
                    }
                }
            }
        }
        let receipt = try await center.restore(original, expectedLatestVersion: 1)
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        #expect(receipt.artifact == nil && receipt.registrationError != nil)
        #expect(browser.shelves.first?.center === center && center.handle === replacement)
        #expect(browser.publicationWarnings.map(\.receipt) == [receipt])
        #expect(browser.publicationWarnings.first?.handle === replacement)
        #expect(try Data(contentsOf: published) == Data("real restored bytes".utf8))
        #expect(try store.artifacts().count == 1)
    }

    @Test func recordedRunRouteOpensOnlyTheExactDiscoveredRootAndRun() async throws {
        let (context, store, authority, initial) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await initial.create(Data("original run artifact".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let artifact = try #require(initial.lastCreated)
        let owner = try #require(context.agentWorkspace)
        let run = HanlinAgentWorkspaceRun(id: UUID(), conversationID: owner.conversationID,
            profileID: nil, profileName: nil, rowID: nil, isDelegated: false)
        let selected = HanlinWorkspaceRunEntry(rootConversationID: owner.conversationID,
            conversationTitle: "Selected", run: run, temporary: true)
        let foreignRoot = HanlinWorkspaceRunEntry(rootConversationID: UUID(),
            conversationTitle: "Foreign root", run: run, temporary: true)
        let otherRun = HanlinWorkspaceRunEntry(rootConversationID: owner.conversationID,
            conversationTitle: "Other run", run: .init(id: UUID(), conversationID: owner.conversationID,
                profileID: nil, profileName: nil, rowID: nil, isDelegated: false), temporary: true)
        var opened: [HanlinWorkspaceRunEntry] = []
        let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
            discoveringEntries: { ([foreignRoot, otherRun, selected], []) }, openingEntry: { entry in
                _ = try authority.resolve()
                opened.append(entry)
                return initial.handle
            }, recordedRun: .init(rootConversationID: selected.rootConversationID, runID: run.id))
        browser.refresh()
        #expect(browser.entries == [selected] && opened == [selected] && browser.shelves.count == 1)
        let center = try #require(browser.shelves.first?.center)
        #expect(try await center.read(artifact, offset: 0, limit: Int.max).data == Data("original run artifact".utf8))
        #expect(throws: HanlinHostError.staleContext) { _ = try browser.open(foreignRoot) }
        #expect(throws: HanlinHostError.staleContext) { _ = try browser.open(otherRun) }
        #expect(opened == [selected])
        authority.active = false
        browser.refresh()
        #expect(browser.shelves.isEmpty && !browser.warnings.isEmpty)
        #expect(throws: HanlinHostError.staleContext) { _ = try browser.open(selected) }
        #expect(try store.artifacts().count == 1)
    }

    @Test(arguments: [false, true])
    func recordedRunRouteNeverFallsBackForUnknownRunOrForeignRoot(foreignRoot: Bool) throws {
        let (context, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let owner = try #require(context.agentWorkspace)
        let run = HanlinAgentWorkspaceRun(id: UUID(), conversationID: owner.conversationID,
            profileID: nil, profileName: nil, rowID: nil, isDelegated: false)
        let entry = HanlinWorkspaceRunEntry(rootConversationID: owner.conversationID,
            conversationTitle: "Available original run", run: run, temporary: true)
        let selection = HanlinWorkspaceRecordedRun(
            rootConversationID: foreignRoot ? UUID() : entry.rootConversationID,
            runID: foreignRoot ? run.id : UUID())
        var opens = 0
        let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
            discoveringEntries: { ([entry], []) }, openingEntry: { _ in
                opens += 1
                return center.handle
            }, recordedRun: selection)
        browser.refresh()
        #expect(browser.entries.isEmpty && browser.shelves.isEmpty && browser.error != nil && opens == 0)
        #expect(throws: HanlinHostError.staleContext) { _ = try browser.open(entry) }
        #expect(opens == 0 && browser.publicationWarnings.isEmpty)
    }

    @Test func importedDraftReadsMetadataAndCopiesCurrentBytesOnlyOnSave() async throws {
        let (context, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("שלום.txt")
        try Data("old".utf8).write(to: source)
        let selected = try await HanlinWorkspaceImportedFile.metadata(source)
        #expect(selected.url == source && selected.byteCount == 3)
        #expect(center.imports.isEmpty && center.artifacts.isEmpty)
        let current = Data("actual bytes at Save".utf8)
        try current.write(to: source)
        let receipt = try await center.importFile(selected, title: "Current", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        let artifact = try #require(receipt.artifact)
        #expect(receipt.registrationError == nil && receipt.file.byteCount == current.count)
        #expect(center.imports == [receipt] && center.lastCreated == artifact)
        let read = try await center.read(artifact, offset: 0, limit: Int.max)
        #expect(read.data == current)
    }

    @Test func fileRemovedAfterSelectionDoesNotCreateAnImportReceiptFromCachedBytes() async throws {
        let (_, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("removed.txt")
        try Data("do not cache this payload".utf8).write(to: source)
        let selected = try await HanlinWorkspaceImportedFile.metadata(source)
        try FileManager.default.removeItem(at: source)
        do {
            _ = try await center.importFile(selected, title: "Removed", mimeType: "text/plain",
                versionOf: nil, expectedLatestVersion: nil, retention: .durable)
            Issue.record("Import used cached data after its selected source disappeared")
        } catch { }
        #expect(center.imports.isEmpty && center.artifacts.isEmpty && center.lastCreated == nil)
    }

    @Test func publishedImportSurvivesVersionConflictWithoutPhantomVersionOrReplay() async throws {
        let (context, store, _, center) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try await center.create(Data("one".utf8), title: "Versioned", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let first = try #require(center.lastCreated)
        try await center.create(Data("two".utf8), title: "Versioned", mimeType: "text/plain",
            versionOf: first, expectedLatestVersion: 1, retention: .durable)
        let second = try #require(center.lastCreated)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("conflicted.txt")
        let bytes = Data("published despite the concurrent version".utf8)
        try bytes.write(to: source)
        let selected = try await HanlinWorkspaceImportedFile.metadata(source)
        let receipt = try await center.importFile(selected, title: "Conflicted", mimeType: "text/plain",
            versionOf: first, expectedLatestVersion: 1, retention: .durable)
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        #expect(receipt.artifact == nil && receipt.registrationError != nil)
        #expect(center.imports == [receipt] && center.lastCreated == second && center.artifacts.count == 2)
        #expect(try Data(contentsOf: published) == bytes)
        let preview = try await NativeUIRetainedFileAccess.workspace(center.handle).resolve(receipt.file)
        #expect(preview == published)
        center.refresh()
        #expect(center.imports == [receipt] && center.latestVersion(first.id) == 2)
    }
}
