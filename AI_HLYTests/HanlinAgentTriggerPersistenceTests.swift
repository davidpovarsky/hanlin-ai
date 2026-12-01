import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentTriggerPersistenceTests {
    private func fixture() throws -> (ModelContainer, AllModels, HanlinAgentProfile) {
        let container = try ModelContainer(for: AllModels.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let definition = HanlinAgentWorkflowDefinition(title: "Original workflow")
        var profile = HanlinAgentProfile(name: "Original owner", model: .init(provider: "fixture", modelID: "base"),
            workflows: [definition])
        profile.triggers = [.init(title: "Actual import", enabled: true, eventKind: .fileImported,
            workflowID: definition.id, mode: .automatic)]
        let row = AllModels(id: profile.id, name: "base_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: 0, company: "fixture")
        try row.setAgentProfile(profile, in: container.mainContext)
        container.mainContext.insert(row)
        try container.mainContext.save()
        return (container, row, profile)
    }

    @Test func originalAgentRowReopensDeliveryAndDeduplicatesWithoutChangingProfile() throws {
        let (container, row, profile) = try fixture()
        let profileBytes = row.agentProfileJSON
        let event = HanlinAgentTriggerEvent(id: "original-inbox:batch:item", kind: .fileImported,
            sourceID: "fixture", payload: .object(["itemID": .string("owned-item")]))
        var queue = try row.agentTriggerQueue()
        let admitted = try queue.ingest(event, trigger: profile.triggers[0], ownerProfileID: row.id, profile: profile)
        let id = try #require(admitted)
        try row.saveAgentTriggerQueue(queue, replacing: nil, in: container.mainContext)

        let reopenedContext = ModelContext(container)
        let reopenedRows = try reopenedContext.fetch(FetchDescriptor<AllModels>())
        let reopened = try #require(reopenedRows.first { $0.id == profile.id })
        var restored = try reopened.agentTriggerQueue()
        #expect(restored.revision == 1 && restored.deliveries.first?.id == id)
        let duplicate = try restored.ingest(event, trigger: profile.triggers[0], ownerProfileID: row.id, profile: profile)
        #expect(duplicate == nil && restored.deliveries.count == 1)
        #expect(reopened.agentProfileJSON == profileBytes && reopened.agentProfileHistoryJSON == row.agentProfileHistoryJSON)
    }

    @Test func anotherContextCannotOverwriteNewerOriginalQueueRevision() throws {
        let (container, row, profile) = try fixture()
        let otherContext = ModelContext(container)
        let values = try otherContext.fetch(FetchDescriptor<AllModels>())
        let stale = try #require(values.first { $0.id == profile.id })
        let expected = stale.agentTriggerQueueJSON
        var next = try row.agentTriggerQueue()
        let event = HanlinAgentTriggerEvent(id: "first", kind: .fileImported, sourceID: "fixture", payload: .object([:]))
        _ = try next.ingest(event, trigger: profile.triggers[0], ownerProfileID: profile.id, profile: profile)
        try row.saveAgentTriggerQueue(next, replacing: nil, in: container.mainContext)
        let protectedBytes = row.agentTriggerQueueJSON

        #expect(throws: HanlinHostError.storeConflict) {
            try stale.saveAgentTriggerQueue(.init(), replacing: expected, in: otherContext)
        }
        let verifier = ModelContext(container)
        let persisted = try verifier.fetch(FetchDescriptor<AllModels>()).first { $0.id == profile.id }
        #expect(persisted?.agentTriggerQueueJSON == protectedBytes)
    }

    @Test func restartPreservesActualIdentifiersAndAnUncertainAttemptWithoutReplay() throws {
        let (container, row, profile) = try fixture()
        var queue = try row.agentTriggerQueue()
        let event = HanlinAgentTriggerEvent(id: "actual", kind: .fileImported, sourceID: "fixture", payload: .object([:]))
        _ = try queue.ingest(event, trigger: profile.triggers[0], ownerProfileID: profile.id, profile: profile)
        let runID = UUID(), conversationID = UUID()
        queue.deliveries[0].state = .running; queue.deliveries[0].attempts = 1
        queue.deliveries[0].canonicalRunID = runID; queue.deliveries[0].conversationID = conversationID
        try row.saveAgentTriggerQueue(queue, replacing: nil, in: container.mainContext)

        let reopenedContext = ModelContext(container)
        let rows = try reopenedContext.fetch(FetchDescriptor<AllModels>())
        let reopened = try #require(rows.first { $0.id == profile.id })
        var recovered = try reopened.agentTriggerQueue()
        recovered.recoverInterrupted()
        try reopened.saveAgentTriggerQueue(recovered, replacing: reopened.agentTriggerQueueJSON, in: reopenedContext)
        let actual = try reopened.agentTriggerQueue().deliveries[0]
        #expect(actual.state == .needsReconciliation && actual.effectState == .uncertain)
        #expect(actual.canonicalRunID == runID && actual.conversationID == conversationID)
        #expect(actual.attemptHistory?.count == 1 && actual.attemptHistory?.first?.canonicalRunID == runID)
        #expect(actual.isPending == false)
    }

    @Test func unsupportedOriginalQueueDoesNotBecomeAnEmptyQueue() throws {
        let (container, row, _) = try fixture()
        var future = HanlinAgentTriggerQueue(); future.schemaVersion = 2
        row.agentTriggerQueueJSON = String(decoding: try JSONEncoder().encode(future), as: UTF8.self)
        try container.mainContext.save()
        let before = row.agentTriggerQueueJSON
        #expect(throws: HanlinHostError.invalidRecord) { try row.agentTriggerQueue() }
        #expect(row.agentTriggerQueueJSON == before)
    }
}
