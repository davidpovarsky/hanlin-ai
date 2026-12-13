import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

private actor WorkflowProviderProbe {
    private(set) var calls = 0
    func reject() throws {
        calls += 1
        throw HanlinHostError.unsupportedProviderCapability
    }
}
/// A deterministic host operation must never manufacture a model request.
private struct WorkflowUnusedModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "workflow-unused"
    let probe: WorkflowProviderProbe
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        try await probe.reject()
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        try await probe.reject()
        throw HanlinHostError.unsupportedProviderCapability
    }
}
private actor WorkflowBarrier {
    private var arrivals = 0
    private var released = false
    private var held: [CheckedContinuation<Void, Never>] = []
    private var observers: [(Int, CheckedContinuation<Void, Never>)] = []
    func enter() async {
        arrivals += 1
        let ready = observers.filter { arrivals >= $0.0 }
        observers.removeAll { arrivals >= $0.0 }
        for (_, observer) in ready { observer.resume() }
        if !released { await withCheckedContinuation { held.append($0) } }
    }
    func waitForArrivals(_ count: Int) async {
        if arrivals >= count { return }
        await withCheckedContinuation { observers.append((count, $0)) }
    }
    func release() {
        released = true
        let pending = held; held = []
        for continuation in pending { continuation.resume() }
    }
}
private struct WorkflowBarrierStore: HanlinConversationStore {
    enum Operation: Sendable {
        case load(UUID)
        case save(HanlinAgentWorkflowRun.State, fail: Bool)
    }

    let underlying: HanlinInMemoryConversationStore
    let operation: Operation
    let barrier: WorkflowBarrier

    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        if case .load(let blockedID) = operation, id == blockedID { await barrier.enter() }
        return await underlying.load(id, namespace: namespace)
    }

    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        if case .save(let state, let fail) = operation, record.workflowRun?.state == state {
            await barrier.enter()
            if fail { throw HanlinHostError.storeConflict }
        }
        try await underlying.save(record, replacing: revision)
    }

    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await underlying.delete(id, namespace: namespace, replacing: revision)
    }
}

private enum WorkflowFixtureFailure: Error { case deliveryLost }

@MainActor private final class WorkflowActualHostHarness {
    let parent: HanlinHostSession
    let store: any HanlinConversationStore
    let probe = WorkflowProviderProbe()
    private(set) var hosts: [UUID: SyntheticFixtureHost] = [:]
    private(set) var sessions: [UUID: HanlinAgentSession] = [:]
    private(set) var submittedArguments: [HanlinJSONValue] = []

    init(parent: HanlinHostSession, store: any HanlinConversationStore) {
        self.parent = parent; self.store = store
    }
    func session(_ id: UUID) -> HanlinAgentSession {
        if let session = sessions[id] { return session }
        let identity = HanlinHostSession(conversationID: id, context: .init(namespace: parent.context.namespace,
            sceneID: parent.context.sceneID, generation: UUID()))
        let host = SyntheticFixtureHost(context: identity.context)
        let engine = HanlinAISDKAgentEngine(configuration: .init(modelID: "fixture",
            endpoint: URL(fileURLWithPath: "/fixture"), apiKey: ""),
            model: .v3(WorkflowUnusedModel(probe: probe)))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: store)
        hosts[id] = host; sessions[id] = session
        return session
    }
    func perform(_ invocation: HanlinWorkflowStepInvocation) async throws -> HanlinWorkflowStepOutcome {
        submittedArguments.append(invocation.arguments)
        let child = session(invocation.invocationID)
        let tool = try SyntheticFixtureHost.tool("fixture_create", risk: .write, guarantee: .independentObjectCreation)
        let result = try await child.executeHostOperation(logicalToolID: tool.route.logicalToolID,
            arguments: invocation.arguments, invocationID: invocation.invocationID, profile: invocation.profile)
        return .init(output: .string(result.output.modelText), receipt: .init(invocationID: invocation.invocationID,
            sessionID: result.session.id, runID: result.runID, reference: result.receipt.reconciliationReference,
            effectState: result.receipt.effectState))
    }
    func writeCount() async -> Int {
        var count = 0
        for host in hosts.values { count += await host.nativeWrites }
        return count
    }
    func recover(_ checkpoint: HanlinWorkflowStepCheckpoint,
                 from recoveredStore: any HanlinConversationStore) async throws -> HanlinWorkflowStepOutcome {
        let record = try #require(await recoveredStore.load(checkpoint.invocationID, namespace: parent.context.namespace))
        let providerID = "workflow:" + checkpoint.invocationID.uuidString.lowercased()
        for entry in record.entries.reversed() {
            if case .toolResult(let callID, let result) = entry.payload, callID == providerID {
                return .init(output: .string("Recovered actual fixture receipt"),
                    receipt: .init(invocationID: checkpoint.invocationID, runID: entry.runID,
                        reference: result.reconciliationReference, effectState: result.effectState))
            }
        }
        throw HanlinHostError.unresolvedWrite
    }
}


@MainActor private final class WorkflowProtectedValueFixture {
    let secret = "fixture-sensitive-value-" + UUID().uuidString
    let reference: HanlinJSONValue = .object(["fixtureProtectedReference": .string("owned")])
    var available = false
    func protect(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        if value == .string(secret) { return reference }
        switch value {
        case .object(let values): return .object(try values.mapValues(protect))
        case .array(let values): return .array(try values.map(protect))
        default: return value
        }
    }
    func resolve(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        if value == reference {
            guard available else { throw HanlinWorkflowInputUnavailable(message: "Fixture input is unavailable.") }
            return .string(secret)
        }
        switch value {
        case .object(let values): return .object(try values.mapValues(resolve))
        case .array(let values): return .array(try values.map(resolve))
        default: return value
        }
    }
    var policy: HanlinWorkflowValueProtection {
        .init(protectSnapshot: { [self] run in
            var protected = run
            protected.inputs = try protect(run.inputs)
            protected.variables = try run.variables.mapValues(protect)
            protected.output = try run.output.map(protect)
            for (path, checkpoint) in run.checkpoints {
                var item = checkpoint
                item.arguments = try item.arguments.map(protect); item.value = try item.value.map(protect)
                item.output = try item.output.map(protect)
                protected.checkpoints[path] = item
            }
            return protected
        }, resolveValue: { [self] in try resolve($0) })
    }
}

@Suite struct HanlinAgentWorkflowTests {
    @MainActor private func parent() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "workflow-tests", account: "a", workspace: "w", space: "s")
        return .init(conversationID: UUID(), context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }
    private func profile() -> HanlinAgentProfile {
        .init(name: "Workflow fixture", model: .init(provider: "fixture", modelID: "workflow-unused"))
    }
    private func write(_ id: String, dependencies: [String] = [],
                       text: HanlinWorkflowValue = .literal(.string("Fixture note"))) -> HanlinWorkflowStep {
        .init(id: id, kind: .tool, dependencies: dependencies,
            reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "fixture_create"),
            arguments: .object(["text": text]))
    }
    @MainActor private func coordinator(parent: HanlinHostSession, store: any HanlinConversationStore,
                                       harness: WorkflowActualHostHarness) -> HanlinAgentWorkflowCoordinator {
        .init(namespace: parent.context.namespace, store: store,
            admission: { run in
                guard run.parentSession.context.namespace == parent.context.namespace else { throw HanlinHostError.staleContext }
            }, performer: { try await harness.perform($0) })
    }



    @Test(.timeLimit(.minutes(1))) @MainActor
    func missingProtectedInputPausesBeforeDispatchAndResumesUsingOriginalReceipt() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store), protected = WorkflowProtectedValueFixture()
        let definition = HanlinAgentWorkflowDefinition(title: "Protected input",
            steps: [write("write", text: .reference("/inputs/password"))])
        let coordinator = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { _ in }, performer: { try await harness.perform($0) }, valueProtection: protected.policy)
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object(["password": .string(protected.secret)]))
        let waiting = try await coordinator.start(run)
        #expect(waiting.state == .awaitingInput)
        #expect(await harness.writeCount() == 0)
        let pendingRecord = try #require(await store.load(run.id, namespace: parent.context.namespace))
        #expect(!String(decoding: try JSONEncoder().encode(pendingRecord), as: UTF8.self).contains(protected.secret))
        protected.available = true
        let completed = try await coordinator.resume(run.id)
        #expect(completed.state == .completed && harness.submittedArguments == [.object(["text": .string(protected.secret)])])
        #expect(await harness.writeCount() == 1)
        let record = try #require(await store.load(run.id, namespace: parent.context.namespace))
        #expect(!String(decoding: try JSONEncoder().encode(record), as: UTF8.self).contains(protected.secret))
        _ = try await coordinator.resume(run.id)
        #expect(await harness.writeCount() == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func explicitInputRepairPreservesCommittedStepsAndSchemaBeforeResume() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store), protected = WorkflowProtectedValueFixture()
        protected.available = true
        let definition = HanlinAgentWorkflowDefinition(title: "Repair unavailable input",
            inputSchema: .object(["type": .string("object"), "properties": .object([
                "password": .object(["type": .string("string")])]), "required": .array([.string("password")])]),
            steps: [write("first"), write("after", dependencies: ["first"], text: .reference("/inputs/password"))])
        let coordinator = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { _ in }, performer: { invocation in
                let result = try await harness.perform(invocation)
                if invocation.step.id == "first" { protected.available = false }
                return result
            }, valueProtection: protected.policy)
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object(["password": .string(protected.secret)]))
        let waiting = try await coordinator.start(run)
        #expect(waiting.state == .awaitingInput && waiting.checkpoints["first"]?.receipt?.effectState == .confirmedCommitted)
        #expect(await harness.writeCount() == 1)
        do {
            try await coordinator.intervene(variables: [:], inputs: .object(["password": .integer(44)]))
            Issue.record("An invalid input patch changed the paused workflow.")
        } catch { }
        #expect(coordinator.snapshot?.inputs == waiting.inputs)
        try await coordinator.intervene(variables: ["continuedByUser": .bool(true)],
            inputs: .object(["password": .string("repaired input")]))
        #expect(coordinator.snapshot?.checkpoints["first"] == waiting.checkpoints["first"])
        let completed = try await coordinator.resume(run.id)
        #expect(completed.state == .completed && harness.submittedArguments.last == .object(["text": .string("repaired input")]))
        #expect(await harness.writeCount() == 2)
        let saved = try await store.load(run.id, namespace: parent.context.namespace)
        let actual = try #require(saved)
        #expect(actual.entries.contains { if case .workflowEvent(.inputs) = $0.payload { return true }; return false })
        #expect(!String(decoding: try JSONEncoder().encode(actual), as: UTF8.self).contains(protected.secret))
        _ = try await coordinator.resume(run.id)
        #expect(await harness.writeCount() == 2)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func hostOnlySessionRequiresNoModelEngineAndPreservesOriginalPresentationReference() async throws {
        let identity = try parent(), store = HanlinInMemoryConversationStore()
        let host = SyntheticFixtureHost(context: identity.context)
        let session = HanlinAgentSession(identity: identity, host: host, store: store)
        do {
            _ = try await session.stream(messages: [], modelReference: profile().model)
            Issue.record("A host-only session admitted a model stream.")
        } catch { #expect(error as? HanlinHostError == .unsupportedProviderCapability) }
        #expect(!session.isRunning)
        let tool = try SyntheticFixtureHost.tool("fixture_create", risk: .write, guarantee: .independentObjectCreation)
        let result = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
            arguments: .object(["text": .string("Real fixture write without a provider")]),
            invocationID: UUID(), profile: profile(), presentationReference: "fixture.original.row")
        #expect(result.receipt.effectState == .confirmedCommitted)
        #expect(await host.nativeWrites == 1)
        let record = try #require(await store.load(identity.conversationID, namespace: identity.context.namespace))
        #expect(record.entries.contains {
            if case .presentationReference(let version, let reference) = $0.payload {
                return version == 1 && reference == "fixture.original.row" && $0.runID == result.runID
            }
            return false
        })
        #expect(!session.isRunning)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func deterministicOperationUsesOriginalHostAndRejectsDuplicateInvocation() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store), invocationID = UUID()
        let session = harness.session(invocationID)
        let tool = try SyntheticFixtureHost.tool("fixture_create", risk: .write, guarantee: .independentObjectCreation)
        let result = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
            arguments: .object(["text": .string("Actual fixture dispatch")]), invocationID: invocationID, profile: profile())
        #expect(result.receipt.effectState == .confirmedCommitted)
        #expect(await harness.writeCount() == 1)
        #expect(await harness.probe.calls == 0)
        do {
            _ = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
                arguments: .object(["text": .string("Must not repeat")]), invocationID: invocationID, profile: profile())
            Issue.record("The same durable invocation was executed twice.")
        } catch let error as HanlinAgentHostOperationFailure { #expect(error.effectState == .notDispatched) }
        #expect(await harness.writeCount() == 1)
        let record = try #require(await store.load(invocationID, namespace: parent.context.namespace))
        #expect(record.entries.contains { if case .hostResultIdentity = $0.payload { return true }; return false })
        #expect(record.entries.contains {
            if case .workflowHostReceipt(let receipt) = $0.payload {
                return receipt.invocationID == invocationID && receipt.output == .string("Created synthetic note")
                    && receipt.session == result.session && receipt.effectState == .confirmedCommitted
            }
            return false
        })
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancellationWhileResumeLoadsPreventsAnyHostDispatch() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore(), barrier = WorkflowBarrier()
        let namespace = parent.context.namespace
        let definition = HanlinAgentWorkflowDefinition(title: "Cancel during load", steps: [write("create")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let entry = HanlinTranscriptEntry(runID: run.id, step: 0, sequence: 0, payload: .workflowEvent(.state(.queued)))
        try await store.save(.init(namespace: namespace, conversationID: run.id, revision: 0,
                                   entries: [entry], workflowRun: run), replacing: nil)
        let delayedStore = WorkflowBarrierStore(underlying: store, operation: .load(run.id), barrier: barrier)
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let resumed = coordinator(parent: parent, store: delayedStore, harness: harness)
        let pending = Task { @MainActor in try await resumed.resume(run.id) }
        defer { pending.cancel(); Task { await barrier.release() } }

        await barrier.waitForArrivals(1)
        do { try await resumed.cancel() }
        catch { Issue.record("Cancellation during load failed: \(error)") }
        await barrier.release()

        let result = try await pending.value
        let record = try #require(await store.load(run.id, namespace: namespace))
        let states = record.entries.compactMap { entry -> HanlinAgentWorkflowRun.State? in
            if case .workflowEvent(.state(let state)) = entry.payload { return state }
            return nil
        }
        #expect(result.state == .cancelled && result.checkpoints.isEmpty)
        #expect(record.workflowRun == result)
        #expect(states == [.queued, .cancelled])
        #expect(await harness.writeCount() == 0)
        #expect(harness.sessions.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func repeatedCancellationReportsFailedTerminalPersistence() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore(), barrier = WorkflowBarrier()
        let namespace = parent.context.namespace
        let definition = HanlinAgentWorkflowDefinition(title: "Failed cancellation save", steps: [write("create")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let original = HanlinConversationRecord(namespace: namespace, conversationID: run.id, revision: 0, workflowRun: run)
        try await store.save(original, replacing: nil)
        let failingStore = WorkflowBarrierStore(underlying: store, operation: .save(.cancelled, fail: true), barrier: barrier)
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let coordinator = coordinator(parent: parent, store: failingStore, harness: harness)
        _ = try await coordinator.inspect(run.id)
        let first = Task { @MainActor in try await coordinator.cancel() }
        defer { first.cancel(); Task { await barrier.release() } }

        await barrier.waitForArrivals(1)
        #expect(await store.load(run.id, namespace: namespace) == original)
        await barrier.release()
        do { try await first.value; Issue.record("The failed cancellation save succeeded.") }
        catch { #expect(error as? HanlinHostError == .storeConflict) }
        do { try await coordinator.cancel(); Issue.record("Repeated cancellation hid the persistence failure.") }
        catch { #expect(error as? HanlinHostError == .storeConflict) }
        #expect(await store.load(run.id, namespace: namespace) == original)
        #expect(harness.sessions.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancellationDuringFailedStepRepairReportsAnActiveOperation() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore(), barrier = WorkflowBarrier()
        let namespace = parent.context.namespace
        let definition = HanlinAgentWorkflowDefinition(title: "Cancel during repair", steps: [
            write("create", text: .reference("/variables/unavailable"))
        ])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let delayedStore = WorkflowBarrierStore(underlying: store, operation: .save(.paused, fail: false), barrier: barrier)
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let coordinator = coordinator(parent: parent, store: delayedStore, harness: harness)
        do { _ = try await coordinator.start(run); Issue.record("A step with missing arguments ran.") } catch {}
        try #require(coordinator.snapshot?.state == .failed)
        try #require(coordinator.snapshot?.checkpoints["create"]?.receipt?.effectState == .notDispatched)

        let repair = Task { @MainActor in try await coordinator.retryFailed(path: "create") }
        defer { repair.cancel(); Task { await barrier.release() } }
        await barrier.waitForArrivals(1)
        #expect(await store.load(run.id, namespace: namespace)?.workflowRun?.state == .failed)
        do { try await coordinator.cancel(); Issue.record("Cancellation appeared to succeed during repair.") }
        catch { #expect(error as? HanlinHostError == .duplicateInvocation) }
        await barrier.release()
        try await repair.value
        #expect(await store.load(run.id, namespace: namespace)?.workflowRun?.state == .paused)
        #expect(harness.sessions.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func completedBranchAndLoopResumeWithoutRepeatingTheirActualHostWrites() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let loop = HanlinWorkflowStep(id: "each", kind: .forEach, variable: "item",
            value: .reference("/inputs/names"), steps: [write("create", text: .reference("/variables/item"))])
        let branch = HanlinWorkflowStep(id: "choice", kind: .branch,
            condition: .equals(.reference("/inputs/enabled"), .literal(.bool(true))), steps: [loop],
            otherwise: [write("never")])
        let definition = HanlinAgentWorkflowDefinition(title: "Conditional fixture writes", steps: [branch],
            outputs: ["chosen": .reference("/steps/choice/output")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object(["enabled": .bool(true), "names": .array([.string("A"), .string("B")])]))
        let first = coordinator(parent: parent, store: store, harness: harness)
        let finished = try await first.start(run)
        #expect(finished.state == .completed && finished.output == .object(["chosen": .bool(true)]))
        #expect(await harness.writeCount() == 2)
        let reopened = coordinator(parent: parent, store: store, harness: harness)
        #expect(try await reopened.inspect(run.id).state == .completed)
        #expect(await harness.writeCount() == 2)
        #expect(try await reopened.resume(run.id).state == .completed)
        #expect(await harness.writeCount() == 2)
        #expect(await harness.probe.calls == 0)
        let record = try #require(await store.load(run.id, namespace: parent.context.namespace))
        try await reopened.cancel()
        #expect(reopened.snapshot == finished)
        #expect(await store.load(run.id, namespace: parent.context.namespace) == record)
        let entered = record.entries.filter {
            if case .workflowEvent(.checkpoint(let value)) = $0.payload { return value.state == .running }
            return false
        }
        #expect(entered.count == 2)
        #expect(finished.checkpoints["choice/then/each/0/create"]?.arguments == .object(["text": .string("A")]))
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func actualCommittedReceiptSurvivesDeliveryLossAndReopenWithoutReplay() async throws {
        let directory = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appending(path: "HanlinWorkflowTest-" + UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let parent = try parent(), store = try HanlinPrivateConversationStore(directory: directory)
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let definition = HanlinAgentWorkflowDefinition(title: "Lost caller delivery", steps: [write("create")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let first = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { _ in }, performer: { invocation in
                _ = try await harness.perform(invocation)
                throw WorkflowFixtureFailure.deliveryLost
            })
        do { _ = try await first.start(run); Issue.record("Lost delivery must remain uncertain.") }
        catch { #expect(first.snapshot?.state == .needsReconciliation) }
        #expect(await harness.writeCount() == 1)
        let reopenedStore = try HanlinPrivateConversationStore(directory: directory)
        let reopened = coordinator(parent: parent, store: reopenedStore, harness: harness)
        do { _ = try await reopened.resume(run.id); Issue.record("An uncertain external effect was automatically retried.") }
        catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
        #expect(await harness.writeCount() == 1)
        let uncertain = try #require(await reopenedStore.load(run.id, namespace: parent.context.namespace))
        try await reopened.cancel()
        #expect(reopened.snapshot?.state == .needsReconciliation)
        #expect(try await reopenedStore.load(run.id, namespace: parent.context.namespace) == uncertain)
        try await reopened.reconcile(path: "create") { try await harness.recover($0, from: reopenedStore) }
        let completed = try await reopened.resume(run.id)
        #expect(completed.state == .completed)
        #expect(completed.checkpoints["create"]?.receipt?.effectState == .confirmedCommitted)
        #expect(await harness.writeCount() == 1)
        #expect(await harness.probe.calls == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func pauseAndInterventionPreserveStartedArgumentsAndChangeTheNextStep() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore(), barrier = WorkflowBarrier()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let definition = HanlinAgentWorkflowDefinition(title: "Intervention", steps: [
            write("first", text: .literal(.string("Already started"))),
            write("second", dependencies: ["first"], text: .reference("/variables/nextText"))
        ])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { _ in }, performer: { invocation in
                let result = try await harness.perform(invocation)
                if invocation.step.id == "first" { await barrier.enter() }
                return result
            })
        let pending = Task { @MainActor in try await coordinator.start(run) }
        defer { pending.cancel(); Task { await barrier.release() } }
        await barrier.waitForArrivals(1)
        try await coordinator.requestPause()
        try await coordinator.intervene(variables: ["nextText": .string("User updated")])
        await barrier.release()
        let paused = try await pending.value
        #expect(paused.state == .paused && paused.checkpoints["second"] == nil)
        #expect(paused.checkpoints["first"]?.arguments == .object(["text": .string("Already started")]))
        let reopened = self.coordinator(parent: parent, store: store, harness: harness)
        let finished = try await reopened.resume(run.id)
        #expect(finished.state == .completed)
        #expect(finished.checkpoints["second"]?.arguments == .object(["text": .string("User updated")]))
        #expect(await harness.writeCount() == 2)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func independentReadyStepsEnterActualHostCallsConcurrently() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore(), barrier = WorkflowBarrier()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let definition = HanlinAgentWorkflowDefinition(title: "Concurrent fixture writes", steps: [write("a"), write("b")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { _ in }, performer: { invocation in
                let result = try await harness.perform(invocation)
                await barrier.enter()
                return result
            })
        let pending = Task { @MainActor in try await coordinator.start(run) }
        defer { pending.cancel(); Task { await barrier.release() } }
        await barrier.waitForArrivals(2)
        #expect(await harness.writeCount() == 2)
        #expect(coordinator.snapshot?.checkpoints.values.filter { $0.state == .running }.count == 2)
        await barrier.release()
        #expect(try await pending.value.state == .completed)
    }

    @Test @MainActor
    func cyclicDefinitionFailsBeforeCreatingAnyChildOrPersistentRun() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let definition = HanlinAgentWorkflowDefinition(title: "Invalid graph", steps: [
            write("ready"), write("a", dependencies: ["b"]), write("b", dependencies: ["a"])
        ])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile(), parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = coordinator(parent: parent, store: store, harness: harness)
        do { _ = try await coordinator.start(run); Issue.record("A cyclic definition started.") } catch {}
        #expect(harness.sessions.isEmpty)
        #expect(await store.load(run.id, namespace: parent.context.namespace) == nil)
    }

    @Test func minimalImportedWorkflowUsesDocumentedDefaults() throws {
        let data = Data(#"{"title":"Wait for input","steps":[{"id":"answer","kind":"waitForInput","variable":"answer"}]}"#.utf8)
        let definition = try JSONDecoder().decode(HanlinAgentWorkflowDefinition.self, from: data)
        try definition.validate()
        #expect(definition.schemaVersion == 1 && definition.revision == 1)
        #expect(definition.maximumParallelSteps == nil && definition.toolExposure == .disabled)
        #expect(definition.steps[0].dependencies.isEmpty)
        #expect(try JSONDecoder().decode(HanlinAgentWorkflowDefinition.self, from: JSONEncoder().encode(definition)) == definition)
    }
    @Test func explicitValueWireFormatResolvesTypedObjectsAndEscapedPointers() throws {
        let data = Data(#"{"kind":"object","members":{"value":{"kind":"reference","pointer":"/inputs/a~1b"},"label":{"kind":"template","text":"Count: ${/inputs/count}"}}}"#.utf8)
        let expression = try JSONDecoder().decode(HanlinWorkflowValue.self, from: data)
        let output = try expression.resolve(in: .object(["inputs": .object(["a/b": .integer(7), "count": .integer(2)])]))
        #expect(output == .object(["value": .integer(7), "label": .string("Count: 2")]))
        #expect(try JSONDecoder().decode(HanlinWorkflowValue.self, from: JSONEncoder().encode(expression)) == expression)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nestedWorkflowDefaultsReachActualHostAndExplicitInputsWin() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let nested = HanlinAgentWorkflowDefinition(title: "Reusable defaults",
            inputSchema: .object(["type": .string("object"), "required": .array([.string("text"), .string("count"), .string("enabled")]),
                "properties": .object(["text": .object(["type": .string("string")]),
                    "count": .object(["type": .string("integer")]), "enabled": .object(["type": .string("boolean")])])]),
            defaultInputs: ["text": .string("Default note"), "count": .integer(7), "enabled": .bool(true)],
            steps: [write("create", text: .reference("/inputs/text"))],
            outputs: ["text": .reference("/inputs/text"), "count": .reference("/inputs/count"),
                "enabled": .reference("/inputs/enabled")])
        var profile = profile(); profile.workflows = [nested]
        let definition = HanlinAgentWorkflowDefinition(title: "Call reusable defaults", steps: [
            .init(id: "defaults", kind: .workflow, workflowID: nested.id),
            .init(id: "override", kind: .workflow, dependencies: ["defaults"], workflowID: nested.id,
                arguments: .object(["text": .literal(.string("Supplied note")), "enabled": .literal(.bool(false))]))
        ], outputs: ["defaults": .reference("/steps/defaults/output"), "override": .reference("/steps/override/output")])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = coordinator(parent: parent, store: store, harness: harness)
        let finished = try await coordinator.start(run)
        let defaults: HanlinJSONValue = .object(["text": .string("Default note"), "count": .integer(7), "enabled": .bool(true)])
        let supplied: HanlinJSONValue = .object(["text": .string("Supplied note"), "count": .integer(7), "enabled": .bool(false)])
        #expect(finished.state == .completed)
        #expect(finished.output == .object(["defaults": defaults, "override": supplied]))
        #expect(finished.checkpoints["defaults"]?.arguments == defaults)
        #expect(finished.checkpoints["override"]?.arguments == supplied)
        #expect(harness.submittedArguments == [.object(["text": .string("Default note")]), .object(["text": .string("Supplied note")])])
        #expect(finished.checkpoints["defaults/workflow/create"]?.receipt?.effectState == .confirmedCommitted)
        #expect(finished.checkpoints["override/workflow/create"]?.receipt?.effectState == .confirmedCommitted)
        #expect(await harness.writeCount() == 2)
        #expect(await harness.probe.calls == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nestedWorkflowResumeKeepsFrozenInputsAndCommittedReceipt() async throws {
        let directory = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appending(path: "HanlinNestedWorkflowTest-" + UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let parent = try parent(), store = try HanlinPrivateConversationStore(directory: directory)
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let nested = HanlinAgentWorkflowDefinition(title: "Paused reusable workflow",
            defaultInputs: ["text": .string("Frozen default"), "label": .string("Fallback label")],
            steps: [
                write("first", text: .template("${/inputs/text}/${/inputs/label}")),
                .init(id: "approval", kind: .waitForInput, dependencies: ["first"], variable: "approval"),
                write("second", dependencies: ["approval"], text: .template("${/inputs/text}/${/inputs/label}"))
            ], outputs: ["label": .reference("/inputs/label")])
        var profile = profile(); profile.workflows = [nested]
        let definition = HanlinAgentWorkflowDefinition(title: "Resume reusable workflow", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id,
                arguments: .object(["label": .reference("/variables/nextLabel")]))
        ], outputs: ["nested": .reference("/steps/call/output")])
        var run = HanlinAgentWorkflowRun(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        run.variables["nextLabel"] = .string("Before")
        let first = coordinator(parent: parent, store: store, harness: harness)
        let waiting = try await first.start(run)
        let frozen: HanlinJSONValue = .object(["text": .string("Frozen default"), "label": .string("Before")])
        let receipt = try #require(waiting.checkpoints["call/workflow/first"]?.receipt)
        #expect(waiting.state == .awaitingInput)
        #expect(waiting.checkpoints["call"]?.arguments == frozen)
        #expect(receipt.effectState == .confirmedCommitted)
        #expect(await harness.writeCount() == 1)

        let reopenedStore = try HanlinPrivateConversationStore(directory: directory)
        let reopened = coordinator(parent: parent, store: reopenedStore, harness: harness)
        #expect(try await reopened.inspect(run.id).checkpoints["call"]?.arguments == frozen)
        try await reopened.intervene(variables: ["nextLabel": .string("After"), "approval": .bool(true)])
        let finished = try await reopened.resume(run.id)
        #expect(finished.state == .completed)
        #expect(finished.checkpoints["call"]?.arguments == frozen)
        #expect(finished.checkpoints["call/workflow/first"]?.receipt == receipt)
        #expect(finished.output == .object(["nested": .object(["label": .string("Before")])]))
        #expect(harness.submittedArguments == [.object(["text": .string("Frozen default/Before")]),
            .object(["text": .string("Frozen default/Before")])])
        #expect(await harness.writeCount() == 2)
        #expect(try await reopened.resume(run.id).state == .completed)
        #expect(await harness.writeCount() == 2)
        #expect(await harness.probe.calls == 0)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinJSONValue.null, .array([]), .string("invalid")]) @MainActor
    func nestedWorkflowRejectsNonobjectInputsBeforeHostDispatch(arguments: HanlinJSONValue) async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let nested = HanlinAgentWorkflowDefinition(title: "Object inputs only", inputSchema: .object([:]),
            defaultInputs: ["text": .string("Default note")], steps: [write("never")])
        var profile = profile(); profile.workflows = [nested]
        let definition = HanlinAgentWorkflowDefinition(title: "Reject invalid nested inputs", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id, arguments: .literal(arguments))
        ])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = coordinator(parent: parent, store: store, harness: harness)
        do { _ = try await coordinator.start(run); Issue.record("A nested workflow accepted nonobject inputs.") }
        catch { #expect(error as? HanlinHostError == .invalidArguments) }
        #expect(coordinator.snapshot?.state == .failed)
        #expect(coordinator.snapshot?.checkpoints["call"]?.receipt?.effectState == .notDispatched)
        #expect(coordinator.snapshot?.checkpoints["call/workflow/never"] == nil)
        #expect(harness.sessions.isEmpty)
        #expect(await harness.writeCount() == 0)
        #expect(await harness.probe.calls == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nestedWorkflowValidatesEffectiveDefaultsBeforeHostDispatch() async throws {
        let parent = try parent(), store = HanlinInMemoryConversationStore()
        let harness = WorkflowActualHostHarness(parent: parent, store: store)
        let nested = HanlinAgentWorkflowDefinition(title: "Validate reusable defaults",
            inputSchema: .object(["type": .string("object"), "required": .array([.string("text")]),
                "properties": .object(["text": .object(["type": .string("string")])])]),
            defaultInputs: ["text": .integer(7)], steps: [write("never", text: .reference("/inputs/text"))])
        var profile = profile(); profile.workflows = [nested]
        let definition = HanlinAgentWorkflowDefinition(title: "Reject invalid default", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id)
        ])
        let run = HanlinAgentWorkflowRun(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object([:]))
        let coordinator = coordinator(parent: parent, store: store, harness: harness)
        do { _ = try await coordinator.start(run); Issue.record("An invalid default reached a child workflow.") }
        catch { #expect(coordinator.snapshot?.state == .failed) }
        #expect(coordinator.snapshot?.checkpoints["call"]?.arguments == .object(["text": .integer(7)]))
        #expect(coordinator.snapshot?.checkpoints["call"]?.receipt?.effectState == .notDispatched)
        #expect(coordinator.snapshot?.checkpoints["call/workflow/never"] == nil)
        #expect(harness.sessions.isEmpty)
        #expect(await harness.writeCount() == 0)
        #expect(await harness.probe.calls == 0)
    }

}
