import CryptoKit
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
#if HANLIN_ARTIFACT_TEXT_LOADING_COMPONENT
@testable import ArtifactTextLoadingComponent
#else
@testable import AI_Hanlin
#endif

@MainActor
@Suite("Load an original artifact version into an editable text draft")
struct HanlinWorkspaceArtifactTextLoadingTests {
    private typealias Loading = HanlinWorkspaceArtifactTextLoading

    @Test(arguments: ["", "שלום\nمرحبا", "e\u{301} é", "first\r\nsecond\r\n", "👩‍💻\0tail", "\u{FEFF}BOM text"])
    func completeUTF8PreservesEveryByte(_ text: String) throws {
        let bytes = Data(text.utf8), source = descriptor(bytes)
        let loaded = try Loading.verifiedText(.init(data: bytes, offset: 0, totalBytes: bytes.count), source: source)
        #expect(loaded.utf8.elementsEqual(bytes))
    }

    @Test(arguments: [0, 1, 65_537])
    func originalReadIsCalledOnceWithCompleteBounds(_ count: Int) async throws {
        let marker = NSObject(), bytes = Data(repeating: 65, count: count)
        let request = try makeRequest(bytes, marker: marker), source = request.source
        var calls = 0
        let loaded = try await Loading.load(request) { offset, limit in
            calls += 1
            #expect(offset == 0 && limit == max(1, count))
            return .init(data: bytes, offset: offset, totalBytes: source.byteCount)
        }
        #expect(calls == 1)
        #expect(loaded.utf8.elementsEqual(bytes))
    }

    @Test(arguments: ["offset", "truncated", "total", "oversized"])
    func partialOrMismatchedRangesNeverBecomeDrafts(_ fixture: String) throws {
        let bytes = Data("complete".utf8), source = descriptor(bytes)
        let slice: HanlinAgentArtifactDataSlice
        switch fixture {
        case "offset": slice = .init(data: bytes, offset: 1, totalBytes: bytes.count)
        case "truncated": slice = .init(data: bytes.dropLast(), offset: 0, totalBytes: bytes.count)
        case "total": slice = .init(data: bytes, offset: 0, totalBytes: bytes.count + 1)
        default: slice = .init(data: bytes + Data([0]), offset: 0, totalBytes: bytes.count)
        }
        #expect(throws: Loading.Failure.incompleteRead) { try Loading.verifiedText(slice, source: source) }
    }

    @Test func completeButChangedBytesAreRejected() throws {
        let source = descriptor(Data("before".utf8)), changed = Data("after!".utf8)
        #expect(throws: Loading.Failure.changedContent) {
            try Loading.verifiedText(.init(data: changed, offset: 0, totalBytes: changed.count), source: source)
        }
    }

    @Test(arguments: [Data([0xff]), Data([0xc3]), Data([0xed, 0xa0, 0x80])])
    func invalidUTF8IsNotReplacedLossily(_ bytes: Data) throws {
        #expect(throws: Loading.Failure.invalidUTF8) {
            try Loading.verifiedText(.init(data: bytes, offset: 0, totalBytes: bytes.count), source: descriptor(bytes))
        }
    }

    @Test(arguments: ["metadata", "removed", "version", "hash", "reference", "workspace"])
    func refreshedOriginalSourceMustRetainItsVersionAndScope(_ fixture: String) throws {
        let marker = NSObject(), bytes = Data("source".utf8), request = try makeRequest(bytes, marker: marker)
        let original = request.source
        let owner = fixture == "workspace"
            ? HanlinAgentWorkspaceIdentity(app: original.owner.app, account: original.owner.account,
                workspace: "another", space: original.owner.space, conversationID: original.owner.conversationID,
                profileID: original.owner.profileID, isTemporary: original.owner.isTemporary)
            : original.owner
        let currentReference = fixture == "reference" ? "ref_" + String(repeating: "b", count: 32) : original.referenceID
        let current = HanlinAgentArtifactDescriptor(id: original.id,
            version: fixture == "version" ? 2 : original.version, metadataRevision: 2,
            referenceID: currentReference,
            owner: owner, title: "New metadata title", mimeType: original.mimeType,
            byteCount: original.byteCount, sha256: fixture == "hash" ? String(repeating: "0", count: 64) : original.sha256,
            source: .toolResult(currentReference), removedAt: fixture == "removed" ? .now : nil)
        try current.validate()
        #expect(request.matchesSource(current) == (fixture == "metadata"))
        #expect(!request.matchesSource(nil))
    }

    @Test(arguments: ["draft", "file", "center", "mode", "request"])
    func lateCompletionRequiresTheSameDraftAndPresentation(_ change: String) throws {
        let marker = NSObject(), other = NSObject(), bytes = Data("selected".utf8)
        let request = try makeRequest(bytes, marker: marker, draft: "kept draft")
        let context = Loading.Presentation(center: ObjectIdentifier(change == "center" ? other : marker),
            modeID: change == "mode" ? "version/other" : request.presentation.modeID)
        #expect(request.accepts(activeID: request.id, presentation: request.presentation,
                                draft: "kept draft", usesFile: false))
        #expect(!request.accepts(activeID: change == "request" ? UUID() : request.id,
            presentation: context, draft: change == "draft" ? "new edit" : "kept draft", usesFile: change == "file"))
    }

    @Test func canonicallyEquivalentTextIsStillADifferentDraftOrContext() throws {
        let marker = NSObject(), bytes = Data("selected".utf8)
        let request = try makeRequest(bytes, marker: marker, draft: "e\u{301}")
        #expect("e\u{301}" == "é")
        #expect(!request.matches(presentation: request.presentation, draft: "é", usesFile: false))
        let decomposed = Loading.Presentation(center: ObjectIdentifier(marker), modeID: "e\u{301}")
        let composed = Loading.Presentation(center: ObjectIdentifier(marker), modeID: "é")
        #expect(decomposed != composed)
        let owner = request.source.owner
        let a = HanlinAgentWorkspaceIdentity(app: owner.app, account: owner.account, workspace: "e\u{301}",
            space: owner.space, conversationID: owner.conversationID, profileID: owner.profileID, isTemporary: owner.isTemporary)
        let b = HanlinAgentWorkspaceIdentity(app: owner.app, account: owner.account, workspace: "é",
            space: owner.space, conversationID: owner.conversationID, profileID: owner.profileID, isTemporary: owner.isTemporary)
        let first = descriptor(bytes, owner: a)
        let scoped = try Loading.Request(presentation: request.presentation, source: first, draft: "")
        let other = HanlinAgentArtifactDescriptor(id: first.id, version: first.version, referenceID: first.referenceID,
            owner: b, title: first.title, mimeType: first.mimeType, byteCount: first.byteCount, sha256: first.sha256,
            source: first.source)
        #expect(!scoped.matchesSource(other))
    }

    @Test func cancellationBeforeLoadingDoesNotRead() async throws {
        let marker = NSObject(), request = try makeRequest(Data(), marker: marker)
        var calls = 0
        let task = Task { @MainActor in
            try await Loading.load(request) { _, _ in
                calls += 1
                return .init(data: Data(), offset: 0, totalBytes: 0)
            }
        }
        task.cancel()
        do { _ = try await task.value; Issue.record("A cancelled request returned editable text") }
        catch is CancellationError { }
        #expect(calls == 0)
    }

    @Test func cancellationRejectsALateNoncancellableReadResult() async throws {
        let marker = NSObject(), bytes = Data("late result".utf8), gate = SuspendedArtifactTextRead()
        let request = try makeRequest(bytes, marker: marker)
        let task = Task { @MainActor in try await Loading.load(request) { _, _ in await gate.read() } }
        await gate.waitUntilRead()
        task.cancel()
        gate.finish(.init(data: bytes, offset: 0, totalBytes: bytes.count))
        do { _ = try await task.value; Issue.record("A retired read returned editable text") }
        catch is CancellationError { }
        #expect(gate.calls == 1)
    }

    @Test func changedDraftRejectsACompletedReadWithoutDiscardingTheEdit() async throws {
        let marker = NSObject(), bytes = Data("selected version".utf8), gate = SuspendedArtifactTextRead()
        let request = try makeRequest(bytes, marker: marker, draft: "opening draft")
        var draft = request.openingDraft.value
        let task = Task { @MainActor in try await Loading.load(request) { _, _ in await gate.read() } }
        await gate.waitUntilRead()
        draft = "user edited while loading"
        gate.finish(.init(data: bytes, offset: 0, totalBytes: bytes.count))
        let loaded = try await task.value
        #expect(loaded.utf8.elementsEqual(bytes))
        #expect(!request.accepts(activeID: request.id, presentation: request.presentation, draft: draft, usesFile: false))
        #expect(draft == "user edited while loading")
    }

    @Test func readFailureIsPropagatedWithoutRetryOrReplacement() async throws {
        enum ReadFailure: Error { case unavailable }
        let marker = NSObject(), request = try makeRequest(Data("selected".utf8), marker: marker, draft: "retained")
        var calls = 0
        do {
            _ = try await Loading.load(request) { _, _ in calls += 1; throw ReadFailure.unavailable }
            Issue.record("Failed original read returned text")
        } catch ReadFailure.unavailable { }
        #expect(calls == 1 && request.openingDraft.value == "retained")
    }

#if !HANLIN_ARTIFACT_TEXT_LOADING_COMPONENT
    /// Original App/Store acceptance, deliberately excluded from the component gate.
    @Test func originalStoreReopensLoadsEditsAndCreatesAVersionWithoutChangingTheSource() async throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "artifact-text-edit-tests", account: UUID().uuidString,
                workspace: "test", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let center = HanlinWorkspaceArtifactCenter(handle: access)
        let initial = Data("שלום\nOriginal text\n".utf8)
        try await center.create(initial, title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let first = try #require(center.lastCreated)

        let reopenedStore = ToolResultStore(workspace: owner)
        let reopenedAccess = try HanlinAgentWorkspaceAccess(context: context, store: reopenedStore) { context }
        let reopened = HanlinWorkspaceArtifactCenter(handle: reopenedAccess)
        reopened.refresh()
        let selected = try #require(reopened.artifact(first.referenceID))
        let mode = HanlinWorkspaceArtifactEditorMode.version(selected, expectedLatestVersion: 1)
        let request = try Loading.Request(presentation: .init(center: ObjectIdentifier(reopened), modeID: mode.id),
            source: selected, draft: "")
        let loaded = try await Loading.load(request) { offset, limit in
            try await reopened.read(selected, offset: offset, limit: limit)
        }
        #expect(loaded.utf8.elementsEqual(initial))
        #expect(request.matchesSource(try reopened.handle.artifact(reference: selected.referenceID)))
        let edited = Data((loaded + "Edited\n").utf8)
        try await reopened.create(edited, title: selected.title, mimeType: selected.mimeType,
            versionOf: selected, expectedLatestVersion: 1, retention: selected.retention)
        let next = try #require(reopened.lastCreated)
        #expect(next.id == first.id && next.version == 2 && next.dependencies == [first.versionReference])
        #expect(try await reopened.read(first, offset: 0, limit: Int.max).data == initial)
        #expect(try await reopened.read(next, offset: 0, limit: Int.max).data == edited)
        let thirdStore = ToolResultStore(workspace: owner)
        #expect(try thirdStore.artifact(reference: next.referenceID)?.version == 2)
    }
#endif

    private func makeRequest(_ bytes: Data, marker: NSObject, draft: String = "") throws -> Loading.Request {
        try .init(presentation: .init(center: ObjectIdentifier(marker), modeID: "version/selected"),
                  source: descriptor(bytes), draft: draft)
    }

    private func descriptor(_ bytes: Data, owner: HanlinAgentWorkspaceIdentity? = nil) -> HanlinAgentArtifactDescriptor {
        let reference = "ref_" + String(repeating: "a", count: 32)
        return .init(id: UUID(), version: 1, referenceID: reference,
            owner: owner ?? .init(app: "text-loading-tests", account: "test", workspace: "selected",
                space: "test", conversationID: UUID(), profileID: nil, isTemporary: true),
            title: "Selected text", mimeType: "text/plain", byteCount: bytes.count,
            sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
            source: .toolResult(reference))
    }
}

/// A controlled suspended read of the actual slice value type. It substitutes
/// no Store, authority, access handle or production editor in this component gate.
@MainActor
private final class SuspendedArtifactTextRead {
    private var pending: CheckedContinuation<HanlinAgentArtifactDataSlice, Never>?
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var calls = 0

    func read() async -> HanlinAgentArtifactDataSlice {
        await withCheckedContinuation { continuation in
            pending = continuation
            calls += 1
            let started = waiting
            waiting.removeAll()
            started.forEach { $0.resume() }
        }
    }

    func waitUntilRead() async {
        if calls > 0 { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func finish(_ slice: HanlinAgentArtifactDataSlice) {
        let continuation = pending
        pending = nil
        continuation?.resume(returning: slice)
    }
}
