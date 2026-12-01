import Foundation
import Testing
import HanlinHostContracts
@testable import AI_Hanlin

@MainActor
@Suite("Trigger UI controls use original delivery state and live admission")
struct HanlinTriggerDeliveryUITests {
    private func delivery(mode: HanlinAgentTriggerDefinition.Mode = .manual) throws -> HanlinAgentTriggerDelivery {
        let profile = HanlinAgentProfile(name: "Fixture", model: .init(provider: "fixture", modelID: "fixture"))
        var trigger = HanlinAgentTriggerDefinition(title: "Fixture", eventKind: .manual,
            target: .agent, task: .literal(.string("Fixture task")))
        trigger.enabled = true; trigger.mode = mode
        return try .init(trigger: trigger, ownerProfileID: profile.id, profile: profile,
            event: .init(id: "fixture-event", kind: .manual, sourceID: "fixture", payload: .object([:])))
    }

    @Test func manualRunNeverReplaysAnAdmittedOrUncertainDelivery() throws {
        let original = try delivery()
        #expect(HanlinTriggerDeliveryPresentation.canRun(original))
        var admitted = original; admitted.canonicalRunID = UUID()
        #expect(!HanlinTriggerDeliveryPresentation.canRun(admitted))
        var uncertain = original; uncertain.effectState = .uncertain
        #expect(!HanlinTriggerDeliveryPresentation.canRun(uncertain))
        for state in [HanlinAgentTriggerDelivery.State.running, .completed, .failed, .cancelled, .needsReconciliation, .missed] {
            var changed = original; changed.state = state
            #expect(!HanlinTriggerDeliveryPresentation.canRun(changed))
        }
    }

    @Test func runningSnapshotAloneDoesNotEnableLiveCancellation() throws {
        var value = try delivery(); value.state = .running
        #expect(!HanlinTriggerDeliveryPresentation.canCancel(value, live: false))
        #expect(HanlinTriggerDeliveryPresentation.canCancel(value, live: true))
        value.state = .needsReconciliation
        #expect(!HanlinTriggerDeliveryPresentation.canCancel(value, live: true))
    }

    @Test func liveAdmissionMustMatchOriginalConversationRowProfileAndOwnerToken() throws {
        var value = try delivery()
        let conversation = UUID(), row = UUID(), run = UUID()
        value.conversationID = conversation; value.responseRowID = row; value.uiRunID = run
        let actual = HanlinConversationRunAdmission(conversationID: conversation, responseRowID: row,
            uiRunID: run, profileID: value.profile.id)
        #expect(HanlinTriggerDeliveryPresentation.matchesLiveAdmission(value,
            admission: actual, ownerRunID: run, isRunning: true))
        #expect(!HanlinTriggerDeliveryPresentation.matchesLiveAdmission(value,
            admission: actual, ownerRunID: nil, isRunning: true))
        #expect(!HanlinTriggerDeliveryPresentation.matchesLiveAdmission(value,
            admission: actual, ownerRunID: UUID(), isRunning: true))
        #expect(!HanlinTriggerDeliveryPresentation.matchesLiveAdmission(value,
            admission: actual, ownerRunID: run, isRunning: false))
        let otherAdmissions = [
            HanlinConversationRunAdmission(conversationID: UUID(), responseRowID: row,
                uiRunID: run, profileID: value.profile.id),
            HanlinConversationRunAdmission(conversationID: conversation, responseRowID: UUID(),
                uiRunID: run, profileID: value.profile.id),
            HanlinConversationRunAdmission(conversationID: conversation, responseRowID: row,
                uiRunID: UUID(), profileID: value.profile.id),
            HanlinConversationRunAdmission(conversationID: conversation, responseRowID: row,
                uiRunID: run, profileID: UUID())
        ]
        for other in otherAdmissions {
            #expect(!HanlinTriggerDeliveryPresentation.matchesLiveAdmission(value,
                admission: other, ownerRunID: run, isRunning: true))
        }
    }

    @Test func testEventAlwaysWaitsInTheOriginalQueueEvenForAutomaticDefinition() throws {
        let original = try delivery(mode: .automatic)
        let test = try HanlinTriggerDeliveryPresentation.testEvent(original.event)
        #expect(test.isTest && test.id == original.event.id && test.payload == original.event.payload)
        var queue = HanlinAgentTriggerQueue()
        let id = try queue.ingest(test, trigger: original.trigger,
            ownerProfileID: original.ownerProfileID, profile: original.profile)
        #expect(id != nil && queue.deliveries.count == 1)
        #expect(queue.deliveries[0].state == .waitingForUser)
        #expect(queue.deliveries[0].canonicalRunID == nil && queue.deliveries[0].effectState == .notDispatched)
        #expect(try queue.ingest(test, trigger: original.trigger,
            ownerProfileID: original.ownerProfileID, profile: original.profile) == nil)
    }
}
