import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinWorkflowExpressionEditingTests {
    private typealias Editing = HanlinWorkflowExpressionEditing

    @Test func editedValueGraphUsesOriginalCodecAndResolver() throws {
        let source: HanlinWorkflowValue = .object([
            "name": .reference("/inputs/name"),
            "message": .template("Hello " + "$" + "{/inputs/name}"),
            "items": .array([.literal(.integer(Int64.max)), .reference("/inputs/a~1b")])
        ])
        try Editing.validate(source)
        let decoded = try JSONDecoder().decode(HanlinWorkflowValue.self, from: JSONEncoder().encode(source))
        #expect(decoded == source)
        let context: HanlinJSONValue = .object([
            "inputs": .object(["name": .string("שרה"), "a/b": .bool(true)])
        ])
        #expect(try decoded.resolve(in: context) == .object([
            "name": .string("שרה"), "message": .string("Hello שרה"),
            "items": .array([.integer(Int64.max), .bool(true)])
        ]))
    }

    @Test func editedConditionGraphUsesOriginalCodecAndEvaluator() throws {
        let condition: HanlinWorkflowCondition = .all([
            .exists("/inputs/name"),
            .equals(.reference("/inputs/amount"), .literal(.integer(7))),
            .any([.exists("/inputs/optional"), .not(.exists("/inputs/missing"))])
        ])
        try Editing.validate(condition)
        let restored = try JSONDecoder().decode(HanlinWorkflowCondition.self, from: JSONEncoder().encode(condition))
        #expect(restored == condition)
        #expect(try restored.evaluate(in: .object([
            "inputs": .object(["name": .string("שלום"), "amount": .integer(7)])
        ])))
        #expect(try !restored.evaluate(in: .object([
            "inputs": .object(["name": .string("שלום"), "amount": .integer(8)])
        ])))
        #expect(try HanlinWorkflowCondition.all([]).evaluate(in: .null))
        #expect(try !HanlinWorkflowCondition.any([]).evaluate(in: .null))
    }

    @Test(arguments: ["", "/", "/names/a~1b", "/~0", "/עברית/שם", "/0", "/a~01", "/ "])
    func validReferenceSyntaxIsPreserved(_ pointer: String) throws {
        let value = HanlinWorkflowValue.reference(pointer)
        try Editing.validate(value)
        let restored = try JSONDecoder().decode(HanlinWorkflowValue.self, from: JSONEncoder().encode(value))
        #expect(restored == value)
    }

    @Test(arguments: ["inputs/name", "~0", "/name~", "/name~2", "/~x/a"])
    func malformedReferenceCannotBeApplied(_ pointer: String) {
        let original = HanlinWorkflowValue.literal(.string("keep me"))
        #expect(throws: Editing.EditError.self) {
            try Editing.committing(.reference(pointer), expected: original, current: original)
        }
        #expect(original == .literal(.string("keep me")))
    }

    @Test func nestedInvalidDraftsRemainUnapplied() throws {
        let original = HanlinWorkflowValue.array([.literal(.string("original"))])
        let badTemplate = HanlinWorkflowValue.object([
            "nested": .array([.template("Hello " + "$" + "{/inputs/name")])
        ])
        #expect(throws: Editing.EditError.self) {
            try Editing.committing(badTemplate, expected: original, current: original)
        }
        let condition = HanlinWorkflowCondition.any([
            .not(.equals(.literal(.null), .reference("/invalid~3")))
        ])
        #expect(throws: Editing.EditError.self) { try Editing.validate(condition) }
        #expect(throws: (any Error).self) {
            try Editing.validate(HanlinWorkflowValue.literal(.number(.infinity)))
        }
        #expect(original == .array([.literal(.string("original"))]))
    }

    @Test func numericInputRetainsIntegerPrecisionAndRejectsOtherJSON() throws {
        #expect(try Editing.number(from: "9223372036854775807") == .integer(Int64.max))
        #expect(try Editing.number(from: "-9223372036854775808") == .integer(Int64.min))
        #expect(try Editing.number(from: "9007199254740993") == .integer(9_007_199_254_740_993))
        #expect(try Editing.number(from: "1.25") == .number(1.25))
        for raw in ["", "1e", "NaN", "Infinity", "01", "true", "\"7\"", "[]", "{}"] {
            #expect(throws: Editing.EditError.self) { try Editing.number(from: raw) }
        }
    }

    @Test func renamingMembersPreservesExpressionsAndRejectsCollisions() throws {
        let nested = HanlinWorkflowValue.array([.reference("/inputs/a~1b"), .literal(.string("עברית"))])
        let original: [String: HanlinWorkflowValue] = ["שם": nested, "existing": .literal(.bool(true))]
        let before = try JSONEncoder().encode(HanlinWorkflowValue.object(original))
        let renamed = try Editing.renamingMember("שם", to: "ש ם/חדש~", in: original)
        #expect(renamed["ש ם/חדש~"] == nested)
        #expect(renamed["שם"] == nil)
        #expect(renamed["existing"] == original["existing"])
        #expect(throws: Editing.EditError.self) {
            try Editing.renamingMember("שם", to: "existing", in: original)
        }
        #expect(try Editing.renamingMember("שם", to: "שם", in: original) == original)
        #expect(try Editing.addingMember(named: "", to: original)[""] == .literal(.string("")))
        #expect(throws: Editing.EditError.self) { try Editing.addingMember(named: "שם", to: original) }
        let after = try JSONEncoder().encode(HanlinWorkflowValue.object(original))
        #expect(try JSONDecoder().decode(HanlinWorkflowValue.self, from: before)
                == JSONDecoder().decode(HanlinWorkflowValue.self, from: after))
    }

    @Test func applyRejectsConcurrentValueAndConditionChanges() throws {
        let original = HanlinWorkflowValue.reference("/inputs/original")
        let candidate = HanlinWorkflowValue.template("result")
        let foreign = HanlinWorkflowValue.literal(.string("changed elsewhere"))
        #expect(try Editing.committing(candidate, expected: original, current: original) == candidate)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(candidate, expected: original, current: foreign)
        }
        let originalCondition = HanlinWorkflowCondition.exists("/inputs/original")
        let changedCondition = HanlinWorkflowCondition.not(originalCondition)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.all([]), expected: originalCondition, current: changedCondition)
        }
        #expect(foreign == .literal(.string("changed elsewhere")))
        #expect(changedCondition == .not(originalCondition))
    }

    @Test func retainedDraftUsesOpeningBaselineWithRefreshedApply() throws {
        let original = HanlinWorkflowValue.reference("/inputs/original")
        var edit = Editing.Draft(initial: original)
        edit.value = .template("my retained draft")
        var current = HanlinWorkflowValue.literal(.string("updated externally"))
        let refreshedApply: (HanlinWorkflowValue, HanlinWorkflowValue) throws -> Void = { candidate, baseline in
            current = try Editing.committing(candidate, expected: baseline, current: current)
        }
        #expect(throws: Editing.EditError.changedValue) {
            try refreshedApply(edit.value, edit.baseline)
        }
        #expect(edit.baseline == original)
        #expect(current == .literal(.string("updated externally")))

        let originalCondition = HanlinWorkflowCondition.exists("/inputs/original")
        var conditionEdit = Editing.Draft(initial: originalCondition)
        conditionEdit.value = .all([])
        var currentCondition = HanlinWorkflowCondition.not(originalCondition)
        let refreshedConditionApply: (HanlinWorkflowCondition, HanlinWorkflowCondition) throws -> Void = {
            candidate, baseline in
            currentCondition = try Editing.committing(candidate, expected: baseline, current: currentCondition)
        }
        #expect(throws: Editing.EditError.changedValue) {
            try refreshedConditionApply(conditionEdit.value, conditionEdit.baseline)
        }
        #expect(conditionEdit.baseline == originalCondition)
        #expect(currentCondition == .not(originalCondition))
    }

    @Test func referenceSuggestionsRetainActualContextOnly() {
        let suggestions = [
            HanlinWorkflowExpressionReference(title: "Input", pointer: "/inputs"),
            HanlinWorkflowExpressionReference(title: "Duplicate label", pointer: "/inputs"),
            HanlinWorkflowExpressionReference(title: "Previous result", pointer: "/steps/a~1b/output")
        ]
        #expect(HanlinWorkflowExpressionReference.unique(suggestions) == [suggestions[0], suggestions[2]])
        #expect(HanlinWorkflowExpressionReference.unique([]).isEmpty)
    }
}
