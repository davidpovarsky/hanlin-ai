import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinWorkflowUnicodeExpressionEditingTests {
    private typealias Editing = HanlinWorkflowExpressionEditing

    @Test(arguments: ["\u{0301}", "\u{200D}", "\u{093E}", "\u{FE0F}"])
    func legalScalarReferencesCommitAndResolve(suffix: String) throws {
        let name = suffix + "value"
        let original = HanlinWorkflowValue.literal(.string("original"))
        let candidate = HanlinWorkflowValue.object([
            "leading": .reference("/" + name),
            "nested": .reference("/parent/" + name),
            "tilde": .reference("/~0" + name),
            "slash": .reference("/~1" + name)
        ])
        let root: HanlinJSONValue = .object([
            name: .string("leading member"),
            "parent": .object([name: .string("nested member")]),
            "~" + name: .bool(true),
            "/" + name: .integer(7),
            "value": .string("must not replace the complete member")
        ])

        let committed = try Editing.committing(candidate, expected: original, current: original)
        let restored = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: JSONEncoder().encode(committed))

        #expect(committed == candidate)
        #expect(restored == candidate)
        #expect(try restored.resolve(in: root) == .object([
            "leading": .string("leading member"), "nested": .string("nested member"),
            "tilde": .bool(true), "slash": .integer(7)
        ]))
        #expect(original == .literal(.string("original")))
    }

    @Test(arguments: ["\u{0301}", "\u{200D}", "\u{093E}", "\u{FE0F}"])
    func malformedScalarEscapeCannotApplyTheRetainedDraft(suffix: String) throws {
        let pointer = "/bad~" + suffix + "0"
        let original = HanlinWorkflowValue.literal(.string("keep me"))
        var draft = Editing.Draft(initial: original)
        draft.value = .reference(pointer)
        var current = original
        let root: HanlinJSONValue = .object(["bad~" + suffix + "0": .string("literal member exists")])

        #expect(throws: Editing.EditError.invalidReference(pointer)) {
            current = try Editing.committing(draft.value, expected: draft.baseline, current: current)
        }
        #expect(current == original)
        #expect(draft.baseline == original)
        #expect(draft.value == .reference(pointer))
        #expect(throws: HanlinHostError.invalidArguments) {
            try draft.value.resolve(in: root)
        }
    }

    @Test(arguments: ["\u{0301}", "\u{200D}", "\u{093E}", "\u{FE0F}"])
    func scalarTemplateSuffixesCommitAndResolve(suffix: String) throws {
        let text = "start ${/value}" + suffix + " / ${/number}" + suffix + " end"
        let expected = "start note" + suffix + " / 7" + suffix + " end"
        let original = HanlinWorkflowValue.literal(.string("before"))
        let candidate = HanlinWorkflowValue.template(text)
        let committed = try Editing.committing(candidate, expected: original, current: original)
        let restored = try JSONDecoder().decode(HanlinWorkflowValue.self,
            from: JSONEncoder().encode(committed))

        #expect(restored == candidate)
        if case .template(let retainedText) = restored {
            #expect(Array(retainedText.utf8) == Array(text.utf8))
        } else {
            Issue.record("The editor must preserve the original template expression")
        }
        let resolved = try restored.resolve(in: .object(["value": .string("note"), "number": .integer(7)]))
        if case .string(let rendered) = resolved {
            #expect(Array(rendered.utf8) == Array(expected.utf8))
        } else {
            Issue.record("The original template resolver must return a string")
        }
    }

    @Test func importedNestedConditionUsesScalarValidation() throws {
        let imported = try JSONDecoder().decode(HanlinWorkflowCondition.self, from: Data(
            #"{"kind":"all","conditions":[{"kind":"exists","pointer":"/~0\u0301"},{"kind":"not","condition":{"kind":"exists","pointer":"/missing"}}]}"#.utf8))
        let candidate = HanlinWorkflowCondition.all([
            imported, .equals(.reference("/~1\u{0301}"), .literal(.integer(9)))
        ])
        let original = HanlinWorkflowCondition.all([])
        let committed = try Editing.committing(candidate, expected: original, current: original)
        let restored = try JSONDecoder().decode(HanlinWorkflowCondition.self,
            from: JSONEncoder().encode(committed))

        #expect(restored == candidate)
        #expect(try restored.evaluate(in: .object(["~\u{0301}": .string("present"), "/\u{0301}": .integer(9)])))
    }

    @Test func nestedTemplateReportsTheMalformedScalarPointer() {
        let pointer = "/bad~\u{0301}1"
        let candidate = HanlinWorkflowValue.object([
            "nested": .array([.template("value ${" + pointer + "}\u{0301}")])
        ])
        let original = HanlinWorkflowValue.literal(.null)

        #expect(throws: Editing.EditError.invalidReference(pointer)) {
            try Editing.committing(candidate, expected: original, current: original)
        }
        #expect(throws: Editing.EditError.invalidReference(pointer)) {
            try Editing.validate(HanlinWorkflowCondition.any([
                .not(.equals(.literal(.null), candidate))
            ]))
        }
    }

    @Test func refreshedValueAndConditionConflictsStillWinBeforeValidation() {
        let pointer = "/bad~\u{0301}0"
        let original = HanlinWorkflowValue.literal(.string("opening value"))
        let candidate = HanlinWorkflowValue.reference(pointer)
        var current = HanlinWorkflowValue.literal(.string("changed elsewhere"))

        #expect(throws: Editing.EditError.changedValue) {
            current = try Editing.committing(candidate, expected: original, current: current)
        }
        #expect(current == .literal(.string("changed elsewhere")))
        #expect(throws: Editing.EditError.invalidReference(pointer)) {
            try Editing.committing(candidate, expected: original, current: original)
        }

        let originalCondition = HanlinWorkflowCondition.all([])
        var currentCondition = HanlinWorkflowCondition.not(originalCondition)
        #expect(throws: Editing.EditError.changedValue) {
            currentCondition = try Editing.committing(.exists(pointer),
                expected: originalCondition, current: currentCondition)
        }
        #expect(currentCondition == .not(originalCondition))
    }

    @Test func validMissingScalarReferenceRemainsARuntimeConcern() throws {
        let pointer = "/\u{0301}missing"
        let original = HanlinWorkflowValue.literal(.null)
        let committed = try Editing.committing(.reference(pointer), expected: original, current: original)
        let originalCondition = HanlinWorkflowCondition.all([])
        let condition = try Editing.committing(.exists(pointer),
            expected: originalCondition, current: originalCondition)

        #expect(committed == .reference(pointer))
        #expect(throws: HanlinHostError.invalidArguments) {
            try committed.resolve(in: .object([:]))
        }
        #expect(try !condition.evaluate(in: .object([:])))
    }

    @Test func onlyAScalarASCIIClosingBraceTerminatesAPlaceholder() {
        for text in ["${/\u{0301}member\u{FF5D}", "${/~0\u{0301}"] {
            #expect(throws: Editing.EditError.invalidTemplate) {
                try Editing.validate(HanlinWorkflowValue.template(text))
            }
        }
        let nonroot = "\u{0301}/member"
        #expect(throws: Editing.EditError.invalidReference(nonroot)) {
            try Editing.validate(HanlinWorkflowValue.reference(nonroot))
        }
    }
}
