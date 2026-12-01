import Foundation
import SwiftData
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
