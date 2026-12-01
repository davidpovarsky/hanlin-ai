import Foundation
import SwiftData
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Workflow editor canonical drafts, versions and persistence")
struct HanlinWorkflowEditorTests {
    @Test func changedDefinitionsAdvanceOnceAndPinnedRunsKeepTheirSnapshot() throws {
        let original = HanlinWorkflowEditing.conditionExample()
        let originalBytes = try HanlinWorkflowJSON.display(original)
        let unchanged = try HanlinWorkflowEditing.upserting(original, replacing: original, in: [original])
        #expect(unchanged == [original])
        var edited = original
        edited.title = "ברכה מעודכנת"
        edited.revision = 900 // Source editing cannot forge the next revision.
        let saved = try #require(HanlinWorkflowEditing.upserting(edited, replacing: original, in: [original]).first)
        #expect(saved.id == original.id && saved.revision == 2 && saved.title == "ברכה מעודכנת")
        #expect(try HanlinWorkflowJSON.display(original) == originalBytes)
    }

    @Test func staleDraftAndIdentityReplacementFailWithoutChangingTheLibrary() throws {
        let original = HanlinWorkflowEditing.conditionExample()
        var latest = original; latest.summary = "Another edit"; latest.revision = 2
        let library = [latest]
        var stale = original; stale.title = "Old draft"
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinWorkflowEditing.upserting(stale, replacing: original, in: library)
        }
        var wrongIdentity = original; wrongIdentity.id = UUID()
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinWorkflowEditing.upserting(wrongIdentity, replacing: original, in: [original])
        }
        #expect(library == [latest])
    }

    @Test func deletingAReferencedWorkflowKeepsTheOriginalLibraryIntact() throws {
        let reusable = HanlinWorkflowEditing.loopExample()
        let caller = HanlinAgentWorkflowDefinition(title: "Caller",
            steps: [.init(id: "call", kind: .workflow, workflowID: reusable.id,
                arguments: .object(["items": .literal(.array([]))]))])
        let library = [reusable, caller]
        #expect(throws: (any Error).self) {
            try HanlinWorkflowEditing.removing([reusable.id], from: library)
        }
        #expect(try HanlinWorkflowEditing.removing([caller.id], from: library) == [reusable])
        #expect(library.count == 2)
    }

    @Test func importAndDuplicatePreserveStableExpressionWireAndIndependentIdentity() throws {
        let original = HanlinWorkflowEditing.conditionExample()
        let document = try HanlinWorkflowDocument(original)
        let decoded = try HanlinWorkflowJSON.definition(from: document.data)
        #expect(decoded == original)
        let duplicate = decoded.duplicated(title: "עותק")
        #expect(duplicate.id != original.id && duplicate.revision == 1)
        #expect(duplicate.steps == original.steps && duplicate.outputs == original.outputs)
        let value = try HanlinJSONValue.decodeCanonicalJSON(document.data)
        #expect(try HanlinWorkflowValue.lookup("/steps/0/condition/kind", in: value) == .string("exists"))
        #expect(try HanlinWorkflowValue.lookup("/steps/0/steps/0/value/kind", in: value) == .string("template"))
        #expect(try HanlinWorkflowValue.lookup("/outputs/message/kind", in: value) == .string("reference"))
    }

    @Test func newStepsUseUniqueStableIDsAndExplicitSerialDependencies() throws {
        let first = HanlinWorkflowEditing.step(.assign)
        let second = HanlinWorkflowEditing.step(.assign, after: first.id)
        #expect(first.id != second.id)
        #expect(first.dependencies.isEmpty && second.dependencies == [first.id])
        #expect(!first.id.contains("/") && !first.id.contains("~"))
        try HanlinWorkflowStep.validateGraph([first, second])
        var cycle = first; cycle.dependencies = [second.id]
        #expect(throws: (any Error).self) { try HanlinWorkflowStep.validateGraph([cycle, second]) }
        let unselectedAgent = HanlinWorkflowEditing.step(.agent)
        #expect(throws: (any Error).self) { try HanlinWorkflowStep.validateGraph([unselectedAgent]) }
    }

    @Test func malformedExpressionsAndExecutableSchemasAreRejected() throws {
        let invalid = HanlinJSONValue.object(["kind": .string("reference"), "pointer": .integer(7)])
        #expect(throws: (any Error).self) {
            try HanlinWorkflowJSON.decode(HanlinWorkflowValue.self, from: invalid)
        }
        var definition = HanlinWorkflowEditing.blank()
        definition.inputSchema = .object(["type": .string("not-a-json-schema-type")])
        #expect(throws: (any Error).self) { try HanlinWorkflowEditing.validate([definition]) }
        definition = HanlinWorkflowEditing.conditionExample()
        try HanlinWorkflowEditing.validate([definition, HanlinWorkflowEditing.loopExample()])
    }

    @Test func workflowsUseTheOriginalAgentWriterAndVersionHistory() throws {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let base = AllModels(name: "workflow-editor-fixture", displayName: "Workflow fixture",
            position: 0, company: "FIXTURE", systemProvision: false)
        let first = HanlinWorkflowEditing.conditionExample()
        var profile = HanlinAgentProfile(name: "תהליכי עבודה",
            model: .init(provider: "FIXTURE", modelID: "workflow-editor-fixture"), workflows: [first])
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        var changed = first; changed.summary = "Versioned workflow"
        profile.workflows = try HanlinWorkflowEditing.upserting(changed, replacing: first, in: profile.workflows)
        try row.setAgentProfile(profile); try context.save()
        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first)
        let reopenedSnapshot = try reopened.agentProfileSnapshot()
        let snapshot = try #require(reopenedSnapshot)
        #expect(snapshot.revision == 2 && snapshot.workflows.first?.revision == 2)
        #expect(reopened.agentProfileHistory.first?.workflows == [first])
        #expect(try HanlinWorkflowJSON.definition(from: HanlinWorkflowDocument(snapshot.workflows[0]).data) == snapshot.workflows[0])
    }
}
