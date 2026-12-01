import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Workflow run UI preserves original receipts and scope")
struct HanlinWorkflowRunUITests {
    private func run() throws -> HanlinAgentWorkflowRun {
        let namespace = try HanlinConversationNamespace(app: "workflow-ui-tests", account: "fixture",
            workspace: "fixture", space: "fixture")
        let session = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let definition = HanlinAgentWorkflowDefinition(title: "Fixture",
            steps: [.init(id: "value", kind: .assign, variable: "value", value: .literal(.integer(1)))])
        let profile = HanlinAgentProfile(name: "Fixture",
            model: .init(provider: "fixture", modelID: "fixture"), workflows: [definition])
        return .init(definition: definition, profile: profile, parentSession: session,
            parentRunID: UUID(), inputs: .object([:]))
    }

    @Test func storedRunningStateDoesNotGrantAnOwnerLiveAuthority() throws {
        var snapshot = try run(); snapshot.state = .running
        let owner = HanlinAppAgentSessionOwner()
        let unrelatedUIRunID = UUID()
        #expect(owner.workflowControlRunID == nil)
        #expect(!owner.isCurrentWorkflow(snapshot.id, uiRunID: unrelatedUIRunID))
        #expect(!owner.isWorkflowExecuting(snapshot.id, uiRunID: unrelatedUIRunID))
        #expect(snapshot.state == .running) // Presentation never rewrites the receipt.
    }

    @Test func newerCompletedReceiptSurvivesAnOlderLateCancellationSnapshot() throws {
        var completed = try run(); completed.state = .completed
        completed.output = .object(["value": .integer(1)])
        completed.updatedAt = Date(timeIntervalSince1970: 200)
        var older = completed; older.state = .cancelled; older.output = nil
        older.updatedAt = Date(timeIntervalSince1970: 100)
        let conversation = completed.parentSession.conversationID
        let entries = HanlinWorkflowRunPresentation.merged([
            [.init(conversationID: conversation, conversationTitle: "Original", temporary: false, run: completed)],
            [.init(conversationID: conversation, conversationTitle: "Original", temporary: false, run: older)]
        ])
        let saved = try #require(entries.first)
        #expect(entries.count == 1 && saved.run.state == .completed && saved.run.output == completed.output)
    }

    @Test func temporaryAndStoredReceiptsNeverCollapseAcrossScope() throws {
        let snapshot = try run()
        let id = snapshot.parentSession.conversationID
        let stored = HanlinWorkflowRunEntry(conversationID: id, conversationTitle: "Stored", temporary: false, run: snapshot)
        let temporary = HanlinWorkflowRunEntry(conversationID: id, conversationTitle: "Temporary", temporary: true, run: snapshot)
        let other = HanlinWorkflowRunEntry(conversationID: UUID(), conversationTitle: "Other", temporary: false, run: snapshot)
        #expect(Set([stored.id, temporary.id, other.id]).count == 3)
        #expect(HanlinWorkflowRunPresentation.merged([[stored, temporary, other]]).count == 3)
    }

    @Test func uncertainOrRunningCheckpointCannotBeOfferedAsResume() throws {
        var snapshot = try run(); snapshot.state = .needsReconciliation
        snapshot.checkpoints["write"] = .init(path: "write", state: .uncertain)
        #expect(!HanlinWorkflowRunPresentation.canResume(snapshot, executing: false))
        snapshot.checkpoints["write"]?.state = .running
        #expect(!HanlinWorkflowRunPresentation.canResume(snapshot, executing: false))
        snapshot.checkpoints["write"]?.state = .failed
        #expect(!HanlinWorkflowRunPresentation.canResume(snapshot, executing: false))
        snapshot.checkpoints["write"]?.state = .waiting
        snapshot.state = .awaitingInput
        #expect(HanlinWorkflowRunPresentation.canResume(snapshot, executing: false))
        #expect(!HanlinWorkflowRunPresentation.canResume(snapshot, executing: true))
    }

    @Test func retryNeedsAnActualNoEffectReceiptAndReconcileNeedsAnUncertainStep() {
        let invocationID = UUID()
        var checkpoint = HanlinWorkflowStepCheckpoint(path: "write", invocationID: invocationID, state: .failed)
        #expect(!HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: false))
        checkpoint.receipt = .init(invocationID: invocationID, effectState: .uncertain)
        #expect(!HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: false))
        checkpoint.receipt?.effectState = .confirmedCommitted
        #expect(!HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: false))
        checkpoint.receipt?.effectState = .confirmedNoEffect
        #expect(HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: false))
        #expect(!HanlinWorkflowRunPresentation.canRetry(checkpoint, executing: true))
        checkpoint.state = .uncertain
        #expect(HanlinWorkflowRunPresentation.canReconcile(checkpoint, executing: false))
        #expect(!HanlinWorkflowRunPresentation.canReconcile(checkpoint, executing: true))
        checkpoint.state = .completed
        #expect(!HanlinWorkflowRunPresentation.canReconcile(checkpoint, executing: false))
    }

    @Test func exportUsesActualCanonicalRunAndInvocationIDs() throws {
        var snapshot = try run(); snapshot.state = .paused
        let invocationID = UUID()
        snapshot.checkpoints["value"] = .init(path: "value", invocationID: invocationID,
            state: .completed, output: .integer(1),
            receipt: .init(invocationID: invocationID, sessionID: snapshot.parentSession.id,
                runID: snapshot.parentRunID, effectState: .confirmedNoEffect))
        let text = try HanlinWorkflowJSON.display(snapshot)
        let decoded = try JSONDecoder().decode(HanlinAgentWorkflowRun.self, from: Data(text.utf8))
        #expect(decoded == snapshot)
        #expect(decoded.checkpoints["value"]?.receipt?.invocationID == invocationID)
        #expect(decoded.parentSession == snapshot.parentSession && decoded.parentRunID == snapshot.parentRunID)
    }
}
