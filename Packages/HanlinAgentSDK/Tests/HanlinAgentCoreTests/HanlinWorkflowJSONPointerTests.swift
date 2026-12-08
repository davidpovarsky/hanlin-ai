import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import Testing

@MainActor private final class WorkflowPointerPerformerProbe {
    private(set) var arguments: [HanlinJSONValue] = []

    func perform(_ invocation: HanlinWorkflowStepInvocation) -> HanlinWorkflowStepOutcome {
        arguments.append(invocation.arguments)
        return .init(output: invocation.arguments, receipt: .init(invocationID: invocation.invocationID))
    }
}

@MainActor private struct WorkflowPointerFixture {
    let store: HanlinInMemoryConversationStore
    let probe: WorkflowPointerPerformerProbe
    let coordinator: HanlinAgentWorkflowCoordinator
    let run: HanlinAgentWorkflowRun

    init(value: HanlinWorkflowValue) throws {
        let store = HanlinInMemoryConversationStore()
        let probe = WorkflowPointerPerformerProbe()
        self.store = store
        self.probe = probe
        let namespace = try HanlinConversationNamespace(app: "workflow-pointer-tests", account: "owner",
            workspace: "original", space: UUID().uuidString)
        let parent = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let definition = HanlinAgentWorkflowDefinition(title: "Original pointer boundary", steps: [
            .init(id: "consume", kind: .tool,
                reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "fixture_create"),
                arguments: .object(["value": value]))
        ])
        let profile = HanlinAgentProfile(name: "Pointer fixture",
            model: .init(provider: "fixture", modelID: "unused"))
        run = .init(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object(["token~2": .string("original value")]))
        coordinator = .init(namespace: namespace, store: store, admission: { _ in },
            performer: { probe.perform($0) })
    }
}

@Suite struct HanlinWorkflowJSONPointerTests {
    @Test(arguments: ["~", "~2", "~9", "~x", "~~", "~\u{0301}", "~１"])
    func malformedEscapeCannotReadAMatchingLiteralMember(token: String) throws {
        let root: HanlinJSONValue = .object(["inputs": .object([token: .string("must not be selected")])])
        let pointer = "/inputs/" + token

        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.lookup(pointer, in: root)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.reference(pointer).resolve(in: root)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.template("Value: ${" + pointer + "}").resolve(in: root)
        }
        #expect(try HanlinWorkflowCondition.exists(pointer).evaluate(in: root) == false)
    }

    @Test(arguments: ["~02", "~01", "~0~1", "~0\u{0301}"])
    func validEscapesKeepSinglePassDecodingAndOriginalMemberBytes(token: String) throws {
        let root: HanlinJSONValue = .object(["inputs": .object([
            "~2": .string("literal invalid-looking name"),
            "~1": .string("literal escape-looking name"),
            "~/": .string("both escaped characters"),
            "~\u{0301}": .string("combining scalar retained")
        ])])
        let expected: [String: HanlinJSONValue] = [
            "~02": .string("literal invalid-looking name"),
            "~01": .string("literal escape-looking name"),
            "~0~1": .string("both escaped characters"),
            "~0\u{0301}": .string("combining scalar retained")
        ]
        let pointer = "/inputs/" + token
        let expectedValue = try #require(expected[token])

        #expect(try HanlinWorkflowValue.lookup(pointer, in: root) == expectedValue)
        #expect(try HanlinWorkflowValue.reference(pointer).resolve(in: root) == expectedValue)
        #expect(try HanlinWorkflowCondition.exists(pointer).evaluate(in: root))
    }

    @Test func importedWireExpressionsAndConditionKeepTheSameStrictBoundary() throws {
        let root: HanlinJSONValue = .object(["inputs": .object(["token~2": .integer(7)])])
        let reference = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: Data(#"{"kind":"reference","pointer":"/inputs/token~2"}"#.utf8))
        let template = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: Data(#"{"kind":"template","text":"Value: ${/inputs/token~2}"}"#.utf8))
        let condition = try JSONDecoder().decode(HanlinWorkflowCondition.self,
            from: Data(#"{"kind":"exists","pointer":"/inputs/token~2"}"#.utf8))

        #expect(throws: HanlinHostError.invalidArguments) { try reference.resolve(in: root) }
        #expect(throws: HanlinHostError.invalidArguments) { try template.resolve(in: root) }
        #expect(try condition.evaluate(in: root) == false)
        #expect(try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: JSONEncoder().encode(reference)) == reference)
    }

    @Test func aValidPointerToAMissingMemberKeepsItsOriginalFailurePolicy() throws {
        let root: HanlinJSONValue = .object(["inputs": .object(["present": .integer(1)])])
        let pointer = "/inputs/missing~0~1"

        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.lookup(pointer, in: root)
        }
        #expect(try HanlinWorkflowCondition.exists(pointer).evaluate(in: root) == false)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func malformedInputStopsTheOriginalCoordinatorBeforePerformer(template: Bool) async throws {
        let value: HanlinWorkflowValue = template
            ? .template("${/inputs/token~2}") : .reference("/inputs/token~2")
        let fixture = try WorkflowPointerFixture(value: value)

        await #expect(throws: HanlinHostError.invalidArguments) {
            try await fixture.coordinator.start(fixture.run)
        }
        #expect(fixture.probe.arguments.isEmpty)
        let record = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        let saved = try #require(record.workflowRun)
        let checkpoint = try #require(saved.checkpoints["consume"])
        #expect(saved.state == .failed)
        #expect(checkpoint.state == .failed)
        #expect(checkpoint.receipt?.effectState == .notDispatched)
        #expect(checkpoint.output == nil)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func aCorrectlyEscapedInputStillReachesTheOriginalCoordinatorOnce() async throws {
        let fixture = try WorkflowPointerFixture(value: .reference("/inputs/token~02"))
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(fixture.probe.arguments == [.object(["value": .string("original value")])])
        let checkpoint = try #require(result.checkpoints["consume"])
        #expect(checkpoint.state == .completed)
        #expect(checkpoint.receipt?.effectState == .confirmedNoEffect)
        #expect(checkpoint.output == .object(["value": .string("original value")]))
    }
}
