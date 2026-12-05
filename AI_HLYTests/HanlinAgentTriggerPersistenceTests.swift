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
    @Test func failedScheduledAdmissionIsNotAcknowledgedAndDoesNotAdvanceCursor() throws {
        let (container, row, original) = try fixture()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        var profile = original
        profile.triggers[0].eventKind = .scheduled
        profile.triggers[0].schedule = .init(kind: .once, startAt: due, timeZoneIdentifier: "UTC")
        try row.setAgentProfile(profile, in: container.mainContext)
        try container.mainContext.save()
        let trigger = try #require(try row.agentProfileSnapshot()).triggers[0]
        let profileBytes = row.agentProfileJSON
        var failAdmission = true
        var acknowledged: [UUID]?
        var eventIDs: [String] = []
        var cursorSaves = 0

        func deliver() throws {
            try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: row, missed: false,
                receive: { event in
                    eventIDs.append(event.id)
                    let result = try HanlinApplicationAgentTriggers.admit(event, onlyTrigger: trigger.id, owners: [row],
                        target: { _, owner in owner },
                        save: { queue, owner in
                            if failAdmission { throw HanlinHostError.storeConflict }
                            try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
                        })
                    acknowledged = result.admitted
                    return result.admitted
                },
                markMissed: { _ in Issue.record("An on-time delivery was marked missed.") },
                save: { queue, owner in
                    cursorSaves += 1
                    try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
                })
        }

        #expect(throws: HanlinHostError.storeConflict) { try deliver() }
        #expect(acknowledged == nil)
        #expect(cursorSaves == 0)
        #expect(try row.agentTriggerQueue().deliveries.isEmpty)
        #expect(try row.agentTriggerQueue().scheduleCursors[trigger.id] == nil)
        #expect(row.agentTriggerQueueJSON == nil)

        failAdmission = false
        try deliver()
        let committed = try #require(row.agentTriggerQueue().deliveries.first)
        #expect(acknowledged == [committed.id])
        #expect(try row.agentTriggerQueue().scheduleCursors[trigger.id] == due)
        #expect(committed.canonicalRunID == nil && committed.effectState == .notDispatched)
        try deliver()
        #expect(acknowledged == [])
        #expect(Set(eventIDs).count == 1 && eventIDs.first == committed.event.id)
        #expect(try row.agentTriggerQueue().deliveries.map(\.id) == [committed.id])
        #expect(try row.agentTriggerQueue().scheduleCursors[trigger.id] == due)
        #expect(row.agentProfileJSON == profileBytes)
    }

    @Test func failedOwnerDoesNotBlockIndependentOwnerAndRetryDoesNotDuplicateItsDelivery() throws {
        let (container, failed, _) = try fixture()
        let workflow = HanlinAgentWorkflowDefinition(title: "Independent workflow")
        var profile = HanlinAgentProfile(name: "Independent owner", model: .init(provider: "fixture", modelID: "base"),
            workflows: [workflow])
        profile.triggers = [.init(title: "Independent import", enabled: true, eventKind: .fileImported,
            workflowID: workflow.id, mode: .automatic)]
        let independent = AllModels(id: profile.id, name: "base_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: 1, company: "fixture")
        try independent.setAgentProfile(profile, in: container.mainContext)
        container.mainContext.insert(independent)
        try container.mainContext.save()
        let event = HanlinAgentTriggerEvent(id: "independent-owner-event", kind: .fileImported,
            sourceID: "fixture", payload: .object(["itemID": .string("owned-item")]))
        var failFirstOwner = true
        var attemptedOwners: [UUID] = []
        var acknowledged: [UUID]?

        func receive() throws -> [UUID] {
            try HanlinApplicationAgentTriggers.admit(event, owners: [failed, independent],
                target: { _, owner in owner },
                save: { queue, owner in
                    attemptedOwners.append(owner.id)
                    if failFirstOwner && owner.id == failed.id { throw HanlinHostError.storeConflict }
                    try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
                }).admitted
        }

        #expect(throws: HanlinHostError.storeConflict) { acknowledged = try receive() }
        #expect(acknowledged == nil)
        #expect(attemptedOwners == [failed.id, independent.id])
        #expect(try failed.agentTriggerQueue().deliveries.isEmpty)
        let saved = try independent.agentTriggerQueue()
        let originalID = try #require(saved.deliveries.first?.id)

        failFirstOwner = false
        attemptedOwners = []
        let retried = try receive()
        let recoveredID = try #require(failed.agentTriggerQueue().deliveries.first?.id)
        #expect(retried == [recoveredID])
        #expect(attemptedOwners == [failed.id])
        #expect(try independent.agentTriggerQueue() == saved)
        #expect(try independent.agentTriggerQueue().deliveries.map(\.id) == [originalID])
        #expect(try receive().isEmpty)
        #expect(try failed.agentTriggerQueue().deliveries.map(\.id) == [recoveredID])
    }

    @Test func rejectedEventIsAcknowledgedOnlyAfterItsRejectionIsDurable() throws {
        let (container, row, profile) = try fixture()
        let event = HanlinAgentTriggerEvent(id: "rejected-event", kind: .fileImported, sourceID: "fixture", payload: .object([:]))
        var failSave = true
        var successfulSaves = 0
        var acknowledged: [UUID]?

        func receive() throws -> (admitted: [UUID], rejection: Error?) {
            try HanlinApplicationAgentTriggers.admit(event, owners: [row],
                target: { _, _ in throw HanlinHostError.staleContext },
                save: { queue, owner in
                    if failSave { throw HanlinHostError.storeConflict }
                    try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
                    successfulSaves += 1
                })
        }

        #expect(throws: HanlinHostError.storeConflict) { acknowledged = try receive().admitted }
        #expect(acknowledged == nil && row.agentTriggerQueueJSON == nil)
        failSave = false
        let result = try receive()
        #expect(result.admitted.isEmpty && result.rejection as? HanlinHostError == .staleContext)
        let rejection = try #require(row.agentTriggerQueue().rejections?.first)
        #expect(rejection.eventID == event.id && rejection.triggerID == profile.triggers[0].id)
        #expect(try row.agentTriggerQueue().deliveries.isEmpty)
        #expect(try receive().admitted.isEmpty)
        #expect(try row.agentTriggerQueue().rejections?.count == 1)
        #expect(successfulSaves == 1)
    }

    @Test(arguments: ["missed", "cursor"])
    func missedScheduleRetryCompletesOriginalDeliveryAfterCommitFailure(failingBoundary: String) throws {
        let (container, row, original) = try fixture()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        var profile = original
        profile.triggers[0].eventKind = .scheduled
        profile.triggers[0].schedule = .init(kind: .once, startAt: due, timeZoneIdentifier: "UTC", missedRunPolicy: .skip)
        try row.setAgentProfile(profile, in: container.mainContext)
        try container.mainContext.save()
        let trigger = try #require(try row.agentProfileSnapshot()).triggers[0]
        var failedOnce = false
        var missedAttempts: [UUID] = []
        var admittedIDs: [[UUID]] = []

        func save(_ queue: HanlinAgentTriggerQueue, _ owner: AllModels) throws {
            try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
        }
        func deliver() throws {
            try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: row, missed: true,
                receive: { event in
                    let result = try HanlinApplicationAgentTriggers.admit(event, onlyTrigger: trigger.id, owners: [row],
                        target: { _, owner in owner }, save: save)
                    admittedIDs.append(result.admitted)
                    return result.admitted
                },
                markMissed: { id in
                    missedAttempts.append(id)
                    if failingBoundary == "missed" && !failedOnce {
                        failedOnce = true
                        throw HanlinHostError.storeConflict
                    }
                    var queue = try row.agentTriggerQueue()
                    let index = try #require(queue.deliveries.firstIndex { $0.id == id })
                    queue.deliveries[index].state = .missed
                    try save(queue, row)
                },
                save: { queue, owner in
                    if failingBoundary == "cursor" && !failedOnce {
                        failedOnce = true
                        throw HanlinHostError.storeConflict
                    }
                    try save(queue, owner)
                })
        }

        #expect(throws: HanlinHostError.storeConflict) { try deliver() }
        let interrupted = try row.agentTriggerQueue()
        let originalDelivery = try #require(interrupted.deliveries.first)
        #expect(interrupted.deliveries.count == 1 && interrupted.scheduleCursors[trigger.id] == nil)
        #expect(originalDelivery.state == (failingBoundary == "missed" ? .queued : .missed))
        #expect(originalDelivery.attempts == 0 && originalDelivery.canonicalRunID == nil)
        #expect(originalDelivery.effectState == .notDispatched)
        try deliver()

        let reopenedContext = ModelContext(container)
        let reopened = try #require(reopenedContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let restored = try reopened.agentTriggerQueue()
        let finished = try #require(restored.deliveries.first)
        #expect(restored.deliveries.count == 1 && finished.id == originalDelivery.id)
        #expect(finished.eventIDs == originalDelivery.eventIDs && finished.state == .missed)
        #expect(finished.attempts == 0 && finished.canonicalRunID == nil && finished.effectState == .notDispatched)
        #expect(restored.scheduleCursors[trigger.id] == due)
        #expect(admittedIDs == [[originalDelivery.id], []])
        #expect(missedAttempts == Array(repeating: originalDelivery.id, count: failingBoundary == "missed" ? 2 : 1))

        let attempts = missedAttempts
        try deliver()
        #expect(missedAttempts == attempts)
        #expect(try row.agentTriggerQueue().deliveries == restored.deliveries)
    }

    @Test(arguments: [HanlinAgentTriggerDelivery.State.running, .completed, .needsReconciliation, .queued])
    func missedScheduleRecoveryPreservesStartedAndTerminalDeliveries(state: HanlinAgentTriggerDelivery.State) throws {
        let (container, row, original) = try fixture()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        var profile = original
        profile.triggers[0].eventKind = .scheduled
        profile.triggers[0].schedule = .init(kind: .once, startAt: due, timeZoneIdentifier: "UTC", missedRunPolicy: .skip)
        try row.setAgentProfile(profile, in: container.mainContext)
        try container.mainContext.save()
        let trigger = try #require(try row.agentProfileSnapshot()).triggers[0]
        func save(_ queue: HanlinAgentTriggerQueue, _ owner: AllModels) throws {
            try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
        }
        func receive(_ event: HanlinAgentTriggerEvent) throws -> [UUID] {
            try HanlinApplicationAgentTriggers.admit(event, onlyTrigger: trigger.id, owners: [row],
                target: { _, owner in owner }, save: save).admitted
        }
        try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: row, missed: false,
            receive: receive, markMissed: { _ in Issue.record("An on-time delivery was marked missed.") }, save: save)
        var queue = try row.agentTriggerQueue()
        queue.scheduleCursors[trigger.id] = nil
        queue.deliveries[0].state = state
        queue.deliveries[0].attempts = 1
        queue.deliveries[0].canonicalRunID = UUID()
        queue.deliveries[0].conversationID = UUID()
        queue.deliveries[0].effectState = state == .completed ? .confirmedCommitted
            : state == .queued ? .confirmedNoEffect : .uncertain
        queue.deliveries[0].output = .object(["receipt": .string("Original persisted result")])
        try save(queue, row)
        let preserved = try row.agentTriggerQueue().deliveries

        try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: row, missed: true,
            receive: receive,
            markMissed: { _ in Issue.record("A started or completed delivery was replaced with a missed receipt.") },
            save: save)
        #expect(try row.agentTriggerQueue().deliveries == preserved)
        #expect(try row.agentTriggerQueue().scheduleCursors[trigger.id] == due)
    }

    @Test(arguments: ["admission", "cursor"])
    func skippedScheduleIsNeverRunnableAcrossAdmissionOrCursorFailure(failingBoundary: String) throws {
        let (container, row, original) = try fixture()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        var profile = original
        profile.triggers[0].eventKind = .scheduled
        profile.triggers[0].schedule = .init(kind: .once, startAt: due, timeZoneIdentifier: "UTC", missedRunPolicy: .skip)
        try row.setAgentProfile(profile, in: container.mainContext)
        try container.mainContext.save()
        let trigger = try #require(try row.agentProfileSnapshot()).triggers[0]
        var failedOnce = false
        var acknowledged: [UUID]?

        func save(_ queue: HanlinAgentTriggerQueue, _ owner: AllModels) throws {
            try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
        }
        func deliver() throws {
            try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: row, missed: true,
                receive: { event in
                    let result = try HanlinApplicationAgentTriggers.admit(event, onlyTrigger: trigger.id,
                        onlyOwner: row.id, missedSchedule: true, owners: [row],
                        target: { _, owner in owner },
                        save: { queue, owner in
                            #expect(queue.deliveries.allSatisfy { $0.state == .missed && !$0.isPending })
                            if failingBoundary == "admission" && !failedOnce {
                                failedOnce = true
                                throw HanlinHostError.storeConflict
                            }
                            try save(queue, owner)
                        })
                    acknowledged = result.admitted
                    return result.admitted
                },
                markMissed: { _ in Issue.record("A new skipped schedule required a second state commit.") },
                save: { queue, owner in
                    if failingBoundary == "cursor" && !failedOnce {
                        failedOnce = true
                        throw HanlinHostError.storeConflict
                    }
                    try save(queue, owner)
                })
        }

        #expect(throws: HanlinHostError.storeConflict) { try deliver() }
        let interrupted = try row.agentTriggerQueue()
        #expect(interrupted.scheduleCursors[trigger.id] == nil)
        // drain() admits only isPending deliveries. Neither failed boundary may expose one.
        #expect(interrupted.deliveries.allSatisfy { $0.state == .missed && !$0.isPending })
        if failingBoundary == "admission" {
            #expect(acknowledged == nil && interrupted.deliveries.isEmpty)
        } else {
            let committed = try #require(interrupted.deliveries.first)
            #expect(acknowledged == [committed.id])
        }
        try deliver()
        let reopenedContext = ModelContext(container)
        let reopened = try #require(reopenedContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let restored = try reopened.agentTriggerQueue()
        let delivery = try #require(restored.deliveries.first)
        #expect(restored.deliveries.count == 1 && delivery.state == .missed && !delivery.isPending)
        #expect(delivery.attempts == 0 && delivery.canonicalRunID == nil && delivery.effectState == .notDispatched)
        #expect(restored.scheduleCursors[trigger.id] == due)
        if let committed = interrupted.deliveries.first { #expect(delivery.id == committed.id) }
        try deliver()
        #expect(acknowledged == [])
        #expect(try row.agentTriggerQueue().deliveries == restored.deliveries)
    }

    @Test func scheduledAdmissionScopesCopiedTriggerIdentityToItsOriginalOwner() throws {
        let (container, first, original) = try fixture()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        var profile = original
        profile.triggers[0].eventKind = .scheduled
        profile.triggers[0].schedule = .init(kind: .once, startAt: due, timeZoneIdentifier: "UTC", missedRunPolicy: .skip)
        try first.setAgentProfile(profile, in: container.mainContext)
        let trigger = profile.triggers[0]
        var other = HanlinAgentProfile(name: "Copied schedule owner", model: profile.model, workflows: profile.workflows)
        other.triggers = [trigger]
        let second = AllModels(id: other.id, name: "base_agent_" + other.id.uuidString,
            displayName: other.name, identity: "agent", position: 1, company: "fixture")
        try second.setAgentProfile(other, in: container.mainContext)
        container.mainContext.insert(second)
        try container.mainContext.save()

        func save(_ queue: HanlinAgentTriggerQueue, _ owner: AllModels) throws {
            try owner.saveAgentTriggerQueue(queue, replacing: owner.agentTriggerQueueJSON, in: container.mainContext)
        }
        func deliver(to owner: AllModels) throws {
            try HanlinApplicationAgentTriggers.admitScheduled(due, trigger: trigger, owner: owner, missed: true,
                receive: { event in
                    try HanlinApplicationAgentTriggers.admit(event, onlyTrigger: trigger.id, onlyOwner: owner.id,
                        missedSchedule: true, owners: [first, second], target: { _, profile in profile }, save: save).admitted
                },
                markMissed: { _ in Issue.record("A new skipped schedule required a second state commit.") },
                save: save)
        }
        try deliver(to: first)
        let firstQueue = try first.agentTriggerQueue()
        #expect(firstQueue.deliveries.count == 1 && firstQueue.deliveries.first?.ownerProfileID == first.id)
        #expect(firstQueue.deliveries.first?.state == .missed && firstQueue.scheduleCursors[trigger.id] == due)
        #expect(try second.agentTriggerQueue().deliveries.isEmpty)
        #expect(try second.agentTriggerQueue().scheduleCursors[trigger.id] == nil)

        try deliver(to: second)
        let secondQueue = try second.agentTriggerQueue()
        #expect(secondQueue.deliveries.count == 1 && secondQueue.deliveries.first?.ownerProfileID == second.id)
        #expect(secondQueue.deliveries.first?.state == .missed && secondQueue.scheduleCursors[trigger.id] == due)
        #expect(firstQueue.deliveries.first?.id != secondQueue.deliveries.first?.id)
        #expect(try first.agentTriggerQueue() == firstQueue)
    }

}
