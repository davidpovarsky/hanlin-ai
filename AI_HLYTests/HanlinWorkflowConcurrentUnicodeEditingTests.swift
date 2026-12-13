import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

struct HanlinWorkflowConcurrentUnicodeEditingTests {
    private typealias Editing = HanlinWorkflowExpressionEditing

    @Test(arguments: [false, true])
    func referenceAndTemplateSpellingChangesRejectStaleApply(template: Bool) throws {
        let before = "/inputs/\u{00E9}"
        let changed = "/inputs/e\u{0301}"
        let expected: HanlinWorkflowValue = template ? .template("${\(before)}") : .reference(before)
        let current: HanlinWorkflowValue = template ? .template("${\(changed)}") : .reference(changed)
        let context: HanlinJSONValue = .object([
            "inputs": .object(["\u{00E9}": .string("opening"), "e\u{0301}": .string("current")])
        ])
        #expect(expected == current)
        #expect(try expected.resolve(in: context) == .string("opening"))
        #expect(try current.resolve(in: context) == .string("current"))
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.literal(.null), expected: expected, current: current)
        }
    }

    @Test(arguments: [0, 1, 2])
    func nestedValueAndLiteralTextChangesRejectStaleApply(shape: Int) throws {
        func value(_ text: String) -> HanlinWorkflowValue {
            switch shape {
            case 0: .object(["entry": .literal(.string(text))])
            case 1: .array([.literal(.string(text))])
            default: .literal(.object(["entry": .array([.string(text)])]))
            }
        }
        let expected = value("\u{00E9}")
        let current = value("e\u{0301}")
        #expect(expected == current)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.literal(.null), expected: expected, current: current)
        }
    }

    @Test(arguments: [0, 1, 2, 3, 4, 5])
    func everyConditionShapePreservesChangedText(shape: Int) throws {
        func condition(_ pointer: String) -> HanlinWorkflowCondition {
            switch shape {
            case 0: .exists(pointer)
            case 1: .equals(.reference(pointer), .literal(.null))
            case 2: .equals(.literal(.null), .template("${\(pointer)}"))
            case 3: .all([.exists(""), .exists(pointer)])
            case 4: .any([.exists(pointer), .exists("")])
            default: .not(.exists(pointer))
            }
        }
        let expected = condition("/inputs/\u{00E9}")
        let current = condition("/inputs/e\u{0301}")
        #expect(expected == current)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.all([]), expected: expected, current: current)
        }
    }

    @Test func expressionMemberKeySpellingIsPartOfTheOpeningValue() throws {
        let expected = HanlinWorkflowValue.object(["\u{00E9}": .literal(.integer(1))])
        let current = HanlinWorkflowValue.object(["e\u{0301}": .literal(.integer(1))])
        #expect(expected == current)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.literal(.null), expected: expected, current: current)
        }
    }

    @Test func originalObjectOrderingAndExactKeyLookupRemainCompatible() throws {
        let first = try HanlinObject<HanlinJSONValue>(uniqueMembers: [
            (key: "\u{00E9}", value: .integer(1)),
            (key: "e\u{0301}", value: .integer(2))
        ])
        let reordered = try HanlinObject<HanlinJSONValue>(uniqueMembers: [
            (key: "e\u{0301}", value: .integer(2)),
            (key: "\u{00E9}", value: .integer(1))
        ])
        var expectedMembers: [String: HanlinWorkflowValue] = [:]
        expectedMembers["z"] = .literal(.object(first))
        expectedMembers["a"] = .array([.literal(.bool(true)), .literal(.null)])
        var currentMembers: [String: HanlinWorkflowValue] = [:]
        currentMembers["a"] = .array([.literal(.bool(true)), .literal(.null)])
        currentMembers["z"] = .literal(.object(reordered))
        let expected = HanlinWorkflowValue.object(expectedMembers)
        let current = HanlinWorkflowValue.object(currentMembers)
        #expect(first.count == 2)
        #expect(reordered["\u{00E9}"] == .integer(1))
        #expect(reordered["e\u{0301}"] == .integer(2))
        #expect(expected == current)
        let candidate = HanlinWorkflowValue.reference("/inputs/current")
        #expect(try Editing.committing(candidate, expected: expected, current: current) == candidate)
        let expectedCondition = HanlinWorkflowCondition.equals(expected, .literal(.null))
        let currentCondition = HanlinWorkflowCondition.equals(current, .literal(.null))
        let candidateCondition = HanlinWorkflowCondition.not(.exists("/inputs/current"))
        #expect(try Editing.committing(candidateCondition, expected: expectedCondition,
                                      current: currentCondition) == candidateCondition)
    }

    @Test(arguments: [0, 1, 2])
    func originalLiteralNumberEqualityStillAllowsAValidReplacement(kind: Int) throws {
        let expected: HanlinJSONValue
        let current: HanlinJSONValue
        switch kind {
        case 0:
            expected = .number(-0.0); current = .number(0.0)
        case 1:
            expected = .number(.infinity); current = .number(.infinity)
        default:
            expected = .integer(Int64.max); current = .integer(Int64.max)
        }
        #expect(expected == current)
        let candidate = HanlinWorkflowValue.literal(.integer(9_007_199_254_740_993))
        #expect(try Editing.committing(candidate, expected: .literal(expected),
                                      current: .literal(current)) == candidate)
        let expectedCondition = HanlinWorkflowCondition.equals(.literal(expected), .literal(.null))
        let currentCondition = HanlinWorkflowCondition.equals(.literal(current), .literal(.null))
        let candidateCondition = HanlinWorkflowCondition.exists("")
        #expect(try Editing.committing(candidateCondition, expected: expectedCondition,
                                      current: currentCondition) == candidateCondition)
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func changedNonTextValuesStillRejectBeforeCandidateValidation(kind: Int) throws {
        let expected: HanlinWorkflowValue
        let current: HanlinWorkflowValue
        switch kind {
        case 0: expected = .literal(.integer(1)); current = .literal(.number(1))
        case 1: expected = .literal(.bool(false)); current = .literal(.bool(true))
        case 2: expected = .literal(.null); current = .literal(.integer(0))
        case 3: expected = .literal(.number(.nan)); current = .literal(.number(.nan))
        default: expected = .array([.literal(.null)]); current = .array([])
        }
        #expect(expected != current)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.reference("invalid"), expected: expected, current: current)
        }
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.exists("invalid"),
                                   expected: .equals(expected, .literal(.null)),
                                   current: .equals(current, .literal(.null)))
        }
    }

    @Test func unchangedOpeningValueStillUsesOriginalCandidateValidation() throws {
        let baseline = HanlinWorkflowValue.reference("/inputs/e\u{0301}")
        #expect(throws: Editing.EditError.invalidReference("invalid")) {
            try Editing.committing(.reference("invalid"), expected: baseline, current: baseline)
        }
        #expect(throws: HanlinContractError.self) {
            try Editing.committing(.literal(.number(.infinity)), expected: baseline, current: baseline)
        }
        let condition = HanlinWorkflowCondition.not(.exists("/inputs/e\u{0301}"))
        #expect(throws: Editing.EditError.invalidReference("invalid")) {
            try Editing.committing(.exists("invalid"), expected: condition, current: condition)
        }
    }
}
