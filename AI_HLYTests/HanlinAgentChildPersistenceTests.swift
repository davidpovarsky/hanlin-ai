import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentChildPersistenceTests {
    private func database() throws -> ModelContainer {
        try ModelContainer(for: ChatRecords.self, AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
    private func namespace(_ id: UUID) throws -> HanlinConversationNamespace {
        try .init(app: "hanlin", account: "local-personal-library", workspace: "swiftdata", space: id.uuidString)
    }

    @Test func independentChildrenUseOneOriginalRowAndIndependentCAS() async throws {
        let container = try database(), context = container.mainContext
        let row = ChatRecords(name: "Original", type: "chat"), owner = try #require(row.id)
        context.insert(row); try context.save()
        let namespace = try namespace(owner), firstID = UUID(), secondID = UUID()
        let first = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: firstID)
        let second = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: secondID)
        let firstRecord = HanlinConversationRecord(namespace: namespace, conversationID: firstID, revision: 0, draft: "first")
        let secondRecord = HanlinConversationRecord(namespace: namespace, conversationID: secondID, revision: 0, draft: "second")
        async let saveFirst: Void = first.save(firstRecord, replacing: nil)
        async let saveSecond: Void = second.save(secondRecord, replacing: nil)
        try await saveFirst; try await saveSecond
        #expect(try await first.load(firstID, namespace: namespace) == firstRecord)
        #expect(try await second.load(secondID, namespace: namespace) == secondRecord)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
        #expect(row.agentSDKRecordData == nil && row.messages?.isEmpty != false)
        do { try await first.save(firstRecord, replacing: nil); Issue.record("Duplicate child create overwrote a receipt.") }
        catch { #expect(error as? HanlinHostError == .storeConflict) }
        let reopened = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: secondID)
        #expect(try await reopened.load(secondID, namespace: namespace) == secondRecord)
    }

    @Test(arguments: [false, true])
    func historyClearRevokesChildrenBeforeAndAfterTheirFirstWrite(hadRecord: Bool) async throws {
        let container = try database(), context = container.mainContext
        let row = ChatRecords(name: "Original", type: "chat"), owner = try #require(row.id), childID = UUID()
        context.insert(row); try context.save()
        let namespace = try namespace(owner)
        let parent = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false)
        let child = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: childID)
        if hadRecord {
            try await child.save(.init(namespace: namespace, conversationID: childID, revision: 0), replacing: nil)
        }
        let old = try await child.load(childID, namespace: namespace)
        _ = try parent.clearHistory(replacementText: "Cleared")
        do {
            try await child.save(.init(namespace: namespace, conversationID: childID,
                revision: old.map { $0.revision + 1 } ?? 0, draft: "Must not return"), replacing: old?.revision)
            Issue.record("A child resurrected cleared history.")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(row.agentChildSDKRecordsData == nil)
        #expect(row.messages?.count == 1 && row.messages?.first?.text == "Cleared")
    }

    @Test func firstProfileSaveIsRevisionOneAndRestoringCreatesANewRevision() throws {
        let container = try database(), context = container.mainContext
        let id = UUID()
        let row = AllModels(id: id, name: "base_agent_" + id.uuidString, displayName: "First", identity: "agent", position: nil, company: "fixture")
        var profile = HanlinAgentProfile(id: id, name: "First", model: .init(provider: "fixture", modelID: "base"))
        try row.setAgentProfile(profile)
        context.insert(row); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 1)
        profile.name = "Second"
        try row.setAgentProfile(profile); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 2)
        #expect(row.agentProfileHistory.first?.name == "First")
        try row.restoreAgentProfile(revision: 1); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 3)
        #expect(try row.agentProfileSnapshot()?.name == "First")
        #expect(row.agentProfileHistory.map(\.revision) == [1, 2])
    }

    @Test func executableSchemaValidationPrecedesAnyOriginalProfileMutation() throws {
        let id = UUID()
        let row = AllModels(id: id, name: "base_agent_" + id.uuidString, displayName: "Original", identity: "agent", position: nil, company: "fixture")
        var profile = HanlinAgentProfile(id: id, name: "Original", model: .init(provider: "fixture", modelID: "base"))
        try row.setAgentProfile(profile)
        let original = row.agentProfileJSON
        profile.name = "Invalid schema"
        profile.toolExports = [.init(id: "action", title: "Action", inputSchema: .object([
            "type": .string("object"), "properties": .string("must be an object")
        ]))]
        #expect(throws: (any Error).self) { try row.setAgentProfile(profile) }
        #expect(row.agentProfileJSON == original && row.displayName == "Original")
    }
}
