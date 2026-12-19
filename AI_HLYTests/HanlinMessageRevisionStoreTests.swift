import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Message revision persistence")
struct HanlinMessageRevisionStoreTests {
    @Test func reopenKeepsActiveBranchIsolatedAndRestoresOriginalValues() throws {
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let record = ChatRecords(name: "Revisions", type: "chat")
        context.insert(record)
        let user = ChatMessages(role: "user", text: "ישן\nOld", timestamp: .distantPast, record: record)
        let answer = ChatMessages(role: "assistant", text: "old answer", timestamp: .init(timeIntervalSince1970: 1), record: record)
        user.documents = ["file:///example.pdf"]
        user.images = Data([1, 2])
        user.quoteAttachmentsData = Data([3, 4])
        context.insert(user)
        context.insert(answer)
        try context.save()
        let originalID = user.id
        let stamp = try #require(HanlinMessageRevisionStamp(user, record))
        let edit = HanlinMessageRevisionEdit(source: user, text: "חדש\nNew", stamp: stamp)
        let plan = try HanlinMessageRevisions.prepare(edit, record: record, modelName: "Model", modelDisplayName: nil)
        #expect(plan.requestHistory.map(\.id) == [plan.user.id])
        #expect(plan.user.documents == user.documents)
        #expect(plan.user.quoteAttachmentsData == user.quoteAttachmentsData)
        let scope = HanlinApplicationLegacyWriteAuthority.capture(for: record, in: context)
        let response = ChatMessages(role: "assistant", text: "new answer")
        try HanlinMessageRevisions.commit(plan, assistant: response, record: record, context: context,
                                          temporary: false, scope: scope)
        let reopened = ModelContext(container)
        reopened.autosaveEnabled = false
        let saved = try #require(try reopened.fetch(FetchDescriptor<ChatRecords>()).first)
        let rows = HanlinMessageRevisions.ordered(saved)
        #expect(rows.map(\.text) == ["חדש\nNew", "new answer"])
        #expect(try reopened.fetchCount(FetchDescriptor<ChatMessages>()) == 2)
        let metadata = try #require(saved.revisionGraphData)
        let graph = try PropertyListDecoder().decode(HanlinMessageRevisionGraph.self, from: metadata)
        let first = try #require(graph.choices(for: rows[0].id).first)
        let target = HanlinMessageRevisionTarget(source: rows[0], node: first,
            stamp: try #require(HanlinMessageRevisionStamp(rows[0], saved)))
        let restored = try HanlinMessageRevisions.select(target, record: saved, context: reopened, temporary: false)
        #expect(restored.map(\.text) == ["ישן\nOld", "old answer"])
        #expect(restored.first?.id == originalID)
        #expect(restored.first?.documents == ["file:///example.pdf"])
        #expect(restored.first?.images == Data([1, 2]))
        #expect(restored.first?.quoteAttachmentsData == Data([3, 4]))
        #expect(throws: (any Error).self) {
            try HanlinMessageRevisions.select(target, record: saved, context: reopened, temporary: false)
        }
    }
}
