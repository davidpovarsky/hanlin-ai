import Foundation
import Testing
import HanlinPresentationKit
import HanlinRichUI
@testable import HanlinChatUI

@MainActor
struct HanlinRichDocumentCommitTests {
    @MainActor private final class Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        private var observers: [CheckedContinuation<Void, Never>] = []
        func pause() async {
            await withCheckedContinuation {
                continuation = $0
                for observer in observers { observer.resume() }
                observers.removeAll()
            }
        }
        func entered() async {
            if continuation != nil { return }
            await withCheckedContinuation { observers.append($0) }
        }
        func release() { continuation?.resume(); continuation = nil }
    }
    @MainActor private final class Participant: OpenUICommitParticipant {
        let commitID = UUID()
        var commitPart: OpenUICommitPart?
        var commitGeneration = 1
        var hasPendingInput = true
        var hostActionCount = 0
        var committed = false
        let operation: @MainActor () async throws -> Void
        init(_ operation: @escaping @MainActor () async throws -> Void) { self.operation = operation }
        func commitPendingInput() async throws {
            try await operation()
            hasPendingInput = false; committed = true
        }
        func discardPendingInput() { hasPendingInput = false; commitGeneration += 1 }
    }
    private func makeSession() throws -> HanlinRichDocumentSession {
        HanlinRichDocumentSession(document: try OpenUICatalogs.richDocument(appID: "commit-proof",
            containerID: UUID(), documentID: UUID(), source: "Details", plainText: "Details"))
    }

    @Test func commitReturnsOnlyAfterLatestDocumentCallbackAndAuthoringKeepsThatInput() async throws {
        let controller = HanlinRichDocumentController(), session = try makeSession(), gate = Gate()
        controller.attach(session)
        var boundDocument = session.document
        session.onChange = { boundDocument = $0 }
        session.state.set(.string("Persisted "), for: "$contact")
        let participant = Participant {
            await gate.pause()
            session.state.set(.string("Persisted answer"), for: "$contact")
        }
        controller.inputScope.attach(participant)
        var returned = false
        let save = Task { @MainActor in
            try await controller.commitPendingChanges()
            returned = true
            return boundDocument
        }
        await gate.entered()
        #expect(controller.hasPendingChanges)
        #expect(controller.isCommitting)
        #expect(!returned)
        gate.release()
        let saved = try await save.value
        #expect(saved.snapshot.values["$contact"] == .string("Persisted answer"))
        #expect(!controller.hasPendingChanges)
        let appended = try HanlinRichDocumentAuthoring.appending(.text,
            input: .init(content: "Another section"), to: boundDocument)
        try controller.replaceDocument(appended)
        #expect(session.document.snapshot.values["$contact"] == .string("Persisted answer"))
        #expect(session.document.source.contains("Another section"))
    }

    @Test func onePresentationCommitsTaskAndIndependentReminderSessions() async throws {
        let controller = HanlinRichDocumentController(), task = try makeSession(), reminder = try makeSession()
        controller.attach(task); controller.attach(reminder)
        let a = Participant { task.state.set(.string("Task value"), for: "$field") }
        let b = Participant { reminder.state.set(.string("Reminder value"), for: "$field") }
        controller.inputScope.attach(a); controller.inputScope.attach(b)
        try await controller.commitPendingChanges()
        #expect(a.committed && b.committed)
        #expect(task.document.identity != reminder.document.identity)
        #expect(task.document.snapshot.values["$field"] == .string("Task value"))
        #expect(reminder.document.snapshot.values["$field"] == .string("Reminder value"))
    }

    @Test func explicitReplacementWhileWaitingPreventsTheOldSave() async throws {
        let controller = HanlinRichDocumentController(), session = try makeSession(), gate = Gate()
        controller.attach(session)
        let original = session.document
        let oldState = session.state
        let participant = Participant {
            await gate.pause()
            oldState.set(.string("Obsolete"), for: "$field")
        }
        controller.inputScope.attach(participant)
        let save = Task { @MainActor in try await controller.commitPendingChanges() }
        await gate.entered()
        try controller.replaceDocument(original)
        gate.release()
        var failed = false
        do { try await save.value } catch { failed = true }
        #expect(failed)
        let preserved = session.document == original
        #expect(preserved)
    }

    @Test func reentrantHostActionsFailBeforeWaitingOnTheirOwnAcknowledgement() async throws {
        let controller = HanlinRichDocumentController()
        let participant = Participant { Issue.record("Must not enter the action's own pending bridge") }
        participant.hostActionCount = 1
        controller.inputScope.attach(participant)
        var rejected = false
        do { try await controller.commitPendingChanges() }
        catch OpenUICommitError.actionInProgress { rejected = true }
        #expect(rejected)
        #expect(!participant.committed)
        #expect(!controller.isCommitting)
    }

    @Test func cancellationOrUnmountCannotReportASuccessfulCommit() async throws {
        for remove in [false, true] {
            let controller = HanlinRichDocumentController(), gate = Gate()
            let participant = Participant { await gate.pause() }
            controller.inputScope.attach(participant)
            let save = Task { @MainActor in try await controller.commitPendingChanges() }
            await gate.entered()
            if remove { controller.inputScope.detach(participant) } else { save.cancel() }
            gate.release()
            var failed = false
            do { try await save.value } catch { failed = true }
            #expect(failed)
            #expect(!controller.isCommitting)
        }
    }

    @Test func detachingPendingContentBeforeSaveStillBlocksFalseSuccess() async throws {
        let controller = HanlinRichDocumentController(), session = try makeSession()
        controller.attach(session)
        let participant = Participant {}
        participant.commitPart = .init(identity: session.document.identity, partID: "original-part")
        controller.inputScope.attach(participant)
        controller.inputScope.detach(participant)
        controller.detach(session)
        #expect(controller.hasPendingChanges)
        var failed = false
        do { try await controller.commitPendingChanges() } catch { failed = true }
        #expect(failed)
        // Explicitly restoring/replacing the document acknowledges discarding
        // that lost pending presentation. Merely scrolling back does not.
        try controller.replaceDocument(session.document)
        #expect(!controller.hasPendingChanges)
        try await controller.commitPendingChanges()
    }
}
