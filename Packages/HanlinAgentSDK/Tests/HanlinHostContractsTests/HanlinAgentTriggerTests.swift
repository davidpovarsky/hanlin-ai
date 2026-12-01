import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinAgentTriggerTests {
    private func configured() -> (HanlinAgentProfile, HanlinAgentTriggerDefinition) {
        let workflow = HanlinAgentWorkflowDefinition(title: "Observed input")
        let profile = HanlinAgentProfile(name: "Event owner", model: .init(provider: "fixture", modelID: "base"), workflows: [workflow])
        let trigger = HanlinAgentTriggerDefinition(title: "Share input", enabled: true, eventKind: .shareReceived,
            workflowID: workflow.id, mode: .automatic)
        return (profile, trigger)
    }
    @Test func durableEventIdentityDeduplicatesAfterEncodingAndCoalescesOnlyPendingWork() throws {
        let (profile, initial) = configured()
        var trigger = initial; trigger.coalescing = .byCorrelation
        var queue = HanlinAgentTriggerQueue()
        let first = HanlinAgentTriggerEvent(id: "share:batch-1", kind: .shareReceived, sourceID: "original-inbox",
            correlationID: "same-batch", payload: .object(["value": .integer(1)]))
        let id = try #require(queue.ingest(first, trigger: trigger, ownerProfileID: profile.id, profile: profile))
        queue = try JSONDecoder().decode(HanlinAgentTriggerQueue.self, from: JSONEncoder().encode(queue))
        #expect(try queue.ingest(first, trigger: trigger, ownerProfileID: profile.id, profile: profile) == nil)
        var second = first; second.id = "share:batch-2"; second.payload = .object(["value": .integer(2)])
        #expect(try queue.ingest(second, trigger: trigger, ownerProfileID: profile.id, profile: profile) == id)
        #expect(queue.deliveries.count == 1 && queue.deliveries[0].eventIDs == [first.id, second.id])
        #expect(queue.deliveries[0].inputs == second.payload)
        queue.deliveries[0].state = .running
        var third = first; third.id = "share:batch-3"
        #expect(try queue.ingest(third, trigger: trigger, ownerProfileID: profile.id, profile: profile) != id)
        #expect(queue.deliveries.count == 2)
    }

    @Test func disabledTriggersAndTestEventsCannotSilentlyStartAutomation() throws {
        let (profile, initial) = configured()
        var trigger = initial; trigger.enabled = false
        let observed = HanlinAgentTriggerEvent(id: "actual", kind: .shareReceived, sourceID: "original-inbox", payload: .object([:]))
        var queue = HanlinAgentTriggerQueue()
        #expect(try queue.ingest(observed, trigger: trigger, ownerProfileID: profile.id, profile: profile) == nil)
        trigger.enabled = true
        var test = observed; test.id = "manual-test"; test.isTest = true
        _ = try queue.ingest(test, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        #expect(queue.deliveries.first?.state == .waitingForUser)
    }

    @Test func processLossPreservesUncertainRunIdentityAndPreventsAutomaticRetry() throws {
        let (profile, initial) = configured()
        var trigger = initial; trigger.readOnlyRetry = .init(maximumAttempts: 4, delaySeconds: 2)
        var queue = HanlinAgentTriggerQueue()
        let event = HanlinAgentTriggerEvent(id: "actual", kind: .shareReceived, sourceID: "original-inbox", payload: .object([:]))
        let id = try #require(queue.ingest(event, trigger: trigger, ownerProfileID: profile.id, profile: profile))
        queue.deliveries[0].state = .running; queue.deliveries[0].attempts = 1
        let actualRun = UUID(); queue.deliveries[0].uiRunID = actualRun
        var reopened = try JSONDecoder().decode(HanlinAgentTriggerQueue.self, from: JSONEncoder().encode(queue))
        reopened.recoverInterrupted()
        #expect(reopened.deliveries[0].id == id && reopened.deliveries[0].uiRunID == actualRun)
        #expect(reopened.deliveries[0].state == .needsReconciliation && reopened.deliveries[0].effectState == .uncertain)
        try queue.finish(id, state: .failed, effectState: .confirmedNoEffect)
        #expect(queue.deliveries[0].state == .queued)
        queue.deliveries[0].state = .running
        try queue.finish(id, state: .failed, effectState: .uncertain)
        #expect(queue.deliveries[0].state == .needsReconciliation)
    }

    @Test func scheduleUsesRealCalendarTimezoneAndExplicitRepeatedTimePolicy() throws {
        let start = try #require(ISO8601DateFormatter().date(from: "2026-11-01T00:00:00Z"))
        var schedule = HanlinAgentSchedule(kind: .calendar, startAt: start,
            components: .init(hour: 1, minute: 30), timeZoneIdentifier: "America/New_York")
        let first = try #require(schedule.next(after: start))
        schedule.repeatedTimePolicy = .last
        let last = try #require(schedule.next(after: start))
        #expect(last.timeIntervalSince(first) == 3_600)
        let interval = HanlinAgentSchedule(kind: .interval, startAt: start, intervalSeconds: 60)
        #expect(try interval.next(after: start.addingTimeInterval(149)) == start.addingTimeInterval(180))
        #expect(try HanlinAgentSchedule(kind: .once, startAt: start).next(after: start) == nil)
        #expect(throws: (any Error).self) { try HanlinAgentSchedule(kind: .interval, startAt: start, intervalSeconds: 0).validate() }
    }

    @Test func profileCopyDisablesAutomationAndAssignsNewTriggerIdentities() throws {
        var (profile, trigger) = configured()
        trigger.agentID = profile.id; trigger.agentRevision = profile.revision
        profile.triggers = [trigger]
        try profile.validate()
        let copy = profile.duplicated()
        #expect(copy.triggers.count == 1 && copy.triggers[0].id != trigger.id)
        #expect(copy.triggers[0].enabled == false && copy.triggers[0].agentID == copy.id)
        #expect(copy.triggers[0].agentRevision == nil)
        try copy.validate()
    }
}
