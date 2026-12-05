import Foundation
import Testing
#if HANLIN_SKILL_ARGUMENT_COMPONENT
@testable import SkillInvocationComponent
#else
import HanlinSkillFormat
@testable import AI_Hanlin
#endif

@Suite("Skill invocation argument input")
struct SkillInvocationArgumentsTests {
    @Test("The original tool receives exact ordered argument bytes",
          arguments: [
            [String](), [""], ["  leading and trailing  ", "", "two words"],
            ["עברית", "مرحبا", "中文", "e\u{301}", "\u{E9}"],
            ["--name=two words", "\"quoted\"", "'single'", "$HOME", "$(printf unsafe)", "x;y", "a\\b", "line\nbreak"]
          ])
    func originalToolReceivesLiteralArguments(_ values: [String]) throws {
        let selection = selection(arguments: values)
        let dictionary = try NativeToolJSON.validatedDictionary(from: selection.argumentsJSON(),
            allowedKeys: ["skill_id", "relative_path", "engine", "arguments"])
        let decoded = try NativeToolJSON.strictStringArray(dictionary, "arguments")
        #expect(decoded.map { Data($0.utf8) } == values.map { Data($0.utf8) })
        #expect(try NativeToolJSON.strictRequiredString(dictionary, "skill_id") == selection.skillID)
        #expect(try NativeToolJSON.strictRequiredString(dictionary, "relative_path") == selection.path)
        #expect(try NativeToolJSON.strictRequiredString(dictionary, "engine") == selection.engine)
    }

    @Test("Adding, moving and removing rows retain empty arguments and stable controls")
    func orderedEditing() {
        var arguments = SkillInvocationArguments()
        arguments.append()
        let emptyID = arguments.items[0].id
        arguments.append()
        arguments.items[1].value = " two words "
        let textID = arguments.items[1].id
        arguments.move(id: textID, by: -1)
        #expect(arguments.values == [" two words ", ""])
        #expect(arguments.items.map(\.id) == [textID, emptyID])
        arguments.move(id: textID, by: -1)
        arguments.move(id: emptyID, by: Int.max)
        #expect(arguments.items.map(\.id) == [textID, emptyID])
        arguments.remove(id: textID)
        #expect(arguments.values == [""])
        arguments.remove(id: emptyID)
        #expect(arguments.values.isEmpty)
    }

    @Test("Every input change invalidates the displayed plan")
    func editedSelectionCannotRunAgainstOldPlan() {
        let current = selection(arguments: ["a", "b"])
        #expect(current.matchesPublishedPlan(current, isExecutable: true))
        #expect(!current.matchesPublishedPlan(nil, isExecutable: true))
        #expect(!current.matchesPublishedPlan(current, isExecutable: false))
        let changed = [
            selection(arguments: ["ab"]),
            selection(arguments: ["b", "a"]),
            selection(arguments: ["a", "b", ""]),
            selection(arguments: [" a", "b"]),
            selection(arguments: ["a", "b"], path: "scripts/other.py"),
            selection(arguments: ["a", "b"], engine: "node"),
            selection(arguments: ["a", "b"], revision: 2)
        ]
        for selection in changed {
            #expect(!selection.matchesPublishedPlan(current, isExecutable: true))
        }
        #expect(Set(changed + [current]).count == changed.count + 1)
    }

    @Test("Unicode normalization edits invalidate exact invocation identity")
    func unicodeIdentityPreservesBytes() {
        let composed = selection(arguments: ["\u{E9}"])
        let decomposed = selection(arguments: ["e\u{301}"])
        #expect(composed != decomposed)
        #expect(Set([composed, decomposed]).count == 2)
        #expect(!decomposed.matchesPublishedPlan(composed, isExecutable: true))
    }

    @Test("A failed historical receipt does not block an explicitly approved retry")
    func originalPlannerAllowsManualRetryWithoutErasingFailure() {
        typealias C = SkillRuntimeContract
        let now = Date(timeIntervalSince1970: 1_000)
        let source = String(repeating: "a", count: 64)
        let code = String(repeating: "b", count: 64)
        let invocation = String(repeating: "c", count: 64)
        let binding = C.EngineBinding(engineID: .python, engineVersion: "fixture",
            engineFingerprint: String(repeating: "d", count: 64), environmentID: "fixture",
            environmentFingerprint: String(repeating: "e", count: 64))
        let key = C.RequirementKey(kind: .engine, name: C.EngineID.python.rawValue, versionConstraint: nil)
        let requirement = C.SkillRequirement(id: "engine", key: key,
            evidence: .init(kind: .declared, producer: "ArgumentInputTest", producerVersion: nil,
                sourceID: "literal-arguments", sourceVersion: nil, sourceFingerprint: source,
                observedAt: nil, artifactReference: nil))
        let action = C.Action(id: "scripts/helper.py", kind: .script, skillID: "literal-arguments",
            sourceFingerprint: source, actionFingerprint: code, invocationFingerprint: invocation,
            relativePath: "scripts/helper.py", environmentID: "fixture", engineID: .python,
            requirements: [requirement], requirementsComplete: true)
        let fact = C.CapabilityFact(requirement: key, binding: binding, status: .available,
            resolvedVersion: "fixture", resolvedPath: nil,
            evidence: .init(kind: .observed, producer: "ArgumentInputTest", producerVersion: nil,
                sourceID: C.EngineID.python.rawValue, sourceVersion: nil,
                sourceFingerprint: binding.engineFingerprint, observedAt: now, artifactReference: nil))
        let facts = C.EngineFacts(engineID: .python, binding: binding, facts: [fact])
        let failure = C.ExecutionTest(actionID: action.id, sourceFingerprint: source,
            actionFingerprint: code, invocationFingerprint: invocation, binding: binding, outcome: .failed,
            evidence: .init(kind: .tested, producer: "ArgumentInputTest", producerVersion: nil,
                sourceID: action.id, sourceVersion: nil, sourceFingerprint: code, observedAt: now,
                artifactReference: "fixture-failure-receipt"))
        let freshness = C.Freshness(notBefore: now.addingTimeInterval(-1), now: now)
        let display = SkillRuntimePlanner.evaluate(action: action, engineFacts: facts,
            lastTest: failure, freshness: freshness)
        // SkillRuntimeService.plan(forExecution: true) uses this original path:
        // omit historical execution evidence while retaining observed requirements.
        let execution = SkillRuntimePlanner.evaluate(action: action, engineFacts: facts,
            lastTest: nil, freshness: freshness)
        #expect(display.readiness == .unknown && !display.isExecutable)
        #expect(display.lastTest == failure)
        #expect(display.issues.contains(where: { $0.code == .previousTestFailed }))
        #expect(execution.readiness == .likely && execution.isExecutable)
        #expect(display.action == execution.action && display.binding == execution.binding)
        let selected = selection(arguments: ["same input"])
        #expect(selected.matchesPublishedPlan(selected, isExecutable: execution.isExecutable))
        #expect(!selection(arguments: ["changed input"]).matchesPublishedPlan(selected,
            isExecutable: execution.isExecutable))
    }

    #if !HANLIN_SKILL_ARGUMENT_COMPONENT
    @Test("Runtime05 fingerprints the same arguments sent to the original executor")
    func canonicalInvocationFingerprint() throws {
        let document = try SkillDocumentParser.parse(Data("""
        ---
        name: literal-arguments
        description: Literal argument acceptance.
        ---
        Use the helper with the supplied argument values.
        """.utf8))
        let original = selection(arguments: ["", " two words ", "עברית", "e\u{301}", "$(printf unsafe)"])
        let object = try NativeToolJSON.dictionary(from: original.argumentsJSON())
        let decoded = try NativeToolJSON.strictStringArray(object, "arguments")
        func action(_ values: [String]) throws -> SkillRuntimeContract.Action {
            try SkillRuntimeRequirements.action(skillID: original.skillID, document: document,
                path: original.path, bytes: Data("print(1)".utf8), engine: .python,
                arguments: values, environmentID: "skill/" + original.skillID)
        }
        let planned = try action(original.arguments)
        let repeated = try action(decoded)
        #expect(planned == repeated)
        #expect(planned.invocationFingerprint == repeated.invocationFingerprint)
        #expect(planned.invocationFingerprint != (try action(Array(decoded.dropLast()))).invocationFingerprint)
        #expect((try action(["\u{E9}"])).invocationFingerprint != (try action(["e\u{301}"])).invocationFingerprint)
    }
    #endif

    private func selection(arguments: [String], path: String = "scripts/helper.py",
                           engine: String = "localPython", revision: UInt64 = 1) -> SkillInvocationSelection {
        SkillInvocationSelection(skillID: "literal-arguments", path: path, engine: engine,
            arguments: arguments, storeRevision: revision)
    }
}
