import Foundation
import Testing
@testable import HanlinPresentationKit

@MainActor
@Suite("Independent shared message copy feedback")
struct HanlinMessageCopyFeedbackTests {
    @Test func repeatCopyRestartsDeadlineAndPulses() async throws {
        let state = HanlinMessageCopyFeedback(resetDelay: .milliseconds(400))
        state.recordCopy()
        let pulse = state.feedbackPulse
        #expect(state.isCopied)
        try await Task.sleep(for: .milliseconds(220))
        state.recordCopy()
        #expect(state.feedbackPulse != pulse)
        try await Task.sleep(for: .milliseconds(220))
        #expect(state.isCopied)
        try await Task.sleep(for: .milliseconds(300))
        #expect(!state.isCopied)
    }

    @Test func independentMessageAndExplicitReset() async throws {
        let a = HanlinMessageCopyFeedback(resetDelay: .milliseconds(300))
        let b = HanlinMessageCopyFeedback(resetDelay: .milliseconds(300))
        a.recordCopy()
        #expect(!b.isCopied)
        b.recordCopy()
        a.reset()
        #expect(!a.isCopied)
        #expect(b.isCopied)
        a.recordCopy()
        #expect(a.isCopied)
        try await Task.sleep(for: .milliseconds(450))
        #expect(!a.isCopied)
        #expect(!b.isCopied)
    }

    @Test func timerDoesNotRetainRemovedMessage() {
        var state: HanlinMessageCopyFeedback? = HanlinMessageCopyFeedback()
        weak var weakState = state
        state?.recordCopy()
        state = nil
        #expect(weakState == nil)
    }
}
