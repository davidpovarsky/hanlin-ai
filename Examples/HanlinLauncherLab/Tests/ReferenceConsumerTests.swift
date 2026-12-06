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
