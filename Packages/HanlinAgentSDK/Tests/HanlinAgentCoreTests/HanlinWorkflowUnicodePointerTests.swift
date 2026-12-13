import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import Testing

@MainActor private final class WorkflowUnicodePointerPerformerProbe {
    private(set) var arguments: [HanlinJSONValue] = []

    func perform(_ invocation: HanlinWorkflowStepInvocation) -> HanlinWorkflowStepOutcome {
        arguments.append(invocation.arguments)
        return .init(output: invocation.arguments, receipt: .init(invocationID: invocation.invocationID))
    }
}

@MainActor private struct WorkflowUnicodePointerFixture {
    let store: HanlinInMemoryConversationStore
    let probe: WorkflowUnicodePointerPerformerProbe
    let coordinator: HanlinAgentWorkflowCoordinator
    let run: HanlinAgentWorkflowRun

    init(value: HanlinWorkflowValue, inputs: HanlinJSONValue) throws {
        let store = HanlinInMemoryConversationStore()
        let probe = WorkflowUnicodePointerPerformerProbe()
        self.store = store
        self.probe = probe
        let namespace = try HanlinConversationNamespace(app: "workflow-unicode-pointer-tests", account: "owner",
            workspace: "original", space: UUID().uuidString)
        let parent = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let definition = HanlinAgentWorkflowDefinition(title: "Unicode pointer boundary", steps: [
            .init(id: "consume", kind: .tool,
                reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "fixture_create"),
                arguments: .object(["value": value]))
        ])
        let profile = HanlinAgentProfile(name: "Unicode pointer fixture",
            model: .init(provider: "fixture", modelID: "unused"))
        run = .init(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: inputs)
        coordinator = .init(namespace: namespace, store: store, admission: { _ in },
            performer: { probe.perform($0) })
    }
}

@Suite struct HanlinWorkflowUnicodePointerTests {
    @Test(arguments: ["\u{0301}title", "\u{200D}title", "\u{093E}title", "\u{FE0F}title"])
    func leadingScalarDelimiterKeepsTheWholeFirstMember(name: String) throws {
        let root: HanlinJSONValue = .object([name: .string("whole member"), "title": .string("truncated member")])
        let pointer = "/" + name

        #expect(try HanlinWorkflowValue.lookup(pointer, in: root) == .string("whole member"))
        #expect(try HanlinWorkflowValue.reference(pointer).resolve(in: root) == .string("whole member"))
        #expect(try HanlinWorkflowCondition.exists(pointer).evaluate(in: root))
    }

    @Test(arguments: ["\u{0301}name", "\u{200D}name", "\u{093E}name"])
    func nestedScalarDelimiterDoesNotSelectALiteralSlashMember(name: String) throws {
        let root: HanlinJSONValue = .object([
            "inputs": .object([name: .string("nested member")]),
            "inputs/" + name: .string("literal slash member")
        ])
        let nested = "/inputs/" + name
        let literal = "/inputs~1" + name

        #expect(try HanlinWorkflowValue.lookup(nested, in: root) == .string("nested member"))
        #expect(try HanlinWorkflowValue.reference(nested).resolve(in: root) == .string("nested member"))
        #expect(try HanlinWorkflowValue.template("Value: ${" + nested + "}").resolve(in: root)
            == .string("Value: nested member"))
        #expect(try HanlinWorkflowValue.lookup(literal, in: root) == .string("literal slash member"))
        #expect(try HanlinWorkflowCondition.equals(.reference(nested), .literal(.string("nested member")))
            .evaluate(in: root))
    }

    @Test func emptyMembersAndArrayTraversalKeepScalarBoundaries() throws {
        let root: HanlinJSONValue = .object([
            "": .object(["\u{0301}": .object(["": .integer(7)])]),
            "/\u{0301}/": .integer(99)
        ])

        #expect(try HanlinWorkflowValue.lookup("//\u{0301}/", in: root) == .integer(7))
        #expect(try HanlinWorkflowValue.lookup("/~1\u{0301}~1", in: root) == .integer(99))
        #expect(try HanlinWorkflowValue.lookup("/0//\u{0301}/", in: .array([root])) == .integer(7))
    }

    @Test func importedExpressionsPreserveUnicodePointerContent() throws {
        let name = "\u{0301}name"
        let root: HanlinJSONValue = .object([
            "inputs": .object([name: .string("nested member")]),
            "inputs/" + name: .string("literal slash member")
        ])
        let reference = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: Data(#"{"kind":"reference","pointer":"/inputs/\u0301name"}"#.utf8))
        let template = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: Data(#"{"kind":"template","text":"Value: ${/inputs/\u0301name}"}"#.utf8))
        let condition = try JSONDecoder().decode(HanlinWorkflowCondition.self,
            from: Data(#"{"kind":"exists","pointer":"/inputs/\u0301name"}"#.utf8))

        #expect(reference == .reference("/inputs/" + name))
        #expect(try reference.resolve(in: root) == .string("nested member"))
        #expect(try template.resolve(in: root) == .string("Value: nested member"))
        #expect(try condition.evaluate(in: root))
        #expect(try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: JSONEncoder().encode(reference)) == reference)
    }

    @Test func missingNestedMemberDoesNotFallBackToLiteralSlashKey() throws {
        let name = "\u{0301}missing"
        let root: HanlinJSONValue = .object([
            "inputs": .object([:]),
            "inputs/" + name: .string("must not be selected")
        ])
        let pointer = "/inputs/" + name

        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.lookup(pointer, in: root)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.reference(pointer).resolve(in: root)
        }
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.template("${" + pointer + "}").resolve(in: root)
        }
        #expect(try HanlinWorkflowCondition.exists(pointer).evaluate(in: root) == false)
        #expect(try HanlinWorkflowValue.lookup("/inputs~1" + name, in: root) == .string("must not be selected"))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func unicodeInputReachesOriginalCoordinatorOnce(template: Bool) async throws {
        let name = "\u{0301}value"
        let pointer = "/inputs/" + name
        let value: HanlinWorkflowValue = template ? .template("${" + pointer + "}") : .reference(pointer)
        let fixture = try WorkflowUnicodePointerFixture(value: value,
            inputs: .object([name: .string("whole input"), "value": .string("truncated input")]))
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(fixture.probe.arguments == [.object(["value": .string("whole input")])])
        let record = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        let saved = try #require(record.workflowRun)
        let checkpoint = try #require(saved.checkpoints["consume"])
        #expect(saved.state == .completed)
        #expect(checkpoint.state == .completed)
        #expect(checkpoint.receipt?.effectState == .confirmedNoEffect)
        #expect(checkpoint.output == .object(["value": .string("whole input")]))
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func missingUnicodeInputStopsCoordinatorBeforePerformer() async throws {
        let name = "\u{0301}missing"
        let fixture = try WorkflowUnicodePointerFixture(value: .reference("/inputs/group/" + name),
            inputs: .object(["group": .object([:]), "group/" + name: .string("must not be selected")]))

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
}
