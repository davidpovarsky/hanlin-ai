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
        let admitted = try queue.ingest(first, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        let id = try #require(admitted)
        queue = try JSONDecoder().decode(HanlinAgentTriggerQueue.self, from: JSONEncoder().encode(queue))
        let duplicate = try queue.ingest(first, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        #expect(duplicate == nil)
        var second = first; second.id = "share:batch-2"; second.payload = .object(["value": .integer(2)])
        let coalesced = try queue.ingest(second, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        #expect(coalesced == id)
        #expect(queue.deliveries.count == 1 && queue.deliveries[0].eventIDs == [first.id, second.id])
        #expect(queue.deliveries[0].inputs == second.payload)
        queue.deliveries[0].state = .running
        var third = first; third.id = "share:batch-3"
        let newDelivery = try queue.ingest(third, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        #expect(newDelivery != id)
        #expect(queue.deliveries.count == 2)
    }

    @Test func disabledTriggersAndTestEventsCannotSilentlyStartAutomation() throws {
        let (profile, initial) = configured()
        var trigger = initial; trigger.enabled = false
        let observed = HanlinAgentTriggerEvent(id: "actual", kind: .shareReceived, sourceID: "original-inbox", payload: .object([:]))
        var queue = HanlinAgentTriggerQueue()
        let disabled = try queue.ingest(observed, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        #expect(disabled == nil)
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
        let admitted = try queue.ingest(event, trigger: trigger, ownerProfileID: profile.id, profile: profile)
        let id = try #require(admitted)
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
        let firstDate = try schedule.next(after: start)
        let first = try #require(firstDate)
        schedule.repeatedTimePolicy = .last
        let lastDate = try schedule.next(after: start)
        let last = try #require(lastDate)
        #expect(last.timeIntervalSince(first) == 3_600)
        let interval = HanlinAgentSchedule(kind: .interval, startAt: start, intervalSeconds: 60)
        #expect(try interval.next(after: start.addingTimeInterval(149)) == start.addingTimeInterval(180))
        #expect(try HanlinAgentSchedule(kind: .once, startAt: start).next(after: start) == nil)
        #expect(throws: (any Error).self) { try HanlinAgentSchedule(kind: .interval, startAt: start, intervalSeconds: 0).validate() }
    }

    @Test func latestRecoveryUsesActualIntervalWithoutEnumeratingMissedRuns() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start, intervalSeconds: 0.25)
        let latest = try schedule.latest(onOrBefore: start.addingTimeInterval(25_000_000.11))
        #expect(latest == start.addingTimeInterval(25_000_000))
        let before = try schedule.latest(onOrBefore: start.addingTimeInterval(-1))
        #expect(before == nil)
        let once = try HanlinAgentSchedule(kind: .once, startAt: start).latest(onOrBefore: start)
        #expect(once == start)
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
