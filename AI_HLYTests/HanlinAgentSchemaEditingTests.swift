import Foundation
import Testing
import HanlinPlatformContracts
@testable import AI_Hanlin

@Suite("Agent schema editing")
struct HanlinAgentSchemaEditingTests {
    private typealias Editing = HanlinAgentSchemaEditing
    private typealias JSONEditing = HanlinWorkflowInterfaceEditing

    private func snapshot(_ schema: HanlinJSONValue?, context: [String] = ["profile", "action", "input"]) -> Editing.Snapshot {
        .init(context: context, schema: schema)
    }

    @Test func nativePropertyRenameKeepsReferencesAndUnknownConstraints() throws {
        let original: HanlinJSONValue = .object([
            "$defs": .object(["result": .object(["type": .string("integer")])]),
            "type": .string("object"), "additionalProperties": .bool(false),
            "x-owner": .object(["maximum": .integer(Int64.max), "label": .string("תוצאה")]),
            "required": .array([.string("old"), .string("outside-properties")]),
            "properties": .object([
                "old": .object(["$ref": .string("#/$defs/result"), "default": .integer(Int64.min),
                                "description": .string("e\u{0301}"), "x-extra": .array([.null, .bool(false)])]),
                "untouched": .bool(false)
            ])
        ])
        let baseline = try #require(Editing.property(named: "old", in: original))
        var candidate = baseline
        candidate.name = "result"
        let changed = try Editing.applying(candidate, replacing: baseline, in: original)
        guard case .object(var expected) = original, case .object(var members)? = expected["properties"] else {
            Issue.record("Fixture shape"); return
        }
        members["old"] = nil
        members["result"] = baseline.schema
        expected["properties"] = .object(members)
        expected["required"] = .array([.string("result"), .string("outside-properties")])
        #expect(try JSONEditing.equal(changed, .object(expected)))
        #expect(try JSONEditing.equal(Editing.property(named: "result", in: changed)?.schema, baseline.schema))
        #expect(Editing.property(named: "old", in: original) != nil)
    }

    @Test func unchangedPropertyDoesNotIntroduceMissingKeywords() throws {
        let original: HanlinJSONValue = .object(["properties": .object(["name": .object([:])]),
                                                "$comment": .string("preserve")])
        let baseline = try #require(Editing.property(named: "name", in: original))
        let changed = try Editing.applying(baseline, replacing: baseline, in: original)
        #expect(try JSONEditing.equal(changed, original))
        guard case .object(let object) = changed else { Issue.record("Expected object"); return }
        #expect(object["required"] == nil)
        #expect(object["type"] == nil)
        let empty: HanlinJSONValue = .object(["$comment": .string("empty")])
        let result = try Editing.committing(snapshot(empty), expected: snapshot(empty),
            current: snapshot(empty), requiredObject: true, validate: { _ in })
        #expect(try JSONEditing.equal(result.schema, empty))
    }

    @Test func exactUnicodePropertiesAndRequiredNamesRemainDistinct() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let original: HanlinJSONValue = .object([
            "properties": .object(try .init(uniqueMembers: [
                (composed, .object(["default": .integer(Int64.max)])),
                (decomposed, .object(["default": .integer(Int64.min)]))
            ])),
            "required": .array([.string(composed), .string(decomposed), .string("external")])
        ])
        let baseline = try #require(Editing.property(named: composed, in: original))
        var candidate = baseline
        candidate.name = "renamed"
        candidate.required = false
        let changed = try Editing.applying(candidate, replacing: baseline, in: original)
        #expect(JSONEditing.properties(in: changed)?.count == 2)
        #expect(try JSONEditing.equal(JSONEditing.requiredNames(in: changed), [decomposed, "external"]))
        #expect(try JSONEditing.equal(Editing.property(named: decomposed, in: changed)?.schema,
                                     Editing.property(named: decomposed, in: original)?.schema))
        candidate.name = decomposed
        #expect(throws: Editing.EditError.duplicateName) {
            try Editing.applying(candidate, replacing: baseline, in: original)
        }
    }

    @Test func unknownRequiredAllowsSchemaEditButBlocksRenamingAndRemoval() throws {
        let original: HanlinJSONValue = .object([
            "required": .object(["future": .bool(true)]),
            "properties": .object(["name": .object(["type": .string("string"), "x-owner": .integer(9)])])
        ])
        let baseline = try #require(Editing.property(named: "name", in: original))
        #expect(baseline.required == nil)
        var candidate = baseline
        candidate.schema = try JSONEditing.settingType(.integer, in: candidate.schema)
        let changed = try Editing.applying(candidate, replacing: baseline, in: original)
        guard case .object(let object) = changed else { Issue.record("Expected object"); return }
        #expect(object["required"] == .object(["future": .bool(true)]))
        candidate.name = "other"
        #expect(throws: Editing.EditError.unsupportedRequired) {
            try Editing.applying(candidate, replacing: baseline, in: original)
        }
        #expect(throws: Editing.EditError.unsupportedRequired) { try Editing.removingProperty("name", from: original) }
        candidate = baseline
        candidate.required = false
        #expect(throws: Editing.EditError.unsupportedRequired) {
            try Editing.applying(candidate, replacing: baseline, in: original)
        }
    }

    @Test(arguments: [
        HanlinJSONValue.bool(false),
        .object(["type": .array([.string("object"), .string("null")]), "x": .integer(Int64.max)]),
        .object(["type": .string("array"), "items": .object(["type": .string("string")])]),
        .object(["properties": .array([.integer(9)])])
    ])
    func unsupportedPropertyShapesAreNotCoerced(schema: HanlinJSONValue) throws {
        let originalBytes = try JSONEditing.bytes(schema)
        #expect(throws: Editing.EditError.unsupportedProperties) {
            try Editing.applying(.init(name: "new", schema: .object([:]), required: false), replacing: nil, in: schema)
        }
        #expect(try JSONEditing.bytes(schema) == originalBytes)
    }

    @Test func removePropertyTouchesOnlyItsExactRequiredEntry() throws {
        let original: HanlinJSONValue = .object([
            "type": .string("object"), "default": .object(["removed": .integer(1)]),
            "properties": .object(["removed": .bool(true), "kept": .bool(false)]),
            "required": .array([.string("removed"), .string("kept"), .string("external")]),
            "x-owner": .string("keep")
        ])
        let changed = try Editing.removingProperty("removed", from: original)
        #expect(try JSONEditing.equal(changed, .object([
            "type": .string("object"), "default": .object(["removed": .integer(1)]),
            "properties": .object(["kept": .bool(false)]),
            "required": .array([.string("kept"), .string("external")]), "x-owner": .string("keep")
        ])))
        // Schema default data is not a runtime argument map and is never rewritten.
    }

    @Test func keywordEditsRetainNestedSchemasAndExactOriginalValues() throws {
        let original: HanlinJSONValue = .object([
            "$defs": .object(["element": .object(["type": .string("integer")])]),
            "type": .string("array"), "items": .object(["$ref": .string("#/$defs/element")]),
            "x-unknown": .array([.integer(Int64.min), .integer(Int64.max), .number(1.25)])
        ])
        let values: HanlinJSONValue = .array([.null, .bool(false), .integer(Int64.max), .string("e\u{0301}")])
        let changed = try Editing.settingKeyword(.examples, to: values, expected: nil, in: original)
        let second = try Editing.settingKeyword(.defaultValue, to: .null, expected: nil, in: changed)
        #expect(Editing.keyword(.defaultValue, in: second) == .null)
        #expect(try JSONEditing.equal(Editing.keyword(.items, in: second), Editing.keyword(.items, in: original)))
        let restored = try Editing.settingKeyword(.examples, to: nil, expected: values,
            in: Editing.settingKeyword(.defaultValue, to: nil, expected: .null, in: second))
        #expect(try JSONEditing.equal(restored, original))
        #expect(try JSONEditing.equal(try JSONEditing.json(from: JSONEditing.jsonText(second)), second))
    }

    @Test func absentKeywordAndNullCannotPassEachOthersBaseline() throws {
        let absent: HanlinJSONValue = .object(["type": .string("string")])
        let included = try Editing.settingKeyword(.defaultValue, to: .null, expected: nil, in: absent)
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.settingKeyword(.defaultValue, to: .string("edit"), expected: nil, in: included)
        }
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.settingKeyword(.defaultValue, to: .string("edit"), expected: .null, in: absent)
        }
        #expect(try JSONEditing.equal(included, .object(["type": .string("string"), "default": .null])))
    }

    @Test func stablePropertyDraftCannotOverwriteNewerSource() throws {
        let source: HanlinJSONValue = .object(["properties": .object(["name": .object(["title": .string("old")])])])
        let property = try #require(Editing.property(named: "name", in: source))
        var opened = HanlinWorkflowExpressionEditing.Draft(initial: property)
        opened.value.name = "edited"
        let current: HanlinJSONValue = .object(["properties": .object(["name": .object(["title": .string("new")])])])
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.applying(opened.value, replacing: opened.baseline, in: current)
        }
        #expect(try JSONEditing.equal(Editing.property(named: "name", in: source), property))
        #expect(Editing.property(named: "edited", in: current) == nil)
    }

    @Test(arguments: [["other-profile", "action", "input"], ["profile", "other-action", "input"],
                      ["profile", "action", "output"]])
    func changedOwnerOrFieldRejectsApplyBeforeValidation(context: [String]) throws {
        let baseline = snapshot(.object([:]))
        let current = snapshot(.object([:]), context: context)
        var calls = 0
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(snapshot(.object(["type": .string("string")])),
                expected: baseline, current: current, requiredObject: true, validate: { _ in calls += 1 })
        }
        #expect(calls == 0)
    }

    @Test func utf8OnlyContextAndContentChangesRejectStaleApply() throws {
        let first = snapshot(.object(["title": .string("\u{00E9}")]), context: ["profile", "\u{00E9}", "output"])
        let changedContent = snapshot(.object(["title": .string("e\u{0301}")]), context: first.context)
        let changedContext = snapshot(first.schema, context: ["profile", "e\u{0301}", "output"])
        for current in [changedContent, changedContext] {
            #expect(throws: Editing.EditError.changedValue) {
                try Editing.committing(first, expected: first, current: current, requiredObject: false, validate: { _ in })
            }
        }
    }

    @Test func optionalAbsenceAndBooleanSchemasKeepTheirMeaning() throws {
        let absent = snapshot(nil)
        var validated: [HanlinJSONValue] = []
        let unchanged = try Editing.committing(absent, expected: absent, current: absent,
            requiredObject: false, validate: { validated.append($0) })
        #expect(unchanged.schema == nil)
        #expect(validated.isEmpty)
        let included = snapshot(.bool(false))
        let changed = try Editing.committing(included, expected: absent, current: absent,
            requiredObject: false, validate: { validated.append($0) })
        #expect(changed.schema == .bool(false))
        #expect(validated == [.bool(false)])
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(included, expected: absent, current: included, requiredObject: false, validate: { _ in })
        }
        #expect(throws: Editing.EditError.requiredSchema) {
            try Editing.committing(absent, expected: absent, current: absent, requiredObject: true, validate: { _ in })
        }
        #expect(throws: Editing.EditError.objectRequired) {
            try Editing.committing(included, expected: absent, current: absent, requiredObject: true, validate: { _ in })
        }
    }

    @Test(arguments: [HanlinJSONValue.null, .integer(3), .string("schema"), .array([])])
    func unsupportedRootIsKeptInDraftAndCannotApply(schema: HanlinJSONValue) throws {
        let original = snapshot(.object([:]))
        let candidate = snapshot(schema)
        var calls = 0
        #expect(throws: Editing.EditError.schemaRootRequired) {
            try Editing.committing(candidate, expected: original, current: original,
                requiredObject: false, validate: { _ in calls += 1 })
        }
        #expect(calls == 0)
        #expect(try JSONEditing.equal(candidate.schema, schema))
    }

    @Test func onlyWholeRootReachesSuppliedOriginalValidationBoundary() throws {
        let root: HanlinJSONValue = .object([
            "$defs": .object(["result": .object(["type": .string("integer")])]),
            "properties": .object(["result": .object(["$ref": .string("#/$defs/result")])])
        ])
        let baseline = snapshot(root)
        var captured: [HanlinJSONValue] = []
        _ = try Editing.committing(baseline, expected: baseline, current: baseline,
            requiredObject: true, validate: { captured.append($0) })
        #expect(captured.count == 1)
        #expect(try JSONEditing.equal(captured.first, root))
        // This checks the callback boundary, not the host compiler's semantics.
    }

    @Test func validatorFailureDoesNotProduceReplacement() throws {
        enum Rejected: Error { case fixture }
        let original = snapshot(.object(["type": .string("string")]))
        var draft = HanlinWorkflowExpressionEditing.Draft(initial: original)
        draft.value.schema = .object(["$ref": .string("missing")])
        var current = original
        var calls = 0
        #expect(throws: Rejected.self) {
            let approved = try Editing.committing(draft.value, expected: draft.baseline, current: current,
                requiredObject: false, validate: { _ in calls += 1; throw Rejected.fixture })
            current = approved
        }
        #expect(calls == 1)
        #expect(try JSONEditing.equal(current, original))
        #expect(draft.value.schema == .object(["$ref": .string("missing")]))
    }
    @Test func addingAnAlreadyRequiredNameKeepsItsExistingConstraint() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let original: HanlinJSONValue = .object([
            "type": .string("object"), "required": .array([.string(composed), .string("external")])
        ])
        let candidate = Editing.newProperty(named: composed, in: original)
        #expect(candidate.required == true)
        let changed = try Editing.applying(candidate, replacing: nil, in: original)
        #expect(try JSONEditing.equal(JSONEditing.requiredNames(in: changed), [composed, "external"]))
        #expect(Editing.newProperty(named: decomposed, in: original).required == false)
        #expect(Editing.newProperty(named: "name", in: .object(["required": .bool(true)])).required == nil)
    }

}
