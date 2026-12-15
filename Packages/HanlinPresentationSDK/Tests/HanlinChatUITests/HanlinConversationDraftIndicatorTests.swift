import Testing
import HanlinChatUI

@Suite("Conversation draft indicator semantics")
struct HanlinConversationDraftIndicatorTests {
    @Test(arguments: [nil, "", " \n\t ", "\u{00a0}\u{2003}"] as [String?])
    func emptyDraftIsNotMarked(_ text: String?) {
        #expect(!HanlinConversationDraftStatus.hasContent(text: text))
    }

    @Test(arguments: ["\u{05e9}\u{05dc}\u{05d5}\u{05dd}", "Hello", "\u{05e9}\u{05dc}\u{05d5}\u{05dd}\nHello \u{1f30d}", "  x  "])
    func actualDraftIsMarked(_ text: String) {
        #expect(HanlinConversationDraftStatus.hasContent(text: text))
    }

    @Test func attachmentsAndQuotesWithoutTextAreMarked() {
        #expect(HanlinConversationDraftStatus.hasContent(text: nil, hasAttachments: true))
        #expect(HanlinConversationDraftStatus.hasContent(text: "", hasQuotes: true))
    }

    @Test func temporaryDraftNeverGetsAPersistedSidebarMarker() {
        #expect(!HanlinConversationDraftStatus.hasContent(text: "private", hasAttachments: true,
            hasQuotes: true, isTemporary: true))
    }

    @Test func clearingDraftClearsIndicator() {
        #expect(HanlinConversationDraftStatus.hasContent(text: "draft"))
        #expect(!HanlinConversationDraftStatus.hasContent(text: ""))
    }
}
