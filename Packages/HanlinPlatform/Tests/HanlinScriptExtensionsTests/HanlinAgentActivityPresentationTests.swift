import Foundation
import Testing
@testable import HanlinScriptExtensions

@Suite("Agent Live Activity rendering values")
struct HanlinAgentActivityPresentationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func progressUsesPermille() {
        #expect(HanlinAgentActivityPresentation.progressFraction(0) == 0)
        #expect(HanlinAgentActivityPresentation.progressFraction(780) == 0.78)
        #expect(HanlinAgentActivityPresentation.progressFraction(1000) == 1)
    }

    @Test func invalidProgressIsNotRendered() {
        #expect(HanlinAgentActivityPresentation.progressFraction(-1) == nil)
        #expect(HanlinAgentActivityPresentation.progressFraction(1001) == nil)
        #expect(HanlinAgentActivityPresentation.progressFraction(nil) == nil)
    }

    @Test func countdownUsesUnixDeadline() {
        let range = HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: 1_800_000_900, now: now)
        #expect(range?.lowerBound == now)
        #expect(range?.upperBound.timeIntervalSince1970 == 1_800_000_900)
    }

    @Test func expiredCountdownNeverReversesDirection() {
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: 1_799_999_999, now: now) == now...now)
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: 1_800_000_000, now: now) == now...now)
    }

    @Test func futureWindowAndInvalidValues() {
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: 1_800_259_200, now: now) != nil)
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: 1_800_259_201, now: now) == nil)
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: Int64.max, now: now) == nil)
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: -1, now: now) == nil)
        #expect(HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: nil, now: now) == nil)
    }
}
