import Foundation
import Testing
import HanlinAgentActivityCore
@testable import HanlinLauncherLab

@MainActor @Suite("Lab reference consumer", .serialized)
struct ReferenceConsumerTests {
    @Test func parallelReceiptsStayIndependent() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.start(.calendar, in: &run)
        LabActivityReceipts.start(.calculate, in: &run)
        #expect(run.steps.count == 2)
        LabActivityReceipts.complete(.calculate, in: &run)
        #expect(run.steps.first?.status == .running)
        #expect(run.steps.last?.status == .completed)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(run.steps.first?.status == .cancelled)
        #expect(run.steps.last?.status == .completed)
    }

    @Test func searchAndFailureRetainOriginalReceipts() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.start(.search, in: &run)
        LabActivityReceipts.complete(.search, in: &run)
        LabActivityReceipts.start(.failure, in: &run)
        LabActivityReceipts.complete(.failure, status: .failed, in: &run)
        #expect(run.steps.first?.sourceItems.count == 2)
        #expect(run.steps.last?.errorDescription == "The sample service is unavailable.")
        #expect(run.steps.last?.status == .failed)
    }

    @Test func approvalRequiresCurrentPendingIdentity() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.requestApproval(in: &run)
        let id = run.approvals[0].id
        #expect(!LabActivityReceipts.answerApproval("other", allow: true, in: &run))
        #expect(LabActivityReceipts.answerApproval(id, allow: false, in: &run))
        #expect(run.approvals[0].disposition == .notApproved)
        #expect(run.steps.last?.status == .cancelled)
        #expect(!LabActivityReceipts.answerApproval(id, allow: true, in: &run))
    }

    @Test func childCancellationClosesNestedRun() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.delegate(in: &run)
        #expect(run.delegations.count == 1)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(run.delegations.first?.status == .cancelled)
        #expect(run.delegations.first?.run?.status == .cancelled)
    }

    @Test func copyResetsAndSecondTapOwnsDeadline() async throws {
        let session = LabSession()
        let id = try #require(session.messages.first?.id)
        session.copyMessage(id, text: "First")
        #expect(session.messages[0].isCopied)
        let firstPulse = session.messages[0].copyFeedback
        try await Task.sleep(for: .milliseconds(500))
        session.copyMessage(id, text: "Second")
        #expect(session.messages[0].copyFeedback != firstPulse)
        try await Task.sleep(for: .milliseconds(2700))
        #expect(session.messages[0].isCopied)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!session.messages[0].isCopied)
    }
}

@MainActor @Suite("Manual send presentation gate", .serialized)
struct LabSendPresentationGateTests {
    @Test func noResponseOrModelClockUntilMatchingArrival() async throws {
        let session = LabSession()
        defer { session.stop() }
        session.draft.text = "A new message"
        session.sendDraft(deferResponse: true)
        let user = try #require(session.messages.dropLast().last)
        let reply = try #require(session.messages.last)
        #expect(user.isUser && !reply.isUser)
        #expect(session.pendingSendUserID == user.id)
        #expect(session.isPendingResponse(reply.id))
        #expect(session.isResponseActive)
        #expect(!session.isCurrent(reply.id))
        #expect(!session.isStreaming)
        #expect(session.demoStatus == "Sending")
        #expect(reply.agentRun == nil && reply.responseStartedAt == nil)
        #expect(!reply.isThinking && reply.text.isEmpty)
        // An unrelated completion, step, or fixture cannot release the gate.
        session.startPendingSend(for: UUID())
        session.stepDemo()
        session.runDemo()
        session.revealDemoPhotos()
        await Task.yield()
        #expect(session.pendingSendUserID == user.id)
        #expect(session.messages.last?.agentRun == nil)
        #expect(session.demoCursor == 0)

        let arrival = Date()
        session.startPendingSend(for: user.id)
        #expect(session.pendingSendUserID == nil)
        #expect(session.isCurrent(reply.id))
        #expect(session.isStreaming)
        #expect(session.demoStatus == "Thinking")
        let active = try #require(session.messages.last)
        let started = try #require(active.responseStartedAt)
        #expect(started >= arrival)
        #expect(active.agentRun != nil && active.isThinking)
        #expect(active.text.isEmpty)
        #expect(active.id == reply.id)
        session.startPendingSend(for: user.id)
        #expect(session.messages.last?.responseStartedAt == started)
    }

    @Test func cancellationCannotBeRevivedByOldAnimationCompletion() throws {
        let session = LabSession()
        session.send("Cancelled send", deferResponse: true)
        let old = try #require(session.pendingSendUserID)
        let oldReply = try #require(session.messages.last?.id)
        session.stop()
        #expect(!session.isResponseActive)
        #expect(session.pendingSendUserID == nil)
        #expect(!session.messages.contains(where: { $0.id == oldReply }))
        #expect(session.messages.last?.id == old)
        session.send("Second send", deferResponse: true)
        let current = try #require(session.pendingSendUserID)
        session.startPendingSend(for: old)
        #expect(session.pendingSendUserID == current)
        #expect(session.messages.last?.agentRun == nil)
        session.deleteMessage(current)
        session.startPendingSend(for: current)
        #expect(!session.isResponseActive)
        #expect(session.pendingSendUserID == nil)
        #expect(session.messages.last?.id == old)
    }

    @Test func explicitImmediateSendAndDemoRemainIndependent() throws {
        let session = LabSession()
        defer { session.stop() }
        session.send("Immediate host send")
        #expect(session.pendingSendUserID == nil)
        #expect(session.isStreaming)
        #expect(session.messages.last?.agentRun != nil)
        session.stop()
        session.runDemo()
        #expect(session.pendingSendUserID == nil)
        #expect(session.messages.last?.agentRun != nil)
    }
}
