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

    @Test func recordedWorkspaceLinksUseOnlyIssuedCanonicalRunsAndKeepTemporaryScope() throws {
        var snapshot = try run()
        let rootID = snapshot.parentSession.conversationID
        let childID = UUID(), childConversationID = UUID(), unissuedID = UUID()
        let childInvocationID = UUID(), unissuedInvocationID = UUID()
        snapshot.checkpoints["child"] = .init(path: "child", invocationID: childInvocationID, state: .completed,
            receipt: .init(invocationID: childInvocationID, runID: childID, effectState: .confirmedNoEffect))
        snapshot.checkpoints["unissued"] = .init(path: "unissued", invocationID: unissuedInvocationID, state: .completed,
            receipt: .init(invocationID: unissuedInvocationID, runID: unissuedID, effectState: .confirmedNoEffect))
        let parent = HanlinAgentWorkspaceRun(id: snapshot.parentRunID, conversationID: rootID,
            profileID: snapshot.profile.id, profileName: "Parent", rowID: nil, isDelegated: false)
        let child = HanlinAgentWorkspaceRun(id: childID, conversationID: childConversationID,
            profileID: UUID(), profileName: "Child", rowID: nil, isDelegated: true)
        let unrelated = HanlinAgentWorkspaceRun(id: UUID(), conversationID: rootID,
            profileID: snapshot.profile.id, profileName: "Other run", rowID: nil, isDelegated: false)
        let entry = HanlinWorkflowRunEntry(conversationID: rootID, conversationTitle: "Original", temporary: false, run: snapshot)
        let choices = HanlinWorkflowRunPresentation.workspaceRuns(for: entry, from: [unrelated, parent, child])
        #expect(choices == [parent, child])
        #expect(!choices.contains { $0.id == snapshot.id || $0.id == unissuedID })
        #expect(choices.last?.conversationID == childConversationID)
        #expect(entry.conversationID == rootID)
        let temporary = HanlinWorkflowRunEntry(conversationID: rootID, conversationTitle: "Temporary", temporary: true, run: snapshot)
        #expect(HanlinWorkflowRunPresentation.workspaceRuns(for: temporary, from: [parent, child]).isEmpty)
        let collidingJournalID = HanlinAgentWorkspaceRun(id: snapshot.id, conversationID: rootID,
            profileID: snapshot.profile.id, profileName: "Unrelated canonical run", rowID: nil, isDelegated: false)
        #expect(HanlinWorkflowRunPresentation.workspaceRuns(for: entry, from: [collidingJournalID]).isEmpty)
    }

}
