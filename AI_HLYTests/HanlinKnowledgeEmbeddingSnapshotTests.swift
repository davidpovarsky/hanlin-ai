import Foundation
import Testing

#if !HANLIN_KNOWLEDGE_PUBLICATION_COMPONENT
@testable import AI_Hanlin
#endif

@Suite("Knowledge save and indexing admission")
struct HanlinKnowledgeEmbeddingSnapshotTests {
    private typealias Snapshot = HanlinKnowledgeEmbeddingSnapshot
    private enum RecordIdentity {}
    private enum OtherRecordIdentity {}
    private enum ContextIdentity {}
    private enum OtherContextIdentity {}
    private enum CommitFailure: Error, Equatable { case expected }

    enum BindingChange: CaseIterable, Sendable {
        case recordID, recordInstance, context, missingContext
    }

    struct CountCase: Sendable {
        let chunks: Int
        let embeddings: Int
    }

    private struct Fixture {
        let recordID = UUID()
        let modelID = UUID()
        let runID = UUID()

        var binding: Snapshot.Binding {
            .init(recordID: recordID, recordIdentity: ObjectIdentifier(RecordIdentity.self),
                  contextIdentity: ObjectIdentifier(ContextIdentity.self))
        }

        var baseline: Snapshot.DraftBaseline {
            .init(binding: binding, content: "original")
        }

        var draft: Snapshot.DraftState {
            .init(binding: binding, presentedBinding: binding,
                  persistedContent: "original", visibleContent: "original", isLiveRecord: true)
        }

        var snapshot: Snapshot {
            .init(runID: runID, binding: binding, content: "original", modelID: modelID)
        }

        var current: Snapshot.CurrentState {
            .init(activeRunID: runID, binding: binding, presentedBinding: binding,
                  persistedContent: "original", visibleContent: "original",
                  selectedModelID: modelID, isLiveRecord: true, isCancelled: false)
        }

        func changedBinding(_ change: BindingChange) -> Snapshot.Binding {
            let context: ObjectIdentifier?
            switch change {
            case .context: context = ObjectIdentifier(OtherContextIdentity.self)
            case .missingContext: context = nil
            default: context = binding.contextIdentity
            }
            return .init(
                recordID: change == .recordID ? UUID() : recordID,
                recordIdentity: change == .recordInstance
                    ? ObjectIdentifier(OtherRecordIdentity.self) : binding.recordIdentity,
                contextIdentity: context
            )
        }
    }

    private actor ResponseGate {
        private var released = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            if released { return }
            await withCheckedContinuation { waiting.append($0) }
        }

        func release() {
            released = true
            let continuations = waiting
            waiting.removeAll()
            for continuation in continuations { continuation.resume() }
        }
    }

    @Test(arguments: ["original", "edited"])
    func admittedSaveAlwaysCommitsBeforeReturningANewBaseline(content: String) throws {
        let fixture = Fixture()
        var state = fixture.draft
        state.visibleContent = content
        var calls = 0
        let saved = try fixture.baseline.saving(in: state) {
            calls += 1
            #expect(fixture.baseline.content == "original")
        }
        #expect(calls == 1)
        #expect(saved.binding == fixture.binding)
        #expect(saved.content == content)
    }

    @Test
    func failedSaveDoesNotAdvanceBaselineAndMatchingMemoryStillRetries() throws {
        let fixture = Fixture()
        let baseline = fixture.baseline
        var state = fixture.draft
        state.visibleContent = "edited"
        var inMemoryContent = "original"
        var calls = 0
        do {
            _ = try baseline.saving(in: state) {
                calls += 1
                inMemoryContent = "edited"
                throw CommitFailure.expected
            }
            Issue.record("A failed original save must throw.")
        } catch {
            #expect(error as? CommitFailure == .expected)
        }
        #expect(baseline.content == "original")
        #expect(calls == 1)
        state.persistedContent = inMemoryContent
        let saved = try baseline.saving(in: state) { calls += 1 }
        #expect(calls == 2)
        #expect(saved.content == "edited")
    }

    @Test
    func externalContentConflictRetainsDraftWithoutEnteringSave() {
        let fixture = Fixture()
        var state = fixture.draft
        state.persistedContent = "newer content from another window"
        state.visibleContent = "my unsaved draft"
        var calls = 0
        do {
            _ = try fixture.baseline.saving(in: state) { calls += 1 }
            Issue.record("A conflicting draft must not save.")
        } catch {
            #expect(error is Snapshot.DraftBaseline.SaveError)
        }
        #expect(calls == 0)
        #expect(state.visibleContent == "my unsaved draft")
        #expect(fixture.baseline.admission(in: state) == .changed)
    }

    @Test(arguments: BindingChange.allCases)
    func replacedRecordOrContextCannotSaveAnOpeningDraft(change: BindingChange) {
        let fixture = Fixture()
        var state = fixture.draft
        state.binding = fixture.changedBinding(change)
        state.presentedBinding = state.binding
        var calls = 0
        do {
            _ = try fixture.baseline.saving(in: state) { calls += 1 }
            Issue.record("A replaced record or context must not enter save.")
        } catch {
            #expect(error is Snapshot.DraftBaseline.SaveError)
        }
        #expect(calls == 0)
        #expect(fixture.baseline.admission(in: state) == .unavailable)
    }

    @Test(arguments: [false, true])
    func oldViewCaptureCannotSaveAfterTheRealPresentationRebinds(missing: Bool) {
        let fixture = Fixture()
        var state = fixture.draft
        state.presentedBinding = missing ? nil : fixture.changedBinding(.context)
        #expect(fixture.baseline.admission(in: state) == .unavailable)
    }

    @Test
    func deletedOrDetachedOriginalRecordCannotSave() {
        let fixture = Fixture()
        var state = fixture.draft
        state.isLiveRecord = false
        #expect(fixture.baseline.admission(in: state) == .unavailable)
    }

    @Test(arguments: [false, true])
    func draftBaselineUsesExactUnicodeBytes(reverse: Bool) {
        let fixture = Fixture()
        let composed = "café"
        let decomposed = "cafe\u{301}"
        #expect(composed == decomposed)
        let baseline = Snapshot.DraftBaseline(
            binding: fixture.binding, content: reverse ? decomposed : composed
        )
        var state = fixture.draft
        state.persistedContent = reverse ? composed : decomposed
        state.visibleContent = "my edit"
        #expect(baseline.admission(in: state) == .changed)
        #expect(Snapshot.ExactText(composed) != Snapshot.ExactText(decomposed))
    }

    @Test(arguments: [0, 2])
    func freshCompleteResultInvokesOriginalMutationExactlyOnce(count: Int) throws {
        let fixture = Fixture()
        var calls = 0
        let decision = try fixture.snapshot.publishing(
            in: fixture.current, chunkCount: count, embeddingCount: count
        ) { calls += 1 }
        #expect(decision == .publish)
        #expect(calls == 1)
    }

    @Test(arguments: [
        CountCase(chunks: 1, embeddings: 0),
        CountCase(chunks: 0, embeddings: 1),
        CountCase(chunks: 2, embeddings: 1),
        CountCase(chunks: 1, embeddings: 2)
    ])
    func incompleteResultCannotEnterAnyDeletionOrReplacement(example: CountCase) throws {
        let fixture = Fixture()
        var retained = ["existing bytes"]
        let decision = try fixture.snapshot.publishing(
            in: fixture.current, chunkCount: example.chunks, embeddingCount: example.embeddings
        ) { retained.removeAll() }
        #expect(decision == .incomplete)
        #expect(retained == ["existing bytes"])
    }

    @Test
    func supersededRunCannotPublishOrFinishTheNewerRun() throws {
        let fixture = Fixture()
        let newerID = UUID()
        var state = fixture.current
        state.activeRunID = newerID
        var calls = 0
        #expect(!fixture.snapshot.ownsRun(in: state))
        #expect(try fixture.snapshot.publishing(
            in: state, chunkCount: 1, embeddingCount: 1
        ) { calls += 1 } == .superseded)
        #expect(calls == 0)
        let newer = Snapshot(runID: newerID, binding: fixture.binding,
                             content: "original", modelID: fixture.modelID)
        #expect(newer.ownsRun(in: state))
        #expect(newer.isCurrent(in: state))
    }

    @Test(arguments: [false, true])
    func cancellationOrOriginalDeletionRejectsPublication(cancelled: Bool) throws {
        let fixture = Fixture()
        var state = fixture.current
        if cancelled { state.isCancelled = true } else { state.isLiveRecord = false }
        var calls = 0
        #expect(try fixture.snapshot.publishing(
            in: state, chunkCount: 1, embeddingCount: 1
        ) { calls += 1 } == .superseded)
        #expect(calls == 0)
    }

    @Test(arguments: BindingChange.allCases)
    func changedRecordOrContextRejectsTheCapturedResult(change: BindingChange) {
        let fixture = Fixture()
        var state = fixture.current
        state.binding = fixture.changedBinding(change)
        #expect(!fixture.snapshot.isCurrent(in: state))
    }

    @Test(arguments: BindingChange.allCases)
    func observedRebindRejectsAnOtherwiseUnchangedOldViewCapture(change: BindingChange) {
        let fixture = Fixture()
        var state = fixture.current
        // The old closure still reports its old record/context values.
        state.presentedBinding = fixture.changedBinding(change)
        #expect(!fixture.snapshot.ownsRun(in: state))
        #expect(!fixture.snapshot.isCurrent(in: state))
    }

    @Test(arguments: [false, true])
    func modelSelectionChangeOrRemovalRejectsOldResults(missing: Bool) {
        let fixture = Fixture()
        var state = fixture.current
        state.selectedModelID = missing ? nil : UUID()
        #expect(!fixture.snapshot.isCurrent(in: state))
    }

    @Test(arguments: [false, true])
    func persistedOrVisibleContentUsesExactUnicodeBytes(visible: Bool) {
        let fixture = Fixture()
        let snapshot = Snapshot(runID: fixture.runID, binding: fixture.binding,
                                content: "café", modelID: fixture.modelID)
        var state = fixture.current
        state.persistedContent = "café"
        state.visibleContent = "café"
        if visible { state.visibleContent = "cafe\u{301}" }
        else { state.persistedContent = "cafe\u{301}" }
        #expect(!snapshot.isCurrent(in: state))
    }

    @Test
    func delayedResultAfterAnEditCannotEnterTheMutationClosure() async throws {
        let fixture = Fixture()
        let snapshot = fixture.snapshot
        let gate = ResponseGate()
        let pendingCount = Task { await gate.wait(); return 1 }
        var state = fixture.current
        state.visibleContent = "edited while awaiting"
        state.persistedContent = "edited while awaiting"
        await gate.release()
        let count = await pendingCount.value
        var retained = ["previous index"]
        let decision = try snapshot.publishing(in: state, chunkCount: 1, embeddingCount: count) {
            retained = ["late result"]
        }
        #expect(decision == .superseded)
        #expect(retained == ["previous index"])
    }

    @Test
    func originalPublicationFailurePropagatesWithoutRetryingMutation() {
        let fixture = Fixture()
        var calls = 0
        do {
            _ = try fixture.snapshot.publishing(
                in: fixture.current, chunkCount: 1, embeddingCount: 1
            ) {
                calls += 1
                throw CommitFailure.expected
            }
            Issue.record("An original publication failure must throw.")
        } catch {
            #expect(error as? CommitFailure == .expected)
        }
        #expect(calls == 1)
    }

    @Test
    func currentRunCanClearItsBusyStateAfterAnEditButNotAfterRebind() {
        let fixture = Fixture()
        var state = fixture.current
        state.visibleContent = "edited"
        #expect(fixture.snapshot.ownsRun(in: state))
        #expect(!fixture.snapshot.isCurrent(in: state))
        state.presentedBinding = fixture.changedBinding(.context)
        #expect(!fixture.snapshot.ownsRun(in: state))
    }
}
