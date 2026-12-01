import Foundation
import HanlinHostContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor struct HanlinAgentVersionPersistenceTests {
    private func fixture() throws -> (ModelContainer, AllModels, HanlinAgentProfile) {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(
                "HanlinAgentVersionPersistence-\(UUID().uuidString)",
                isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
        let context = container.mainContext; context.autosaveEnabled = false
        let base = AllModels(name: "base", displayName: "Base", position: 0, company: "fixture",
            price: 2, supportsSearch: true, supportsMultimodal: true, supportsReasoning: true,
            supportReasoningChange: true, supportsToolUse: true)
        context.insert(base); try context.save()
        let profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "base"))
        let row = AllModels(id: profile.id, name: "base_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: 1, company: "fixture")
        try row.setAgentProfile(profile, in: context)
        context.insert(row); try context.save()
        return (container, row, profile)
    }

    @Test func draftSurvivesReopenAndCommitCreatesOneVersionInOriginalRow() throws {
        let (container, row, original) = try fixture()
        var draft = original; draft.instructions = "Edited but not live"
        let before = try row.agentVersionHistory()
        try row.updateAgentVersionHistory(expectedRevision: before.revision) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: draft)
        }
        try container.mainContext.save()
        #expect(try row.agentProfileSnapshot() == original)
        let reopenedContext = ModelContext(container); reopenedContext.autosaveEnabled = false
        let reopened = try #require(reopenedContext.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let history = try reopened.agentVersionHistory()
        #expect(history.draft?.profile == draft && history.snapshots.isEmpty)
        try reopened.commitAgentProfileDraft(expectedHistoryRevision: history.revision, expectedDraftRevision: 1)
        try reopenedContext.save()
        #expect(try reopened.agentProfileSnapshot()?.revision == 2)
        #expect(try reopened.agentProfileSnapshot()?.instructions == draft.instructions)
        #expect(try reopened.agentVersionHistory().draft == nil)
        #expect(try reopened.agentVersionHistory().snapshots == [original])
        #expect(try reopenedContext.fetch(FetchDescriptor<AllModels>()).filter { $0.identity == "agent" }.count == 1)
        #expect(reopened.supportsToolUse && reopened.supportsMultimodal && reopened.supportsReasoning && reopened.price == 2)
    }

    @Test func committedGenerationAndEqualContentRestoreKeepDistinctLineageAfterReopen() throws {
        let (container, row, original) = try fixture()
        let source = HanlinAgentAuthoringSource(conversationID: UUID(), responseRowID: UUID(),
            uiRunID: UUID(), canonicalRunID: UUID(), model: original.model)
        try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: original, source: source)
        }
        try row.commitAgentProfileDraft(expectedHistoryRevision: row.agentVersionHistory().revision, expectedDraftRevision: 1)
        try row.restoreAgentProfile(revision: 1)
        try container.mainContext.save()
        let reader = ModelContext(container)
        let stored = try #require(reader.fetch(FetchDescriptor<AllModels>()).first { $0.id == original.id })
        let history = try stored.agentVersionHistory()
        #expect(try stored.agentProfileSnapshot()?.revision == 3)
        #expect(history.snapshots.map(\.revision) == [1, 2])
        #expect(history.draft == nil && history.metadata(for: 2)?.source == source)
        #expect(history.metadata(for: 3)?.restoredFromRevision == 1)
        #expect(history.metadata(for: 1)?.source == nil && history.metadata(for: 3)?.source == nil)
    }

    @Test func invalidReviewedGenerationLeavesPriorDraftAndHistoryIntact() throws {
        let (container, row, original) = try fixture()
        var prior = original; prior.instructions = "Original draft"
        try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: prior)
        }
        try container.mainContext.save()
        let before = try row.agentVersionHistory()
        var invalid = original; invalid.name = ""
        #expect(throws: (any Error).self) {
            try row.applyGeneratedAgentProfile(invalid, source: nil,
                expectedHistoryRevision: before.revision, expectedDraftRevision: before.draft?.revision)
        }
        #expect(try row.agentVersionHistory() == before && row.agentProfileSnapshot() == original)
    }

    @Test func staleContextCannotOverwriteMetadataOrClearAnotherSavedDraft() throws {
        let (container, row, original) = try fixture()
        let other = ModelContext(container); other.autosaveEnabled = false
        let stale = try #require(other.fetch(FetchDescriptor<AllModels>()).first { $0.id == row.id })
        let expected = try stale.agentVersionHistory().revision
        try row.updateAgentVersionHistory(expectedRevision: expected) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: original)
            try history.setState(.published, for: current.revision, current: current)
        }
        try container.mainContext.save()
        let stored = row.agentProfileHistoryJSON
        #expect(throws: HanlinHostError.storeConflict) {
            try stale.updateAgentVersionHistory(expectedRevision: expected) { history, _ in history.draft = nil }
        }
        var edit = original; edit.name = "Stale overwrite"
        #expect(throws: HanlinHostError.storeConflict) { try stale.setAgentProfile(edit) }
        #expect(row.agentProfileHistoryJSON == stored)
    }

    @Test func archivedRestoreCreatesNewRevisionAndRetainsStaleDraftForComparison() throws {
        let (container, row, original) = try fixture()
        var draft = original; draft.summary = "Uncommitted review"
        try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, current in
            history.draft = .init(baseProfileRevision: current.revision, profile: draft)
            try history.setState(.archived, for: current.revision, current: current)
        }
        try container.mainContext.save()
        var next = original; next.instructions = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let before = try row.agentVersionHistory()
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try row.commitAgentProfileDraft(expectedHistoryRevision: before.revision, expectedDraftRevision: 1)
        }
        try row.restoreAgentProfile(revision: 1); try container.mainContext.save()
        let history = try row.agentVersionHistory()
        #expect(try row.agentProfileSnapshot()?.revision == 3)
        #expect(try row.agentProfileSnapshot()?.instructions == original.instructions)
        #expect(history.metadata(for: 1)?.state == .archived)
        #expect(history.snapshots.map(\.revision) == [1, 2] && history.draft?.profile == draft)
    }

    @Test func malformedHistoryAndAttemptedSnapshotMutationPreserveOriginalBytes() throws {
        let (container, row, original) = try fixture()
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let valid = row.agentProfileHistoryJSON
        #expect(throws: (any Error).self) {
            try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, _ in
                history.snapshots[0].instructions = "Rewrite evidence"
            }
        }
        #expect(row.agentProfileHistoryJSON == valid)
        row.agentProfileHistoryJSON = "{\"schemaVersion\":99}"
        try container.mainContext.save()
        let profileBytes = row.agentProfileJSON
        #expect(throws: (any Error).self) { try row.restoreAgentProfile(revision: 1) }
        #expect(row.agentProfileJSON == profileBytes && row.agentProfileHistoryJSON == "{\"schemaVersion\":99}")
    }

    @Test func exactPendingInsertCanBeConfiguredBeforeItsFirstSave() throws {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(
                "HanlinAgentVersionPersistence-\(UUID().uuidString)",
                isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
        let context = container.mainContext; context.autosaveEnabled = false
        var profile = HanlinAgentProfile(name: "First", model: .init(provider: "fixture", modelID: "base"))
        let row = AllModels(id: profile.id, name: "base", displayName: "Legacy draft", identity: "agent",
            position: 0, company: "fixture")
        context.insert(row)
        try row.setAgentProfile(profile)
        #expect(try row.agentProfileSnapshot()?.revision == 1)
        profile.name = "Second before save"
        try row.setAgentProfile(profile)
        try context.save()
        let reader = ModelContext(container)
        let originals = try reader.fetch(FetchDescriptor<AllModels>())
        let actual = try #require(originals.first { $0.id == profile.id })
        #expect(try actual.agentProfileSnapshot()?.revision == 2)
        #expect(try actual.agentVersionHistory().snapshots.map(\.name) == ["First"])
    }

    @Test func repeatedUnsavedEditsKeepOneVerifiedOriginalBaseline() throws {
        let (container, row, original) = try fixture()
        var first = original; first.name = "Second"
        try row.setAgentProfile(first)
        let stage = try row.agentProfileSnapshot()
        var second = try #require(stage); second.instructions = "Third"
        try row.setAgentProfile(second)
        try row.updateAgentVersionHistory(expectedRevision: row.agentVersionHistory().revision) { history, current in
            try history.setState(.published, for: current.revision, current: current)
        }
        try container.mainContext.save()
        let reader = ModelContext(container)
        let originals = try reader.fetch(FetchDescriptor<AllModels>())
        let actual = try #require(originals.first { $0.id == row.id })
        #expect(try actual.agentProfileSnapshot()?.revision == 3)
        #expect(try actual.agentVersionHistory().snapshots.map(\.revision) == [1, 2])
        #expect(try actual.agentVersionHistory().latestPublishedRevision == 3)
        let actualSnapshot = try actual.agentProfileSnapshot()
        var fourth = try #require(actualSnapshot); fourth.summary = "After commit"
        try actual.setAgentProfile(fourth); try reader.save()
        #expect(try actual.agentProfileSnapshot()?.revision == 4)
    }

    @Test(arguments: [false, true])
    func stagedEditsCannotAdoptAnExternalChangeOrDelete(deleted: Bool) throws {
        let (container, row, original) = try fixture()
        let other = ModelContext(container); other.autosaveEnabled = false
        let originals = try other.fetch(FetchDescriptor<AllModels>())
        let external = try #require(originals.first { $0.id == row.id })
        var staged = original; staged.name = "Unsaved local"
        try row.setAgentProfile(staged)
        if deleted { other.delete(external) }
        else {
            var externalEdit = original; externalEdit.name = "Actual external save"
            try external.setAgentProfile(externalEdit)
        }
        try other.save()
        let localValue = try row.agentProfileSnapshot()
        var next = try #require(localValue); next.instructions = "Must not overwrite"
        #expect(throws: (any Error).self) { try row.setAgentProfile(next) }
        let reader = ModelContext(container)
        let actual = try reader.fetch(FetchDescriptor<AllModels>()).filter { $0.id == row.id }
        if deleted { #expect(actual.isEmpty) }
        else { #expect(try actual.first?.agentProfileSnapshot()?.name == "Actual external save") }
    }

    @Test func pendingDuplicateOrDeletedRowNeverGainsCreateAuthority() throws {
        let (container, originalRow, profile) = try fixture()
        let context = container.mainContext
        let duplicate = AllModels(id: profile.id, name: "base", displayName: "Duplicate", identity: "agent",
            position: 2, company: "fixture")
        context.insert(duplicate)
        #expect(throws: HanlinHostError.storeConflict) { try duplicate.setAgentProfile(profile) }
        context.delete(duplicate)
        context.delete(originalRow)
        #expect(throws: (any Error).self) { try originalRow.setAgentProfile(profile) }
    }
}
