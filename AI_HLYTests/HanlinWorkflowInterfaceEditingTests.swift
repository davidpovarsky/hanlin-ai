import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@Suite("Workflow interface editing")
struct HanlinWorkflowInterfaceEditingTests {
    private typealias Editing = HanlinWorkflowInterfaceEditing

    private func snapshot(schema: HanlinJSONValue = .object(["type": .string("object")]),
                          defaults: [String: HanlinJSONValue] = [:]) -> Editing.Snapshot {
        .init(HanlinAgentWorkflowDefinition(id: UUID(uuidString: "F26E9B17-4685-46C1-90DE-4BFAB02BE5BD")!,
            title: "Original workflow", inputSchema: schema, defaultInputs: defaults,
            steps: [.init(id: "result", kind: .assign, variable: "result", value: .literal(.integer(1)))],
            outputs: ["result": .reference("/steps/result/output")]))
    }

    @Test func nativePropertyEditsPreserveEveryUnknownKeyword() throws {
        let schema: HanlinJSONValue = .object([
            "type": .string("object"),
            "$defs": .object(["other": .object(["enum": .array([.string("a"), .string("b")])])]),
            "additionalProperties": .bool(false),
            "x-owner": .object(["large": .integer(Int64.max), "name": .string("שדה")]),
            "required": .array([.string("legacy"), .string("name")]),
            "properties": .object([
                "name": .object(["type": .string("string"), "pattern": .string("^a"),
                                 "x-custom": .array([.null, .integer(Int64.min)])]),
                "untouched": .bool(false)
            ])
        ])
        let original = snapshot(schema: schema, defaults: ["name": .string("before"), "orphan": .bool(true)])
        let baseline = try #require(Editing.property(named: "name", in: original))
        var candidate = baseline
        candidate.name = "renamed"
        candidate.schema = try Editing.settingType(.integer, in: candidate.schema)
        candidate.defaultInput = .integer(Int64.max)
        let result = try Editing.applying(candidate, replacing: baseline, in: original)
        guard case .object(var expectedRoot) = schema,
              case .object(var expectedProperties)? = expectedRoot["properties"],
              case .object(var expectedProperty)? = expectedProperties["name"] else { Issue.record("Fixture shape"); return }
        expectedProperty["type"] = .string("integer")
        expectedProperties["name"] = nil
        expectedProperties["renamed"] = .object(expectedProperty)
        expectedRoot["properties"] = .object(expectedProperties)
        expectedRoot["required"] = .array([.string("legacy"), .string("renamed")])
        #expect(try Editing.equal(result.inputSchema, .object(expectedRoot)))
        #expect(try Editing.equal(result.defaultInputs, ["renamed": .integer(Int64.max), "orphan": .bool(true)]))
        #expect(try Editing.equal(result.outputs, original.outputs))
        #expect(try Editing.equal(original.inputSchema, schema))
    }

    @Test(arguments: [
        HanlinJSONValue.bool(false),
        .object(["type": .array([.string("object"), .string("null")]), "x": .integer(Int64.max)]),
        .object(["type": .string("array"), "items": .bool(true)]),
        .object(["properties": .array([.string("unsupported")])])
    ])
    func unsupportedRootShapesAreKeptExactly(schema: HanlinJSONValue) throws {
        let original = snapshot(schema: schema)
        #expect(Editing.properties(in: schema) == nil)
        let kept = try Editing.committing(original, expected: original, current: original)
        #expect(try Editing.equal(kept.inputSchema, schema))
        #expect(throws: Editing.EditError.unsupportedSchema) {
            try Editing.applying(.init(name: "new", schema: .object([:]), required: false, defaultInput: nil),
                                 replacing: nil, in: original)
        }
    }

    @Test func noOpDoesNotIntroducePropertiesRequiredOrDefaults() throws {
        let empty = snapshot(schema: .object(["x-owner": .string("keep")]))
        let same = try Editing.committing(empty, expected: empty, current: empty)
        #expect(try Editing.equal(same, empty))
        var source = empty
        source.inputSchema = .object(["properties": .object(["name": .object(["type": .string("string")])]),
                                      "x-owner": .string("keep")])
        let property = try #require(Editing.property(named: "name", in: source))
        let unchanged = try Editing.applying(property, replacing: property, in: source)
        #expect(try Editing.equal(unchanged, source))
        guard case .object(let object) = unchanged.inputSchema else { Issue.record("Expected object"); return }
        #expect(object["required"] == nil)
        #expect(unchanged.defaultInputs.isEmpty)
    }

    @Test func absentAndExplicitNullDefaultsRemainDistinct() throws {
        let initial = snapshot()
        var property = Editing.Property(name: "input", schema: .object(["type": .string("string")]),
                                        required: false, defaultInput: nil)
        let absent = try Editing.applying(property, replacing: nil, in: initial)
        let baseline = try #require(Editing.property(named: "input", in: absent))
        #expect(baseline.defaultInput == nil)
        property.defaultInput = .null
        property.schema = try Editing.settingSchemaDefault(.null, in: property.schema)
        let included = try Editing.applying(property, replacing: baseline, in: absent)
        #expect(included.defaultInputs["input"] == .null)
        guard case .object(let object) = property.schema else { Issue.record("Expected schema"); return }
        #expect(object["default"] == .null)
        var removed = property
        removed.defaultInput = nil
        removed.schema = try Editing.settingSchemaDefault(nil, in: removed.schema)
        let result = try Editing.applying(removed, replacing: property, in: included)
        #expect(result.defaultInputs["input"] == nil)
        #expect(try Editing.equal(result.inputSchema, absent.inputSchema))
    }

    @Test func requiredNamesKeepUnknownMembersAndExactUnicode() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let source = snapshot(schema: .object([
            "properties": .object(try .init(uniqueMembers: [
                (composed, .object([:])), (decomposed, .object([:]))
            ])),
            "required": .array([.string("outside-properties"), .string(composed), .string(decomposed)])
        ]))
        let baseline = try #require(Editing.property(named: composed, in: source))
        var candidate = baseline
        candidate.required = false
        let result = try Editing.applying(candidate, replacing: baseline, in: source)
        let names = try #require(Editing.requiredNames(in: result.inputSchema))
        #expect(try Editing.equal(names, ["outside-properties", decomposed]))
        #expect(Editing.properties(in: result.inputSchema)?.count == 2)
    }

    @Test func unsupportedRequiredIsPreservedAndDestructiveChangesFailClosed() throws {
        let source = snapshot(schema: .object([
            "properties": .object(["input": .object(["type": .string("string")])]),
            "required": .object(["future": .bool(true)])
        ]))
        let baseline = try #require(Editing.property(named: "input", in: source))
        #expect(baseline.required == nil)
        var candidate = baseline
        candidate.schema = try Editing.settingType(.number, in: candidate.schema)
        let changed = try Editing.applying(candidate, replacing: baseline, in: source)
        guard case .object(let root) = changed.inputSchema else { Issue.record("Expected object"); return }
        #expect(root["required"] == .object(["future": .bool(true)]))
        candidate = baseline
        candidate.name = "renamed"
        #expect(throws: Editing.EditError.unsupportedRequired) {
            try Editing.applying(candidate, replacing: baseline, in: source)
        }
        #expect(throws: Editing.EditError.unsupportedRequired) { try Editing.removingProperty("input", from: source) }
    }

    @Test func propertyRemovalTouchesOnlyItsOwnRequiredAndDefault() throws {
        let source = snapshot(schema: .object([
            "properties": .object(["first": .object([:]), "second": .bool(false)]),
            "required": .array([.string("first"), .string("second"), .string("external")]),
            "x-owner": .string("keep")
        ]), defaults: ["first": .null, "second": .integer(2), "external": .string("retain")])
        let removed = try Editing.removingProperty("first", from: source)
        #expect(try Editing.equal(removed.inputSchema, .object([
            "properties": .object(["second": .bool(false)]),
            "required": .array([.string("second"), .string("external")]), "x-owner": .string("keep")
        ])))
        #expect(try Editing.equal(removed.defaultInputs, ["second": .integer(2), "external": .string("retain")]))
    }

    @Test func defaultDictionaryCollisionDoesNotMoveOrOverwriteAValue() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let source = snapshot(schema: .object(["properties": .object([
            "source": .object([:]), composed: .object([:])
        ])]), defaults: ["source": .integer(1), composed: .integer(2)])
        let baseline = try #require(Editing.property(named: "source", in: source))
        var candidate = baseline
        candidate.name = decomposed
        #expect(throws: Editing.EditError.duplicateName) { try Editing.applying(candidate, replacing: baseline, in: source) }
        #expect(source.defaultInputs["source"] == .integer(1))
        #expect(source.defaultInputs[composed] == .integer(2))
        let orphan = snapshot(defaults: ["orphan": .string("existing")])
        #expect(throws: Editing.EditError.duplicateName) {
            try Editing.applying(.init(name: "orphan", schema: .object([:]), required: false, defaultInput: nil),
                                 replacing: nil, in: orphan)
        }
    }

    @Test func jsonObjectsKeepDistinctUTF8KeysAndLargeIntegers() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let value = try Editing.json(from: "{\"\\u00e9\":9223372036854775807,\"e\\u0301\":-9223372036854775808,\"list\":[null,true,1.25]}")
        guard case .object(let members) = value else { Issue.record("Expected object"); return }
        #expect(members.count == 3)
        #expect(members[composed] == .integer(Int64.max))
        #expect(members[decomposed] == .integer(Int64.min))
        let renamed = try Editing.renamingJSONMember(composed, to: "changed", in: members)
        #expect(renamed[decomposed] == .integer(Int64.min))
        #expect(renamed[composed] == nil)
        #expect(throws: Editing.EditError.duplicateName) {
            try Editing.renamingJSONMember(composed, to: decomposed, in: members)
        }
        #expect(try Editing.equal(try Editing.json(from: Editing.jsonText(value)), value))
    }

    @Test(arguments: ["{", "[1,]", "{\"same\":1,\"same\":2}", "NaN", "9223372036854775808"])
    func invalidJSONNeverProducesAReplacement(source: String) throws {
        #expect(throws: Editing.EditError.invalidJSON) { try Editing.json(from: source) }
    }

    @Test func unicodeOnlyParentChangesRejectStaleApply() throws {
        let baseline = snapshot(defaults: ["name": .string("\u{00E9}")])
        var current = baseline
        current.defaultInputs["name"] = .string("e\u{0301}")
        var edited = baseline
        edited.outputs["new"] = .literal(.bool(true))
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(edited, expected: baseline, current: current)
        }
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(.integer(9), expected: .string("\u{00E9}"), current: .string("e\u{0301}"))
        }
        var changedIdentity = HanlinAgentWorkflowDefinition(title: "Different")
        changedIdentity.inputSchema = baseline.inputSchema
        changedIdentity.defaultInputs = baseline.defaultInputs
        changedIdentity.outputs = baseline.outputs
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.committing(edited, expected: baseline, current: .init(changedIdentity))
        }
    }

    @Test func nestedPropertyBaselineCannotBeReplacedByAReinitializedView() throws {
        let source = snapshot(schema: .object(["properties": .object(["name": .object(["title": .string("old")])])]))
        let baseline = try #require(Editing.property(named: "name", in: source))
        var opening = HanlinWorkflowExpressionEditing.Draft(initial: baseline)
        opening.value.name = "edited"
        var current = source
        current.inputSchema = .object(["properties": .object(["name": .object(["title": .string("new")])])])
        #expect(throws: Editing.EditError.changedValue) {
            try Editing.applying(opening.value, replacing: opening.baseline, in: current)
        }
        #expect(Editing.property(named: "name", in: current)?.schema == .object(["title": .string("new")]))
    }

    @Test func outputEditingUsesOriginalValuesAndOnlyRealReferenceRoots() throws {
        let steps: [HanlinWorkflowStep] = [
            .init(id: "a/b~c", kind: .branch, steps: [.init(id: "nested", kind: .assign, variable: "x")]),
            .init(id: "later", kind: .assign, variable: "x")
        ]
        let references = Editing.outputReferences(steps: steps).map(\.pointer)
        #expect(references == ["/inputs", "/variables", "/steps/a~1b~0c/output", "/steps/later/output"])
        var source = snapshot()
        source.outputs = try Editing.adding(.object(["answer": .array([.literal(.integer(Int64.max)), .reference("/inputs/name")])]),
                                           named: "native", to: source.outputs)
        source.outputs = try Editing.renaming("native", to: "renamed", in: source.outputs)
        let decoded = try JSONDecoder().decode(Editing.Snapshot.self, from: Editing.bytes(source))
        #expect(try Editing.equal(decoded.outputs, source.outputs))
        #expect(throws: Editing.EditError.duplicateName) {
            try Editing.renaming("renamed", to: "result", in: source.outputs)
        }
    }

    @Test func dictionaryRenameKeepsRequestedUnicodeSpelling() throws {
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        let original: [String: HanlinJSONValue] = [composed: .integer(Int64.max)]
        let result = try Editing.renaming(composed, to: decomposed, in: original)
        #expect(result.count == 1)
        #expect(result.keys.first?.utf8.elementsEqual(decomposed.utf8) == true)
        #expect(Editing.exactValue(composed, in: result) == nil)
        #expect(Editing.exactValue(decomposed, in: result) == .integer(Int64.max))
    }
    @Test(arguments: ["required", "\u{00E9}"])
    func addingPreviouslyRequiredInputPreservesRootConstraint(name: String) throws {
        let original = snapshot(schema: .object([
            "type": .string("object"),
            "required": .array([.string(name), .string("outside-properties")]),
            "x-owner": .integer(Int64.max)
        ]))
        let candidate = Editing.newProperty(named: name, in: original.inputSchema)
        #expect(candidate.required == true)
        #expect(candidate.defaultInput == nil)
        let edited = try Editing.applying(candidate, replacing: nil, in: original)
        #expect(try Editing.equal(Editing.requiredNames(in: edited.inputSchema), [name, "outside-properties"]))
        #expect(edited.defaultInputs.isEmpty)
        #expect(try Editing.equal(edited.outputs, original.outputs))
        let unicodeSchema: HanlinJSONValue = .object(["required": .array([.string("\u{00E9}")])])
        #expect(Editing.newProperty(named: "e\u{0301}", in: unicodeSchema).required == false)
        #expect(Editing.newProperty(named: "new", in: .object([:])).required == false)
        #expect(Editing.newProperty(named: "new", in: .object(["required": .bool(true)])).required == nil)
    }

}
