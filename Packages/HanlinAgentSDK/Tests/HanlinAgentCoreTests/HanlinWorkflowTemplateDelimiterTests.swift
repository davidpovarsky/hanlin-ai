import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import Testing

private func workflowTemplateString(_ value: HanlinJSONValue) throws -> String {
    guard case .string(let string) = value else { throw HanlinHostError.invalidArguments }
    return string
}

@MainActor private final class WorkflowTemplateDelimiterPerformerProbe {
    private(set) var arguments: [HanlinJSONValue] = []

    func perform(_ invocation: HanlinWorkflowStepInvocation) -> HanlinWorkflowStepOutcome {
        arguments.append(invocation.arguments)
        return .init(output: invocation.arguments, receipt: .init(invocationID: invocation.invocationID))
    }
}

@MainActor private struct WorkflowTemplateDelimiterFixture {
    let store: HanlinInMemoryConversationStore
    let probe: WorkflowTemplateDelimiterPerformerProbe
    let coordinator: HanlinAgentWorkflowCoordinator
    let run: HanlinAgentWorkflowRun

    init(value: HanlinWorkflowValue) throws {
        let store = HanlinInMemoryConversationStore()
        let probe = WorkflowTemplateDelimiterPerformerProbe()
        self.store = store
        self.probe = probe
        let namespace = try HanlinConversationNamespace(app: "workflow-template-delimiter-tests", account: "owner",
            workspace: "original", space: UUID().uuidString)
        let parent = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let definition = HanlinAgentWorkflowDefinition(title: "Template delimiter boundary", steps: [
            .init(id: "consume", kind: .tool,
                reference: .init(kind: .tool, sourceID: "fixture.host", capabilityID: "fixture_create"),
                arguments: .object(["value": value]))
        ], outputs: ["rendered": value])
        let profile = HanlinAgentProfile(name: "Template delimiter fixture",
            model: .init(provider: "fixture", modelID: "unused"))
        run = .init(definition: definition, profile: profile, parentSession: parent,
            parentRunID: UUID(), inputs: .object(["name": .string("e"), "bad~2": .string("must not be selected")]))
        coordinator = .init(namespace: namespace, store: store, admission: { _ in },
            performer: { probe.perform($0) })
    }
}

@Suite struct HanlinWorkflowTemplateDelimiterTests {
    @Test(arguments: ["\u{0301}", "\u{200D}", "\u{093E}", "\u{FE0F}"])
    func closingScalarDelimiterPreservesEveryFollowingScalar(suffix: String) throws {
        let root: HanlinJSONValue = .object(["inputs": .object(["name": .string("e")])])
        let resolved = try HanlinWorkflowValue.template("${/inputs/name}" + suffix + " tail").resolve(in: root)
        let rendered = try workflowTemplateString(resolved)

        #expect(Array(rendered.utf8) == Array(("e" + suffix + " tail").utf8))
    }

    @Test func multiplePlaceholdersKeepLiteralAndInsertedBytes() throws {
        let root: HanlinJSONValue = .object([
            "first": .string("e"), "second": .string("\u{00E9}"), "a/b~c": .string("escaped")
        ])
        let expression = "\u{0301}prefix ${/first}\u{0301} + ${/second}\u{FE0F} + ${/a~1b~0c}\u{093E} end"
        let rendered = try workflowTemplateString(HanlinWorkflowValue.template(expression).resolve(in: root))
        let expected = "\u{0301}prefix e\u{0301} + \u{00E9}\u{FE0F} + escaped\u{093E} end"

        #expect(Array(rendered.utf8) == Array(expected.utf8))
    }

    @Test func typedValuesAndEmptyPointerKeepTheirLiteralSuffix() throws {
        let root: HanlinJSONValue = .object(["count": .integer(7), "flags": .array([.bool(true), .null])])
        let rendered = try workflowTemplateString(
            HanlinWorkflowValue.template("${/count}\u{0301}/${/flags}\u{FE0F}").resolve(in: root))
        let entireRoot = try workflowTemplateString(
            HanlinWorkflowValue.template("${}\u{093E}").resolve(in: .array([.bool(true), .null])))

        #expect(Array(rendered.utf8) == Array("7\u{0301}/[true,null]\u{FE0F}".utf8))
        #expect(Array(entireRoot.utf8) == Array("[true,null]\u{093E}".utf8))
    }

    @Test func importedTemplateAndConditionPreserveTheSameBoundary() throws {
        let root: HanlinJSONValue = .object(["inputs": .object(["name": .string("e")])])
        let expression = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: Data(#"{"kind":"template","text":"${/inputs/name}\u0301"}"#.utf8))
        let roundTrip = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: JSONEncoder().encode(expression))
        let rendered = try workflowTemplateString(roundTrip.resolve(in: root))

        #expect(Array(rendered.utf8) == Array("e\u{0301}".utf8))
        #expect(try HanlinWorkflowCondition.equals(expression, .literal(.string("e\u{0301}")))
            .evaluate(in: root))
    }

    @Test(arguments: ["${/inputs/name\u{0301}", "${/inputs/bad~2}\u{0301}", "${/inputs/missing}\u{0301}"])
    func invalidTemplatesKeepTheOriginalFailurePolicy(expression: String) throws {
        let root: HanlinJSONValue = .object(["inputs": .object([
            "name": .string("e"), "bad~2": .string("must not be selected")
        ])])

        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinWorkflowValue.template(expression).resolve(in: root)
        }
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func coordinatorDeliversAndPersistsTheWholeRenderedValue() async throws {
        let fixture = try WorkflowTemplateDelimiterFixture(value: .template("${/inputs/name}\u{0301}"))
        let result = try await fixture.coordinator.start(fixture.run)

        #expect(result.state == .completed)
        #expect(fixture.probe.arguments.count == 1)
        let dispatched = try #require(fixture.probe.arguments.first)
        let actual = try workflowTemplateString(HanlinWorkflowValue.lookup("/value", in: dispatched))
        #expect(Array(actual.utf8) == Array("e\u{0301}".utf8))
        let record = try #require(await fixture.store.load(fixture.run.id,
            namespace: fixture.run.parentSession.context.namespace))
        let saved = try #require(record.workflowRun)
        let checkpoint = try #require(saved.checkpoints["consume"])
        #expect(saved.state == .completed)
        #expect(checkpoint.state == .completed)
        #expect(checkpoint.receipt?.effectState == .confirmedNoEffect)
        let stepOutput = try #require(checkpoint.output)
        let persisted = try workflowTemplateString(HanlinWorkflowValue.lookup("/value", in: stepOutput))
        #expect(Array(persisted.utf8) == Array("e\u{0301}".utf8))
        let runOutput = try #require(saved.output)
        let final = try workflowTemplateString(HanlinWorkflowValue.lookup("/rendered", in: runOutput))
        #expect(Array(final.utf8) == Array("e\u{0301}".utf8))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func invalidTemplateStopsCoordinatorBeforePerformer(missing: Bool) async throws {
        let pointer = missing ? "/inputs/missing" : "/inputs/bad~2"
        let fixture = try WorkflowTemplateDelimiterFixture(value: .template("${" + pointer + "}\u{0301}"))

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
