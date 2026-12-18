import Foundation
import HanlinAgentCore
import HanlinAgentActivityCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// A presentation adapter for real SDK/host receipts. Each child retains its own
/// original accumulator; parent answer/evidence/tool state is never reused.
@MainActor
final class HanlinAgentDelegationActivityProjection {
    private final class Child {
        var snapshot: AgentDelegationActivity
        let session: HanlinHostSession?
        var accumulator: AgentEventAccumulator?
        var sequence: UInt64?
        var modelAttemptSequence: UInt64 = 0
        var step = 0
        var answerSteps = Set<Int>()
        var reasoningSteps = Set<Int>()
        var calls: [String: AgentToolCall] = [:]
        var startedCalls = Set<String>()
        var startedExecutions = Set<String>()
        var completedExecutions = Set<String>()
        var structuredSequence = HanlinChatStructuredPartSequence()
        // A buffered provider event must not downgrade an admitted Host receipt.
        func hasVerifiedRead(_ id: String) -> Bool {
            guard let call = calls[id] else { return false }
            return call.name == ReadToolResultTool.toolName
                && call.presentationProfile.identity == ReadToolResultTool.presentationIdentity
        }

        init(snapshot: AgentDelegationActivity, session: HanlinHostSession?) {
            self.snapshot = snapshot; self.session = session
        }
    }
    private let ownerRunID: UUID
    private let eventSink: (AgentEvent) -> Void
    private var rootCanonicalRunID: UUID?
    private var children: [UUID: Child] = [:]
    private var pendingToolEvents: [UUID: [AgentEvent]] = [:]

    init(ownerRunID: UUID, eventSink: @escaping (AgentEvent) -> Void) {
        self.ownerRunID = ownerRunID; self.eventSink = eventSink
    }

    func receive(_ event: HanlinAgentDelegationEvent) {
        switch event {
        case let .started(id, parentRunID, profile, role, session, parentToolCallID):
            guard children[id] == nil else { return }
            if rootCanonicalRunID == nil { rootCanonicalRunID = parentRunID }
            children[id] = Child(snapshot: makeSnapshot(id: id, parentRunID: parentRunID,
                profile: profile, role: role, parentToolCallID: parentToolCallID,
                session: session, startedAt: Date()), session: session)
            publish(id)
        case let .progress(id, parentRunID, event):
            receiveProgress(delegationID: id, parentRunID: parentRunID, session: event.session,
                runID: event.runID, step: event.step, sequence: event.sequence, event: event.event)
        case let .finished(parentRunID, result):
            finish(parentRunID: parentRunID, result: result)
        }
    }

    /// Called only by the original child tool adapter's admitted callbacks.
    /// Buffer actual host receipts if the stream consumer has not observed the
    /// first child run event yet; that event supplies the real run identity.
    func receiveToolEvents(_ events: [AgentEvent], delegationID: UUID) {
        if children[delegationID]?.snapshot.status.isTerminal == true { return }
        guard let child = children[delegationID], child.accumulator != nil else {
            pendingToolEvents[delegationID, default: []].append(contentsOf: events)
            return
        }
        for event in events { applyHost(event, to: child) }
        child.snapshot.run = child.accumulator?.run
        publish(delegationID)
    }

    // Kept internal so unit tests can exercise ownership/replay rules without
    // pretending their synthetic stream values are a provider execution.
    func receiveProgress(delegationID: UUID, parentRunID: UUID, session: HanlinHostSession,
                         runID: UUID, step: Int, sequence: UInt64, event: HanlinAISDKStreamEvent) {
        guard let child = children[delegationID], !child.snapshot.status.isTerminal,
              child.snapshot.parentRunID == parentRunID, child.session == session,
              child.sequence.map({ sequence > $0 }) ?? true,
              child.snapshot.run.map({ $0.id == runID }) ?? true else { return }
        child.sequence = sequence
        if child.accumulator == nil {
            let run = AgentRun(id: runID, groupID: session.conversationID,
                providerID: child.snapshot.providerID, modelID: child.snapshot.modelID,
                startedAt: child.snapshot.startedAt ?? Date())
            child.accumulator = AgentEventAccumulator(run: run)
            child.snapshot.run = run
            for receipt in pendingToolEvents.removeValue(forKey: delegationID) ?? [] { applyHost(receipt, to: child) }
        }
        child.step = step
        switch event {
        case .runStarted:
            break // The real event above already supplied this run's identity.
        case .modelAttempt(let attempt):
            guard attempt.sequence > child.modelAttemptSequence else { return }
            child.modelAttemptSequence = attempt.sequence
            // Track the original candidate's actual acquisition, not another model round
            // or a fabricated tool/result. Durable attempt history remains with Session.
            let requestID = runID.uuidString + ":candidate:" + attempt.candidateID.uuidString
                + ":acquisition:" + String(attempt.acquisitionIndex)
            switch attempt.phase {
            case .admitted, .streamOpened:
                child.accumulator?.apply(.modelRequestStarted(id: requestID))
            case .failed:
                child.accumulator?.apply(.modelRequestEnded(id: requestID))
            }
        case .stepStarted(let index, _):
            child.step = index
            child.accumulator?.apply(.modelRoundStarted(id: roundID(runID, index)))
            child.accumulator?.apply(.modelRequestStarted(id: roundID(runID, index)))
        case .textDelta(let text):
            appendText(text, child: child, runID: runID)
        case .reasoningDelta(let text):
            let id = reasoningID(runID, child.step)
            if child.reasoningSteps.insert(child.step).inserted {
                child.accumulator?.apply(.reasoningStarted(.init(id: id, title: "", startedAt: Date())))
            }
            child.accumulator?.apply(.reasoningDelta(id: id, text: text))
        case .structuredPart(let part):
            do {
                guard try child.structuredSequence.admit(part) else { break }
                child.snapshot.structuredParts.append(part)
                if case .textDelta(let text) = part.payload { appendText(text, child: child, runID: runID) }
            } catch {
                // The canonical session owns failure. Invalid presentation data
                // gains neither an activity mutation nor live action authority.
                break
            }
        case .source(let id, let url, let title):
            if let parsed = URL(string: url), ["http", "https"].contains(parsed.scheme?.lowercased() ?? ""),
               parsed.host?.lowercased() != "search.local" {
                child.accumulator?.apply(.sourceObserved(.init(id: id, kind: .webPage,
                    title: title ?? url, url: url, wasReturnedToModel: true)))
            }
        case .textCitations(let citations):
            child.accumulator?.apply(.sourceCitations(segmentID: nil, citations: citations.compactMap { value in
                guard let range = value.utf16Range else { return nil }
                return .init(textPartID: value.textPartID, text: value.text, range: range,
                    source: .init(id: value.textPartID + ":" + String(value.startIndex), kind: .webPage,
                        title: value.title, url: value.url, wasReturnedToModel: true))
            }))
        case .toolCallArgumentsStarted(let id, let name):
            guard !child.hasVerifiedRead(id) else { break }
            let call = AgentToolCall.parse(id: id, name: name, argumentsJSON: "{}")
            child.calls[id] = call
            applyHost(.toolCallStarted(call), to: child)
        case .toolCallArgumentsDelta(let id, let delta):
            child.accumulator?.apply(.toolCallArgumentsDelta(id: id, delta: delta))
        case .toolCall(let value):
            guard !child.hasVerifiedRead(value.id) else { break }
            let call = AgentToolCall.parse(id: value.id, name: value.name, argumentsJSON: value.argumentsJSON)
            child.calls[value.id] = call
            child.accumulator?.apply(.toolCallCompleted(call))
        case .toolResult(let callID, let name, let text, _, let isError):
            let executionID = callID + ":execution"
            if !child.completedExecutions.contains(executionID) {
                let call = child.calls[callID] ?? .parse(id: callID, name: name, argumentsJSON: "{}")
                child.accumulator?.apply(.toolCallCompleted(call))
                // Missing host start stays missing. The actual SDK result can
                // finish the call's transcript without inventing an execution.
                child.accumulator?.apply(.toolExecutionCompleted(id: executionID,
                    result: .init(modelText: text, userText: text, richResultBlocks: [],
                        hasLegacyPresentationPayload: false, isError: isError,
                        semanticOutcome: isError ? .failed : .succeeded, duration: 0)))
                child.completedExecutions.insert(executionID)
            }
        case .toolApprovalRequest(let request):
            approval(request, allowed: nil, child: child, runID: runID)
        case .toolApprovalResolved(let request, let allowed):
            approval(request, allowed: allowed, child: child, runID: runID)
        case .toolOutputDenied(let callID, let name):
            child.accumulator?.apply(.toolApprovalChanged(.init(id: "provider-denial:" + callID,
                canonicalRunID: runID, callID: callID, toolName: name, reviewText: "", disposition: .notApproved)))
            child.accumulator?.apply(.toolExecutionFailed(id: callID + ":execution",
                error: AgentSafeError(message: "Tool execution was not approved.")))
        case .stepFinished(let index, let reason, _, _):
            child.accumulator?.apply(.modelRequestEnded(id: roundID(runID, index)))
            if child.reasoningSteps.contains(index) {
                child.accumulator?.apply(.reasoningCompleted(id: reasoningID(runID, index)))
            }
            if child.answerSteps.contains(index) {
                child.accumulator?.apply(.answerSegmentEnded(id: answerID(runID, index),
                    disposition: reason == "tool-calls" ? .interim : .provisional))
            }
        case .finished:
            if child.answerSteps.contains(child.step) {
                child.accumulator?.apply(.answerSegmentEnded(id: answerID(runID, child.step), disposition: .final))
            }
        case .cancelled, .structuredResponseStarted, .file:
            break // Terminal status comes from the coordinator's final receipt.
        }
        child.snapshot.run = child.accumulator?.run
        // A descendant can have arrived before its parent's first consumed
        // stream event. Attach it now that the actual parent run ID is known.
        for id in children.keys where id != delegationID && children[id]?.snapshot.parentRunID == runID {
            if let nested = children[id]?.snapshot { child.accumulator?.apply(.delegationUpdated(ownerRunID: runID, snapshot: nested)) }
        }
        child.snapshot.run = child.accumulator?.run
        publish(delegationID)
    }

    private func appendText(_ text: String, child: Child, runID: UUID) {
        let id = answerID(runID, child.step)
        if child.answerSteps.insert(child.step).inserted {
            child.accumulator?.apply(.answerSegmentStarted(.init(id: id, title: "", startedAt: Date())))
        }
        child.accumulator?.apply(.answerSegmentDelta(id: id, text: text))
    }

    private func applyHost(_ event: AgentEvent, to child: Child) {
        switch event {
        case .toolCallStarted(let call):
            guard child.startedCalls.insert(call.id).inserted else { return }
            child.calls[call.id] = call
        case .toolCallCompleted(let call):
            child.calls[call.id] = call
        case .toolExecutionStarted(let execution):
            guard child.startedExecutions.insert(execution.id).inserted else { return }
        case .toolExecutionCompleted(let id, _), .toolExecutionFailed(let id, _):
            guard child.completedExecutions.insert(id).inserted else { return }
        case .runStarted, .runCompleted, .runCancelled, .runFailed, .delegationUpdated:
            return // A tool callback cannot replace the child run's lifecycle.
        default: break
        }
        child.accumulator?.apply(event)
    }

    private func approval(_ request: HanlinAISDKToolApprovalRequest, allowed: Bool?,
                          child: Child, runID: UUID) {
        child.accumulator?.apply(.toolApprovalChanged(.init(id: request.approvalID,
            canonicalRunID: runID, callID: request.toolCallID, toolName: request.toolName,
            reviewText: AgentDiagnosticsRedactor.sanitize(request.argumentsJSON),
            disposition: allowed.map { $0 ? .allowedOnce : .notApproved } ?? .awaiting)))
    }

    private func finish(parentRunID: UUID, result: HanlinAgentDelegationResult) {
        let id = result.delegationID
        if children[id] == nil {
            if rootCanonicalRunID == nil { rootCanonicalRunID = parentRunID }
            children[id] = Child(snapshot: makeSnapshot(id: id, parentRunID: parentRunID,
                profile: result.profile, role: result.role, parentToolCallID: result.parentToolCallID,
                session: result.session, startedAt: nil), session: result.session)
        }
        guard let child = children[id], !child.snapshot.status.isTerminal,
              child.snapshot.parentRunID == parentRunID,
              child.snapshot.agentID == result.profile.id,
              child.snapshot.agentRevision == result.profile.revision,
              child.snapshot.parentToolCallID == result.parentToolCallID,
              child.snapshot.role == result.role,
              child.session == result.session,
              child.snapshot.run.map({ $0.id == result.runID }) ?? true else { return }
        if let runID = result.runID, child.accumulator == nil, let session = result.session {
            // A completion receipt may contain the real run even if no stream
            // event was consumed. Preserve its ID, never manufacture one.
            child.accumulator = AgentEventAccumulator(run: AgentRun(id: runID, groupID: session.conversationID,
                providerID: result.profile.model.provider, modelID: result.profile.model.modelID,
                startedAt: child.snapshot.startedAt ?? Date()))
            for receipt in pendingToolEvents.removeValue(forKey: id) ?? [] { applyHost(receipt, to: child) }
        }
        switch result.outcome {
        case .completed:
            child.snapshot.status = .completed
            child.accumulator?.apply(.runCompleted)
        case .cancelled:
            child.snapshot.status = .cancelled
            child.accumulator?.apply(.runCancelled)
        case .failed:
            child.snapshot.status = .failed
            child.accumulator?.apply(.runFailed(AgentSafeError(message: result.error ?? "")))
        case .skipped:
            child.snapshot.status = .skipped
        }
        child.snapshot.run = child.accumulator?.run
        child.snapshot.completedAt = Date()
        child.snapshot.resultText = result.text.isEmpty ? child.snapshot.run?.finalAnswer : result.text
        child.snapshot.structuredParts = result.structuredParts
        child.snapshot.errorDescription = result.error.map { AgentSafeError(message: $0).message }
        pendingToolEvents.removeValue(forKey: id)
        publish(id)
    }

    private func publish(_ id: UUID, visited: Set<UUID> = []) {
        guard !visited.contains(id), let child = children[id] else { return }
        if child.snapshot.parentRunID == rootCanonicalRunID {
            eventSink(.delegationUpdated(ownerRunID: ownerRunID, snapshot: child.snapshot))
        } else if let parent = children.first(where: { $0.value.snapshot.run?.id == child.snapshot.parentRunID }) {
            parent.value.accumulator?.apply(.delegationUpdated(ownerRunID: child.snapshot.parentRunID,
                snapshot: child.snapshot))
            parent.value.snapshot.run = parent.value.accumulator?.run
            publish(parent.key, visited: visited.union([id]))
        }
    }

    private func makeSnapshot(id: UUID, parentRunID: UUID, profile: HanlinAgentProfile, role: String,
                              parentToolCallID: String?, session: HanlinHostSession?, startedAt: Date?) -> AgentDelegationActivity {
        .init(id: id, parentRunID: parentRunID, parentToolCallID: parentToolCallID,
            agentID: profile.id, agentRevision: profile.revision, agentName: profile.name,
            agentIcon: profile.icon, providerID: profile.model.provider, modelID: profile.model.modelID,
            role: role, sessionID: session?.id, conversationID: session?.conversationID, startedAt: startedAt)
    }
    private func roundID(_ runID: UUID, _ step: Int) -> String { runID.uuidString + ":step:" + String(step) }
    private func answerID(_ runID: UUID, _ step: Int) -> String { roundID(runID, step) + ":answer" }
    private func reasoningID(_ runID: UUID, _ step: Int) -> String { roundID(runID, step) + ":reasoning" }
}
