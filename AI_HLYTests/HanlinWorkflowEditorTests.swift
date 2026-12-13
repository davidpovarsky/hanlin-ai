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

    private func recordedFixture() throws -> (ModelContainer, AllModels, HanlinAgentProfile, HanlinAgentWorkflowRun) {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let base = AllModels(name: "recorded-workflow-fixture", displayName: "Recorded fixture",
            position: 0, company: "FIXTURE", systemProvision: false)
        var definition = HanlinWorkflowEditing.conditionExample()
        definition.toolExposure = .direct
        definition.defaultInputs = ["name": .string("Saved default")]
        let profile = HanlinAgentProfile(name: "Historical owner",
            model: .init(provider: "FIXTURE", modelID: "recorded-workflow-fixture"), workflows: [definition])
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile, base: base, position: 1,
            cachePolicyJSON: " { \"futureCachePolicy\": true } ", context: context)
        context.insert(row); try context.save()
        let original = try #require(try row.agentProfileSnapshot())
        let namespace = try HanlinConversationNamespace(app: "recorded-workflow-tests",
            account: "fixture", workspace: "fixture", space: original.id.uuidString)
        let session = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        var run = HanlinAgentWorkflowRun(definition: original.workflows[0], profile: original,
            parentSession: session, parentRunID: UUID(),
            inputs: .object(["name": .string("Run-specific input"), "transient": .string("Not a saved default")]))
        run.state = .completed
        run.output = .object(["result": .string("Recorded output")])
        var current = original
        current.name = "Current owner"
        current.instructions = "Keep the current agent configuration."
        try row.setAgentProfile(current); try context.save()
        return (container, row, try #require(try row.agentProfileSnapshot()), run)
    }

    @Test func recordedCopyPersistsFreshDefinitionThroughOriginalWriterWithoutRunInputs() throws {
        let (container, row, current, source) = try recordedFixture()
        let sourceBytes = try HanlinWorkflowJSON.display(source)
        var draft = try HanlinWorkflowEditing.recordedCopy(of: source, for: current)
        let copyID = draft.id
        #expect(copyID != source.definition.id && draft.revision == 1 && draft.toolExposure == .disabled)
        draft.title = "Reviewed recorded workflow"
        draft.revision = 999
        try HanlinWorkflowEditing.saveRecordedCopy(draft, copyID: copyID, source: source,
            profile: current, row: row, context: container.mainContext)

        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let saved = try #require(try reopened.agentProfileSnapshot())
        let definition = try #require(saved.workflows.first { $0.id == copyID })
        #expect(saved.revision == current.revision + 1 && definition.revision == 1)
        #expect(definition.title == draft.title && definition.toolExposure == .disabled)
        #expect(definition.defaultInputs == source.definition.defaultInputs)
        #expect(definition.steps == source.definition.steps && definition.outputs == source.definition.outputs)
        let suppliedName = try HanlinWorkflowValue.lookup("/name", in: source.inputs)
        #expect(definition.defaultInputs["name"] != suppliedName)
        var expected = current
        expected.revision = saved.revision
        expected.workflows.append(definition)
        #expect(saved == expected)
        #expect(reopened.agentProfileHistory.contains(current))
        #expect(reopened.promptCachePolicyJSON == " { \"futureCachePolicy\": true } ")
        #expect(try HanlinWorkflowJSON.display(source) == sourceBytes)
    }

    @Test(arguments: ["foreignSource", "changedIdentity"])
    func recordedCopyRejectsForeignSourceAndIdentityReplacement(invalidEdit: String) throws {
        let (container, row, current, original) = try recordedFixture()
        var source = original
        var draft = try HanlinWorkflowEditing.recordedCopy(of: source, for: current)
        let copyID = draft.id
        let before = row.agentProfileJSON
        let history = row.agentProfileHistoryJSON
        if invalidEdit == "foreignSource" {
            source.profile.id = UUID()
            #expect(throws: HanlinAgentProfileError.identityMismatch) {
                try HanlinWorkflowEditing.recordedCopy(of: source, for: current)
            }
            #expect(throws: HanlinAgentProfileError.identityMismatch) {
                try HanlinWorkflowEditing.saveRecordedCopy(draft, copyID: copyID, source: source,
                    profile: current, row: row, context: container.mainContext)
            }
        } else {
            draft.id = source.definition.id
            #expect(throws: HanlinAgentProfileError.revisionConflict) {
                try HanlinWorkflowEditing.saveRecordedCopy(draft, copyID: copyID, source: source,
                    profile: current, row: row, context: container.mainContext)
            }
        }
        #expect(row.agentProfileJSON == before && row.agentProfileHistoryJSON == history)
        #expect(try row.agentProfileSnapshot() == current)
    }

    @Test func recordedCopyRejectsConcurrentSavedAgentRevision() throws {
        let (container, row, current, source) = try recordedFixture()
        let draft = try HanlinWorkflowEditing.recordedCopy(of: source, for: current)
        let otherContext = ModelContext(container)
        let other = try #require(otherContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        var update = try #require(try other.agentProfileSnapshot())
        update.instructions = "Saved by another window."
        try other.setAgentProfile(update); try otherContext.save()
        let winner = try #require(try other.agentProfileSnapshot())
        do {
            try HanlinWorkflowEditing.saveRecordedCopy(draft, copyID: draft.id, source: source,
                profile: current, row: row, context: container.mainContext)
            Issue.record("A recorded copy overwrote a newer saved agent revision.")
        } catch {
            #expect((error as? HanlinHostError) == .storeConflict ||
                (error as? HanlinAgentProfileError) == .revisionConflict)
        }
        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let persisted = try #require(try reopened.agentProfileSnapshot())
        #expect(persisted == winner)
        #expect(!persisted.workflows.contains { $0.id == draft.id })
    }

}
