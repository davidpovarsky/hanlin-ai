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

import Foundation

extension HanlinConversationActivityTests {
    @Test func sidebarPriorityAndSelection() {
        let first = UUID(), second = UUID(), run = UUID()
        let ids = [first, second]
        #expect(HanlinConversationActivity.sidebar(ids: ids, excluding: nil, unread: [first]) {
            $0 == second ? run : nil
        } == .running(run))
        #expect(HanlinConversationActivity.sidebar(ids: ids, excluding: second, unread: [first]) {
            $0 == second ? run : nil
        } == .unread)
        #expect(HanlinConversationActivity.sidebar(ids: ids, excluding: first, unread: [first, UUID()]) { _ in nil } == .idle)
    }

    @Test func dragReverseCancelAndMirror() {
        let viewport = CGRect(x: 0, y: 0, width: 900, height: 600)
        for p: CGFloat in [0, 0.25, 0.75, 0.25, 0, 1, 0, 1] {
            for rtl in [false, true] {
                let column = CGRect(x: rtl ? 900 - 300 * p : -300 + 300 * p,
                                    y: 0, width: 300, height: 600)
                let progress = HanlinSidebarGlyphLayout.visibleFraction(column: column, viewport: viewport, open: false)
                #expect(progress == p)
                #expect(HanlinSidebarGlyphLayout.displacement(progress: progress, rtl: rtl) == (rtl ? -1 : 1) * (p - 0.5) * 4)
            }
        }
        #expect(HanlinSidebarGlyphLayout.visibleFraction(column: .zero, viewport: viewport, open: true) == 1)
    }
}
