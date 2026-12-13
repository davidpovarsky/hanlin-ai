import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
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

    @Test func explicitRetainedResolutionPreservesOneCurrentCatalogAndExactOriginalBytes() throws {
        let (container, row, original) = try fixture()
        var changed = original
        changed.instructions = "Current revision only"
        changed.toolExports = [.init(id: "current", title: "Current action")]
        try row.setAgentProfile(changed); try container.mainContext.save()
        let current = try #require(try row.agentProfileSnapshot())
        let profiles = try HanlinAgentAssistantToolExports.profiles(in: container.mainContext)
        let beforeHistory = row.agentProfileHistoryJSON
        let selected = try HanlinAgentAssistantToolExports.resolveSavedProfile(
            .init(agentID: original.id, revision: 1), availableProfiles: profiles, context: container.mainContext)
        #expect(selected == original && selected.revision == 1 && current.revision == 2)
        #expect(profiles == [current])
        #expect(HanlinAgentAssistantToolExports.descriptors(profiles: profiles)
            .allSatisfy { $0.reference.revision != "1" })
        #expect(try row.agentProfileSnapshot() == current && row.agentProfileHistoryJSON == beforeHistory)
        #expect(try HanlinAgentAssistantToolExports.resolveSavedProfile(.init(agentID: original.id),
            availableProfiles: profiles, context: container.mainContext) == current)
    }

    @Test func retainedCapabilitySessionRequiresFactoryBindingAndRevokesWhenCurrentChanges() throws {
        let (container, row, original) = try fixture()
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let current = try #require(try row.agentProfileSnapshot())
        let session = AssistantCapabilitySession(isTemporaryChat: true, agentProfile: original,
            availableAgentProfiles: [current])
        #expect(throws: HanlinHostError.staleContext) {
            try session.requireAgentProfile(original, context: container.mainContext)
        }
        try session.bindRetainedAgentAuthority(current, context: container.mainContext)
        try session.requireAgentProfile(original, context: container.mainContext)
        #expect(throws: HanlinHostError.staleContext) {
            try session.bindRetainedAgentAuthority(current, context: container.mainContext)
        }
        var third = current; third.instructions = "Changed live authority"
        try row.setAgentProfile(third); try container.mainContext.save()
        #expect(throws: HanlinHostError.staleContext) {
            try session.requireAgentProfile(original, context: container.mainContext)
        }
        #expect(try row.agentVersionHistory().profile(revision: 1,
            current: #require(try row.agentProfileSnapshot())) == original)
    }

    @Test func retainedAuthorityCannotUseACachedRowAfterAnotherContextAdvancesIt() throws {
        let (container, row, original) = try fixture()
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let current = try #require(try row.agentProfileSnapshot())
        let other = ModelContext(container); other.autosaveEnabled = false
        let stored = try #require(other.fetch(FetchDescriptor<AllModels>()).first { $0.id == original.id })
        var third = current; third.name = "Third in another context"
        try stored.setAgentProfile(third); try other.save()
        #expect(throws: (any Error).self) {
            try HanlinAgentAssistantToolExports.requireSelected(original, current: current,
                context: container.mainContext)
        }
    }

    @Test func aRetainedRevisionNumberCannotAuthorizeAlteredProfileBytes() throws {
        let (container, row, original) = try fixture()
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let current = try #require(try row.agentProfileSnapshot())
        var forged = original; forged.instructions = "Not in the original retained snapshot"
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinAgentAssistantToolExports.requireSelected(forged, current: current,
                context: container.mainContext)
        }
        #expect(throws: HanlinAgentProfileError.missingRevision(99)) {
            try HanlinAgentAssistantToolExports.resolveSavedProfile(
                .init(agentID: original.id, revision: 99), availableProfiles: [current],
                context: container.mainContext)
        }
    }

    @Test func deletedOriginalRowCannotBeRecoveredIntoExecutionByItsRetainedSnapshot() throws {
        let (container, row, original) = try fixture()
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try container.mainContext.save()
        let current = try #require(try row.agentProfileSnapshot())
        container.mainContext.delete(row); try container.mainContext.save()
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinAgentAssistantToolExports.resolveSavedProfile(
                .init(agentID: original.id, revision: 1), availableProfiles: [current],
                context: container.mainContext)
        }
    }


    private func savedParent(children: [HanlinAgentChildReference],
                             context: ModelContext) throws -> HanlinAgentProfile {
        let parent = HanlinAgentProfile(name: "Parent", model: .init(provider: "fixture", modelID: "base"),
            children: children)
        let row = AllModels(id: parent.id, name: "base_agent_" + parent.id.uuidString,
            displayName: parent.name, identity: "agent", position: 2, company: "fixture")
        try row.setAgentProfile(parent, in: context)
        context.insert(row); try context.save()
        return try #require(try row.agentProfileSnapshot())
    }

    private func hostSession(conversationID: UUID = UUID()) throws -> HanlinHostSession {
        .init(conversationID: conversationID, context: .init(
            namespace: try .init(app: "agent-version-tests", account: "fixture",
                                 workspace: "isolated", space: UUID().uuidString),
            sceneID: UUID(), generation: UUID()))
    }

    @Test(arguments: ["retained", "current", "unversioned", "unconfigured"])
    func directSavedChildToolUsesOnlyParentsPinnedRevision(selection: String) async throws {
        let (container, row, original) = try fixture()
        let context = container.mainContext
        var next = original; next.instructions = "Current configuration"
        try row.setAgentProfile(next); try context.save()
        let current = try #require(try row.agentProfileSnapshot())
        let children: [HanlinAgentChildReference]
        switch selection {
        case "retained": children = [.init(agentID: original.id, revision: original.revision)]
        case "current": children = [.init(agentID: original.id, revision: current.revision)]
        case "unversioned": children = [.init(agentID: original.id)]
        default: children = []
        }
        let parent = try savedParent(children: children, context: context)
        let before = row.agentProfileHistoryJSON
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: directory), agentProfile: parent,
            availableAgentProfiles: [current])
        let captured = VersionDelegationCapture()
        capabilities.delegateAgents = { requests in
            captured.requests = requests
            // This fixture observes the real tool's selection boundary. The original
            // Coordinator/session execution is covered separately by native SDK tests.
            return requests.map { .init(delegationID: $0.id, profile: $0.profile,
                parentToolCallID: $0.parentToolCallID, outcome: .completed, text: "selection fixture") }
        }
        let tool = try #require(HanlinAgentAssistantToolExports.tools(profiles: [current])
            .first { $0.name == HanlinAgentAssistantToolExports.delegationName })
        // A model-supplied revision field cannot create a retained authority.
        let wire = """
        {"agents":[{"agent_id":"\(original.id.uuidString)","task":"Select original child","revision":1}]}
        """
        let result = await tool.execute(argumentsJSON: wire, context: .init(localeIdentifier: "en",
            modelContext: context, toolCallID: "version-selection", capabilitySession: capabilities))
        let selected = try #require(captured.requests.first)
        #expect(captured.requests.count == 1 && result.outcome == .succeeded)
        #expect(selected.profile == (selection == "retained" ? original : current))
        #expect(selected.parentToolCallID == "version-selection")
        #expect(try row.agentProfileSnapshot() == current && row.agentProfileHistoryJSON == before)
        #expect(try HanlinAgentAssistantToolExports.profiles(in: context)
            .filter { $0.id == original.id } == [current])
    }

    @Test(arguments: ["missing", "advanced", "deleted", "unavailable", "ambiguous"])
    func directSavedChildToolRejectsMissingOrStaleHistory(reason: String) async throws {
        let (container, row, original) = try fixture()
        let context = container.mainContext
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try context.save()
        let current = try #require(try row.agentProfileSnapshot())
        let parent = try savedParent(children: [.init(agentID: original.id,
            revision: reason == "missing" ? 99 : original.revision)], context: context)
        var available = [current]
        if reason == "advanced" {
            let other = ModelContext(container); other.autosaveEnabled = false
            let stored = try #require(other.fetch(FetchDescriptor<AllModels>())
                .first { $0.id == original.id })
            var third = current; third.instructions = "Changed durable authority"
            try stored.setAgentProfile(third); try other.save()
        } else if reason == "deleted" {
            context.delete(row); try context.save()
        } else if reason == "unavailable" {
            available = []
        } else if reason == "ambiguous" {
            available = [current, current]
        }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: directory), agentProfile: parent,
            availableAgentProfiles: available)
        let captured = VersionDelegationCapture()
        capabilities.delegateAgents = { requests in captured.requests = requests; return [] }
        let tool = try #require(HanlinAgentAssistantToolExports.tools(profiles: [current])
            .first { $0.name == HanlinAgentAssistantToolExports.delegationName })
        let result = await tool.execute(argumentsJSON: """
            {"agents":[{"agent_id":"\(original.id.uuidString)","task":"Must not execute stale child"}]}
            """, context: .init(localeIdentifier: "en", modelContext: context,
                toolCallID: "version-denied", capabilitySession: capabilities))
        #expect(result.outcome == .failed && captured.requests.isEmpty)
    }

    @Test func retainedHostOperationRequiresItsOriginalBoundSession() throws {
        let (container, row, original) = try fixture()
        let context = container.mainContext
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try context.save()
        let current = try #require(try row.agentProfileSnapshot())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: directory), agentProfile: original,
            availableAgentProfiles: [current])
        let owner = try hostSession()
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(original, current: current,
                parent: owner, context: context)
        }
        try capabilities.bindRetainedAgentAuthority(current, context: context)
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(original, current: current,
                parent: owner, context: context)
        }
        try capabilities.bindHostSession(owner)
        try capabilities.requireRetainedHostOperation(original, current: current,
            parent: owner, context: context)
        let foreign = HanlinHostSession(conversationID: owner.conversationID, context: .init(
            namespace: owner.context.namespace, sceneID: owner.context.sceneID, generation: UUID()))
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(original, current: current,
                parent: foreign, context: context)
        }
        var forged = original; forged.instructions = "Not the admitted owner"
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(forged, current: current,
                parent: owner, context: context)
        }
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(original, current: original,
                parent: owner, context: context)
        }
        #expect(capabilities.hostSession == owner && capabilities.retainedAgentAuthority == current)
        #expect(try row.agentProfileSnapshot() == current)
        #expect(try row.agentVersionHistory().profile(revision: 1, current: current) == original)
    }

    @Test(arguments: ["advanced", "deleted"])
    func retainedHostOperationRevokesWhenDurableAuthorityChanges(change: String) throws {
        let (container, row, original) = try fixture()
        let context = container.mainContext
        var next = original; next.name = "Second"
        try row.setAgentProfile(next); try context.save()
        let current = try #require(try row.agentProfileSnapshot())
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: directory), agentProfile: original,
            availableAgentProfiles: [current])
        try capabilities.bindRetainedAgentAuthority(current, context: context)
        let owner = try hostSession()
        try capabilities.bindHostSession(owner)
        try capabilities.requireRetainedHostOperation(original, current: current,
            parent: owner, context: context)
        let other = ModelContext(container); other.autosaveEnabled = false
        let stored = try #require(other.fetch(FetchDescriptor<AllModels>()).first { $0.id == original.id })
        if change == "deleted" {
            other.delete(stored)
        } else {
            var third = current; third.name = "Third"
            try stored.setAgentProfile(third)
        }
        try other.save()
        #expect(throws: HanlinHostError.staleContext) {
            try capabilities.requireRetainedHostOperation(original, current: current,
                parent: owner, context: context)
        }
        #expect(capabilities.hostSession == owner && capabilities.retainedAgentAuthority == current)
    }

}

@MainActor
private final class VersionDelegationCapture {
    var requests: [HanlinAgentDelegationRequest] = []
}
