import Foundation
import SwiftData
import SwiftUI
import Testing
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
@testable import AI_Hanlin

@MainActor
@Suite("Agent editor persistence and new conversation presentation")
struct HanlinAgentEditorTests {
    private func database() throws -> ModelContainer {
        try ModelContainer(for: ChatRecords.self, ChatMessages.self, AllModels.self, APIKeys.self, UserInfo.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func base(_ name: String = "editor-model", company: String = "EDITOR_TEST", position: Int = 0) -> AllModels {
        AllModels(name: name, displayName: name, position: position, company: company,
            supportsMultimodal: true, supportsToolUse: true, systemProvision: false)
    }

    private func profile(_ base: AllModels) -> HanlinAgentProfile {
        .init(name: "סוכן בדיקה", icon: "calendar", summary: "Editor persistence",
            instructions: "Preserve the user's selected capabilities.",
            model: .init(provider: base.company ?? "", modelID: base.name ?? ""),
            tools: [.init(attachment: .init(
                reference: .init(kind: .tool, sourceID: "fixture.apple", capabilityID: "calendar.list"),
                title: "Calendar", configuration: .object(["duration": .number(0.5)])), exposure: .direct)],
            freeAPIAccess: false, knowledgeReferences: [UUID().uuidString], memoryScope: .agent,
            suggestedStarters: ["תכנן את השבוע"], presentationProfileID: "hanlin.research",
            presentationProfileVersion: 1, home: .init(kind: .starterPrompts),
            runtime: .init(maxConcurrentChildren: nil))
    }

    @Test func freshRowKeepsFirstRevisionAndTheEntireProfile() throws {
        let container = try database(), context = container.mainContext
        let base = base(), profile = profile(base)
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile, base: base, position: 1, context: context)
        #expect(row.modelContext == nil)
        #expect(try row.agentProfileSnapshot() == profile)
        #expect(row.agentProfileHistory.isEmpty)
        #expect(row.supportsToolUse && row.supportsMultimodal)
        context.insert(row)
        try context.save()
        let loaded = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first)
        #expect(try loaded.agentProfileSnapshot() == profile)
        #expect(loaded.agentProfile?.revision == 1)
    }

    @Test func editingDoesNotImplicitlyDuplicateAndExplicitCopyPreservesConfiguration() throws {
        let container = try database(), context = container.mainContext
        let first = base(), second = base("other-model", company: "OTHER_TEST", position: 1)
        let original = try HanlinAgentEditorPersistence.makeRow(profile: profile(first), base: first, position: 2, context: context)
        context.insert(first); context.insert(second); context.insert(original)
        try context.save()
        let originalSnapshot = try original.agentProfileSnapshot()
        var edited = try #require(originalSnapshot)
        edited.summary = "Changed summary"
        try HanlinAgentEditorPersistence.save(profile: edited, row: original, base: first,
            copyBase: nil, copyPosition: 3, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        #expect(try context.fetch(FetchDescriptor<AllModels>()).filter { $0.identity == "agent" }.count == 1)
        #expect(original.agentProfile?.revision == 2)
        #expect(original.agentProfileHistory.map(\.revision) == [1])

        let currentSnapshot = try original.agentProfileSnapshot()
        let current = try #require(currentSnapshot)
        try HanlinAgentEditorPersistence.save(profile: current, row: original, base: first,
            copyBase: second, copyPosition: 3, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        let copied = try #require(context.fetch(FetchDescriptor<AllModels>()).first {
            $0.identity == "agent" && $0.id != original.id
        })
        let copiedSnapshot = try copied.agentProfileSnapshot()
        let snapshot = try #require(copiedSnapshot)
        #expect(snapshot.id != current.id && snapshot.revision == 1)
        #expect(snapshot.model == .init(provider: "OTHER_TEST", modelID: "other-model"))
        #expect(snapshot.tools == current.tools && snapshot.home == current.home)
        #expect(snapshot.knowledgeReferences == current.knowledgeReferences && snapshot.memoryScope == .agent)
        #expect(!snapshot.freeAPIAccess && snapshot.runtime.maxConcurrentChildren == nil)
        #expect(original.agentProfile?.revision == 2)
    }

    @Test func staleEditPreservesLatestProfileAndUnrelatedPendingEdits() throws {
        let container = try database(), context = container.mainContext
        let base = base(), originalProfile = profile(base)
        let row = try HanlinAgentEditorPersistence.makeRow(profile: originalProfile, base: base, position: 1, context: context)
        let unrelated = self.base("unrelated", position: 2)
        context.insert(row); context.insert(unrelated); try context.save()
        var latest = originalProfile; latest.summary = "Latest saved content"
        try row.setAgentProfile(latest); try context.save()
        let bytes = row.agentProfileJSON, history = row.agentProfileHistoryJSON
        unrelated.displayName = "Unrelated unsaved edit"
        var stale = originalProfile; stale.summary = "Stale edit"
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinAgentEditorPersistence.save(profile: stale, row: row, base: base,
                copyBase: nil, copyPosition: 3, cacheMutation: .preserve,
                cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        }
        #expect(row.agentProfileJSON == bytes && row.agentProfileHistoryJSON == history)
        #expect(unrelated.displayName == "Unrelated unsaved edit" && context.hasChanges)
    }

    @Test(arguments: ["legacy-model_repeat_00000000-0000-0000-0000-000000000001", "legacy-model_hanlin"])
    func legacyAgentMigrationPreservesIdentityAndCanonicalModelAfterReload(rawModel: String) throws {
        let container = try database(), context = container.mainContext
        let id = UUID(), rawName = rawModel + "_agent_" + UUID().uuidString
        let row = AllModels(id: id, name: rawName, displayName: "Existing agent",
            identity: "agent", position: 0, company: "EDITOR_TEST", systemProvision: false)
        row.characterDesign = "Existing instructions"
        row.relatedKnowledge = "original-reference"
        context.insert(row)
        try context.save()

        let reader = ModelContext(container)
        let restored = try #require(reader.fetch(FetchDescriptor<AllModels>()).first)
        #expect(restored.agentProfileJSON == nil)
        let profile = try #require(try restored.agentProfileSnapshot())
        #expect(profile.id == id && profile.revision == 1)
        #expect(profile.model == .init(provider: "EDITOR_TEST", modelID: "legacy-model"))
        #expect(profile.instructions == "Existing instructions")
        #expect(profile.knowledgeReferences == ["original-reference"])
        try restored.persistAgentProfileMigration()
        try reader.save()

        let migrated = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first)
        #expect(migrated.id == id && migrated.name == rawName)
        #expect(try migrated.agentProfileSnapshot() == profile)
        #expect(migrated.agentProfileJSON != nil)
    }

    @Test func editingUserAddedBaseModelsKeepsCanonicalRoutingAndCopiedConfiguration() throws {
        let container = try database(), context = container.mainContext
        let first = base("editor-model_repeat_" + UUID().uuidString)
        let second = base("other-model_repeat_" + UUID().uuidString, company: "OTHER_TEST", position: 1)
        context.insert(first); context.insert(second); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile(first), base: first, position: 2, context: context)
        context.insert(row); try context.save()
        let identity = row.id
        var draft = try #require(try row.agentProfileSnapshot())
        #expect(draft.model == .init(provider: "EDITOR_TEST", modelID: "editor-model"))
        draft.summary = "Preserved after editing a user-added model"
        try HanlinAgentEditorPersistence.save(profile: draft, row: row, base: first,
            copyBase: nil, copyPosition: 3, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        let edited = try #require(try row.agentProfileSnapshot())
        #expect(edited.id == identity && edited.model == draft.model && edited.revision == 2)
        #expect(edited.tools == draft.tools && edited.presentationProfileID == draft.presentationProfileID)

        try HanlinAgentEditorPersistence.save(profile: edited, row: row, base: second,
            copyBase: first, copyPosition: 3, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        let rebound = try #require(try row.agentProfileSnapshot())
        #expect(rebound.id == identity && rebound.revision == 3)
        #expect(rebound.model == .init(provider: "OTHER_TEST", modelID: "other-model"))
        #expect(row.agentProfileHistory.map(\.revision) == [1, 2])
        let copied = try #require(context.fetch(FetchDescriptor<AllModels>()).first {
            $0.identity == "agent" && $0.id != identity
        })
        let copy = try #require(try copied.agentProfileSnapshot())
        #expect(copy.model == draft.model && copy.revision == 1 && copy.id != identity)
        #expect(copy.tools == rebound.tools && copy.knowledgeReferences == rebound.knowledgeReferences)
        #expect(copy.presentationProfileID == rebound.presentationProfileID)
    }

    @Test(arguments: ["fallback-model", "fallback-model_repeat_00000000-0000-0000-0000-000000000002", "fallback-model_hanlin"])
    func fallbackPickerPreservesProviderAndCanonicalReferenceAfterReload(rawModel: String) throws {
        let container = try database(), context = container.mainContext
        let primary = base(), otherProvider = base(rawModel, company: "OTHER_TEST", position: 1)
        let fallback = base(rawModel, company: "FALLBACK_TEST", position: 2)
        context.insert(primary); context.insert(otherProvider); context.insert(fallback)
        var original = profile(primary)
        // Earlier editor versions saved the raw row name in fallback references.
        original.runtime.fallbackModel = .init(provider: "FALLBACK_TEST", modelID: rawModel)
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: primary,
            position: 3, context: context)
        context.insert(row); try context.save()
        let rowID = row.id, rowName = row.name, fallbackID = fallback.id

        let reader = ModelContext(container)
        let models = try reader.fetch(FetchDescriptor<AllModels>())
        let loaded = try #require(models.first { $0.id == rowID })
        let loadedPrimary = try #require(models.first { $0.id == primary.id })
        let loadedFallback = try #require(models.first { $0.id == fallbackID })
        let loadedOtherProvider = try #require(models.first { $0.id == otherProvider.id })
        var draft = try #require(try loaded.agentProfileSnapshot())
        let selection = HanlinAgentEditorFallbackModelSelection.binding(
            reference: Binding(get: { draft.runtime.fallbackModel }, set: { draft.runtime.fallbackModel = $0 }),
            models: [loadedOtherProvider, loadedFallback, loadedPrimary, loaded])
        #expect(selection.wrappedValue == fallbackID)
        #expect(draft.runtime.fallbackModel?.modelID == rawModel)
        selection.wrappedValue = fallbackID
        let canonical = HanlinModelReference(provider: "FALLBACK_TEST", modelID: "fallback-model")
        #expect(draft.runtime.fallbackModel == canonical)
        try HanlinAgentEditorPersistence.save(profile: draft, row: loaded, base: loadedPrimary,
            copyBase: nil, copyPosition: 4, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: reader)

        let reloadedModels = try ModelContext(container).fetch(FetchDescriptor<AllModels>())
        let saved = try #require(reloadedModels.first { $0.id == rowID })
        var reopened = try #require(try saved.agentProfileSnapshot())
        let restoredSelection = HanlinAgentEditorFallbackModelSelection.binding(
            reference: Binding(get: { reopened.runtime.fallbackModel }, set: { reopened.runtime.fallbackModel = $0 }),
            models: reloadedModels)
        #expect(reopened.id == rowID && reopened.revision == 2)
        #expect(reopened.runtime.fallbackModel == canonical)
        #expect(restoredSelection.wrappedValue == fallbackID)
        #expect(saved.name == rowName)
        #expect(reloadedModels.first { $0.id == fallbackID }?.name == rawModel)
        #expect(reloadedModels.first { $0.id == otherProvider.id }?.name == rawModel)
        restoredSelection.wrappedValue = nil
        #expect(reopened.runtime.fallbackModel == nil && restoredSelection.wrappedValue == nil)
        #expect(try saved.agentProfileSnapshot()?.runtime.fallbackModel == canonical)
    }

    @Test func versionMetadataChangeStagesDirtyDraftAndPreservesItsNoteAndSource() throws {
        let container = try database(), context = container.mainContext
        let base = base(), original = profile(base)
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let source = HanlinAgentAuthoringSource(conversationID: UUID(), responseRowID: UUID(),
            uiRunID: UUID(), canonicalRunID: UUID(), model: original.model)
        var savedDraft = original; savedDraft.summary = "Previously saved draft"
        try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: savedDraft, source: source)
            try history.setState(.published, for: current.revision, current: current, note: "Keep the review note")
        }
        try context.save()
        let before = try row.agentVersionHistory()
        let reviewed = HanlinAgentEditorHistorySelection(current: original, history: before)
        var dirty = savedDraft; dirty.instructions = "Unsaved form input"
        let staged = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: dirty, lastPersistedProfile: savedDraft, row: row, selection: reviewed,
            editorHistoryRevision: before.revision, editorDraftRevision: before.draft?.revision, context: context)
        #expect(try row.agentProfileSnapshot() == original)
        #expect(staged.draft?.id == before.draft?.id && staged.draft?.source == source)
        #expect(staged.draft?.revision == 2 && staged.draft?.baseProfileRevision == original.revision)
        // The production UI invokes the SDK facade. This partial-schema fixture
        // exercises the same original row mutation without installing a process runtime.
        try row.updateAgentVersionHistory(expectedRevision: staged.revision) { history, current in
            try history.setState(.archived, for: current.revision, current: current,
                note: staged.metadata(for: current.revision)?.note ?? "")
        }
        try context.save()
        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let updated = try reopened.agentVersionHistory()
        #expect(try reopened.agentProfileSnapshot() == original)
        #expect(updated.draft == staged.draft && updated.metadata(for: 1)?.note == "Keep the review note")
        #expect(updated.metadata(for: 1)?.state == .archived)
        var furtherEdit = dirty; furtherEdit.summary = "Further editor input"
        let bytes = row.agentProfileHistoryJSON
        let freshReview = HanlinAgentEditorHistorySelection(current: original, history: updated)
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinAgentEditorPersistence.prepareVersionChange(profile: furtherEdit, lastPersistedProfile: dirty,
                row: row, selection: reviewed, editorHistoryRevision: updated.revision,
                editorDraftRevision: updated.draft?.revision, context: context)
        }
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinAgentEditorPersistence.prepareVersionChange(profile: furtherEdit, lastPersistedProfile: dirty,
                row: row, selection: freshReview, editorHistoryRevision: staged.revision,
                editorDraftRevision: staged.draft?.revision, context: context)
        }
        #expect(row.agentProfileHistoryJSON == bytes)
        let continued = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: furtherEdit, lastPersistedProfile: dirty, row: row, selection: freshReview,
            editorHistoryRevision: updated.revision, editorDraftRevision: updated.draft?.revision, context: context)
        #expect(continued.draft?.id == updated.draft?.id && continued.draft?.source == source)
        #expect(continued.draft?.profile == furtherEdit && continued.metadata(for: 1)?.note == "Keep the review note")
    }

    @Test(arguments: [false, true])
    func reviewedEqualContentRestoreRecordsLineageAndPreservesTheOriginalDraft(hasDraft: Bool) throws {
        let container = try database(), context = container.mainContext
        let base = base(), original = profile(base)
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let source = HanlinAgentAuthoringSource(conversationID: UUID(), responseRowID: UUID(),
            uiRunID: UUID(), canonicalRunID: UUID(), model: original.model)
        try row.setAgentProfile(original, in: context, source: source); try context.save()
        let current = try #require(try row.agentProfileSnapshot())
        let unchanged = try HanlinAgentProfileDiff.compare(original, current)
        #expect(current.revision == 2 && unchanged.changes.isEmpty)
        var editable = current
        if hasDraft {
            editable.summary = "Retained editor draft"
            _ = try HanlinAgentEditorPersistence.stageDraft(editable, row: row,
                expectedHistoryRevision: row.agentVersionHistory().revision,
                expectedDraftRevision: nil, context: context)
        }
        let before = try row.agentVersionHistory()
        let reviewed = HanlinAgentEditorHistorySelection(current: current, history: before)
        let staged = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: editable, lastPersistedProfile: editable, row: row, selection: reviewed,
            editorHistoryRevision: before.revision, editorDraftRevision: before.draft?.revision, context: context)
        #expect(staged == before)
        try row.restoreAgentProfile(revision: 1); try context.save()
        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let restored = try #require(try reopened.agentProfileSnapshot()), history = try reopened.agentVersionHistory()
        let comparison = try HanlinAgentProfileDiff.compare(original, restored)
        #expect(restored.revision == 3 && comparison.changes.isEmpty)
        #expect(history.metadata(for: 3)?.restoredFromRevision == 1 && history.metadata(for: 3)?.source == nil)
        #expect(history.metadata(for: 2)?.source == source)
        #expect(history.snapshots.map(\.revision) == [1, 2])
        #expect(Array(history.snapshots.prefix(before.snapshots.count)) == before.snapshots)
        #expect(history.draft == before.draft)
        if hasDraft {
            #expect(history.draft?.profile == editable && history.draft?.baseProfileRevision == 2)
        } else {
            #expect(history.draft == nil)
        }
    }

    @Test(arguments: [false, true])
    func versionReviewRejectsAnotherWritersHistoryOrProfileBeforeStaging(changesProfile: Bool) throws {
        let container = try database(), context = container.mainContext
        let base = base(), original = profile(base)
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let other = ModelContext(container); other.autosaveEnabled = false
        let rows = try other.fetch(FetchDescriptor<AllModels>())
        let stale = try #require(rows.first { $0.id == row.id })
        let unrelated = try #require(rows.first { $0.id == base.id })
        let before = try stale.agentVersionHistory()
        let reviewed = HanlinAgentEditorHistorySelection(current: original, history: before)
        if changesProfile {
            var latest = original; latest.summary = "Another window saved this profile"
            try row.setAgentProfile(latest)
        } else {
            try row.updateAgentVersionHistory(expectedRevision: before.revision) { history, current in
                try history.setState(.published, for: current.revision, current: current, note: "Other window")
            }
        }
        try context.save()
        let storedProfile = row.agentProfileJSON, storedHistory = row.agentProfileHistoryJSON
        unrelated.displayName = "Keep this unrelated pending edit"
        var dirty = original; dirty.instructions = "Still unsaved in the stale editor"
        #expect(throws: HanlinHostError.storeConflict) {
            try HanlinAgentEditorPersistence.prepareVersionChange(profile: dirty, lastPersistedProfile: original,
                row: stale, selection: reviewed, editorHistoryRevision: before.revision,
                editorDraftRevision: before.draft?.revision, context: other)
        }
        #expect(row.agentProfileJSON == storedProfile && row.agentProfileHistoryJSON == storedHistory)
        #expect(unrelated.displayName == "Keep this unrelated pending edit" && other.hasChanges)
        #expect(try stale.agentVersionHistory().draft == nil)
    }

    @Test func versionReviewRejectsInterveningLocalAutosaveWithoutReplacingTheSavedDraft() throws {
        let container = try database(), context = container.mainContext
        let base = base(), original = profile(base)
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let reviewed = HanlinAgentEditorHistorySelection(current: original, history: try row.agentVersionHistory())
        var draft = original; draft.instructions = "Saved after comparison opened"
        let staged = try HanlinAgentEditorPersistence.stageDraft(draft, row: row,
            expectedHistoryRevision: reviewed.historyRevision, expectedDraftRevision: nil, context: context)
        var dirty = draft; dirty.summary = "New unsaved input"
        let bytes = row.agentProfileHistoryJSON
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinAgentEditorPersistence.prepareVersionChange(profile: dirty, lastPersistedProfile: draft,
                row: row, selection: reviewed, editorHistoryRevision: staged.revision,
                editorDraftRevision: staged.draft?.revision, context: context)
        }
        #expect(row.agentProfileHistoryJSON == bytes)
        #expect(try row.agentVersionHistory().draft == staged.draft && row.agentProfileSnapshot() == original)
    }

    @Test func failedVersionActionKeepsTheSuccessfullyStagedEditorDraft() throws {
        let container = try database(), context = container.mainContext
        let base = base(), original = profile(base)
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: original, base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let before = try row.agentVersionHistory()
        let reviewed = HanlinAgentEditorHistorySelection(current: original, history: before)
        var dirty = original; dirty.instructions = "Retain this input even if the action fails"
        let staged = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: dirty, lastPersistedProfile: original, row: row, selection: reviewed,
            editorHistoryRevision: before.revision, editorDraftRevision: nil, context: context)
        #expect(throws: HanlinAgentProfileError.missingRevision(99)) {
            try row.restoreAgentProfile(revision: 99)
        }
        let reopened = try #require(ModelContext(container).fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let durable = try reopened.agentVersionHistory()
        #expect(durable == staged && durable.draft?.profile == dirty)
        #expect(try reopened.agentProfileSnapshot() == original)
        let freshReview = HanlinAgentEditorHistorySelection(current: original, history: staged)
        let preparedAgain = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: dirty, lastPersistedProfile: dirty, row: row, selection: freshReview,
            editorHistoryRevision: staged.revision, editorDraftRevision: staged.draft?.revision, context: context)
        #expect(preparedAgain == staged)
    }

    @Test func failedCopyPreservesEarlierStagedProfileWriterAndUnrelatedEdits() throws {
        let container = try database(), context = container.mainContext
        let base = base(), unrelated = self.base("unrelated")
        context.insert(base); context.insert(unrelated); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile(base), base: base, position: 2, context: context)
        context.insert(row); try context.save()
        var earlier = try #require(try row.agentProfileSnapshot())
        earlier.summary = "Earlier unsaved edit"
        try row.setAgentProfile(earlier)
        unrelated.displayName = "Unrelated unsaved edit"
        let staged = try #require(try row.agentProfileSnapshot())
        let bytes = row.agentProfileJSON, history = row.agentProfileHistoryJSON
        var rejected = staged
        rejected.summary = "This edit must roll back when copying fails"
        let invalidCopyBase = self.base("", company: "")
        #expect(throws: HanlinAgentProfileError.self) {
            try HanlinAgentEditorPersistence.save(profile: rejected, row: row, base: base,
                copyBase: invalidCopyBase, copyPosition: 3, cacheMutation: .preserve,
                cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        }
        #expect(row.agentProfileJSON == bytes && row.agentProfileHistoryJSON == history)
        #expect(unrelated.displayName == "Unrelated unsaved edit" && context.hasChanges)
        var recovered = try #require(try row.agentProfileSnapshot())
        recovered.summary = "Committed after failed copy"
        try HanlinAgentEditorPersistence.save(profile: recovered, row: row, base: base,
            copyBase: nil, copyPosition: 3, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
        let saved = try #require(try row.agentProfileSnapshot())
        #expect(saved.summary == recovered.summary && saved.revision == staged.revision + 1)
        #expect(try ModelContext(container).fetch(FetchDescriptor<AllModels>()).filter { $0.identity == "agent" }.count == 1)
    }

    @Test func existingEditorDraftReopensWithoutApplyingLiveProfileAndSaveConsumesIt() throws {
        let container = try database(), context = container.mainContext
        let base = base()
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile(base), base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let original = try #require(try row.agentProfileSnapshot())
        var draft = original; draft.instructions = "Persisted editor draft, not live"
        let staged = try HanlinAgentEditorPersistence.stageDraft(draft, row: row,
            expectedHistoryRevision: row.agentVersionHistory().revision, expectedDraftRevision: nil, context: context)
        #expect(try row.agentProfileSnapshot() == original)
        #expect(staged.draft?.profile == draft && staged.snapshots.isEmpty)

        let reopenedContext = ModelContext(container)
        let reopened = try #require(reopenedContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let history = try reopened.agentVersionHistory()
        let reopenedDraft = try #require(history.draft)
        #expect(reopenedDraft.profile == draft && reopenedDraft.id == staged.draft?.id)
        #expect(try reopened.agentProfileSnapshot() == original)
        try HanlinAgentEditorPersistence.save(profile: reopenedDraft.profile, row: reopened, base: nil,
            copyBase: nil, copyPosition: 2, cacheMutation: .preserve, cachePolicyJSON: nil, copyCachePolicyJSON: nil,
            draftHistoryRevision: history.revision, draftRevision: reopenedDraft.revision, context: reopenedContext)
        #expect(try reopened.agentVersionHistory().draft == nil)
        #expect(try reopened.agentProfileSnapshot()?.instructions == draft.instructions)
        #expect(try reopened.agentProfileSnapshot()?.revision == original.revision + 1)
        #expect(try reopened.agentVersionHistory().snapshots == [original])
    }

    @Test func staleEditorCannotReplaceOrDiscardAnotherWindowsSavedDraft() throws {
        let container = try database(), context = container.mainContext
        let base = base()
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile(base), base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let otherContext = ModelContext(container)
        let other = try #require(otherContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let original = try #require(try row.agentProfileSnapshot())
        let originalHistory = try other.agentVersionHistory()
        var draft = original; draft.summary = "First window"
        let saved = try HanlinAgentEditorPersistence.stageDraft(draft, row: row,
            expectedHistoryRevision: originalHistory.revision, expectedDraftRevision: nil, context: context)
        var stale = original; stale.summary = "Stale second window"
        #expect(throws: (any Error).self) {
            _ = try HanlinAgentEditorPersistence.stageDraft(stale, row: other,
                expectedHistoryRevision: originalHistory.revision, expectedDraftRevision: nil, context: otherContext)
        }
        #expect(throws: (any Error).self) {
            _ = try HanlinAgentEditorPersistence.discardDraft(row: other, expectedHistoryRevision: originalHistory.revision,
                expectedDraftRevision: 1, context: otherContext)
        }
        let freshContext = ModelContext(container)
        let fresh = try #require(freshContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        #expect(try fresh.agentVersionHistory() == saved)
        let discarded = try HanlinAgentEditorPersistence.discardDraft(row: row, expectedHistoryRevision: saved.revision,
            expectedDraftRevision: #require(saved.draft).revision, context: context)
        #expect(discarded.draft == nil && discarded.snapshots.isEmpty)
        #expect(try row.agentProfileSnapshot() == original)
    }

    @Test func failedCopyAfterDraftCommitRestoresExactDraftForRetry() throws {
        let container = try database(), context = container.mainContext
        let base = base()
        context.insert(base); try context.save()
        let row = try HanlinAgentEditorPersistence.makeRow(profile: profile(base), base: base, position: 1, context: context)
        context.insert(row); try context.save()
        let original = try #require(try row.agentProfileSnapshot())
        var draft = original; draft.summary = "Saved draft"
        let history = try HanlinAgentEditorPersistence.stageDraft(draft, row: row,
            expectedHistoryRevision: row.agentVersionHistory().revision, expectedDraftRevision: nil, context: context)
        let savedDraft = try #require(history.draft)
        #expect(throws: HanlinAgentProfileError.self) {
            try HanlinAgentEditorPersistence.save(profile: savedDraft.profile, row: row, base: base,
                copyBase: self.base("", company: ""), copyPosition: 2, cacheMutation: .preserve,
                cachePolicyJSON: nil, copyCachePolicyJSON: nil,
                draftHistoryRevision: history.revision, draftRevision: savedDraft.revision, context: context)
        }
        #expect(try row.agentVersionHistory() == history && row.agentProfileSnapshot() == original)
        try HanlinAgentEditorPersistence.save(profile: savedDraft.profile, row: row, base: base,
            copyBase: nil, copyPosition: 2, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil,
            draftHistoryRevision: history.revision, draftRevision: savedDraft.revision, context: context)
        #expect(try row.agentVersionHistory().draft == nil)
        #expect(try row.agentProfileSnapshot()?.summary == draft.summary)
    }

    @Test func explicitAgentSelectionPinsNewShellAndDoesNotRewriteHistory() throws {
        let container = try database(), context = container.mainContext
        let defaultModel = base("first-model"), selectedBase = base("selected-model", position: 1)
        let agent = try HanlinAgentEditorPersistence.makeRow(profile: profile(selectedBase), base: selectedBase, position: 2, context: context)
        context.insert(defaultModel); context.insert(selectedBase); context.insert(agent)
        context.insert(APIKeys(company: "EDITOR_TEST", key: "unit-test-noncredential", isHidden: false, from: .custom))
        try context.save()
        let first = try HanlinConversationCreation.create(in: context, modelID: agent.id)
        let firstBytes = try #require(first.presentationAssignmentData)
        let firstAssignment = try JSONDecoder().decode(ConversationPresentationAssignment.self, from: firstBytes)
        #expect(firstAssignment.profile == .init("hanlin.research", version: 1))
        #expect(firstAssignment.conversationID == first.id)
        #expect(first.messages?.isEmpty ?? true)
        let ordered = try context.fetch(FetchDescriptor<AllModels>(sortBy: [SortDescriptor(\AllModels.position)]))
        #expect(ordered[try #require(first.useModel)].id == agent.id)

        let selectedSnapshot = try agent.agentProfileSnapshot()
        var updated = try #require(selectedSnapshot)
        updated.presentationProfileID = "hanlin.standard"
        try agent.setAgentProfile(updated); try context.save()
        let second = try HanlinConversationCreation.create(in: context, modelID: agent.id)
        let secondAssignment = try JSONDecoder().decode(ConversationPresentationAssignment.self,
            from: #require(second.presentationAssignmentData))
        #expect(secondAssignment.profile.id == "hanlin.standard")
        #expect(first.presentationAssignmentData == firstBytes)
        #expect(try context.fetch(FetchDescriptor<ChatMessages>()).isEmpty)
    }

    @Test func explicitAndHistoricalPresentationsAreNeverReassigned() throws {
        let container = try database(), context = container.mainContext
        let selected = profile(base())
        let explicit = ChatRecords(name: "Explicit presentation", type: "chat")
        let id = try #require(explicit.id)
        explicit.presentationAssignmentData = try JSONEncoder().encode(
            ConversationPresentationAssignment(conversationID: id, profile: .init("hanlin.standard")))
        let original = explicit.presentationAssignmentData
        try HanlinAgentPresentation.applyToNewConversation(explicit, profile: selected, context: context)
        #expect(explicit.presentationAssignmentData == original)
        let history = ChatRecords(name: "Existing history", type: "chat")
        history.messages = [ChatMessages(role: "user", text: "Preserve this message", record: history)]
        try HanlinAgentPresentation.applyToNewConversation(history, profile: selected, context: context)
        #expect(history.presentationAssignmentData == nil && history.messages?.count == 1)
        let persisted = ChatRecords(name: "Existing empty conversation", type: "chat")
        context.insert(persisted); try context.save()
        try HanlinAgentPresentation.applyToNewConversation(persisted, profile: selected, context: context)
        #expect(persisted.presentationAssignmentData == nil)
    }

    @Test func unknownExplicitModelDoesNotSilentlySelectAnother() throws {
        let model = base()
        let provider = APIKeys(company: "EDITOR_TEST", key: "unit-test-noncredential", isHidden: false, from: .custom)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [model], providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: UUID()) == nil)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [model], providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: model.id) == 0)
        provider.isHidden = true
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: [model], providers: [provider],
            nativeAvailable: false, downloadedLocalModels: [], selectedModelID: model.id) == nil)
    }
}
