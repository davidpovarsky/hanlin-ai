import Foundation
import Testing
import HanlinAgentCore
import HanlinAgentActivityCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

/// These are deterministic projection fixtures, not evidence of a live provider
/// or device UI. The coordinator-failure test invokes the actual coordinator.
@Suite("Real child activity ownership and hierarchy") @MainActor
struct HanlinAgentDelegationActivityTests {
    private func session() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "hanlin-projection-test",
            account: "fixture", workspace: "fixture", space: UUID().uuidString)
        return .init(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }
    private func profile(_ name: String) -> HanlinAgentProfile {
        .init(name: name, model: .init(provider: "fixture", modelID: "projection"))
    }
    private func receipt(id: UUID = UUID(), parent: UUID, call: String? = nil,
                         status: AgentDelegationActivity.Status = .running) -> AgentDelegationActivity {
        .init(id: id, parentRunID: parent, parentToolCallID: call,
            agentID: UUID(), agentRevision: 1, agentName: "Child", agentIcon: "",
            providerID: "fixture", modelID: "projection", role: "Research", status: status)
    }
    private final class Sink {
        var accumulator: AgentEventAccumulator
        init(id: UUID) { accumulator = .init(run: .init(id: id, groupID: UUID())) }
        func receive(_ event: AgentEvent) { accumulator.apply(event) }
    }

    @Test func legacyRunsDecodeWithNoInventedChildrenAndNewReceiptsRoundTrip() throws {
        let run = AgentRun(groupID: UUID())
        var value = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any])
        value["schemaVersion"] = 4
        value.removeValue(forKey: "delegations")
        let decoded = try JSONDecoder().decode(AgentRun.self, from: JSONSerialization.data(withJSONObject: value))
        #expect(decoded.delegations.isEmpty)
        #expect(decoded.schemaVersion == 4)
        var updated = run
        updated.applyDelegation(receipt(parent: UUID(), call: "actual-parent-call"))
        let reopened = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(updated))
        #expect(reopened.delegations == updated.delegations)
        #expect(reopened.schemaVersion == 5)
    }

    @Test func wrongUIOwnerAndChangedDelegationIdentityCannotWriteTheRun() {
        let owner = UUID(), child = receipt(parent: UUID(), call: "call")
        let sink = Sink(id: owner)
        sink.receive(.delegationUpdated(ownerRunID: UUID(), snapshot: child))
        #expect(sink.accumulator.run.delegations.isEmpty)
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: child))
        let wrong = receipt(id: child.id, parent: UUID(), call: "another-call", status: .completed)
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: wrong))
        #expect(sink.accumulator.run.delegations == [child])
        var completed = child
        completed.status = .completed
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: completed))
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: child))
        #expect(sink.accumulator.run.delegations.first?.status == .completed)
    }

    @Test func interleavedChildrenKeepSeparateAnswersAndActualRunIDs() throws {
        let owner = UUID(), canonicalParent = UUID(), first = UUID(), second = UUID()
        let firstRun = UUID(), secondRun = UUID(), firstSession = try session(), secondSession = try session()
        let sink = Sink(id: owner)
        sink.receive(.answerSegmentStarted(.init(id: "parent-answer", title: "", startedAt: .now)))
        sink.receive(.answerSegmentDelta(id: "parent-answer", text: "Parent only"))
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        projection.receive(.started(delegationID: first, parentRunID: canonicalParent,
            profile: profile("First"), role: "Research", session: firstSession, parentToolCallID: "parallel-call"))
        projection.receive(.started(delegationID: second, parentRunID: canonicalParent,
            profile: profile("Second"), role: "Review", session: secondSession, parentToolCallID: "parallel-call"))
        projection.receiveProgress(delegationID: first, parentRunID: canonicalParent,
            session: firstSession, runID: firstRun, step: 0, sequence: 0, event: .textDelta("First only"))
        projection.receiveProgress(delegationID: second, parentRunID: canonicalParent,
            session: secondSession, runID: secondRun, step: 0, sequence: 0, event: .textDelta("Second only"))
        let children = sink.accumulator.run.delegations
        #expect(children.count == 2)
        #expect(children[0].run?.id == firstRun && children[1].run?.id == secondRun)
        #expect(children[0].run?.groupID == firstSession.conversationID)
        #expect(children[0].run?.transcriptItems.compactMap(\.text).joined() == "First only")
        #expect(children[1].run?.transcriptItems.compactMap(\.text).joined() == "Second only")
        #expect(sink.accumulator.run.transcriptItems.compactMap(\.text).joined() == "Parent only")
    }

    @Test func mismatchedSessionsRunsParentsAndReplayedSequencesAreIgnored() throws {
        let owner = UUID(), parent = UUID(), id = UUID(), run = UUID(), identity = try session()
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        projection.receive(.started(delegationID: id, parentRunID: parent, profile: profile("Owned"),
            role: "", session: identity, parentToolCallID: nil))
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
            runID: run, step: 0, sequence: 2, event: .textDelta("Kept"))
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
            runID: run, step: 0, sequence: 2, event: .textDelta("Duplicate"))
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
            runID: run, step: 0, sequence: 1, event: .textDelta("Old"))
        projection.receiveProgress(delegationID: id, parentRunID: UUID(), session: identity,
            runID: run, step: 0, sequence: 3, event: .textDelta("Wrong parent"))
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: try session(),
            runID: run, step: 0, sequence: 3, event: .textDelta("Wrong session"))
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
            runID: UUID(), step: 0, sequence: 3, event: .textDelta("Wrong run"))
        #expect(sink.accumulator.run.delegations.first?.run?.transcriptItems.compactMap(\.text).joined() == "Kept")
    }

    @Test func nestedChildrenAttachToTheirRealParentWithoutExtraRootNodes() throws {
        let owner = UUID(), canonicalParent = UUID(), parentID = UUID(), childID = UUID()
        let parentRun = UUID(), childRun = UUID(), parentSession = try session(), childSession = try session()
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        projection.receive(.started(delegationID: parentID, parentRunID: canonicalParent,
            profile: profile("Parent agent"), role: "", session: parentSession, parentToolCallID: "root-call"))
        projection.receiveProgress(delegationID: parentID, parentRunID: canonicalParent,
            session: parentSession, runID: parentRun, step: 0, sequence: 0, event: .runStarted)
        projection.receive(.started(delegationID: childID, parentRunID: parentRun,
            profile: profile("Nested agent"), role: "", session: childSession, parentToolCallID: "nested-call"))
        projection.receiveProgress(delegationID: childID, parentRunID: parentRun,
            session: childSession, runID: childRun, step: 0, sequence: 0, event: .textDelta("Nested result"))
        #expect(sink.accumulator.run.delegations.count == 1)
        let nested = try #require(sink.accumulator.run.delegations.first?.run?.delegations.first)
        #expect(nested.id == childID && nested.parentToolCallID == "nested-call")
        #expect(nested.run?.id == childRun)
        #expect(nested.run?.transcriptItems.compactMap(\.text).joined() == "Nested result")
    }

    @Test func hostExecutionReceiptsBufferUntilIdentityAndAreNotInventedOrDuplicated() throws {
        let owner = UUID(), parent = UUID(), id = UUID(), run = UUID(), identity = try session()
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        let call = AgentToolCall.parse(id: "child-call", name: "fixture_read", argumentsJSON: "{}")
        let execution = AgentToolExecution(id: "child-call:execution", callID: call.id,
            name: call.name, startedAt: .now)
        projection.receiveToolEvents([.toolCallStarted(call), .toolExecutionStarted(execution)], delegationID: id)
        projection.receive(.started(delegationID: id, parentRunID: parent, profile: profile("Child"),
            role: "", session: identity, parentToolCallID: "root-call"))
        #expect(sink.accumulator.run.delegations.first?.run == nil)
        projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
            runID: run, step: 0, sequence: 0, event: .runStarted)
        projection.receiveToolEvents([.toolCallStarted(call), .toolExecutionStarted(execution)], delegationID: id)
        let projected = try #require(sink.accumulator.run.delegations.first?.run)
        #expect(projected.steps.filter { $0.externalID == "execution:child-call:execution" }.count == 1)
        #expect(projected.steps.filter { $0.externalID == "call:child-call" }.count == 1)
        #expect(projected.steps.first { $0.isExecutionLifecycleStep }?.startedAt == execution.startedAt)
    }

    @Test func rejectedChildReadUpgradesProvisionalCallExactlyOnce() async throws {
        let owner = UUID(), parent = UUID(), id = UUID(), run = UUID(), identity = try session()
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        projection.receive(.started(delegationID: id, parentRunID: parent, profile: profile("Child"),
            role: "", session: identity, parentToolCallID: "parent"))
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true)
        try capabilities.bindHostSession(identity)
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [])
        let executors = AssistantToolBridge.Executors(
            executeNative: { _, _, _, _ in NativeToolResult(modelText: "", outcome: .failed) },
            executeScripting: { _, _ in NativeToolResult(modelText: "", outcome: .failed) })
        let adapter = HanlinAISDKToolAdapter(session: capabilities,
            preparedTools: .init(authority: authority, executors: executors), currentLanguage: "he")
        let snapshot = try HanlinOriginalToolCatalog.make(source: adapter, context: identity.context)
        let name = ReadToolResultTool.toolName
        let tool = try #require(snapshot.catalog.tools.first { $0.route.alias == name })
        let executor = HanlinOriginalToolExecution(source: { adapter }, context: { $0.context },
            catalog: { _ in snapshot.catalog }, definitionForAlias: { snapshot.definitions[$0] },
            validateCurrent: { _ in }, confirmInvocation: { _, _ in false })
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString),
            logicalToolID: tool.route.logicalToolID, aliasUsed: name,
            descriptorRevision: tool.route.descriptorRevision, routingTableRevision: snapshot.catalog.revision,
            arguments: .object([:]), origin: .assistantModel, deadline: Date().addingTimeInterval(30),
            limits: try .init())
        let invocation = HanlinHostInvocation(request: request, session: identity, runID: run, step: 0,
            providerCallID: "reader", writeGuarantee: .readOnly, originalArgumentsJSON: Data("{}".utf8))
        func send(_ sequence: UInt64, _ event: HanlinAISDKStreamEvent) {
            projection.receiveProgress(delegationID: id, parentRunID: parent, session: identity,
                runID: run, step: 0, sequence: sequence, event: event)
        }
        send(0, .toolCallArgumentsStarted(id: "reader", name: name))
        send(1, .toolCall(.init(id: "reader", name: name, argumentsJSON: "{}")))
        let provisional = try #require(sink.accumulator.run.delegations.first?.run?.steps.first)
        #expect(provisional.presentationProfile?.identity != ReadToolResultTool.presentationIdentity)
        let result = try await executor.execute(invocation, progress: { _ in })
        #expect(result.effectState == .notDispatched)
        let call = HanlinHostCallIdentity(session: identity, runID: run, step: 0, providerCallID: "reader",
            invocationID: request.id, logicalToolID: request.logicalToolID)
        let wrong = try HanlinHostResultEvent(resultID: UUID(), call: call, result: result)
        #expect(adapter.takeDelegatedReadFailure(wrong) == nil)
        let event = try HanlinHostResultEvent(resultID: invocation.resultID, call: call, result: result)
        let batch = try #require(adapter.takeDelegatedReadFailure(event))
        projection.receiveToolEvents(batch, delegationID: id)
        #expect(adapter.takeDelegatedReadFailure(event) == nil)
        send(2, .toolCall(.init(id: "reader", name: name, argumentsJSON: "{}")))
        send(3, .toolResult(callID: "reader", name: name, modelText: "raw ref_secret", resultReference: nil, isError: true))
        send(4, .toolCall(.init(id: "legacy", name: name, argumentsJSON: "{}")))
        send(5, .toolResult(callID: "legacy", name: name, modelText: "legacy", resultReference: nil, isError: true))
        let mcp = MCPToolDescriptor(serverID: UUID(), serverSlug: "same", serverDisplayName: "Fixture",
            originalName: name, exposedName: name, title: name, summary: name,
            inputSchemaJSON: Data(#"{"type":"object","properties":{}}"#.utf8))
        let external = AgentToolCall.parse(id: "mcp", name: name, argumentsJSON: "{}",
            presentationProfile: MCPToolBridge.presentationProfile(descriptor: mcp))
        projection.receiveToolEvents([.toolCallStarted(external), .toolCallCompleted(external)], delegationID: id)
        let projected = try #require(sink.accumulator.run.delegations.first?.run)
        let reads = projected.steps.filter { $0.toolCallID == "reader" }
        try #require(reads.count == 2)
        #expect(reads[0].id == provisional.id)
        #expect(reads[0].externalID == "call:reader")
        #expect(reads[1].externalID == "execution:reader:execution")
        #expect(reads.allSatisfy { $0.presentationProfile?.identity == "hanlin.meta.read_tool_result" })
        #expect(reads[1].status == .failed)
        #expect(reads[1].errorDescription == ReadToolResultTool.failureSummary(language: "he"))
        #expect(projected.steps.filter { $0.toolCallID == "legacy" }.count == 1)
        let legacy = projected.steps.first { $0.toolCallID == "legacy" }
        #expect(legacy?.presentationProfile?.identity != ReadToolResultTool.presentationIdentity)
        #expect(projected.steps.last?.presentationProfile?.identity == external.presentationProfile.identity)
    }

    @Test func actualCoordinatorAdmissionFailureHasNoFabricatedSessionOrRun() async throws {
        let owner = UUID(), canonicalParent = UUID(), identity = try session()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        let coordinator = HanlinAgentDelegationCoordinator(parent: identity, parentRunID: canonicalParent,
            parentProfile: parentProfile) { _ in throw HanlinHostError.unsupportedProviderCapability }
        coordinator.onEvent = { projection.receive($0) }
        let request = HanlinAgentDelegationRequest(profile: profile("Rejected child"), task: "Fixture",
            role: "Reviewer", parentToolCallID: "actual-parent-call")
        let result = try await coordinator.run(request)
        #expect(result.outcome == .failed)
        let child = try #require(sink.accumulator.run.delegations.first)
        #expect(child.id == request.id && child.status == .failed)
        #expect(child.role == "Reviewer" && child.parentToolCallID == "actual-parent-call")
        #expect(child.run == nil && child.sessionID == nil && child.startedAt == nil)
    }

    @Test func interruptedParentKeepsUnfinishedChildReceiptTruthful() {
        let owner = UUID(), sink = Sink(id: owner), child = receipt(parent: UUID())
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: child))
        sink.receive(.runCancelled)
        #expect(sink.accumulator.run.status == .cancelled)
        #expect(sink.accumulator.run.delegations.first?.status == .running)
        var late = child
        late.status = .completed
        sink.receive(.delegationUpdated(ownerRunID: owner, snapshot: late))
        #expect(sink.accumulator.run.delegations.first?.status == .running)
    }
}

extension HanlinAgentDelegationActivityTests {
    @Test func modelAttemptsTrackOnlyTheOwnedChildAcquisitionWithoutInventingResults() throws {
        let owner = UUID(), parent = UUID(), first = UUID(), second = UUID()
        let firstRun = UUID(), secondRun = UUID(), firstSession = try session(), secondSession = try session()
        let primary = UUID(), fallback = UUID(), other = UUID()
        let sink = Sink(id: owner)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: owner, eventSink: sink.receive)
        for (id, identity) in [(first, firstSession), (second, secondSession)] {
            projection.receive(.started(delegationID: id, parentRunID: parent, profile: profile("Child"),
                role: "", session: identity, parentToolCallID: nil))
        }
        func attempt(_ sequence: UInt64, _ candidate: UUID, _ phase: HanlinModelAttemptEvent.Phase,
                     _ selection: HanlinModelAttemptEvent.Selection = .primary) -> HanlinAISDKStreamEvent {
            .modelAttempt(.init(sequence: sequence, candidateID: candidate, selection: selection,
                step: 0, acquisitionIndex: 1, phase: phase, providerKind: "wire-dialect",
                modelID: selection == .primary ? "primary-runtime-model" : "fallback-runtime-model"))
        }
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 0, event: .runStarted)
        projection.receiveProgress(delegationID: second, parentRunID: parent, session: secondSession,
            runID: secondRun, step: 0, sequence: 0, event: .runStarted)
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 1, event: attempt(1, primary, .admitted))
        #expect(sink.accumulator.run.delegations.first?.run?.pendingModelRequestID?.contains(primary.uuidString) == true)
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 2, event: attempt(2, primary, .failed))
        #expect(sink.accumulator.run.delegations.first?.run?.pendingModelRequestID == nil)
        projection.receiveProgress(delegationID: second, parentRunID: parent, session: secondSession,
            runID: secondRun, step: 0, sequence: 1, event: attempt(1, other, .admitted))
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 3, event: attempt(3, fallback, .admitted, .fallback))
        let pending = try #require(sink.accumulator.run.delegations.first?.run?.pendingModelRequestID)
        #expect(pending.contains(firstRun.uuidString) && pending.contains(fallback.uuidString))
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 4, event: attempt(2, primary, .failed))
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: secondSession,
            runID: firstRun, step: 0, sequence: 5, event: attempt(4, fallback, .failed, .fallback))
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 6, event: attempt(4, fallback, .streamOpened, .fallback))
        let current = try #require(sink.accumulator.run.delegations.first?.run)
        #expect(current.pendingModelRequestID == pending && current.status == .running)
        #expect(current.providerID == "fixture" && current.modelID == "projection")
        #expect(current.steps.isEmpty && current.transcriptItems.isEmpty && current.finalAnswer == nil)
        #expect(sink.accumulator.run.delegations.last?.run?.pendingModelRequestID?.contains(other.uuidString) == true)
        projection.receiveProgress(delegationID: first, parentRunID: parent, session: firstSession,
            runID: firstRun, step: 0, sequence: 7, event: .textDelta("Actual child output"))
        #expect(sink.accumulator.run.delegations.first?.run?.pendingModelRequestID == nil)
        #expect(sink.accumulator.run.delegations.last?.run?.pendingModelRequestID?.contains(other.uuidString) == true)
    }
}
