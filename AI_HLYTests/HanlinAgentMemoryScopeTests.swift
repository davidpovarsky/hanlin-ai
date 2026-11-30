import Foundation
import HanlinHostContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentMemoryScopeTests {
    @Test func scopedNotesStayWithinTheirAgentAndHostAcrossActualSwiftDataReload() throws {
        let container = try ModelContainer(for: MemoryArchive.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let chat = UUID(), otherChat = UUID()
        let original = try HanlinConversationNamespace(app: "hanlin", account: "a", workspace: "w", space: chat.uuidString)
        let later = try HanlinConversationNamespace(app: "hanlin", account: "a", workspace: "w", space: otherChat.uuidString)
        let foreign = try HanlinConversationNamespace(app: "hanlin", account: "b", workspace: "w", space: chat.uuidString)
        var first = HanlinAgentProfile(name: "First", model: .init(provider: "fixture", modelID: "m"))
        first.memoryScope = .agent
        var second = first.duplicated(name: "Second")
        second.memoryScope = .agent
        let note = MemoryArchive(content: "First agent memory")
        try note.bindOrigin(namespace: original, conversationID: chat, profile: first)
        context.insert(note); try context.save()
        let reader = ModelContext(container)
        let restored = try #require(reader.fetch(FetchDescriptor<MemoryArchive>()).first)
        #expect(restored.isVisible(namespace: later, conversationID: otherChat, profile: first))
        #expect(!restored.isVisible(namespace: later, conversationID: otherChat, profile: second))
        #expect(!restored.isVisible(namespace: foreign, conversationID: chat, profile: first))
        #expect(!restored.isVisible(namespace: original, conversationID: chat, profile: nil))
    }

    @Test func conversationSharedOffAndLegacyRemainDistinct() throws {
        let chat = UUID(), otherChat = UUID()
        let scope = try HanlinConversationNamespace(app: "hanlin", account: "a", workspace: "w", space: chat.uuidString)
        var profile = HanlinAgentProfile(name: "Agent", model: .init(provider: "fixture", modelID: "m"))
        let note = MemoryArchive(content: "Conversation note"), legacy = MemoryArchive(content: "Originless legacy note")
        try note.bindOrigin(namespace: scope, conversationID: chat, profile: profile)
        #expect(note.isVisible(namespace: scope, conversationID: chat, profile: profile))
        #expect(!note.isVisible(namespace: scope, conversationID: otherChat, profile: profile))
        #expect(!legacy.isVisible(namespace: scope, conversationID: chat, profile: profile))
        profile.memoryScope = .shared
        #expect(legacy.isVisible(namespace: scope, conversationID: chat, profile: profile))
        #expect(!note.isVisible(namespace: scope, conversationID: chat, profile: profile))
        profile.memoryScope = .off
        #expect(!legacy.isVisible(namespace: scope, conversationID: chat, profile: profile))
        #expect(!note.isVisible(namespace: scope, conversationID: chat, profile: profile))
    }
}
