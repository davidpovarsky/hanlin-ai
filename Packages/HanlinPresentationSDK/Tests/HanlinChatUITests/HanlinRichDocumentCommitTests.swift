import Foundation
import Testing
import SwiftUI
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
        var isReadyForCommit = true
        var commitReadinessError: String?
        var receivedDeadline: ContinuousClock.Instant?
        var validatesFormRules = false
        let operation: @MainActor () async throws -> Void
        init(_ operation: @escaping @MainActor () async throws -> Void) { self.operation = operation }
        func commitPendingInput(until deadline: ContinuousClock.Instant, validatingFormRules: Bool) async throws {
            guard isReadyForCommit else { throw OpenUICommitError.notReady }
            receivedDeadline = deadline
            validatesFormRules = validatingFormRules
            try await operation()
            hasPendingInput = false; committed = true
        }
        func discardPendingInput() { hasPendingInput = false; commitGeneration += 1 }
    }

    @Test func formValidationIsExplicitAndTheOriginalPublicCommitRemainsACKOnly() async throws {
        let scope = OpenUICommitScope()
        let participant = Participant {}
        scope.attach(participant)
        let originalCommit = scope.commitPendingChanges(for:validating:)
        try await originalCommit([], {})
        #expect(!participant.validatesFormRules)

        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        try await scope.commitPendingChanges(until: deadline, validatingFormRules: true)
        #expect(participant.validatesFormRules)
        #expect(participant.receivedDeadline == deadline)
        #expect(!scope.isCommitting)
    }

    @Test func formRuleRejectionKeepsTheCommitRetryable() async throws {
        let scope = OpenUICommitScope()
        var invalid = true
        let participant = Participant {
            if invalid { throw OpenUICommitError.formValidationFailed }
        }
        // Form rules run after the input ACK, including untouched fields.
        participant.hasPendingInput = false
        scope.attach(participant)
        var rejected = false
        do { try await scope.commitPendingChanges(validatingFormRules: true) }
        catch OpenUICommitError.formValidationFailed { rejected = true }
        #expect(rejected)
        #expect(!scope.isCommitting)
        #expect(participant.commitReadinessError == nil)
        #expect(!participant.hasPendingInput)
        invalid = false
        try await scope.commitPendingChanges(validatingFormRules: true)
        #expect(participant.committed && !scope.hasPendingChanges)
    }

    @Test(arguments: [false, true])
    func formCommitRetainsCancellationAndGenerationChecks(_ cancellation: Bool) async throws {
        let scope = OpenUICommitScope(), gate = Gate()
        let participant = Participant { await gate.pause() }
        scope.attach(participant)
        let pending = Task { @MainActor in
            try await scope.commitPendingChanges(validatingFormRules: true)
        }
        await gate.entered()
        #expect(participant.validatesFormRules)
        if cancellation { pending.cancel() }
        else { participant.commitGeneration += 1 }
        gate.release()
        do {
            try await pending.value
            Issue.record("A cancelled or replaced Form commit must not complete")
        } catch is CancellationError {
            #expect(cancellation)
        } catch OpenUICommitError.replaced {
            #expect(!cancellation)
        }
        #expect(!scope.isCommitting)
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

    @MainActor private final class Started {
        private var hasStarted = false
        private var observers: [CheckedContinuation<Void, Never>] = []
        func signal() {
            hasStarted = true
            for observer in observers { observer.resume() }
            observers.removeAll()
        }
        func wait() async {
            if hasStarted { return }
            await withCheckedContinuation { observers.append($0) }
        }
    }

    @Test func firstMountWaitsForExpectedPartRegistrationBeforeSaving() async throws {
        let controller = HanlinRichDocumentController(), started = Started()
        let document = try HanlinRichDocumentAuthoring.appending(.action,
            input: .init(action: .init(id: "complete", title: "Complete task")),
            to: makeSession().document)
        let session = HanlinRichDocumentSession(document: document)
        controller.attach(session)
        let part = try #require(document.parts.first { if case .openUI = $0.payload { true } else { false } })
        let participant = Participant { session.state.set(.string("Mounted action"), for: "$ready") }
        participant.commitPart = .init(identity: part.identity, partID: part.id)
        var completed = false
        let save = Task { @MainActor in
            started.signal()
            defer { completed = true }
            try await controller.commitPendingChanges()
        }
        await started.wait()
        #expect(controller.isCommitting)
        #expect(!completed)
        #expect(!participant.committed)
        controller.inputScope.attach(participant)
        try await save.value
        #expect(participant.committed)
        #expect(session.document.snapshot.values["$ready"] == .string("Mounted action"))
    }

    @Test func firstMountWaitsForOriginalBridgeReadinessBeforeSaving() async throws {
        let controller = HanlinRichDocumentController(), started = Started()
        let participant = Participant {}
        participant.isReadyForCommit = false
        controller.inputScope.attach(participant)
        var completed = false
        let save = Task { @MainActor in
            started.signal()
            defer { completed = true }
            try await controller.commitPendingChanges()
        }
        await started.wait()
        #expect(controller.isCommitting)
        #expect(!completed)
        #expect(!participant.committed)
        participant.isReadyForCommit = true
        controller.inputScope.refresh()
        try await save.value
        #expect(participant.committed)
        #expect(!controller.hasPendingChanges)
    }


    @Test func cancellationClosureReplacementAndLoadErrorsRejectAnUnreadySave() async throws {
        for reason in ["cancel", "closed", "replaced", "load"] {
            let controller = HanlinRichDocumentController(), session = try makeSession(), started = Started()
            controller.attach(session)
            let participant = Participant { Issue.record("An unready or invalidated interpreter must not commit") }
            participant.isReadyForCommit = false
            participant.commitPart = .init(identity: session.document.identity, partID: "pending-part")
            controller.inputScope.attach(participant)
            let save = Task { @MainActor in
                started.signal()
                try await controller.commitPendingChanges()
            }
            await started.wait()
            switch reason {
            case "cancel": save.cancel()
            case "closed": controller.inputScope.detach(participant)
            case "replaced": try controller.replaceDocument(session.document)
            default:
                participant.commitReadinessError = "Original offline resource could not load"
                controller.inputScope.refresh()
            }
            var rejected = false
            do { try await save.value }
            catch is CancellationError { rejected = reason == "cancel" }
            catch OpenUICommitError.closed { rejected = reason == "closed" }
            catch OpenUICommitError.replaced { rejected = reason == "replaced" }
            catch OpenUICommitError.invalidState(let message) {
                rejected = reason == "load" && message == "Original offline resource could not load"
            }
            #expect(rejected)
            #expect(!participant.committed)
            #expect(!controller.isCommitting)
            // Late notifications after cancellation/failure cannot resume the
            // original continuation again or manufacture a successful Save.
            participant.isReadyForCommit = true
            controller.inputScope.refresh()
        }
    }

    @Test func sourceReplacementBeforeInitialReadinessCannotSaveTheOldDocument() async throws {
        let controller = HanlinRichDocumentController(), started = Started()
        let session = try makeSession()
        controller.attach(session)
        let participant = Participant { Issue.record("The replaced initial document must not commit") }
        participant.commitGeneration = 0
        participant.isReadyForCommit = false
        controller.inputScope.attach(participant)
        let save = Task { @MainActor in
            started.signal()
            try await controller.commitPendingChanges()
        }
        await started.wait()
        var remote = session.document
        remote.source = "A newer authoritative document"
        remote.plainText = remote.source
        // This is the decoded external receive path, not explicit replaceDocument.
        session.receive(try HanlinRichDocument.decodeJSON(remote.encodedJSON()))
        participant.commitGeneration = 1
        participant.isReadyForCommit = true
        controller.inputScope.refresh()
        var rejected = false
        do { try await save.value } catch OpenUICommitError.replaced { rejected = true }
        #expect(rejected)
        #expect(session.document.source == "A newer authoritative document")
        #expect(!participant.committed)
    }

    @Test func readinessAndEveryInterpreterAcknowledgementShareOneDeadline() async throws {
        let scope = OpenUICommitScope(), started = Started()
        let first = Participant {}, second = Participant {}
        first.commitGeneration = 0
        first.isReadyForCommit = false
        scope.attach(first); scope.attach(second)
        let deadline = ContinuousClock().now.advanced(by: .seconds(15))
        let save = Task { @MainActor in
            started.signal()
            try await scope.commitPendingChanges(until: deadline)
        }
        await started.wait()
        #expect(scope.isCommitting)
        first.commitGeneration = 1
        first.isReadyForCommit = true
        scope.refresh()
        try await save.value
        #expect(first.receivedDeadline == deadline)
        #expect(second.receivedDeadline == deadline)
        #expect(first.committed && second.committed)
    }

    @Test func expiredReadinessNeverEntersTheInterpreter() async throws {
        let scope = OpenUICommitScope()
        let participant = Participant { Issue.record("The original deadline has already expired") }
        participant.isReadyForCommit = false
        scope.attach(participant)
        var rejected = false
        do { try await scope.commitPendingChanges(until: ContinuousClock().now) }
        catch OpenUICommitError.timedOut { rejected = true }
        #expect(rejected)
        #expect(!participant.committed)
        #expect(!scope.isCommitting)
    }


    @Test func readinessSuccessCannotHideDetachmentBeforeTheSaveResumes() async throws {
        for reattach in [false, true] {
            let scope = OpenUICommitScope(), started = Started()
            let participant = Participant { Issue.record("The readiness snapshot was invalidated before resumption") }
            participant.hasPendingInput = false
            participant.isReadyForCommit = false
            scope.attach(participant)
            let save = Task { @MainActor in
                started.signal()
                try await scope.commitPendingChanges()
            }
            await started.wait()
            // These events occur in one actor turn. The waiting caller cannot
            // run between readiness success and the following unmount/remount.
            participant.isReadyForCommit = true
            scope.refresh()
            scope.detach(participant)
            if reattach { scope.attach(participant) }
            var rejected = false
            do { try await save.value } catch OpenUICommitError.replaced { rejected = true }
            #expect(rejected)
            #expect(!participant.committed)
        }
    }

    @Test func readinessDeadlineRejectsLateMountAndAllowsANewExplicitSave() async throws {
        let scope = OpenUICommitScope()
        let participant = Participant {}
        participant.isReadyForCommit = false
        scope.attach(participant)
        var rejected = false
        do { try await scope.commitPendingChanges(until: ContinuousClock().now.advanced(by: .milliseconds(100))) }
        catch OpenUICommitError.timedOut { rejected = true }
        #expect(rejected)
        #expect(!participant.committed)
        #expect(!scope.isCommitting)
        participant.isReadyForCommit = true
        scope.refresh()
        try await scope.commitPendingChanges()
        #expect(participant.committed)
    }

    @Test func authoredBindingIsAcceptedBeforeTheOriginalControllerChanges() throws {
        for roundTrip in [false, true] {
            let controller = HanlinRichDocumentController(), session = try makeSession()
            controller.attach(session)
            let original = session.document
            var bound = original
            var next = try HanlinRichDocumentAuthoring.appending(.text,
                input: .init(content: "Additional Hebrew text — טקסט"), to: original)
            next.snapshot.expandedActivityIDs = Set((0..<12).map { "activity-\($0)" })
            next.snapshot.values["ordered"] = .array([.string("z"), .string("a"), .string("z")])
            var writes = 0, validations = 0
            let binding = Binding(get: { bound }, set: {
                #expect(session.document == original)
                writes += 1
                if roundTrip {
                    do { bound = try HanlinRichDocument.decodeJSON($0.encodedJSON()) }
                    catch { Issue.record("Original document round trip failed: \(error)") }
                } else { bound = $0 }
            })
            try controller.applyAuthoredDocument(next, to: binding, validateBinding: { validations += 1 })
            #expect(writes == 1 && validations == 2)
            #expect(bound == next && session.document == next)
            #expect(session.document.identity == original.identity)
            #expect(session.document.snapshot.values["ordered"] == .array([.string("z"), .string("a"), .string("z")]))
        }
    }

    @Test func rejectedAuthoredBindingNeverReplacesTheOriginalController() throws {
        for rejection in ["ignored", "source", "plainText", "state", "ordered-array"] {
            let controller = HanlinRichDocumentController(), session = try makeSession()
            controller.attach(session)
            let original = session.document
            var next = original
            next.source = "Cafe\u{301}"
            next.plainText = "Cafe\u{301}"
            next.snapshot.values["name"] = .string("Cafe\u{301}")
            next.snapshot.values["ordered"] = .array([.string("z"), .string("a"), .string("z")])
            var bound = original
            var attempts = 0
            let binding = Binding(get: { bound }, set: { proposed in
                attempts += 1
                guard rejection != "ignored" else { return }
                bound = proposed
                switch rejection {
                case "source": bound.source = "Caf\u{e9}"
                case "plainText": bound.plainText = "Caf\u{e9}"
                case "state": bound.snapshot.values["name"] = .string("Caf\u{e9}")
                default: bound.snapshot.values["ordered"] = .array([.string("a"), .string("z"), .string("z")])
                }
                if rejection != "ordered-array" {
                    #expect(bound == proposed, "Semantic equality must not hide changed Unicode bytes")
                }
            })
            var rejected = false
            do { try controller.applyAuthoredDocument(next, to: binding, validateBinding: {}) }
            catch OpenUICommitError.replaced { rejected = true }
            #expect(rejected && attempts == 1)
            #expect(session.document == original)
        }
    }

    @Test func synchronousUndoAndSameValueReplacementRetireTheAuthoredWrite() throws {
        for replacement in ["undo", "same-value-controller", "same-value-session"] {
            let controller = HanlinRichDocumentController(), session = try makeSession()
            controller.attach(session)
            let original = session.document
            let next = try HanlinRichDocumentAuthoring.appending(.text,
                input: .init(content: "Captured authoring"), to: original)
            let authoritative = replacement == "undo" ? original : next
            var bound = original
            let binding = Binding(get: { bound }, set: { _ in
                bound = authoritative
                if replacement == "same-value-session" {
                    session.receive(authoritative, replacing: true)
                } else {
                    do { try controller.replaceDocument(authoritative) }
                    catch { Issue.record("Original authoritative replacement failed: \(error)") }
                }
            })
            var rejected = false
            do { try controller.applyAuthoredDocument(next, to: binding, validateBinding: {}) }
            catch OpenUICommitError.replaced { rejected = true }
            #expect(rejected)
            #expect(bound == authoritative && session.document == authoritative)
        }
    }

    @Test func synchronousHostRetirementRejectsEvenAnIdenticalAcceptedValue() throws {
        let controller = HanlinRichDocumentController(), session = try makeSession()
        controller.attach(session)
        let original = session.document
        let next = try HanlinRichDocumentAuthoring.appending(.text,
            input: .init(content: "Retired authoring"), to: original)
        let capturedOwner = UUID()
        var owner = capturedOwner
        var bound = original
        let binding = Binding(get: { bound }, set: {
            bound = $0
            owner = UUID()
        })
        var rejected = false
        do {
            try controller.applyAuthoredDocument(next, to: binding, validateBinding: {
                guard owner == capturedOwner else { throw OpenUICommitError.closed }
            })
        } catch OpenUICommitError.closed { rejected = true }
        #expect(rejected)
        #expect(bound == next)
        #expect(session.document == original)
    }

    @Test func authoringRechecksItsHostAfterTheOriginalInputFrontier() async throws {
        let controller = HanlinRichDocumentController(), session = try makeSession(), gate = Gate()
        controller.attach(session)
        let original = session.document
        var bound = original
        var current = true
        let participant = Participant { await gate.pause() }
        controller.inputScope.attach(participant)
        let editor = HanlinRichDocumentEditor(document: Binding(get: { bound }, set: { bound = $0 }),
            controller: controller, validateBinding: {
                guard current else { throw OpenUICommitError.closed }
            }, perform: { _ in .null })
        let pending = Task { @MainActor in try await editor.commitAuthoringInput() }
        await gate.entered()
        current = false
        gate.release()
        var rejected = false
        do { try await pending.value } catch OpenUICommitError.closed { rejected = true }
        #expect(rejected && participant.committed)
        #expect(bound == original && session.document == original)
    }

    @Test func authoredSameValueNativeFailureDoesNotAcknowledgeOrBlockRetry() throws {
        let controller = HanlinRichDocumentController(), session = try makeSession()
        controller.attach(session)
        let original = session.document
        let revision = session.replacementRevision
        var bound = original
        var held = true
        var attempts = 0, writes = 0
        let binding = Binding(get: { bound }, set: { bound = $0 })
        let apply: @MainActor (HanlinRichDocument) throws -> Void = { next in
            attempts += 1
            if held { throw OpenUICommitError.invalidState("Held native stage") }
            writes += 1
            bound = next
        }
        var rejected = false
        do {
            try controller.applyAuthoredDocument(original, to: binding,
                validateBinding: {}, applyDocument: apply)
        } catch OpenUICommitError.invalidState(let message) {
            rejected = message == "Held native stage"
        }
        #expect(rejected && attempts == 1 && writes == 0)
        #expect(session.replacementRevision == revision)
        #expect(bound == original && session.document == original)
        held = false
        try controller.applyAuthoredDocument(original, to: binding,
            validateBinding: {}, applyDocument: apply)
        #expect(attempts == 2 && writes == 1)
        #expect(session.replacementRevision == revision + 1)
        #expect(bound == original && session.document == original)
    }

}
