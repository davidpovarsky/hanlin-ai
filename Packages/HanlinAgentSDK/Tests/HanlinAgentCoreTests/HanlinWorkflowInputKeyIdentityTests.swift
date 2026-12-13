import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import Testing

private let workflowComposedInputKey = "\u{00E9}"
private let workflowDecomposedInputKey = "e\u{0301}"

private func workflowExactInputObject(_ members: [(String, HanlinJSONValue)]) throws -> HanlinJSONValue {
    .object(try .init(uniqueMembers: members))
}

private func workflowInputCapture(_ id: String, dependencies: [String] = []) -> HanlinWorkflowStep {
    .init(id: id, kind: .tool, dependencies: dependencies,
        reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "fixture_create"),
        arguments: .reference("/inputs"))
}

private func workflowInputRepairSteps() -> [HanlinWorkflowStep] {
    [workflowInputCapture("first"),
     .init(id: "approval", kind: .waitForInput, dependencies: ["first"], variable: "approval"),
     workflowInputCapture("after", dependencies: ["approval"])]
}

@MainActor private final class WorkflowInputKeyPerformerProbe {
    private(set) var arguments: [HanlinJSONValue] = []
    private(set) var paths: [String] = []

    func perform(_ invocation: HanlinWorkflowStepInvocation) -> HanlinWorkflowStepOutcome {
        arguments.append(invocation.arguments)
        paths.append(invocation.checkpointPath)
        return .init(output: invocation.arguments,
            receipt: .init(invocationID: invocation.invocationID, effectState: .confirmedNoEffect))
    }
}

@MainActor private struct WorkflowInputKeyFixture {
    let store: HanlinInMemoryConversationStore
    let probe: WorkflowInputKeyPerformerProbe
    let coordinator: HanlinAgentWorkflowCoordinator
    let run: HanlinAgentWorkflowRun

    init(definition: HanlinAgentWorkflowDefinition, inputs: HanlinJSONValue,
         workflows: [HanlinAgentWorkflowDefinition] = [], variables: [String: HanlinJSONValue] = [:]) throws {
        let store = HanlinInMemoryConversationStore()
        let probe = WorkflowInputKeyPerformerProbe()
        self.store = store
        self.probe = probe
        let namespace = try HanlinConversationNamespace(app: "workflow-input-key-tests", account: "owner",
            workspace: "original", space: UUID().uuidString)
        let parent = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        var profile = HanlinAgentProfile(name: "Exact input key fixture",
            model: .init(provider: "fixture", modelID: "unused"))
        profile.workflows = workflows
        var run = HanlinAgentWorkflowRun(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: inputs)
        run.variables = variables
        self.run = run
        coordinator = .init(namespace: namespace, store: store, admission: { value in
            guard value.parentSession.context.namespace == namespace else { throw HanlinHostError.staleContext }
        }, performer: { probe.perform($0) })
    }

    func reopen() -> HanlinAgentWorkflowCoordinator {
        .init(namespace: run.parentSession.context.namespace, store: store, admission: { _ in },
            performer: { probe.perform($0) })
    }
}

@Suite struct HanlinWorkflowInputKeyIdentityTests {
    @Test(.timeLimit(.minutes(1))) @MainActor
    func startPreservesBothSuppliedKeySpellings() async throws {
        let inputs = try workflowExactInputObject([
            (workflowComposedInputKey, .string("composed")),
            (workflowDecomposedInputKey, .string("decomposed"))
        ])
        let definition = HanlinAgentWorkflowDefinition(title: "Exact supplied keys",
            steps: [workflowInputCapture("consume")], outputs: ["inputs": .reference("/inputs")])
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: inputs)
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(result.inputs == inputs)
        #expect(fixture.probe.arguments == [inputs])
        #expect(result.output == .object(["inputs": inputs]))
        let record = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        #expect(record.workflowRun?.inputs == inputs)
        #expect(record.workflowRun?.checkpoints["consume"]?.arguments == inputs)
        #expect(record.workflowRun?.checkpoints["consume"]?.receipt?.effectState == .confirmedNoEffect)
        #expect(try HanlinWorkflowValue.lookup("/" + workflowComposedInputKey, in: inputs) == .string("composed"))
        #expect(try HanlinWorkflowValue.lookup("/" + workflowDecomposedInputKey, in: inputs) == .string("decomposed"))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func startDefaultsReplaceOnlyTheExactSuppliedKey(decomposedDefault: Bool) async throws {
        let defaultKey = decomposedDefault ? workflowDecomposedInputKey : workflowComposedInputKey
        let suppliedKey = decomposedDefault ? workflowComposedInputKey : workflowDecomposedInputKey
        let supplied = try workflowExactInputObject([(suppliedKey, .string("supplied")), ("enabled", .bool(false))])
        let expected = try workflowExactInputObject([
            (defaultKey, .string("default")), (suppliedKey, .string("supplied")),
            ("enabled", .bool(false)), ("count", .integer(7)), ("optional", .null)
        ])
        let definition = HanlinAgentWorkflowDefinition(title: "Exact default overlay",
            defaultInputs: [defaultKey: .string("default"), "enabled": .bool(true), "count": .integer(7), "optional": .null],
            steps: [workflowInputCapture("consume")])
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: supplied)
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(result.inputs == expected)
        #expect(fixture.probe.arguments == [expected])
        #expect(result.checkpoints["consume"]?.output == expected)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nestedWorkflowPreservesBothSuppliedKeySpellings() async throws {
        let supplied = try workflowExactInputObject([
            (workflowComposedInputKey, .integer(1)), (workflowDecomposedInputKey, .integer(2))
        ])
        let nested = HanlinAgentWorkflowDefinition(title: "Exact nested inputs",
            steps: [workflowInputCapture("consume")], outputs: ["inputs": .reference("/inputs")])
        let definition = HanlinAgentWorkflowDefinition(title: "Call exact nested inputs", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id, arguments: .literal(supplied))
        ], outputs: ["nested": .reference("/steps/call/output")])
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: .object([:]), workflows: [nested])
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(fixture.probe.arguments == [supplied])
        #expect(result.checkpoints["call"]?.arguments == supplied)
        #expect(result.checkpoints["call/workflow/consume"]?.arguments == supplied)
        #expect(result.output == .object(["nested": .object(["inputs": supplied])]))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func nestedDefaultsOverrideOnlyMatchingBytes(decomposedDefault: Bool) async throws {
        let defaultKey = decomposedDefault ? workflowDecomposedInputKey : workflowComposedInputKey
        let peerKey = decomposedDefault ? workflowComposedInputKey : workflowDecomposedInputKey
        let supplied = try workflowExactInputObject([
            (defaultKey, .string("exact override")), (peerKey, .string("distinct peer")), ("enabled", .bool(false))
        ])
        let expected = try workflowExactInputObject([
            (defaultKey, .string("exact override")), (peerKey, .string("distinct peer")),
            ("enabled", .bool(false)), ("count", .integer(7))
        ])
        let nested = HanlinAgentWorkflowDefinition(title: "Exact nested defaults",
            defaultInputs: [defaultKey: .string("old default"), "enabled": .bool(true), "count": .integer(7)],
            steps: [workflowInputCapture("consume")])
        let definition = HanlinAgentWorkflowDefinition(title: "Overlay nested defaults", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id, arguments: .literal(supplied))
        ])
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: .object([:]), workflows: [nested])
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(fixture.probe.arguments == [expected])
        #expect(result.checkpoints["call"]?.arguments == expected)
        #expect(result.checkpoints["call/workflow/consume"]?.output == expected)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func inputRepairAddsCanonicalPeerWithoutReplacingExisting(decomposedExisting: Bool) async throws {
        let existingKey = decomposedExisting ? workflowDecomposedInputKey : workflowComposedInputKey
        let addedKey = decomposedExisting ? workflowComposedInputKey : workflowDecomposedInputKey
        let initial = try workflowExactInputObject([(existingKey, .string("original"))])
        let patch = try workflowExactInputObject([(addedKey, .string("added"))])
        let expected = try workflowExactInputObject([(existingKey, .string("original")), (addedKey, .string("added"))])
        let definition = HanlinAgentWorkflowDefinition(title: "Repair adds exact peer", steps: workflowInputRepairSteps())
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: initial)
        let waiting = try await fixture.coordinator.start(fixture.run)
        #expect(waiting.state == .awaitingInput)
        let first = try #require(waiting.checkpoints["first"])
        let reopened = fixture.reopen()
        #expect(try await reopened.inspect(fixture.run.id).inputs == initial)

        try await reopened.intervene(variables: ["approval": .bool(true)], inputs: patch)
        #expect(reopened.snapshot?.inputs == expected)
        #expect(reopened.snapshot?.checkpoints["first"] == first)
        let completed = try await reopened.resume(fixture.run.id)
        #expect(completed.state == .completed)
        #expect(completed.inputs == expected)
        #expect(completed.checkpoints["first"] == first)
        #expect(fixture.probe.arguments == [initial, expected])
        #expect(fixture.probe.paths == ["first", "after"])
        let record = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        #expect(record.workflowRun?.inputs == expected)
        #expect(record.entries.contains {
            if case .workflowEvent(.inputs(let value)) = $0.payload { return value == expected }
            return false
        })
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func inputRepairOverridesOneOfTwoExactKeys(decomposedPatched: Bool) async throws {
        let patchedKey = decomposedPatched ? workflowDecomposedInputKey : workflowComposedInputKey
        let retainedKey = decomposedPatched ? workflowComposedInputKey : workflowDecomposedInputKey
        let initial = try workflowExactInputObject([
            (patchedKey, .string("old")), (retainedKey, .string("retained")), ("optional", .null)
        ])
        let updated: HanlinJSONValue = .array([.integer(7), .bool(false)])
        let patch = try workflowExactInputObject([(patchedKey, updated)])
        let expected = try workflowExactInputObject([(patchedKey, updated), (retainedKey, .string("retained")), ("optional", .null)])
        let definition = HanlinAgentWorkflowDefinition(title: "Repair one exact key", steps: workflowInputRepairSteps())
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: initial)
        let waiting = try await fixture.coordinator.start(fixture.run)
        #expect(waiting.state == .awaitingInput)
        try #require(waiting.inputs == initial)
        let first = try #require(waiting.checkpoints["first"])

        try await fixture.coordinator.intervene(variables: ["approval": .bool(true)], inputs: patch)
        #expect(fixture.coordinator.snapshot?.inputs == expected)
        let completed = try await fixture.coordinator.resume(fixture.run.id)
        #expect(completed.state == .completed)
        #expect(completed.checkpoints["first"] == first)
        #expect(fixture.probe.arguments == [initial, expected])
        #expect(fixture.probe.paths == ["first", "after"])
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func invalidExactKeyRepairLeavesLiveAndDurableStateUnchanged(decomposedPatched: Bool) async throws {
        let schema: HanlinJSONValue = .object([
            "type": .string("object"),
            "properties": try workflowExactInputObject([
                (workflowComposedInputKey, .object(["type": .string("string")])),
                (workflowDecomposedInputKey, .object(["type": .string("integer")]))
            ]),
            "required": .array([.string(workflowComposedInputKey), .string(workflowDecomposedInputKey)]),
            "additionalProperties": .bool(false)
        ])
        let initial = try workflowExactInputObject([
            (workflowComposedInputKey, .string("valid")), (workflowDecomposedInputKey, .integer(1))
        ])
        let patch = try workflowExactInputObject(decomposedPatched
            ? [(workflowDecomposedInputKey, .string("wrong type"))]
            : [(workflowComposedInputKey, .integer(2))])
        let definition = HanlinAgentWorkflowDefinition(title: "Validate exact repaired key", inputSchema: schema,
            steps: workflowInputRepairSteps())
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: initial)
        let waiting = try await fixture.coordinator.start(fixture.run)
        #expect(waiting.state == .awaitingInput)
        let before = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))

        await #expect(throws: (any Error).self) {
            try await fixture.coordinator.intervene(variables: ["approval": .bool(true)], inputs: patch)
        }
        #expect(fixture.coordinator.snapshot?.inputs == initial)
        #expect(fixture.coordinator.snapshot?.variables == waiting.variables)
        #expect(fixture.coordinator.snapshot?.checkpoints == waiting.checkpoints)
        #expect(fixture.coordinator.snapshot?.state == .awaitingInput)
        let after = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        #expect(after.revision == before.revision)
        #expect(after.entries == before.entries)
        #expect(after.workflowRun?.inputs == initial)
        #expect(after.workflowRun?.updatedAt == before.workflowRun?.updatedAt)
        #expect(fixture.probe.paths == ["first"])
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nestedResumeRetainsBothFrozenKeysAndTheOriginalReceipt() async throws {
        let initial = try workflowExactInputObject([
            (workflowComposedInputKey, .string("composed")), (workflowDecomposedInputKey, .string("decomposed"))
        ])
        let replacement = try workflowExactInputObject([(workflowComposedInputKey, .string("changed variable"))])
        let nested = HanlinAgentWorkflowDefinition(title: "Freeze exact nested inputs", steps: workflowInputRepairSteps(),
            outputs: ["inputs": .reference("/inputs")])
        let definition = HanlinAgentWorkflowDefinition(title: "Resume exact nested inputs", steps: [
            .init(id: "call", kind: .workflow, workflowID: nested.id, arguments: .reference("/variables/nextInputs"))
        ], outputs: ["nested": .reference("/steps/call/output")])
        let fixture = try WorkflowInputKeyFixture(definition: definition, inputs: .object([:]),
            workflows: [nested], variables: ["nextInputs": initial])
        let waiting = try await fixture.coordinator.start(fixture.run)
        #expect(waiting.state == .awaitingInput)
        #expect(waiting.checkpoints["call"]?.arguments == initial)
        let first = try #require(waiting.checkpoints["call/workflow/first"])
        let reopened = fixture.reopen()
        #expect(try await reopened.inspect(fixture.run.id).checkpoints["call"]?.arguments == initial)

        try await reopened.intervene(variables: ["approval": .bool(true), "nextInputs": replacement])
        let completed = try await reopened.resume(fixture.run.id)
        #expect(completed.state == .completed)
        #expect(completed.checkpoints["call"]?.arguments == initial)
        #expect(completed.checkpoints["call/workflow/first"] == first)
        #expect(completed.output == .object(["nested": .object(["inputs": initial])]))
        #expect(fixture.probe.arguments == [initial, initial])
        #expect(fixture.probe.paths == ["call/workflow/first", "call/workflow/after"])
        #expect(first.receipt?.effectState == .confirmedNoEffect)
    }
}
