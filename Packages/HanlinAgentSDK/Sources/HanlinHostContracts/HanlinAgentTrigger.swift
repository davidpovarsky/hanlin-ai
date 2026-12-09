import Foundation
import HanlinPlatformContracts

/// An observed host event. Payload is input data, never an execution grant.
public struct HanlinAgentTriggerEvent: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case shareReceived, fileImported, cloudKitChanged, notificationDelivered, notificationAction
        case pushReceived, scheduled, dataChanged, sensorChanged, appLifecycle, agentCompleted, workflowCompleted, manual
    }
    public var id: String
    public var kind: Kind
    public var sourceID: String
    public var occurredAt: Date
    public var correlationID: String?
    public var payload: HanlinJSONValue
    public var isTest: Bool
    public init(id: String, kind: Kind, sourceID: String, occurredAt: Date = .now,
                correlationID: String? = nil, payload: HanlinJSONValue, isTest: Bool = false) {
        self.id = id; self.kind = kind; self.sourceID = sourceID; self.occurredAt = occurredAt
        self.correlationID = correlationID; self.payload = payload; self.isTest = isTest
    }
    public func validate() throws {
        guard !id.isEmpty, !sourceID.isEmpty, occurredAt.timeIntervalSince1970.isFinite else { throw HanlinHostError.invalidArguments }
    }
    public var environment: HanlinJSONValue {
        .object(["event": .object(["id": .string(id), "kind": .string(kind.rawValue), "sourceID": .string(sourceID),
            "occurredAt": .string(ISO8601DateFormatter().string(from: occurredAt)),
            "correlationID": correlationID.map(HanlinJSONValue.string) ?? .null,
            "payload": payload, "isTest": .bool(isTest)])])
    }
}

/// The system can deliver a background opportunity later than this schedule. The schedule
/// describes due instants; it does not claim the app can execute at those instants.
public struct HanlinAgentSchedule: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case once, interval, calendar }
    public enum MissedRunPolicy: String, Codable, CaseIterable, Sendable { case skip, latest, catchUp }
    public enum RepeatedTimePolicy: String, Codable, CaseIterable, Sendable { case first, last }
    public struct Components: Codable, Hashable, Sendable {
        public var year: Int?, month: Int?, day: Int?, hour: Int?, minute: Int?, second: Int?
        public var weekday: Int?, weekdayOrdinal: Int?, weekOfMonth: Int?, weekOfYear: Int?
        public init(year: Int? = nil, month: Int? = nil, day: Int? = nil, hour: Int? = nil,
                    minute: Int? = nil, second: Int? = nil, weekday: Int? = nil,
                    weekdayOrdinal: Int? = nil, weekOfMonth: Int? = nil, weekOfYear: Int? = nil) {
            self.year = year; self.month = month; self.day = day; self.hour = hour
            self.minute = minute; self.second = second; self.weekday = weekday
            self.weekdayOrdinal = weekdayOrdinal; self.weekOfMonth = weekOfMonth; self.weekOfYear = weekOfYear
        }
        var dateComponents: DateComponents {
            var value = DateComponents()
            value.year = year; value.month = month; value.day = day; value.hour = hour; value.minute = minute
            value.second = second; value.weekday = weekday; value.weekdayOrdinal = weekdayOrdinal
            value.weekOfMonth = weekOfMonth; value.weekOfYear = weekOfYear
            return value
        }
    }
    public var kind: Kind
    public var startAt: Date
    public var intervalSeconds: Double?
    public var components: Components?
    public var timeZoneIdentifier: String
    public var missedRunPolicy: MissedRunPolicy
    public var repeatedTimePolicy: RepeatedTimePolicy
    /// Optional user-selected tolerance for skip policy. Nil keeps only a due instant
    /// delivered on time; delayed OS opportunities are represented as missed receipts.
    public var latenessToleranceSeconds: Double?
    public init(kind: Kind, startAt: Date, intervalSeconds: Double? = nil, components: Components? = nil,
                timeZoneIdentifier: String = TimeZone.current.identifier, missedRunPolicy: MissedRunPolicy = .latest,
                repeatedTimePolicy: RepeatedTimePolicy = .first, latenessToleranceSeconds: Double? = nil) {
        self.kind = kind; self.startAt = startAt; self.intervalSeconds = intervalSeconds; self.components = components
        self.timeZoneIdentifier = timeZoneIdentifier; self.missedRunPolicy = missedRunPolicy
        self.repeatedTimePolicy = repeatedTimePolicy; self.latenessToleranceSeconds = latenessToleranceSeconds
    }
    public func validate() throws {
        guard startAt.timeIntervalSince1970.isFinite, TimeZone(identifier: timeZoneIdentifier) != nil,
              latenessToleranceSeconds.map({ $0.isFinite && $0 >= 0 }) ?? true else { throw HanlinHostError.invalidArguments }
        switch kind {
        case .once: break
        case .interval:
            guard let intervalSeconds, intervalSeconds.isFinite, intervalSeconds > 0 else { throw HanlinHostError.invalidArguments }
        case .calendar:
            guard let components, components.dateComponents != DateComponents() else { throw HanlinHostError.invalidArguments }
            guard components.month.map({ (1...12).contains($0) }) ?? true,
                  components.day.map({ (1...31).contains($0) }) ?? true,
                  components.hour.map({ (0...23).contains($0) }) ?? true,
                  components.minute.map({ (0...59).contains($0) }) ?? true,
                  components.second.map({ (0...59).contains($0) }) ?? true,
                  components.weekday.map({ (1...7).contains($0) }) ?? true else { throw HanlinHostError.invalidArguments }
        }
    }
    public func next(after cursor: Date) throws -> Date? {
        try validate()
        switch kind {
        case .once: return startAt > cursor ? startAt : nil
        case .interval:
            guard let intervalSeconds else { throw HanlinHostError.invalidArguments }
            if cursor < startAt { return startAt }
            let count = floor(cursor.timeIntervalSince(startAt) / intervalSeconds) + 1
            let offset = count * intervalSeconds
            guard count.isFinite, offset.isFinite else { throw HanlinHostError.invalidArguments }
            let date = startAt.addingTimeInterval(offset)
            guard date.timeIntervalSinceReferenceDate.isFinite else { throw HanlinHostError.invalidArguments }
            if date > cursor { return date }
            // Division can round a previously returned occurrence down to the prior ordinal.
            // Try the following anchored occurrence once; a nonadvancing Date remains invalid.
            let followingCount = count + 1
            let followingOffset = followingCount * intervalSeconds
            guard followingCount > count, followingOffset.isFinite else { throw HanlinHostError.invalidArguments }
            let followingDate = startAt.addingTimeInterval(followingOffset)
            guard followingDate.timeIntervalSinceReferenceDate.isFinite, followingDate > cursor else {
                throw HanlinHostError.invalidArguments
            }
            return followingDate
        case .calendar:
            guard let components, let zone = TimeZone(identifier: timeZoneIdentifier) else { throw HanlinHostError.invalidArguments }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
            // Components has no nanoseconds, so Calendar matches whole-second instants.
            let beforeStart = Date(timeIntervalSinceReferenceDate:
                startAt.timeIntervalSinceReferenceDate.rounded(.up) - 1)
            return calendar.nextDate(after: max(cursor, beforeStart),
                matching: components.dateComponents, matchingPolicy: .nextTime,
                repeatedTimePolicy: repeatedTimePolicy == .first ? .first : .last, direction: .forward)
        }
    }
    /// Efficient latest/skip recovery does not enumerate every missed interval.
    public func latest(onOrBefore cursor: Date) throws -> Date? {
        try validate()
        guard cursor >= startAt else { return nil }
        switch kind {
        case .once: return startAt
        case .interval:
            guard let intervalSeconds else { throw HanlinHostError.invalidArguments }
            let count = floor(cursor.timeIntervalSince(startAt) / intervalSeconds)
            let offset = count * intervalSeconds
            guard count.isFinite, offset.isFinite else { throw HanlinHostError.invalidArguments }
            return startAt.addingTimeInterval(offset)
        case .calendar:
            guard let components, let zone = TimeZone(identifier: timeZoneIdentifier) else { throw HanlinHostError.invalidArguments }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
            let inclusive = Date(timeIntervalSinceReferenceDate: cursor.timeIntervalSinceReferenceDate.nextUp)
            guard let value = calendar.nextDate(after: inclusive, matching: components.dateComponents,
                matchingPolicy: .nextTime, repeatedTimePolicy: repeatedTimePolicy == .first ? .first : .last,
                direction: .backward), value >= startAt, value <= cursor else { return nil }
            return value
        }
    }
}

public struct HanlinAgentTriggerDefinition: Codable, Hashable, Sendable, Identifiable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case manual, automatic }
    public enum Target: String, Codable, CaseIterable, Sendable { case agent, workflow }
    public enum Coalescing: String, Codable, CaseIterable, Sendable { case everyEvent, latestPending, byCorrelation }
    public enum ExecutionPolicy: String, Codable, CaseIterable, Sendable { case foregroundOnly, whenSystemAllows }
    public struct ReadOnlyRetry: Codable, Hashable, Sendable {
        public var maximumAttempts: Int
        public var delaySeconds: Double
        public init(maximumAttempts: Int, delaySeconds: Double = 0) {
            self.maximumAttempts = maximumAttempts; self.delaySeconds = delaySeconds
        }
    }
    public var id: UUID
    public var revision: Int
    public var title: String
    public var enabled: Bool
    public var eventKind: HanlinAgentTriggerEvent.Kind
    public var sourceID: String?
    public var filter: HanlinWorkflowCondition?
    public var target: Target
    /// Nil uses this profile. A specified target must resolve in this host's existing catalog.
    public var agentID: UUID?
    public var agentRevision: Int?
    public var workflowID: UUID?
    public var workflowRevision: Int?
    public var conversationID: UUID?
    public var inputs: HanlinWorkflowValue
    public var task: HanlinWorkflowValue?
    public var mode: Mode
    public var executionPolicy: ExecutionPolicy
    public var coalescing: Coalescing
    public var delaySeconds: Double
    public var maximumConcurrentRuns: Int?
    public var readOnlyRetry: ReadOnlyRetry?
    public var schedule: HanlinAgentSchedule?
    public init(id: UUID = UUID(), revision: Int = 1, title: String, enabled: Bool = false,
                eventKind: HanlinAgentTriggerEvent.Kind, sourceID: String? = nil,
                filter: HanlinWorkflowCondition? = nil, target: Target = .workflow,
                agentID: UUID? = nil, agentRevision: Int? = nil, workflowID: UUID? = nil,
                workflowRevision: Int? = nil, conversationID: UUID? = nil,
                inputs: HanlinWorkflowValue = .reference("/event/payload"), task: HanlinWorkflowValue? = nil,
                mode: Mode = .manual, executionPolicy: ExecutionPolicy = .foregroundOnly,
                coalescing: Coalescing = .everyEvent, delaySeconds: Double = 0,
                maximumConcurrentRuns: Int? = nil, readOnlyRetry: ReadOnlyRetry? = nil,
                schedule: HanlinAgentSchedule? = nil) {
        self.id = id; self.revision = revision; self.title = title; self.enabled = enabled
        self.eventKind = eventKind; self.sourceID = sourceID; self.filter = filter; self.target = target
        self.agentID = agentID; self.agentRevision = agentRevision; self.workflowID = workflowID
        self.workflowRevision = workflowRevision; self.conversationID = conversationID
        self.inputs = inputs; self.task = task; self.mode = mode; self.executionPolicy = executionPolicy
        self.coalescing = coalescing; self.delaySeconds = delaySeconds
        self.maximumConcurrentRuns = maximumConcurrentRuns; self.readOnlyRetry = readOnlyRetry; self.schedule = schedule
    }
    public func validate() throws {
        guard revision > 0, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              sourceID.map({ !$0.isEmpty }) ?? true, agentRevision.map({ $0 > 0 }) ?? true,
              workflowRevision.map({ $0 > 0 }) ?? true, maximumConcurrentRuns.map({ $0 > 0 }) ?? true,
              delaySeconds.isFinite, delaySeconds >= 0 else { throw HanlinHostError.invalidArguments }
        if target == .workflow { guard workflowID != nil else { throw HanlinHostError.invalidArguments } }
        if target == .agent { guard task != nil else { throw HanlinHostError.invalidArguments } }
        if let readOnlyRetry {
            guard readOnlyRetry.maximumAttempts > 0, readOnlyRetry.delaySeconds.isFinite,
                  readOnlyRetry.delaySeconds >= 0 else { throw HanlinHostError.invalidArguments }
        }
        if eventKind == .scheduled { guard schedule != nil else { throw HanlinHostError.invalidArguments } }
        try schedule?.validate()
    }
    public func matches(_ event: HanlinAgentTriggerEvent) throws -> Bool {
        try validate(); try event.validate()
        guard enabled, event.kind == eventKind, sourceID.map({ $0 == event.sourceID }) ?? true else { return false }
        return try filter?.evaluate(in: event.environment) ?? true
    }
    public func duplicated() -> Self {
        var copy = self; copy.id = UUID(); copy.revision = 1; copy.enabled = false
        return copy
    }
}

public struct HanlinAgentTriggerAttempt: Codable, Hashable, Sendable {
    public var number: Int
    public var conversationID: UUID?
    public var responseRowID: UUID?
    public var uiRunID: UUID?
    public var canonicalRunID: UUID?
    public var workflowRunID: UUID?
    public var effectState: HanlinHostEffectState
    public var state: HanlinAgentTriggerDelivery.State
    public var completedAt: Date
    public init(delivery: HanlinAgentTriggerDelivery, completedAt: Date = .now) {
        number = delivery.attempts; conversationID = delivery.conversationID
        responseRowID = delivery.responseRowID; uiRunID = delivery.uiRunID
        canonicalRunID = delivery.canonicalRunID; workflowRunID = delivery.workflowRunID
        effectState = delivery.effectState; state = delivery.state; self.completedAt = completedAt
    }
}

public struct HanlinAgentTriggerRejection: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var triggerID: UUID
    public var eventID: String
    public var occurredAt: Date
    public var message: String
    public init(id: UUID = UUID(), triggerID: UUID, eventID: String, occurredAt: Date = .now, message: String) {
        self.id = id; self.triggerID = triggerID; self.eventID = eventID
        self.occurredAt = occurredAt; self.message = message
    }
}

/// Queue state is a value persisted by the host's ORIGINAL store before dispatch.
/// It provides durable at-least-once deduplication; native effects may still require reconciliation.
public struct HanlinAgentTriggerDelivery: Codable, Hashable, Sendable, Identifiable {
    public enum State: String, Codable, CaseIterable, Sendable {
        case queued, waitingForUser, waitingForForeground, running, completed, failed, cancelled, needsReconciliation, blocked, missed
    }
    public var id: UUID
    public var trigger: HanlinAgentTriggerDefinition
    public var ownerProfileID: UUID
    public var profile: HanlinAgentProfile
    public var event: HanlinAgentTriggerEvent
    public var eventIDs: [String]
    public var inputs: HanlinJSONValue
    public var task: String?
    /// An optional opaque host-protected task; raw task text is absent from durable receipts.
    public var protectedTask: HanlinJSONValue?
    public var state: State
    public var notBefore: Date
    public var attempts: Int
    public var attemptHistory: [HanlinAgentTriggerAttempt]?
    public var conversationID: UUID?
    public var responseRowID: UUID?
    public var uiRunID: UUID?
    public var canonicalRunID: UUID?
    public var workflowRunID: UUID?
    public var effectState: HanlinHostEffectState
    public var output: HanlinJSONValue?
    public var error: String?
    public var createdAt: Date
    public var updatedAt: Date
    public init(id: UUID = UUID(), trigger: HanlinAgentTriggerDefinition, ownerProfileID: UUID,
                profile: HanlinAgentProfile, event: HanlinAgentTriggerEvent, now: Date = .now) throws {
        try trigger.validate(); try profile.validate(); try event.validate()
        self.id = id; self.trigger = trigger; self.ownerProfileID = ownerProfileID; self.profile = profile
        self.event = event; self.eventIDs = [event.id]; self.inputs = try trigger.inputs.resolve(in: event.environment)
        if let expression = trigger.task {
            guard case .string(let text) = try expression.resolve(in: event.environment) else { throw HanlinHostError.invalidArguments }
            self.task = text
        } else { self.task = nil }
        self.state = trigger.mode == .manual || event.isTest ? .waitingForUser : .queued
        self.notBefore = now.addingTimeInterval(trigger.delaySeconds)
        self.attempts = 0; self.effectState = .notDispatched; self.createdAt = now; self.updatedAt = now
    }
    public var isPending: Bool { [.queued, .waitingForUser, .waitingForForeground].contains(state) }
}

public struct HanlinAgentTriggerQueue: Codable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var revision: UInt64 = 0
    public var deliveries: [HanlinAgentTriggerDelivery] = []
    public var scheduleCursors: [UUID: Date] = [:]
    public var rejections: [HanlinAgentTriggerRejection]?
    public init() {}

    /// Return nil for an event already durably seen by this same stable trigger identity.
    /// Coalescing only changes undispatched work in the same frozen profile revision.
    @discardableResult
    public mutating func ingest(_ event: HanlinAgentTriggerEvent, trigger: HanlinAgentTriggerDefinition,
                                ownerProfileID: UUID, profile: HanlinAgentProfile, now: Date = .now) throws -> UUID? {
        guard try trigger.matches(event) else { return nil }
        guard !deliveries.contains(where: { $0.trigger.id == trigger.id && $0.eventIDs.contains(event.id) }) else { return nil }
        let candidate = try HanlinAgentTriggerDelivery(trigger: trigger, ownerProfileID: ownerProfileID,
            profile: profile, event: event, now: now)
        if trigger.coalescing != .everyEvent, let index = deliveries.firstIndex(where: {
            $0.trigger == trigger && $0.profile == profile && $0.ownerProfileID == ownerProfileID && $0.isPending
                && $0.attempts == 0 && $0.event.isTest == event.isTest
                && (trigger.coalescing == .latestPending || (event.correlationID != nil && $0.event.correlationID == event.correlationID))
        }) {
            deliveries[index].eventIDs.append(event.id); deliveries[index].event = event
            deliveries[index].inputs = candidate.inputs; deliveries[index].task = candidate.task
            deliveries[index].protectedTask = candidate.protectedTask
            deliveries[index].notBefore = candidate.notBefore; deliveries[index].updatedAt = now
            return deliveries[index].id
        }
        deliveries.append(candidate)
        return candidate.id
    }

    public mutating func recoverInterrupted(now: Date = .now) {
        for index in deliveries.indices where deliveries[index].state == .running {
            deliveries[index].state = .needsReconciliation
            deliveries[index].effectState = .uncertain
            deliveries[index].error = "The previous process ended after admission. Inspect the original run receipts before continuing."
            deliveries[index].updatedAt = now
            var history = deliveries[index].attemptHistory ?? []
            if !history.contains(where: { $0.number == deliveries[index].attempts }) {
                history.append(.init(delivery: deliveries[index], completedAt: now))
            }
            deliveries[index].attemptHistory = history
        }
    }

    /// Only the original host can supply the verified effect receipt. This never upgrades
    /// an uncertain write to a fresh automatic retry.
    public mutating func finish(_ id: UUID, state: HanlinAgentTriggerDelivery.State,
                                effectState: HanlinHostEffectState, output: HanlinJSONValue? = nil,
                                error: String? = nil, now: Date = .now) throws {
        guard let index = deliveries.firstIndex(where: { $0.id == id }), deliveries[index].state == .running,
              [.completed, .failed, .cancelled, .needsReconciliation, .blocked].contains(state) else { throw HanlinHostError.staleContext }
        deliveries[index].state = effectState == .uncertain ? .needsReconciliation : state
        deliveries[index].effectState = effectState; deliveries[index].output = output
        deliveries[index].error = error; deliveries[index].updatedAt = now
        var history = deliveries[index].attemptHistory ?? []
        history.append(.init(delivery: deliveries[index], completedAt: now))
        deliveries[index].attemptHistory = history
        if state == .failed, [.confirmedNoEffect, .notDispatched].contains(effectState),
           let retry = deliveries[index].trigger.readOnlyRetry, deliveries[index].attempts < retry.maximumAttempts {
            deliveries[index].state = .queued
            deliveries[index].notBefore = now.addingTimeInterval(retry.delaySeconds)
        }
    }
}
