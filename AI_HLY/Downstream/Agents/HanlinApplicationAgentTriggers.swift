import BackgroundTasks
import CloudKit
import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptStore
import SwiftData
import UIKit

/// Host event admission over the ORIGINAL agent rows and conversation controller.
/// It schedules existing runs; it is not another agent engine or persistence service.
@MainActor
final class HanlinApplicationAgentTriggers {
    private weak var application: HanlinApplicationContext?
    private var prepared = false
    private var foreground = false
    private var backgroundOpportunity: UUID?
    private var live: [UUID: Task<Void, Never>] = [:]
    private var controllers: [UUID: HanlinConversationController] = [:]
    private var userInitiatedRuns = Set<UUID>()
    private var livePolicies: [UUID: HanlinAgentTriggerDefinition.ExecutionPolicy] = [:]
    private var opportunityByDelivery: [UUID: UUID] = [:]
    private var timer: Timer?
    private var polling = false
    private var submittedBackgroundDate: Date?
    private(set) var lastError: String?

    init(application: HanlinApplicationContext) { self.application = application }

    private var app: HanlinApplicationContext {
        get throws {
            guard let application else { throw HanlinHostError.staleContext }
            return application
        }
    }

    private func rows() throws -> [AllModels] {
        try app.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>()).filter { $0.identity == "agent" && !$0.isDeleted }
    }

    private func row(_ id: UUID) throws -> AllModels {
        let matches = try rows().filter { $0.id == id }
        guard matches.count == 1, let row = matches.first else { throw HanlinHostError.staleContext }
        return row
    }

    func prepare() throws {
        guard !prepared else { return }
        for row in try rows() {
            do {
                var queue = try row.agentTriggerQueue()
                let old = queue
                queue.recoverInterrupted()
                if old != queue { try save(queue, row: row) }
            } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        }
        prepared = true
    }

    func deliveries(profileID: UUID?) throws -> [HanlinAgentTriggerDelivery] {
        try prepare()
        return try rows().filter { profileID == nil || $0.id == profileID }
            .flatMap { try $0.agentTriggerQueue().deliveries }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func rejections(profileID: UUID?) throws -> [HanlinAgentTriggerRejection] {
        try rows().filter { profileID == nil || $0.id == profileID }
            .flatMap { try $0.agentTriggerQueue().rejections ?? [] }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    private func protection(for profile: HanlinAgentProfile) throws -> HanlinWorkflowProtectedInputs {
        let application = try app
        let namespace = try application.configuration.namespace(conversationID: profile.id, temporary: false)
        return try .init(profileID: profile.id, namespace: namespace,
            keychain: HanlinAppProviderCredentials.shared.toolValueStore(in: application.modelContainer.mainContext),
            requireAuthority: { [weak application] in
                guard let application,
                      let current = try application.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>())
                        .first(where: { $0.id == profile.id && $0.identity == "agent" && !$0.isDeleted }),
                      try current.agentProfileSnapshot() == profile else { throw HanlinHostError.staleContext }
            })
    }

    private func save(_ value: HanlinAgentTriggerQueue, row: AllModels) throws {
        var safe = value
        for index in safe.deliveries.indices {
            let policy = try protection(for: safe.deliveries[index].profile)
            let protected = try policy.protect(safe.deliveries[index])
            safe.deliveries[index] = protected
        }
        try row.saveAgentTriggerQueue(safe, replacing: row.agentTriggerQueueJSON,
            in: app.modelContainer.mainContext)
    }

    private func target(_ trigger: HanlinAgentTriggerDefinition, owner: HanlinAgentProfile) throws -> HanlinAgentProfile {
        let targetRow = try row(trigger.agentID ?? owner.id)
        guard let current = try targetRow.agentProfileSnapshot() else { throw HanlinHostError.staleContext }
        let profile: HanlinAgentProfile
        if let revision = trigger.agentRevision, revision != current.revision {
            guard let historical = targetRow.agentProfileHistory.first(where: { $0.revision == revision }) else {
                throw HanlinAgentProfileError.missingRevision(revision)
            }
            profile = historical
        } else { profile = current }
        if trigger.target == .workflow {
            guard let definition = profile.workflows.first(where: { $0.id == trigger.workflowID }),
                  trigger.workflowRevision.map({ $0 == definition.revision }) ?? true else {
                throw HanlinAgentProfileError.invalid("The trigger's pinned workflow revision is unavailable.")
            }
        }
        return profile
    }

    @discardableResult
    func receive(_ event: HanlinAgentTriggerEvent, onlyTrigger: UUID? = nil,
                 onlyOwner: UUID? = nil, missedSchedule: Bool = false) throws -> [UUID] {
        try prepare(); try event.validate()
        let event = try normalizedCloudEvent(event)
        defer { reschedule() }
        do {
            let result = try Self.admit(event, onlyTrigger: onlyTrigger, onlyOwner: onlyOwner,
                missedSchedule: missedSchedule, owners: rows(),
                target: { try target($0, owner: $1) }, save: { try save($0, row: $1) })
            if let rejection = result.rejection {
                lastError = AgentDiagnosticsRedactor.sanitize(rejection.localizedDescription)
            }
            return result.admitted
        } catch {
            lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
            throw error
        }
    }

    /// One admission path serves live events and focused original-row persistence tests.
    /// An owner is acknowledged only after its queue is durable; other owners still progress.
    static func admit(_ event: HanlinAgentTriggerEvent, onlyTrigger: UUID? = nil,
                      onlyOwner: UUID? = nil, missedSchedule: Bool = false, owners: [AllModels],
                      target: (HanlinAgentTriggerDefinition, HanlinAgentProfile) throws -> HanlinAgentProfile,
                      save: (HanlinAgentTriggerQueue, AllModels) throws -> Void) throws -> (admitted: [UUID], rejection: Error?) {
        if missedSchedule {
            guard event.kind == .scheduled, onlyOwner != nil, onlyTrigger != nil else {
                throw HanlinHostError.invalidArguments
            }
        }
        var admitted: [UUID] = []
        var firstRejection: Error?
        var firstFailure: Error?
        for ownerRow in owners where onlyOwner == nil || ownerRow.id == onlyOwner {
            do {
                guard let owner = try ownerRow.agentProfileSnapshot() else { continue }
                var queue = try ownerRow.agentTriggerQueue()
                let old = queue
                var ownerAdmissions: [UUID] = []
                for trigger in owner.triggers where onlyTrigger == nil || trigger.id == onlyTrigger {
                    do {
                        guard try trigger.matches(event) else { continue }
                        let profile = try target(trigger, owner)
                        var candidate = queue
                        if let id = try candidate.ingest(event, trigger: trigger, ownerProfileID: owner.id, profile: profile) {
                            if missedSchedule {
                                guard let index = candidate.deliveries.firstIndex(where: { $0.id == id }),
                                      candidate.deliveries[index].isPending, candidate.deliveries[index].attempts == 0,
                                      candidate.deliveries[index].effectState == .notDispatched,
                                      candidate.deliveries[index].canonicalRunID == nil else { throw HanlinHostError.staleContext }
                                // A skipped instant must never be durably visible to drain() as runnable.
                                candidate.deliveries[index].state = .missed
                            }
                            queue = candidate
                            ownerAdmissions.append(id)
                        }
                    } catch {
                        if firstRejection == nil { firstRejection = error }
                        var rejected = queue.rejections ?? []
                        if !rejected.contains(where: { $0.eventID == event.id && $0.triggerID == trigger.id }) {
                            rejected.append(.init(triggerID: trigger.id, eventID: event.id,
                                message: AgentDiagnosticsRedactor.sanitize(error.localizedDescription)))
                        }
                        queue.rejections = rejected
                    }
                }
                if queue != old { try save(queue, ownerRow) }
                admitted.append(contentsOf: ownerAdmissions)
            } catch { if firstFailure == nil { firstFailure = error } }
        }
        // The event source must retry a failed durable admission. Already committed owners
        // retain their original event IDs, so that retry cannot duplicate their deliveries.
        if let firstFailure { throw firstFailure }
        return (admitted, firstRejection)
    }

    private func normalizedCloudEvent(_ event: HanlinAgentTriggerEvent) throws -> HanlinAgentTriggerEvent {
        guard event.kind == .cloudKitChanged, let identity = try cloudIdentity(event.payload) else { return event }
        for owner in try rows() {
            for delivery in try owner.agentTriggerQueue().deliveries where delivery.event.kind == .cloudKitChanged
                && delivery.event.sourceID == event.sourceID {
                guard case .object(let before) = delivery.event.payload, case .object(let after) = event.payload,
                      before["containerID"] == after["containerID"],
                      let previous = try cloudIdentity(delivery.event.payload), identity.isEqual(previous) else { continue }
                var normalized = event
                normalized.id = delivery.event.id
                return normalized
            }
        }
        return event
    }

    private func cloudIdentity(_ value: HanlinJSONValue) throws -> CKNotification.ID? {
        guard case .object(let object) = value,
              case .string(let encoded)? = object["notificationIdentityArchive"],
              let bytes = Data(base64Encoded: encoded) else { return nil }
        // CKNotification.ID intentionally has no public string value. Secure coding plus
        // its public equality operation preserves identity without parsing a private payload.
        return try NSKeyedUnarchiver.unarchivedObject(ofClass: CKNotification.ID.self, from: bytes)
    }

    func setForeground(_ active: Bool) async {
        foreground = active
        if !active {
            timer?.invalidate(); timer = nil
            // Only an actual OS background opportunity owns automatic continuation.
            if backgroundOpportunity == nil {
                for (id, controller) in controllers {
                    if userInitiatedRuns.contains(id), livePolicies[id] == .whenSystemAllows { continue }
                    controller.stop(); live[id]?.cancel()
                }
            }
        }
        do {
            try prepare()
            if active {
                try await importShareEvents()
                try await pollSchedules(recoveredOpportunity: true)
                try drain()
            }
        } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        reschedule()
    }

    func savedOriginalData() {
        guard prepared else { return }
        // Original row/receipt saves do not create recursive "data changed" triggers.
        // Hosts submit a typed event for their actual business-data mutation.
        reschedule()
    }

    func run(_ id: UUID, profileID: UUID, expectedDelivery: HanlinAgentTriggerDelivery? = nil) async throws {
        try prepare()
        let owner = try row(profileID)
        var queue = try owner.agentTriggerQueue()
        guard let index = queue.deliveries.firstIndex(where: { $0.id == id }),
              queue.deliveries[index].isPending || queue.deliveries[index].state == .blocked,
              queue.deliveries[index].effectState == .notDispatched,
              queue.deliveries[index].canonicalRunID == nil else { throw HanlinHostError.staleContext }
        if let expectedDelivery, queue.deliveries[index] != expectedDelivery { throw HanlinHostError.staleContext }
        queue.deliveries[index].state = .queued
        queue.deliveries[index].notBefore = .now
        queue.deliveries[index].updatedAt = .now
        try save(queue, row: owner)
        guard foreground || UIApplication.shared.applicationState == .active else {
            throw HanlinAgentProfileError.invalid("Open the application to run this event manually.")
        }
        foreground = true
        try launch(id, ownerID: profileID, userInitiated: true)
        await live[id]?.value
    }

    func cancel(_ id: UUID, profileID: UUID) async throws {
        try prepare()
        _ = try requireDelivery(id, ownerID: profileID)
        if let task = live[id] {
            controllers[id]?.stop(); task.cancel()
            await task.value
            return
        }
        let owner = try row(profileID)
        var queue = try owner.agentTriggerQueue()
        guard let index = queue.deliveries.firstIndex(where: { $0.id == id }) else { throw HanlinHostError.invalidArguments }
        guard queue.deliveries[index].isPending || queue.deliveries[index].state == .blocked else {
            throw HanlinHostError.staleContext
        }
        queue.deliveries[index].state = .cancelled
        queue.deliveries[index].updatedAt = .now
        try save(queue, row: owner)
        reschedule()
    }

    func drain() throws {
        try prepare()
        for owner in try rows() {
            let queue = try owner.agentTriggerQueue()
            for delivery in queue.deliveries where [.queued, .waitingForForeground].contains(delivery.state)
                && delivery.notBefore <= Date() && live[delivery.id] == nil {
                if !foreground && (backgroundOpportunity == nil || delivery.trigger.executionPolicy == .foregroundOnly) {
                    try update(delivery.id, ownerID: owner.id) { $0.state = .waitingForForeground }
                    continue
                }
                let running = queue.deliveries.filter { $0.trigger.id == delivery.trigger.id && live[$0.id] != nil }.count
                if let maximum = delivery.trigger.maximumConcurrentRuns, running >= maximum { continue }
                do { try launch(delivery.id, ownerID: owner.id, userInitiated: false) }
                catch {
                    lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                    try update(delivery.id, ownerID: owner.id) {
                        $0.state = .blocked; $0.error = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                    }
                }
            }
        }
    }

    private func launch(_ id: UUID, ownerID: UUID, userInitiated: Bool) throws {
        guard live[id] == nil else { throw HanlinHostError.duplicateInvocation }
        let owner = try row(ownerID)
        var queue = try owner.agentTriggerQueue()
        guard let index = queue.deliveries.firstIndex(where: { $0.id == id }),
              queue.deliveries[index].isPending, queue.deliveries[index].notBefore <= Date(),
              let currentOwner = try owner.agentProfileSnapshot(),
              currentOwner.triggers.contains(where: { $0 == queue.deliveries[index].trigger && $0.enabled }) else {
            throw HanlinHostError.staleContext
        }
        let delivery = queue.deliveries[index]
        // Frozen configuration is never silently broadened after a queued event.
        try HanlinAgentAssistantToolExports.requireCurrent(delivery.profile, context: app.modelContainer.mainContext)
        let running = queue.deliveries.filter { $0.trigger.id == delivery.trigger.id && live[$0.id] != nil }.count
        if let maximum = delivery.trigger.maximumConcurrentRuns, running >= maximum { return }
        guard queue.deliveries[index].attempts < Int.max else { throw HanlinHostError.invalidRecord }
        queue.deliveries[index].state = .running
        queue.deliveries[index].conversationID = nil; queue.deliveries[index].responseRowID = nil
        queue.deliveries[index].uiRunID = nil; queue.deliveries[index].canonicalRunID = nil
        queue.deliveries[index].workflowRunID = nil; queue.deliveries[index].output = nil
        queue.deliveries[index].effectState = .notDispatched
        queue.deliveries[index].attempts += 1
        queue.deliveries[index].updatedAt = .now
        queue.deliveries[index].error = nil
        try save(queue, row: owner)
        if userInitiated { userInitiatedRuns.insert(id) }
        livePolicies[id] = delivery.trigger.executionPolicy
        if !foreground { opportunityByDelivery[id] = backgroundOpportunity }
        live[id] = Task { @MainActor [weak self] in
            guard let self else { return }
            await perform(id, ownerID: ownerID, userInitiated: userInitiated)
        }
    }

    private func update(_ id: UUID, ownerID: UUID,
                        _ change: (inout HanlinAgentTriggerDelivery) throws -> Void) throws {
        let owner = try row(ownerID)
        var queue = try owner.agentTriggerQueue()
        guard let index = queue.deliveries.firstIndex(where: { $0.id == id }) else { throw HanlinHostError.staleContext }
        try change(&queue.deliveries[index])
        queue.deliveries[index].updatedAt = .now
        try save(queue, row: owner)
    }

    private func perform(_ id: UUID, ownerID: UUID, userInitiated: Bool) async {
        defer {
            controllers.removeValue(forKey: id); live.removeValue(forKey: id)
            userInitiatedRuns.remove(id); livePolicies.removeValue(forKey: id)
            opportunityByDelivery.removeValue(forKey: id)
            do { try drain() } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
            reschedule()
        }
        var workflowResult: HanlinAgentWorkflowRun?
        var finalError: Error?
        do {
            let delivery = try requireDelivery(id, ownerID: ownerID)
            let application = try app
            let policy = try protection(for: delivery.profile)
            // Resolve before creating a provider request. Unavailable references remain pending.
            let inputs = try policy.resolve(delivery.inputs)
            if delivery.trigger.target == .agent, delivery.protectedTask != nil {
                throw HanlinWorkflowInputUnavailable(message: "Sensitive event fields must be passed as protected workflow inputs, not injected into model text or conversation history.")
            }
            let taskValue = try policy.resolve(delivery.task.map(HanlinJSONValue.string) ?? .null)
            let conversationID = try delivery.trigger.conversationID
                ?? application.createAgentConversation(profileID: delivery.profile.id, title: delivery.trigger.title,
                    requiresProvider: delivery.trigger.target == .agent)
            _ = try application.record(conversationID)
            try update(id, ownerID: ownerID) { $0.conversationID = conversationID }
            let controller = try application.conversationController(conversationID)
            controllers[id] = controller
            let admitted: @MainActor (HanlinConversationRunAdmission) throws -> Void = { [weak self] admission in
                guard let self else { throw HanlinHostError.staleContext }
                try Task.checkCancellation()
                let original = try self.requireDelivery(id, ownerID: ownerID)
                guard original.state == .running, admission.conversationID == conversationID,
                      admission.profileID == delivery.profile.id else { throw HanlinHostError.staleContext }
                try HanlinAgentAssistantToolExports.requireCurrent(delivery.profile,
                    context: self.app.modelContainer.mainContext)
                try self.update(id, ownerID: ownerID) {
                    $0.responseRowID = admission.responseRowID; $0.uiRunID = admission.uiRunID
                }
            }
            let stream: AsyncThrowingStream<HanlinConversationUpdate, Error>
            if delivery.trigger.target == .workflow {
                // Every admitted attempt has its own recorded ID; only verified no-effect
                // attempts can reach the explicit retry policy.
                let runID = UUID()
                try update(id, ownerID: ownerID) { $0.workflowRunID = runID }
                stream = try controller.sendWorkflow(.init(operation: .run,
                    workflowID: delivery.trigger.workflowID, runID: runID, inputs: inputs,
                    expectedRevision: delivery.profile.workflows.first { $0.id == delivery.trigger.workflowID }?.revision),
                    profileID: delivery.profile.id, userInitiated: userInitiated, onAdmission: admitted)
            } else {
                guard case .string(let task) = taskValue else { throw HanlinHostError.invalidArguments }
                stream = try controller.send(.init(text: task, modelRecordID: delivery.profile.id,
                    userInitiated: userInitiated), onAdmission: admitted)
            }
            for try await update in stream {
                try Task.checkCancellation()
                switch update {
                case .agentEvent(let event):
                    if try requireDelivery(id, ownerID: ownerID).canonicalRunID != event.runID {
                        try self.update(id, ownerID: ownerID) { $0.canonicalRunID = event.runID }
                    }
                case .workflowResult(let value):
                    workflowResult = try JSONDecoder().decode(HanlinAgentWorkflowRun.self,
                        from: value.canonicalJSONData(limits: .unbounded))
                default: break
                }
            }
        } catch { finalError = error }
        do {
            let delivery = try requireDelivery(id, ownerID: ownerID)
            if workflowResult == nil, let conversationID = delivery.conversationID, let workflowID = delivery.workflowRunID {
                let application = try app, record = try application.record(conversationID)
                workflowResult = try HanlinAppAgentSessionOwner.workflowRuns(conversation: record,
                    modelContext: application.modelContainer.mainContext, temporary: false).first { $0.id == workflowID }
            }
            let effect = try effectState(delivery, workflow: workflowResult)
            let state: HanlinAgentTriggerDelivery.State
            if effect == .uncertain { state = .needsReconciliation }
            else if finalError is CancellationError || Task.isCancelled { state = .cancelled }
            else if finalError is HanlinWorkflowInputUnavailable { state = .blocked }
            else if finalError != nil { state = .failed }
            else if let workflowResult {
                switch workflowResult.state {
                case .completed: state = .completed
                case .cancelled: state = .cancelled
                case .failed: state = .failed
                case .needsReconciliation: state = .needsReconciliation
                default: state = .blocked
                }
            } else { state = .completed }
            let owner = try row(ownerID)
            var queue = try owner.agentTriggerQueue()
            try queue.finish(id, state: state, effectState: effect,
                output: try workflowResult.map(HanlinAgentWorkflowTools.json),
                error: finalError.map { AgentDiagnosticsRedactor.sanitize($0.localizedDescription) })
            try save(queue, row: owner)
            if state == .completed {
                let event = HanlinAgentTriggerEvent(id: "completed:" + id.uuidString + ":" + String(delivery.attempts),
                    kind: delivery.trigger.target == .workflow ? .workflowCompleted : .agentCompleted,
                    sourceID: delivery.profile.id.uuidString,
                    correlationID: delivery.event.correlationID,
                    payload: .object(["deliveryID": .string(id.uuidString),
                        "profileID": .string(delivery.profile.id.uuidString),
                        "conversationID": delivery.conversationID.map { .string($0.uuidString) } ?? .null,
                        "runID": delivery.canonicalRunID.map { .string($0.uuidString) } ?? .null,
                        "workflowRunID": delivery.workflowRunID.map { .string($0.uuidString) } ?? .null]))
                _ = try receive(event)
            }
        } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
    }

    private func requireDelivery(_ id: UUID, ownerID: UUID) throws -> HanlinAgentTriggerDelivery {
        guard let delivery = try row(ownerID).agentTriggerQueue().deliveries.first(where: { $0.id == id }) else {
            throw HanlinHostError.staleContext
        }
        return delivery
    }

    private func effectState(_ delivery: HanlinAgentTriggerDelivery,
                             workflow: HanlinAgentWorkflowRun?) throws -> HanlinHostEffectState {
        if let workflow {
            let states = workflow.checkpoints.values.compactMap { $0.receipt?.effectState }
            if states.contains(.uncertain) || workflow.state == .needsReconciliation
                || workflow.checkpoints.values.contains(where: { ($0.state == .running || $0.state == .uncertain) && $0.receipt == nil }) {
                return .uncertain
            }
            if states.contains(.confirmedCommitted) { return .confirmedCommitted }
            return states.isEmpty ? .notDispatched : .confirmedNoEffect
        }
        guard let conversationID = delivery.conversationID, let runID = delivery.canonicalRunID else {
            return delivery.responseRowID == nil ? .notDispatched : .uncertain
        }
        let application = try app, record = try application.record(conversationID)
        let namespace = try application.configuration.namespace(conversationID: conversationID, temporary: false)
        let store = HanlinAppConversationStore(context: application.modelContainer.mainContext,
            conversation: record, namespace: namespace, conversationID: conversationID, temporary: false)
        guard let canonical = try store.canonicalHistorySnapshot() else { return .uncertain }
        let allRecords = [canonical] + (try store.childRecordSnapshots())
        var runIDs: Set<UUID> = [runID]
        var changed = true
        while changed {
            changed = false
            for record in allRecords {
                for (childRunID, lineage) in record.agentRunLineage ?? [:] {
                    if runIDs.contains(lineage.parentRunID), runIDs.insert(childRunID).inserted { changed = true }
                }
                if let workflow = record.workflowRun, runIDs.contains(workflow.parentRunID),
                   runIDs.insert(workflow.id).inserted { changed = true }
            }
        }
        var pending = Set<String>(), states: [HanlinHostEffectState] = []
        for record in allRecords {
            for entry in record.entries where runIDs.contains(entry.runID) {
                let prefix = record.conversationID.uuidString + ":" + entry.runID.uuidString + ":"
                switch entry.payload {
                case .toolCall(let id, _, _): pending.insert(prefix + id)
                case .toolResult(let id, let receipt): pending.remove(prefix + id); states.append(receipt.effectState)
                case .workflowHostReceipt(let receipt): states.append(receipt.effectState)
                default: break
                }
            }
            if let workflow = record.workflowRun, runIDs.contains(workflow.id) {
                states += workflow.checkpoints.values.compactMap { $0.receipt?.effectState }
                if workflow.checkpoints.values.contains(where: { ($0.state == .running || $0.state == .uncertain) && $0.receipt == nil }) {
                    states.append(.uncertain)
                }
            }
        }
        if !pending.isEmpty || states.contains(.uncertain) { return .uncertain }
        if states.contains(.confirmedCommitted) { return .confirmedCommitted }
        return states.isEmpty ? .notDispatched : .confirmedNoEffect
    }

    private func importShareEvents() async throws {
        let application = try app
        guard let group = application.configuration.systemIntegrations.shareAppGroupIdentifier,
              group == HanlinApplicationProcessRuntime.shared.systemIntegrations.shareAppGroupIdentifier else { return }
        let scan = try await ChavrusaShareInbox.shared.pendingBatches()
        // Only accepted metadata becomes an event. The original inbox retains both
        // healthy and rejected batches; file bytes still require its owned-file API.
        for batch in scan.batches {
            let payload = try HanlinAgentWorkflowTools.json(batch)
            _ = try receive(.init(id: "share:" + batch.id.uuidString, kind: .shareReceived,
                sourceID: group, occurredAt: batch.createdAt, correlationID: batch.id.uuidString, payload: payload))
            for item in batch.items where item.content == .file {
                _ = try receive(.init(id: "file:" + batch.id.uuidString + ":" + item.id.uuidString,
                    kind: .fileImported, sourceID: group, occurredAt: batch.createdAt,
                    correlationID: batch.id.uuidString,
                    payload: .object(["batchID": .string(batch.id.uuidString),
                        "item": try HanlinAgentWorkflowTools.json(item)])))
            }
        }
    }

    private func pollSchedules(recoveredOpportunity: Bool) async throws {
        guard !polling else { return }
        polling = true
        defer { polling = false }
        let now = Date()
        for owner in try rows() {
            guard let profile = try owner.agentProfileSnapshot() else { continue }
            for trigger in profile.triggers where trigger.enabled && trigger.eventKind == .scheduled {
                guard let schedule = trigger.schedule else { continue }
                var cursor = try owner.agentTriggerQueue().scheduleCursors[trigger.id]
                    ?? schedule.startAt.addingTimeInterval(-1)
                if schedule.missedRunPolicy == .latest || (schedule.missedRunPolicy == .skip && recoveredOpportunity) {
                    if let due = try schedule.latest(onOrBefore: now), due > cursor {
                        let missed = schedule.missedRunPolicy == .skip
                            && now.timeIntervalSince(due) > (schedule.latenessToleranceSeconds ?? 0)
                        try admitScheduled(due, trigger: trigger, owner: owner, missed: missed)
                        cursor = due
                    }
                } else {
                    while let due = try schedule.next(after: cursor), due <= now {
                        try Task.checkCancellation()
                        cursor = due
                        try admitScheduled(due, trigger: trigger, owner: owner, missed: false)
                        await Task.yield()
                    }
                }
                var queue = try owner.agentTriggerQueue()
                if queue.scheduleCursors[trigger.id] != cursor {
                    queue.scheduleCursors[trigger.id] = cursor
                    try save(queue, row: owner)
                }
            }
        }
    }

    private func admitScheduled(_ due: Date, trigger: HanlinAgentTriggerDefinition, owner: AllModels, missed: Bool) throws {
        try Self.admitScheduled(due, trigger: trigger, owner: owner, missed: missed,
            receive: { try receive($0, onlyTrigger: trigger.id, onlyOwner: owner.id, missedSchedule: missed) },
            markMissed: { id in try update(id, ownerID: owner.id) { $0.state = .missed } },
            save: { try save($0, row: $1) })
    }

    /// The cursor follows durable event admission and any missed-delivery receipt.
    static func admitScheduled(_ due: Date, trigger: HanlinAgentTriggerDefinition, owner: AllModels, missed: Bool,
                               receive: (HanlinAgentTriggerEvent) throws -> [UUID],
                               markMissed: (UUID) throws -> Void,
                               save: (HanlinAgentTriggerQueue, AllModels) throws -> Void) throws {
        let event = HanlinAgentTriggerEvent(id: "scheduled:" + trigger.id.uuidString + ":" + String(due.timeIntervalSince1970.bitPattern),
            kind: .scheduled, sourceID: trigger.sourceID ?? trigger.id.uuidString, occurredAt: due,
            payload: .object(["scheduledAt": .string(ISO8601DateFormatter().string(from: due)),
                "timeZone": .string(trigger.schedule?.timeZoneIdentifier ?? TimeZone.current.identifier)]))
        _ = try receive(event)
        if missed {
            // A previous admission may have committed before its missed receipt did.
            // Retry the original undispatched delivery even when event deduplication returns no ID.
            let pending = try owner.agentTriggerQueue().deliveries.filter {
                $0.ownerProfileID == owner.id && $0.trigger.id == trigger.id &&
                    $0.event.id == event.id && $0.eventIDs.contains(event.id) && $0.isPending &&
                    $0.attempts == 0 && $0.effectState == .notDispatched && $0.canonicalRunID == nil
            }
            for delivery in pending { try markMissed(delivery.id) }
        }
        var queue = try owner.agentTriggerQueue()
        queue.scheduleCursors[trigger.id] = due
        try save(queue, owner)
    }

    private func nextDue() throws -> Date? {
        var dates: [Date] = []
        for row in try rows() {
            let queue = try row.agentTriggerQueue()
            dates += queue.deliveries.filter {
                ($0.state == .queued || $0.state == .waitingForForeground)
                    && ($0.notBefore > Date() || (!foreground && $0.trigger.executionPolicy == .whenSystemAllows))
            }.map(\.notBefore)
            if let profile = try row.agentProfileSnapshot() {
                for trigger in profile.triggers where trigger.enabled && trigger.eventKind == .scheduled {
                    if let schedule = trigger.schedule,
                       let due = try schedule.next(after: queue.scheduleCursors[trigger.id] ?? schedule.startAt.addingTimeInterval(-1)) {
                        dates.append(due)
                    }
                }
            }
        }
        return dates.min()
    }

    private func reschedule() {
        timer?.invalidate(); timer = nil
        guard prepared else { return }
        do {
            guard let due = try nextDue() else {
                if let identifier = Self.registeredBackgroundIdentifier, submittedBackgroundDate != nil {
                    BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
                    submittedBackgroundDate = nil
                }
                return
            }
            if foreground {
                let timer = Timer(fire: max(due, Date()), interval: 0, repeats: false) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        do { try await pollSchedules(recoveredOpportunity: false); try drain() }
                        catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
                        reschedule()
                    }
                }
                self.timer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
            if let identifier = Self.registeredBackgroundIdentifier, submittedBackgroundDate != due {
                let request = BGAppRefreshTaskRequest(identifier: identifier)
                request.earliestBeginDate = due
                do { try BGTaskScheduler.shared.submit(request); submittedBackgroundDate = due }
                catch { lastError = "Background opportunity was not scheduled: " + AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
            }
        } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
    }

    private static var registeredBackgroundIdentifier: String?

    static func registerBackgroundTaskFromHost() -> Bool {
        if registeredBackgroundIdentifier != nil { return true }
        guard let identifier = Bundle.main.object(forInfoDictionaryKey: "HanlinAgentBackgroundTaskIdentifier") as? String,
              let allowed = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
              allowed.contains(identifier) else { return false }
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            MainActor.assumeIsolated {
                guard let refresh = task as? BGAppRefreshTask,
                      let application = HanlinApplicationContextRegistry.soleContext() else {
                    task.setTaskCompleted(success: false); return
                }
                application.agentTriggers.performBackground(refresh)
            }
        }
        if registered { registeredBackgroundIdentifier = identifier }
        return registered
    }

    private func performBackground(_ task: BGAppRefreshTask) {
        let opportunity = UUID()
        guard backgroundOpportunity == nil else { task.setTaskCompleted(success: false); return }
        backgroundOpportunity = opportunity
        submittedBackgroundDate = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { task.setTaskCompleted(success: false); return }
            var success = false
            defer {
                if backgroundOpportunity == opportunity { backgroundOpportunity = nil }
                task.expirationHandler = nil
                task.setTaskCompleted(success: success)
                reschedule()
            }
            do {
                try prepare()
                try await importShareEvents()
                try await pollSchedules(recoveredOpportunity: true)
                try drain()
                while opportunityByDelivery.values.contains(opportunity) {
                    let owned = live.filter { opportunityByDelivery[$0.key] == opportunity }.map(\.value)
                    for work in owned { await work.value; try Task.checkCancellation() }
                }
                success = true
            } catch { lastError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription) }
        }
        task.expirationHandler = { [weak self] in
            work.cancel()
            Task { @MainActor in
                guard let self, self.backgroundOpportunity == opportunity else { return }
                self.backgroundOpportunity = nil
                for (id, controller) in self.controllers where self.opportunityByDelivery[id] == opportunity {
                    controller.stop(); self.live[id]?.cancel()
                }
            }
        }
    }
}

public extension HanlinApplicationContext {
    /// Register from the host's existing application didFinishLaunching callback.
    /// The supplied identifier must appear in that host's real permitted identifiers.
    static func registerAgentTriggerBackgroundTaskFromHost() -> Bool {
        HanlinApplicationAgentTriggers.registerBackgroundTaskFromHost()
    }

    func agentTriggerDeliveries(profileID: UUID? = nil) throws -> [HanlinAgentTriggerDelivery] {
        try agentTriggers.deliveries(profileID: profileID)
    }

    func agentTriggerRejections(profileID: UUID? = nil) throws -> [HanlinAgentTriggerRejection] {
        try agentTriggers.rejections(profileID: profileID)
    }

    @discardableResult
    func receiveAgentTriggerEvent(_ event: HanlinAgentTriggerEvent) async throws -> [UUID] {
        let ids = try agentTriggers.receive(event)
        try agentTriggers.drain()
        return ids
    }

    func runAgentTriggerDelivery(_ id: UUID, profileID: UUID,
                                 expectedDelivery: HanlinAgentTriggerDelivery? = nil) async throws {
        try await agentTriggers.run(id, profileID: profileID, expectedDelivery: expectedDelivery)
    }

    func cancelAgentTriggerDelivery(_ id: UUID, profileID: UUID) async throws {
        try await agentTriggers.cancel(id, profileID: profileID)
    }

    var agentTriggerLastError: String? { agentTriggers.lastError }
}

extension HanlinApplicationContext {
    var agentTriggers: HanlinApplicationAgentTriggers {
        if let existing = applicationLifecycle.agentTriggers { return existing }
        let value = HanlinApplicationAgentTriggers(application: self)
        applicationLifecycle.agentTriggers = value
        return value
    }
}
