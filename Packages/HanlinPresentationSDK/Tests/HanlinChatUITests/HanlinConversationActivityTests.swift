import Foundation
import Testing
import HanlinChatUI

@Suite("Conversation activity projection")
struct HanlinConversationActivityTests {
    @Test func theCurrentRunTakesPrecedenceOverPreviousResults() {
        let id = UUID()
        #expect(HanlinConversationActivity(activeRunID: id, hasUnread: true, hasFailed: true) == .running(id))
        #expect(HanlinConversationActivity(activeRunID: nil, hasUnread: true, hasFailed: true) == .failed)
        #expect(HanlinConversationActivity(activeRunID: nil, hasUnread: true, hasFailed: false) == .unread)
        #expect(HanlinConversationActivity(activeRunID: nil, hasUnread: false, hasFailed: false) == .idle)
    }

    @Test func onlyVisibleActiveRunsAnimate() {
        for activity in [HanlinConversationActivity.idle, .running(UUID()), .failed, .unread] {
            for mask in 0..<32 {
                let result = activity.animates(visible: mask & 1 != 0, activeScene: mask & 2 != 0,
                    motionEnabled: mask & 4 != 0, reduceMotion: mask & 8 != 0, voiceOver: mask & 16 != 0)
                #expect(result == (activity.isRunning && mask == 7))
            }
        }
    }
}
