import Foundation
import SwiftUI
import Testing
import HanlinAgentActivityCore
import HanlinChatUI
@testable import HanlinLauncherLab

@MainActor @Suite("Shared shimmer and tool-free history")
struct PresentationParityTests {
    @Test func photoRevealGenerationPreservesSelectionOnRemount() {
        let state = HanlinPhotoCarouselPresentation()
        let now = Date(timeIntervalSinceReferenceDate: 100)
        #expect(state.begin(revealID: 1, firstID: "first", animated: true, now: now))
        state.selectedID = "second"
        state.settle(revealID: 1)
        #expect(!state.begin(revealID: 1, firstID: "first", animated: true, now: now.addingTimeInterval(5)))
        #expect(state.selectedID == "second")
        #expect(state.began == now)
        #expect(state.settled)
        #expect(state.begin(revealID: 2, firstID: "first", animated: true, now: now.addingTimeInterval(6)))
        state.settle(revealID: 1)
        #expect(!state.settled)
    }

    @Test func userScrollSuppressesAutomaticFollowUntilReturnToBottom() {
        let owner = ChatAutoFollowController()
        owner.beginRun()
        owner.updateLayout(.init(contentHeight: 2500, viewportHeight: 700, topInset: 0, bottomInset: 0))
        owner.userInteractionBegan()
        #expect(!owner.shouldRequestScrollForVisualUpdate())
        owner.updateNearBottom(false)
        owner.userInteractionEnded()
        #expect(owner.mode == .pausedByUser)
        #expect(owner.scheduleScroll(animated: false) { _ in } == nil)
        owner.userInteractionBegan()
        owner.updateNearBottom(true)
        owner.userInteractionEnded()
        #expect(owner.mode == .following)
    }

    @Test func neutralDefaultAndExplicitColorPrecedence() {
        var appearance = HanlinChatAppearance()
        let neutral = appearance.resolvedShimmerColors()
        #expect(neutral.count == 7)
        #expect(neutral[3] == Color.primary.opacity(0.75).opacity(1))
        #expect(appearance.resolvedShimmerColors(hostAccent: .blue)[3] == Color.blue.opacity(1))
        appearance.composerAccent = .green
        #expect(appearance.resolvedShimmerColors()[3] == Color.green.opacity(1))
        appearance.shimmerColor = .purple
        #expect(appearance.resolvedShimmerColors(hostAccent: .blue)[3] == Color.purple.opacity(1))
        appearance.shimmerColors = [.orange, .red]
        #expect(appearance.resolvedShimmerColors() == [.orange, .red])
        #expect(appearance.resolvedShimmerColors(explicit: [.cyan, .mint]) == [.cyan, .mint])
        #expect(appearance.resolvedShimmerColors(explicit: []) == [.orange, .red])
    }

    @Test func actualWorkDurationWithoutToolOrReasoningRows() {
        let start = Date(timeIntervalSinceReferenceDate: 100)
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: start)
        #expect(AgentActivityHistoryPolicy.duration(for: run) == nil)
        LabActivityReceipts.answerStarted(in: &run, now: start.addingTimeInterval(12))
        #expect(AgentActivityComposer.compose(run).activities.isEmpty)
        #expect(AgentActivityHistoryPolicy.duration(for: run) == 12)
        LabActivityReceipts.finish(.completed, in: &run, now: start.addingTimeInterval(30))
        #expect(AgentActivityHistoryPolicy.duration(for: run) == 12)
        run.finalAnswerStartedAt = start.addingTimeInterval(-1)
        #expect(AgentActivityHistoryPolicy.duration(for: run) == nil)
    }

    @Test func publicReasoningPreservedWithoutTools() throws {
        let start = Date(timeIntervalSinceReferenceDate: 200)
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: start)
        LabActivityReceipts.publicReasoning(in: &run, now: start)
        LabActivityReceipts.answerStarted(in: &run, now: start.addingTimeInterval(5))
        LabActivityReceipts.finish(.completed, in: &run, now: start.addingTimeInterval(9))
        let activities = AgentActivityComposer.compose(run).activities
        let item = try #require(activities.first)
        #expect(activities.count == 1)
        #expect(item.kind == .reasoning)
        #expect(AgentActivityComposer.reasoningDisplayText(for: item, in: run) == LabActivityReceipts.publicReasoningSummary)
        #expect(AgentActivityHistoryPolicy.supplementalReasoning(for: run, activities: activities,
            publicLegacyReasoning: LabActivityReceipts.publicReasoningSummary).isEmpty)
        #expect(AgentActivityHistoryPolicy.duration(for: run) == 5)
    }

    @Test func attributedSummaryWithoutTextDeltaSurvives() throws {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        run.steps.append(.init(sequence: 0, kind: .reasoning, title: "Thinking",
            userFacingSummary: "Comparing the requested options", summarySource: .providerReasoningSummary,
            status: .completed))
        let rows = AgentActivityComposer.compose(run).activities
        let row = try #require(rows.first)
        #expect(AgentActivityComposer.reasoningDisplayText(for: row, in: run) == "Comparing the requested options")
    }

    @Test func transcriptOnlyPublicReasoningIsNotLostAndPrivateBlocksStayHidden() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        run.transcriptItems.append(.init(sequence: 0, kind: .reasoning,
            status: .completed, text: "Public summary.<think>Private example</think>",
            visibilityAfterCompletion: .collapseIntoThinking))
        #expect(AgentActivityHistoryPolicy.supplementalReasoning(for: run, activities: []) == "Public summary.")
        run.transcriptItems.removeAll()
        #expect(AgentActivityHistoryPolicy.supplementalReasoning(for: run, activities: [],
            publicLegacyReasoning: "<think>Private example</think>").isEmpty)
    }
}
