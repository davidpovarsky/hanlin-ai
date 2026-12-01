import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentWorkflowAppTests {
    @Test func temporaryWorkflowReceiptSurvivesOwnerRecreationWithoutPersistentBytes() async throws {
        let container = try ModelContainer(for: ChatRecords.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let row = ChatRecords(name: "Temporary", type: "chat"), owner = try #require(row.id), invocationID = UUID()
        let namespace = try HanlinConversationNamespace(app: "hanlin", account: "temporary", workspace: "memory", space: owner.uuidString)
        let origin = HanlinHostSession(conversationID: owner,
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let receipt = HanlinWorkflowHostReceipt(invocationID: invocationID, operationID: "fixture.read",
            session: origin, runID: UUID(), output: .object(["observed": .bool(true)]), effectState: .confirmedNoEffect)
        let record = HanlinConversationRecord(namespace: namespace, conversationID: invocationID, revision: 0,
            entries: [.init(runID: receipt.runID, step: 0, sequence: 0, payload: .workflowHostReceipt(receipt))])
        let original = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: true, childConversationID: invocationID)
        try await original.save(record, replacing: nil)
        let reopened = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: true, childConversationID: invocationID)
        #expect(try await reopened.load(invocationID, namespace: namespace) == record)
        #expect(row.agentChildSDKRecordsData == nil && row.agentSDKRecordData == nil)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).isEmpty)
        let parent = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: true)
        _ = try parent.clearHistory(replacementText: "Cleared")
        #expect(row.agentTransientChildSDKRecordsData == nil)
        do { _ = try await reopened.load(invocationID, namespace: namespace); Issue.record("Old temporary receipt survived clear.") }
        catch { #expect(error as? HanlinHostError == .staleContext) }
    }

    @Test func nativeNotificationAcknowledgmentsRetainTheirActualMeaning() throws {
        let id = UUID()
        let accepted = HanlinAppleMutationReceipt(operationID: "notifications.schedule", ids: ["example"], meaning: .acceptedBySystem)
        let requested = HanlinAppleMutationReceipt(operationID: "notifications.remove_pending", ids: ["example"], meaning: .requested)
        let acceptedOutput = try HanlinWorkflowAppleReceiptAdapter.outcome(operationID: accepted.operationID,
            resultJSON: String(decoding: JSONEncoder().encode(accepted), as: UTF8.self), invocationID: id)
        let requestedOutput = try HanlinWorkflowAppleReceiptAdapter.outcome(operationID: requested.operationID,
            resultJSON: String(decoding: JSONEncoder().encode(requested), as: UTF8.self), invocationID: id)
        #expect(acceptedOutput.receipt.effectState == .confirmedCommitted)
        #expect(requestedOutput.receipt.effectState == .uncertain)
        #expect(try HanlinWorkflowValue.lookup("/meaning", in: acceptedOutput.output) == .string("acceptedBySystem"))
        #expect(try HanlinWorkflowValue.lookup("/meaning", in: requestedOutput.output) == .string("requested"))
    }

    @Test func nativeAcknowledgmentForAnotherOperationCannotCompleteTheStep() throws {
        let wrong = HanlinAppleMutationReceipt(operationID: "notifications.remove_delivered", ids: ["example"], meaning: .requested)
        #expect(throws: (any Error).self) {
            try HanlinWorkflowAppleReceiptAdapter.outcome(operationID: "notifications.remove_pending",
                resultJSON: String(decoding: JSONEncoder().encode(wrong), as: UTF8.self), invocationID: UUID())
        }
    }

    @Test func disabledWorkflowExportHasNoRequestToolProjection() throws {
        var profile = HanlinAgentProfile(name: "Workflows", model: .init(provider: "fixture", modelID: "base"))
        let enabled = HanlinAgentWorkflowDefinition(title: "Enabled", toolExposure: .deferred)
        let disabled = HanlinAgentWorkflowDefinition(title: "Disabled", toolExposure: .disabled)
        profile.workflows = [enabled, disabled]
        let descriptors = HanlinAgentWorkflowTools.descriptors(profiles: [profile])
        let tools = try HanlinAgentWorkflowTools.tools(profiles: [profile])
        let enabledName = HanlinAgentWorkflowTools.toolName(profileID: profile.id, workflowID: enabled.id)
        let disabledName = HanlinAgentWorkflowTools.toolName(profileID: profile.id, workflowID: disabled.id)
        #expect(descriptors.contains { $0.reference.capabilityID == enabledName })
        #expect(!descriptors.contains { $0.reference.capabilityID == disabledName })
        #expect(tools.contains { $0.name == enabledName } && !tools.contains { $0.name == disabledName })
    }
    @Test func independentlyOwnedRunLifecyclesDoNotSupersedeAnotherAgent() async throws {
        let first = AgentRunLifecycleCoordinator(), second = AgentRunLifecycleCoordinator()
        let firstID = UUID(), secondID = UUID()
        let firstAdmission = try #require(first.reserveRunAdmission(runID: firstID))
        #expect(await first.beginRun(admission: firstAdmission, recorder: nil))
        let secondAdmission = try #require(second.reserveRunAdmission(runID: secondID))
        #expect(await second.beginRun(admission: secondAdmission, recorder: nil))
        #expect(first.isCurrentRun(firstID) && first.isCurrentAdmission(firstAdmission))
        #expect(second.isCurrentRun(secondID) && second.isCurrentAdmission(secondAdmission))
        await second.cancelRun(runID: secondID)
        #expect(first.isCurrentRun(firstID))
        #expect(!second.isCurrentRun(secondID))
        first.finishRun(runID: firstID)
    }

}
