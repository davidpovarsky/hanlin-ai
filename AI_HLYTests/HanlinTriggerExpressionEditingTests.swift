import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@Suite("Trigger expression editing")
struct HanlinTriggerExpressionEditingTests {
    private typealias Editing = HanlinTriggerExpressionEditing

    private func context() -> Editing.Context {
        let workflowID = UUID(uuidString: "539E9964-A6B0-4A80-812E-F208F8F3B9F1")!
        let targetID = UUID(uuidString: "CB0E5686-241A-4481-B827-BC4A084535CB")!
        let definition = HanlinAgentTriggerDefinition(
            id: UUID(uuidString: "C85663D2-C624-407B-A7E7-3D13C4894DF0")!, revision: 7,
            title: "Observed event", eventKind: .manual, sourceID: "fixture-source",
            filter: .exists("/event/payload"), agentID: targetID, agentRevision: 4,
            workflowID: workflowID, workflowRevision: 3,
            conversationID: UUID(uuidString: "29671639-DF44-4F1D-8844-9F43A28F7512")!,
            inputs: .object(["original": .literal(.string("before")),
                             "large": .literal(.integer(Int64.max))]),
            coalescing: .byCorrelation, delaySeconds: 2, maximumConcurrentRuns: 2,
            readOnlyRetry: .init(maximumAttempts: 2, delaySeconds: 4),
            schedule: .init(kind: .once, startAt: Date(timeIntervalSince1970: 1_700_000_000),
                            timeZoneIdentifier: "UTC", missedRunPolicy: .skip))
        let owner = HanlinAgentProfile(id: UUID(uuidString: "972F3CCE-50EA-4A75-B08C-460FCB4FB451")!,
            revision: 9, name: "Owner", instructions: "Keep these instructions",
            model: .init(provider: "fixture", modelID: "original"), freeAPIAccess: false,
            appleOperationIDs: ["fixture.operation"], triggers: [definition])
        let target = HanlinAgentProfile(id: targetID, revision: 4, name: "Target",
            model: .init(provider: "fixture", modelID: "target"),
            workflows: [.init(id: workflowID, revision: 3, title: "Original workflow",
                steps: [.init(id: "result", kind: .assign, variable: "result",
                              value: .literal(.integer(1)))])])
        return .init(owner: owner, targetProfile: target, definition: definition)
    }

    private func event() -> HanlinAgentTriggerEvent {
        .init(id: "event-1", kind: .manual, sourceID: "fixture-source",
              occurredAt: Date(timeIntervalSince1970: 1_700_000_001), correlationID: nil,
              payload: .object(["name": .string("Hanlin"), "amount": .integer(Int64.max),
                                "task": .string("Perform the requested task")]), isTest: true)
    }

    @Test func noOpRetainsCompleteOriginalDefinitionAndOptionalAbsence() throws {
        let original = context()
        let result = try Editing.committing(.init(original), current: original)
        #expect(try Editing.equal(result, original.definition))
        #expect(result.task == nil)
        #expect(!result.enabled)
        #expect(result.revision == 7)
    }

    @Test func applyingChangesOnlyThreeExpressionFields() throws {
        let original = context()
        var draft = Editing.Draft(original)
        draft.filter = .not(.exists("/event/payload/ignored"))
        draft.inputs = .array([.literal(.integer(Int64.min)), .literal(.string("e\u{0301}"))])
        draft.task = .template("Task " + "$" + "{/event/id}")
        let result = try Editing.committing(draft, current: original)
        var expected = original.definition
        expected.filter = draft.filter
        expected.inputs = draft.inputs
        expected.task = draft.task
        #expect(try Editing.equal(result, expected))
        #expect(try Editing.equal(draft.baseline, original))
        #expect(result.revision == original.definition.revision)
        #expect(result.schedule == original.definition.schedule)
        #expect(result.executionPolicy == original.definition.executionPolicy)
        #expect(result.mode == original.definition.mode)
        #expect(result.enabled == original.definition.enabled)
    }

    @Test func abandonedNestedDraftKeepsOriginalSourceAndPresence() throws {
        let original = context()
        var temporary = Editing.Draft(original)
        temporary.filter = nil
        temporary.inputs = .literal(.null)
        temporary.task = .literal(.string("Unapplied"))
        // The actual View's Cancel only dismisses. No caller mutation occurs
        // until committing the State-held Draft through its explicit callback.
        let reopened = Editing.Draft(original)
        #expect(try Editing.equal(reopened.baseline.definition, original.definition))
        #expect(reopened.filter == original.definition.filter)
        #expect(reopened.task == nil)
        #expect(try Editing.equal(temporary.baseline, original))
    }

    @Test(arguments: 0..<5)
    func allOriginalValueKindsResolveAgainstActualEvent(kind: Int) throws {
        let original = context()
        let value: HanlinWorkflowValue
        let expected: HanlinJSONValue
        switch kind {
        case 0: value = .literal(.integer(Int64.min)); expected = .integer(Int64.min)
        case 1: value = .reference("/event/payload/name"); expected = .string("Hanlin")
        case 2:
            value = .object(["value": .reference("/event/payload/amount")])
            expected = .object(["value": .integer(Int64.max)])
        case 3:
            value = .array([.reference("/event/isTest"), .literal(.null)])
            expected = .array([.bool(true), .null])
        default:
            value = .template("Hello " + "$" + "{/event/payload/name}")
            expected = .string("Hello Hanlin")
        }
        var draft = Editing.Draft(original)
        draft.inputs = value
        let result = try Editing.committing(draft, current: original)
        #expect(try Editing.equal(result.inputs.resolve(in: event().environment), expected))
    }

    @Test(arguments: 0..<5)
    func allOriginalConditionKindsUseOriginalMatcher(kind: Int) throws {
        var original = context()
        original.definition.enabled = true
        var draft = Editing.Draft(original)
        switch kind {
        case 0: draft.filter = .equals(.reference("/event/isTest"), .literal(.bool(true)))
        case 1: draft.filter = .exists("/event/payload/name")
        case 2: draft.filter = .all([.exists("/event/id"), .exists("/event/payload/amount")])
        case 3: draft.filter = .any([.exists("/event/payload/missing"), .exists("/event/id")])
        default: draft.filter = .not(.exists("/event/payload/missing"))
        }
        let result = try Editing.committing(draft, current: original)
        #expect(try result.matches(event()))
        var wrongSource = event()
        wrongSource.sourceID = "another-source"
        #expect(try !result.matches(wrongSource))
    }

    @Test func absentTaskAndLiteralNullRemainDistinct() throws {
        let original = context()
        let absent = try Editing.committing(.init(original), current: original)
        var draft = Editing.Draft(original)
        draft.task = .literal(.null)
        let included = try Editing.committing(draft, current: original)
        #expect(try !Editing.equal(absent.task, included.task))
        #expect(included.task == .literal(.null))
        #expect(absent.task == nil)
    }

    @Test func removedTaskSurvivesOriginalRawCodecRefreshWithoutRecreation() throws {
        var original = context()
        original.definition.target = .agent
        original.definition.task = .reference("/event/payload/task")
        try original.definition.validate()
        var draft = Editing.Draft(original)
        draft.task = nil
        let applied = try Editing.committing(draft, current: original)
        // These are the actual codec calls used by HanlinWorkflowCodableField
        // after its generation refresh. Its binding now retains Optional.none.
        let raw = try HanlinWorkflowJSON.value(applied.task)
        #expect(raw == .null)
        let reopened = try HanlinWorkflowJSON.decode(HanlinWorkflowValue?.self, from: raw)
        #expect(reopened == nil)
        #expect(applied.task == nil)
        #expect(throws: HanlinHostError.invalidArguments) { try applied.validate() }
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinTriggerEditing.upserting(applied, replacing: original.definition,
                                               in: [original.definition])
        }
    }

    @Test(arguments: ["owner identity", "owner revision", "owner permissions", "target identity", "target revision"])
    func changedOwnerOrSelectedTargetRejectsOldDraft(change: String) throws {
        let original = context()
        var current = original
        switch change {
        case "owner identity": current.owner.id = UUID()
        case "owner revision": current.owner.revision += 1
        case "owner permissions": current.owner.freeAPIAccess.toggle()
        case "target identity": current.targetProfile?.id = UUID()
        default: current.targetProfile?.revision += 1
        }
        var draft = Editing.Draft(original)
        draft.inputs = .literal(.string("Old draft"))
        #expect(throws: Editing.EditError.changedContext) {
            try Editing.committing(draft, current: current)
        }
    }

    @Test(arguments: ["identity", "revision", "source", "target", "enabled", "schedule", "inputs"])
    func anyChangedTriggerContextRejectsOldDraft(change: String) throws {
        let original = context()
        var current = original
        switch change {
        case "identity": current.definition.id = UUID()
        case "revision": current.definition.revision += 1
        case "source": current.definition.sourceID = "changed-source"
        case "target": current.definition.target = .agent
        case "enabled": current.definition.enabled.toggle()
        case "schedule": current.definition.schedule?.startAt += 60
        default: current.definition.inputs = .literal(.string("Newer draft"))
        }
        #expect(throws: Editing.EditError.changedContext) {
            try Editing.committing(.init(original), current: current)
        }
    }

    @Test func retainedDraftRejectsFreshOwnerReadBeforeAnyViewReinitialization() throws {
        let opening = context()
        let retained = Editing.Draft(opening)
        var liveOwner = opening.owner
        let readCurrent = {
            Editing.Context(owner: liveOwner, targetProfile: opening.targetProfile,
                            definition: opening.definition)
        }
        // The retained State draft still has its opening owner. The Library
        // callback supplies the current binding value, even before a redraw.
        liveOwner.instructions = "New instructions from the current owner"
        #expect(throws: Editing.EditError.changedContext) {
            try Editing.committing(retained, current: readCurrent())
        }
        #expect(retained.baseline.owner.instructions == opening.owner.instructions)
    }

    @Test func canonicalUnicodeEqualityDoesNotHideChangedContextOrNestedValue() throws {
        var original = context()
        original.owner.instructions = "\u{00E9}"
        var current = original
        current.owner.instructions = "e\u{0301}"
        #expect(original.owner.instructions == current.owner.instructions)
        #expect(throws: Editing.EditError.changedContext) {
            try Editing.committing(.init(original), current: current)
        }
        let expected: HanlinWorkflowValue? = .literal(.string("\u{00E9}"))
        let changed: HanlinWorkflowValue? = .literal(.string("e\u{0301}"))
        #expect(throws: Editing.EditError.changedExpression) {
            try Editing.replacing(Optional(HanlinWorkflowValue.literal(.null)),
                                  expected: expected, current: changed)
        }
    }

    @Test func nestedApplyCannotResurrectRemovedOptionalExpressions() throws {
        let filter: HanlinWorkflowCondition = .exists("/event/id")
        #expect(throws: Editing.EditError.changedExpression) {
            try Editing.replacing(Optional(filter), expected: Optional(filter), current: nil)
        }
        let task: HanlinWorkflowValue = .reference("/event/payload/task")
        #expect(throws: Editing.EditError.changedExpression) {
            try Editing.replacing(Optional(task), expected: Optional(task), current: nil)
        }
    }

    @Test(arguments: ["trigger-inputs", "trigger-filter-shape", "trigger-task-json", "trigger-definition-shape"])
    func invalidOriginalJSONDraftBlocksNativeCommit(key: String) throws {
        let original = context()
        var draft = Editing.Draft(original)
        draft.inputs = .literal(.string("Native candidate"))
        #expect(Editing.hasInvalidExpressionDraft([key]))
        #expect(throws: Editing.EditError.invalidRawDraft) {
            try Editing.committing(draft, current: original, invalidFields: [key])
        }
        #expect(try Editing.equal(draft.baseline, original))
    }

    @Test func unrelatedInvalidFieldsDoNotChangeOrBlockExpressionCommit() throws {
        let original = context()
        var draft = Editing.Draft(original)
        draft.inputs = .literal(.integer(Int64.max))
        let invalid: Set<String> = ["trigger-delay", "trigger-conversation", "trigger-schedule-time"]
        let result = try Editing.committing(draft, current: original, invalidFields: invalid)
        #expect(result.inputs == draft.inputs)
        #expect(result.delaySeconds == original.definition.delaySeconds)
        #expect(result.conversationID == original.definition.conversationID)
        #expect(result.schedule == original.definition.schedule)
    }

    @Test(arguments: 0..<3)
    func invalidRecursiveExpressionsRemainRejected(kind: Int) throws {
        let original = context()
        var draft = Editing.Draft(original)
        switch kind {
        case 0: draft.inputs = .object(["nested": .reference("not/a/pointer")])
        case 1: draft.task = .template("Unclosed " + "$" + "{/event/id")
        default: draft.filter = .not(.all([.exists("/event/~invalid")]))
        }
        #expect(throws: (any Error).self) { try Editing.committing(draft, current: original) }
    }

    @Test func suggestionsContainOnlyRealOriginalEventEnvironmentMembers() throws {
        let source = event()
        let suggestions = Editing.references
        #expect(Set(suggestions.map(\.pointer)) == Set([
            "/event", "/event/id", "/event/kind", "/event/sourceID", "/event/occurredAt",
            "/event/correlationID", "/event/payload", "/event/isTest"
        ]))
        for suggestion in suggestions {
            _ = try HanlinWorkflowValue.reference(suggestion.pointer).resolve(in: source.environment)
        }
        #expect(try HanlinWorkflowValue.reference("/event/correlationID").resolve(in: source.environment) == .null)
        #expect(try HanlinWorkflowValue.reference("/event/isTest").resolve(in: source.environment) == .bool(true))
    }

    @Test func actualOriginalPreviewResolvesMappingsWithoutChangingEnableState() throws {
        var original = context()
        original.definition.enabled = true
        var draft = Editing.Draft(original)
        draft.filter = .equals(.reference("/event/isTest"), .literal(.bool(true)))
        draft.inputs = .object(["amount": .reference("/event/payload/amount"),
                                "name": .reference("/event/payload/name")])
        draft.task = .template("Hello " + "$" + "{/event/payload/name}")
        let applied = try Editing.committing(draft, current: original)
        let preview = try HanlinTriggerEditing.preview(applied, event: event())
        #expect(preview.matches)
        #expect(preview.inputs == .object(["amount": .integer(Int64.max), "name": .string("Hanlin")]))
        #expect(preview.task == "Hello Hanlin")
        var disabled = applied
        disabled.enabled = false
        let disabledPreview = try HanlinTriggerEditing.preview(disabled, event: event())
        #expect(!disabledPreview.matches && disabledPreview.inputs == nil && disabledPreview.task == nil)
        #expect(applied.enabled == original.definition.enabled)
    }

    @Test func originalSaveAuthorityAloneAdvancesRevision() throws {
        let original = context()
        var draft = Editing.Draft(original)
        draft.inputs = .literal(.string("Edited input"))
        let applied = try Editing.committing(draft, current: original)
        #expect(applied.revision == original.definition.revision)
        let saved = try HanlinTriggerEditing.upserting(applied, replacing: original.definition,
                                                       in: [original.definition])
        #expect(saved.count == 1)
        #expect(saved[0].id == original.definition.id)
        #expect(saved[0].revision == original.definition.revision + 1)
        #expect(saved[0].inputs == draft.inputs)
        #expect(saved[0].enabled == original.definition.enabled)
    }

    @Test func originalPreviewStillRejectsNonStringTask() throws {
        var original = context()
        original.definition.enabled = true
        var draft = Editing.Draft(original)
        draft.task = .literal(.integer(42))
        let applied = try Editing.committing(draft, current: original)
        #expect(throws: HanlinHostError.invalidArguments) {
            try HanlinTriggerEditing.preview(applied, event: event())
        }
    }
}
