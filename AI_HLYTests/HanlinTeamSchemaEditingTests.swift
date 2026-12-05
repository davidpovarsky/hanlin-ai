import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@Suite("Team schema editing")
struct HanlinTeamSchemaEditingTests {
    private typealias Editing = HanlinTeamSchemaEditing
    private typealias Schema = HanlinAgentSchemaEditing
    private typealias JSONEditing = HanlinWorkflowInterfaceEditing

    private func fixture() -> (owner: HanlinAgentProfile, team: HanlinAgentTeamDefinition) {
        let savedID = UUID(), dynamicID = UUID(), routedID = UUID()
        let saved = HanlinAgentTeamMember(title: "Writer", roles: ["author"],
            task: .reference("/inputs"), agent: .init(agentID: savedID, revision: 3),
            outputSchema: .object(["type": .string("object"), "x-exact": .integer(Int64.max)]))
        let dynamic = HanlinAgentTeamMember(title: "Reviewer", task: .reference("/goal"),
            dynamicProfile: .init(id: dynamicID, name: "Review template",
                instructions: "Review the result", model: .init(provider: "fixture", modelID: "review")),
            dependencies: [saved.id], outputSchema: .bool(true))
        let router = HanlinAgentTeamMember(title: "Router", task: .literal(.string("Route result")),
            routing: .init(mode: .automatic, candidates: [.init(agentID: routedID, revision: 2)],
                rules: [.init(condition: .exists("/inputs/choice"), agentID: routedID)]),
            dependencies: [dynamic.id])
        let team = HanlinAgentTeamDefinition(revision: 4, title: "Document team", goal: "Create a document",
            inputSchema: .object(["type": .string("object"), "x-owner": .integer(Int64.min)]),
            members: [saved, dynamic, router])
        let owner = HanlinAgentProfile(revision: 6, name: "Owner", instructions: "Keep the approved goal",
            model: .init(provider: "fixture", modelID: "owner"), freeAPIAccess: false,
            workflows: [.init(title: "Original workflow",
                steps: [.init(id: "result", kind: .assign, variable: "result", value: .literal(.integer(1)))])],
            teams: [team])
        return (owner, team)
    }

    private func input(_ owner: HanlinAgentProfile, _ team: HanlinAgentTeamDefinition) throws -> Schema.Snapshot {
        .init(context: try Editing.inputContext(owner: owner, definition: team), schema: team.inputSchema)
    }

    private func output(_ owner: HanlinAgentProfile, _ team: HanlinAgentTeamDefinition,
                        id: UUID) throws -> Schema.Snapshot {
        let index = try #require(Editing.memberIndex(id, in: team))
        return .init(context: try Editing.outputContext(owner: owner, definition: team,
            memberID: id, boundMemberID: id), schema: team.members[index].outputSchema)
    }

    @Test func inputApplyPreservesWholeContextAndUnknownSchemaValues() throws {
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var draft = HanlinWorkflowExpressionEditing.Draft(initial: baseline)
        draft.value.schema = .object([
            "$defs": .object(["amount": .object(["type": .string("integer")])]),
            "properties": .object(["amount": .object(["$ref": .string("#/$defs/amount")])]),
            "x-retained": .array([.integer(Int64.max), .integer(Int64.min), .string("e\u{0301}"), .null])
        ])
        var received: [HanlinJSONValue] = []
        let approved = try Schema.committing(draft.value, expected: draft.baseline,
            current: input(original.owner, original.team), requiredObject: true,
            validate: { received.append($0) })
        var current = original.team
        current.inputSchema = try #require(approved.schema)
        #expect(received.count == 1)
        #expect(try JSONEditing.equal(received.first, draft.value.schema))
        #expect(try JSONEditing.equal(input(original.owner, current), approved))
        current.inputSchema = original.team.inputSchema
        #expect(try JSONEditing.equal(current, original.team))
        // The supplied boundary is observed; this is not a Host compiler test.
    }

    @Test(arguments: 0..<8)
    func liveOwnerChangeRejectsOldDraftBeforeValidation(change: Int) throws {
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var owner = original.owner
        switch change {
        case 0: owner.id = UUID()
        case 1: owner.revision += 1
        case 2: owner.name = "Changed owner"
        case 3: owner.instructions = "Changed instructions"
        case 4: owner.model = .init(provider: owner.model.provider, modelID: "another-model")
        case 5: owner.workflows[0].defaultInputs["fresh"] = .integer(8)
        case 6: owner.teams[0].goal = "Changed saved team"
        default: owner.runtime.responseSchema = .bool(false)
        }
        var calls = 0
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline,
                current: input(owner, original.team), requiredObject: true, validate: { _ in calls += 1 })
        }
        #expect(calls == 0)
    }

    @Test(arguments: 0..<8)
    func liveTeamChangeRejectsOldInputDraft(change: Int) throws {
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var current = original.team
        switch change {
        case 0: current.id = UUID()
        case 1: current.revision += 1
        case 2: current.title = "Changed title"
        case 3: current.goal = "Changed goal"
        case 4: current.scheduling = .sequential
        case 5: current.members[0].roles.append("editor")
        case 6: current.outputMemberIDs = [current.members[1].id]
        default: current.members[1].outputSchema = .bool(false)
        }
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline,
                current: input(original.owner, current), requiredObject: true, validate: { _ in })
        }
    }

    @Test(arguments: [Optional<HanlinJSONValue>.some(.bool(false)), nil])
    func outputApplyChangesOnlyTheSelectedContract(schema: HanlinJSONValue?) throws {
        let original = fixture()
        let id = original.team.members[0].id
        let baseline = try output(original.owner, original.team, id: id)
        var candidate = baseline
        candidate.schema = schema
        var calls = 0
        let approved = try Schema.committing(candidate, expected: baseline, current: baseline,
            requiredObject: false, validate: { _ in calls += 1 })
        var current = original.team
        let index = try #require(Editing.memberIndex(id, in: current))
        current.members[index].outputSchema = approved.schema
        #expect(calls == (schema == nil ? 0 : 1))
        #expect(try JSONEditing.equal(output(original.owner, current, id: id), approved))
        current.members[index].outputSchema = original.team.members[index].outputSchema
        #expect(try JSONEditing.equal(current, original.team))
    }

    @Test(arguments: 0..<8)
    func outputContextKeepsOtherOriginalMemberAndWorkflowData(change: Int) throws {
        let original = fixture()
        let id = original.team.members[0].id
        let baseline = try output(original.owner, original.team, id: id)
        var current = original.team
        switch change {
        case 0: current.inputSchema = .object(["type": .string("object"), "title": .string("Changed")])
        case 1: current.members[0].task = .template("Changed " + "$" + "{/goal}")
        case 2: current.members[0].roles = ["changed"]
        case 3: current.members[0].agent?.revision = 4
        case 4: current.members[1].dynamicProfile?.instructions = "Changed template"
        case 5: current.members[1].dependencies = []
        case 6: current.members[2].routing?.rules[0].condition = .not(.exists("/inputs/choice"))
        default: current.members[1].outputSchema = .object(["type": .string("string")])
        }
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline,
                current: output(original.owner, current, id: id), requiredObject: false, validate: { _ in })
        }
    }

    @Test(arguments: 0..<3)
    func missingDuplicateOrReboundMemberCannotAuthorizeEditor(change: Int) throws {
        let original = fixture()
        let id = original.team.members[0].id
        var current = original.team
        var boundID = id
        switch change {
        case 0: current.members.removeFirst()
        case 1: current.members.append(current.members[0])
        default: boundID = current.members[1].id
        }
        if change != 2 { #expect(Editing.memberIndex(id, in: current) == nil) }
        #expect(throws: Schema.EditError.changedValue) {
            try Editing.outputContext(owner: original.owner, definition: current,
                                      memberID: id, boundMemberID: boundID)
        }
    }

    @Test func reorderedMemberResolvesByIDAndInvalidatesTheOpeningContext() throws {
        let original = fixture()
        let id = original.team.members[0].id
        let baseline = try output(original.owner, original.team, id: id)
        var current = original.team
        current.members.swapAt(0, 2)
        #expect(Editing.memberIndex(id, in: current) == 2)
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline,
                current: output(original.owner, current, id: id), requiredObject: false, validate: { _ in })
        }
    }

    @Test(arguments: 0..<3)
    func canonicallyEquivalentUnicodeStillChangesOriginalIdentity(field: Int) throws {
        var original = fixture()
        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        switch field {
        case 0: original.owner.instructions = composed
        case 1: original.team.goal = composed
        default: original.team.members[1].roles = [composed]
        }
        let baseline = try input(original.owner, original.team)
        var current = original
        switch field {
        case 0: current.owner.instructions = decomposed
        case 1: current.team.goal = decomposed
        default: current.team.members[1].roles = [decomposed]
        }
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline,
                current: input(current.owner, current.team), requiredObject: true, validate: { _ in })
        }
    }

    @Test func contextRetainsAdjacentLargeIntegersExactly() throws {
        let original = fixture()
        let before = try Editing.inputContext(owner: original.owner, definition: original.team)
        var current = original.team
        current.members[0].outputSchema = .object(["type": .string("object"), "x-exact": .integer(Int64.max - 1)])
        let after = try Editing.inputContext(owner: original.owner, definition: current)
        #expect(before != after)
        let encoded = try #require(Data(base64Encoded: before[before.count - 1]))
        let normalized = try HanlinWorkflowJSON.decode(HanlinAgentTeamDefinition.self,
            from: HanlinJSONValue.decodeCanonicalJSON(encoded, limits: .unbounded))
        #expect(try JSONEditing.equal(normalized.members[0].outputSchema, original.team.members[0].outputSchema))
    }

    @Test func optionalOutputAbsenceIsDistinctFromIncludedNullAndBoolean() throws {
        let original = fixture()
        let id = original.team.members[2].id
        let absent = try output(original.owner, original.team, id: id)
        #expect(absent.schema == nil)
        var current = original.team
        current.members[2].outputSchema = .null
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(absent, expected: absent,
                current: output(original.owner, current, id: id), requiredObject: false, validate: { _ in })
        }
        let invalid = try output(original.owner, current, id: id)
        #expect(throws: Schema.EditError.schemaRootRequired) {
            try Schema.committing(invalid, expected: absent, current: absent,
                                  requiredObject: false, validate: { _ in })
        }
        current.members[2].outputSchema = .bool(false)
        let supplied = try output(original.owner, current, id: id)
        let approved = try Schema.committing(supplied, expected: absent, current: absent,
                                            requiredObject: false, validate: { _ in })
        #expect(approved.schema == .bool(false))
    }

    @Test func originalValidatorFailureLeavesSourceAndEditedDraftIntact() throws {
        enum Rejected: Error { case fixture }
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var draft = HanlinWorkflowExpressionEditing.Draft(initial: baseline)
        draft.value.schema = .object(["$ref": .string("unresolved")])
        var current = original.team
        #expect(throws: Rejected.self) {
            let approved = try Schema.committing(draft.value, expected: draft.baseline,
                current: input(original.owner, current), requiredObject: true,
                validate: { _ in throw Rejected.fixture })
            current.inputSchema = try #require(approved.schema)
        }
        #expect(try JSONEditing.equal(current, original.team))
        #expect(draft.value.schema == .object(["$ref": .string("unresolved")]))
    }

    @Test(arguments: [false, true])
    func unencodableOriginalContextDoesNotBecomeAnEmptyIdentity(ownerValue: Bool) throws {
        var original = fixture()
        if ownerValue { original.owner.runtime.responseSchema = .number(.infinity) }
        else { original.team.members[1].outputSchema = .number(.nan) }
        #expect(throws: (any Error).self) {
            try Editing.inputContext(owner: original.owner, definition: original.team)
        }
    }

    @Test func originalTeamAndMemberValidatorsRetainTheirAuthority() throws {
        let original = fixture()
        try original.team.validate(ownerAgentID: original.owner.id)
        var current = original.team
        current.inputSchema = .bool(true)
        #expect(throws: (any Error).self) { try current.validate(ownerAgentID: original.owner.id) }
        current = original.team
        current.members[0].outputSchema = .null
        #expect(throws: (any Error).self) { try current.validate(ownerAgentID: original.owner.id) }
        current.members[0].outputSchema = nil
        try current.validate(ownerAgentID: original.owner.id)
        current.members[0].outputSchema = .bool(false)
        try current.validate(ownerAgentID: original.owner.id)
        current.members[0].dependencies = [current.members[2].id]
        #expect(throws: (any Error).self) { try current.validate(ownerAgentID: original.owner.id) }
    }

    @Test func newerSelectedSchemaRejectsApplyEvenWhenContextIsUnchanged() throws {
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var current = original.team
        current.inputSchema = .object(["title": .string("Newer contract")])
        let updated = try input(original.owner, current)
        #expect(baseline.context == updated.context)
        var calls = 0
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(baseline, expected: baseline, current: updated,
                                  requiredObject: true, validate: { _ in calls += 1 })
        }
        #expect(calls == 0)
    }

    @Test func inputAndMemberOutputCannotShareAnEditingIdentity() throws {
        let original = fixture()
        let baseline = try input(original.owner, original.team)
        var wrongField = try output(original.owner, original.team, id: original.team.members[0].id)
        wrongField.schema = baseline.schema
        #expect(throws: Schema.EditError.changedValue) {
            try Schema.committing(wrongField, expected: baseline, current: baseline,
                                  requiredObject: true, validate: { _ in })
        }
    }
}
