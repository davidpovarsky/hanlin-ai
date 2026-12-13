import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
struct HanlinCompactRoutingTests {
    private typealias Route = HanlinCompactWorkspaceRoute

    @Test func onlyTheDedicatedLibraryIsAChatParent() {
        let id = UUID()
        let primary = Route.LibraryOrigin.sidebar.parentPath + [.chat(id)]
        let secondary = Route.LibraryOrigin.allConversations.parentPath + [.chat(id)]
        #expect(primary == [.chat(id)])
        #expect(secondary == [.allConversations, .chat(id)])
        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: secondary))
        #expect(!HanlinCompactChatWorkspace.isComposerVisible(for: [.allConversations]))
    }

    @Test func resizeKeepsARealParentButFollowsAChangedWideSelection() {
        let original = UUID()
        let next = UUID()
        let previous: [Route] = [.allConversations, .chat(original)]
        #expect(Route.returningToCompact(previous: previous, selectedChatID: original, sharedRoute: nil) == previous)
        #expect(Route.returningToCompact(previous: previous, selectedChatID: next, sharedRoute: nil) == [.chat(next)])
        #expect(Route.returningToCompact(previous: [.allConversations], selectedChatID: original,
                                         sharedRoute: nil) == [.allConversations])
        let shared = HanlinSharedHistoryRoute.conversation(original, originApp: "notebook")
        let nested: [Route] = [.allConversations] + Route.path(for: shared)
        #expect(Route.returningToCompact(previous: nested, selectedChatID: nil, sharedRoute: shared) == nested)
        #expect(Route.returningToCompact(previous: nested, selectedChatID: next, sharedRoute: nil) == [.chat(next)])
    }
}
