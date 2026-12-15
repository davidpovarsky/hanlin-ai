import Foundation
import Testing
import HanlinAgentActivityCore
import HanlinChatUI
import HanlinPresentationKit
import SwiftStreamingMarkdown
@testable import HanlinLauncherLab

@MainActor @Suite("Lab reference consumer", .serialized)
struct ReferenceConsumerTests {
    @Test func quoteNavigationKeepsTheExactRepeatedSelectionOnItsSourceSurface() throws {
        let conversation = UUID()
        let message = UUID()
        let excerpt = "שָׁלוֹם 👩🏽‍💻"
        let rendered = "ראשון \(excerpt)\nשני \(excerpt)"
        let text = rendered as NSString
        let first = text.range(of: excerpt)
        let second = text.range(of: excerpt, options: .backwards)
        let selection = MarkdownTextSelection(attributedText: NSAttributedString(string: rendered),
            selectedRange: second, sourceBlockID: "block-2")
        let copied = HanlinRenderedMessageClipboard.selection(selection.text)
        #expect(copied.plainText.utf16.elementsEqual(excerpt.utf16))
        let selected = try #require(HanlinMessageQuote(conversationID: conversation, messageID: message,
            selection: selection))
        let highlight = try #require(selected.selectionHighlight)
        #expect(highlight.sourceBlockID == "block-2")
        #expect(highlight.range == second && highlight.range != first)
        #expect(highlight.renderedText.utf16.elementsEqual(rendered.utf16))
        #expect(LabQuoteDestination(selected, conversationID: conversation, messageID: message) == .selectionSheet)
        #expect(LabQuoteDestination(selected, conversationID: conversation, messageID: UUID()) == nil)
        #expect(LabQuoteDestination(selected, conversationID: UUID(), messageID: message) == nil)

        let inline = try #require(HanlinMessageQuote(conversationID: conversation, messageID: message,
            text: excerpt, sourceBlockID: "block-2", sourcePartID: "markdown-2", renderedText: rendered, range: second))
        #expect(LabQuoteDestination(inline, conversationID: conversation, messageID: message) == .part("markdown-2"))
        let whole = try #require(HanlinMessageQuote(conversationID: conversation, messageID: message, text: rendered))
        #expect(LabQuoteDestination(whole, conversationID: conversation, messageID: message) == .message)

        #expect(LabQuoteNavigation(quote: selected).id != LabQuoteNavigation(quote: selected).id)
    }

    @Test func compactComposerReservesTrailingControlsBeforeModel() {
        for width in [CGFloat(190), 210, 240, 280, 320, 760] {
            for count in [1, 2, 3] {
                let budget = HanlinMorphGeometry.controlRowBudget(width: width,
                    fixedControlCount: count, spacing: 7)
                #expect(budget.controlWidth == 44)
                #expect(budget.modelMaximumWidth >= 0)
                #expect(budget.modelMaximumWidth + CGFloat(count) *
                    (budget.controlWidth + budget.spacing) <= width + 0.001)
            }
        }
        let compact = HanlinMorphGeometry.controlRowBudget(width: 210, fixedControlCount: 2, spacing: 7)
        #expect(compact.modelMaximumWidth == 108)
    }

    @Test func sendSideShoulderSurvivesFullDrawerMorph() {
        for height in [CGFloat(52), 102, 240] {
            for progress in [CGFloat(0), 0.14, 0.28, 0.65, 1] {
                let geometry = HanlinDrawerMorphGeometry(progress: progress,
                    drawerHeight: 90, naturalHeight: 180, availableHeight: 600,
                    inputHeight: height, toolbarHeight: 44)
                #expect(geometry.trailingInset == HanlinMorphGeometry.panelTrailingInset)
                #expect(geometry.trailingInset > 0)
            }
            // The 13 pt content spacing is filled by the panel material.
            let launcherOffset = 13 + max(0, height - 52)
            #expect(HanlinMorphGeometry.panelGlassExtension(inputHeight: height) == launcherOffset)
            #expect(HanlinMorphGeometry.launcherPanelGap(inputHeight: height) == 0)
        }
    }

    @Test func parallelReceiptsStayIndependent() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.start(.calendar, in: &run)
        LabActivityReceipts.start(.calculate, in: &run)
        #expect(run.steps.count == 2)
        LabActivityReceipts.complete(.calculate, in: &run)
        #expect(run.steps.first?.status == .running)
        #expect(run.steps.last?.status == .completed)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(run.steps.first?.status == .cancelled)
        #expect(run.steps.last?.status == .completed)
    }

    @Test func searchAndFailureRetainOriginalReceipts() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.start(.search, in: &run)
        LabActivityReceipts.complete(.search, in: &run)
        LabActivityReceipts.start(.failure, in: &run)
        LabActivityReceipts.complete(.failure, status: .failed, in: &run)
        #expect(run.steps.first?.sourceItems.count == 2)
        #expect(run.steps.last?.errorDescription == "The sample service is unavailable.")
        #expect(run.steps.last?.status == .failed)
    }

    @Test func approvalRequiresCurrentPendingIdentity() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.requestApproval(in: &run)
        let id = run.approvals[0].id
        #expect(!LabActivityReceipts.answerApproval("other", allow: true, in: &run))
        #expect(LabActivityReceipts.answerApproval(id, allow: false, in: &run))
        #expect(run.approvals[0].disposition == .notApproved)
        #expect(run.steps.last?.status == .cancelled)
        #expect(!LabActivityReceipts.answerApproval(id, allow: true, in: &run))
    }

    @Test func childCancellationClosesNestedRun() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.delegate(in: &run)
        #expect(run.delegations.count == 1)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(run.delegations.first?.status == .cancelled)
        #expect(run.delegations.first?.run?.status == .cancelled)
    }

    @Test func copyResetsAndSecondTapOwnsDeadline() async throws {
        let session = LabSession()
        let id = try #require(session.messages.first?.id)
        session.copyMessage(id, payload: HanlinRenderedMessageClipboard.selection("First"))
        #expect(session.messages[0].isCopied)
        let firstPulse = session.messages[0].copyFeedback
        try await Task.sleep(for: .milliseconds(500))
        session.copyMessage(id, payload: HanlinRenderedMessageClipboard.selection("Second"))
        #expect(session.messages[0].copyFeedback != firstPulse)
        try await Task.sleep(for: .milliseconds(1000))
        #expect(session.messages[0].isCopied)
        try await Task.sleep(for: .milliseconds(700))
        #expect(!session.messages[0].isCopied)
    }
}

@MainActor @Suite("Manual send presentation gate", .serialized)
struct LabSendPresentationGateTests {
    @Test func noResponseOrModelClockUntilMatchingArrival() async throws {
        let session = LabSession()
        defer { session.stop() }
        session.draft.text = "A new message"
        session.sendDraft(deferResponse: true)
        let user = try #require(session.messages.dropLast().last)
        let reply = try #require(session.messages.last)
        #expect(user.isUser && !reply.isUser)
        #expect(session.pendingSendUserID == user.id)
        #expect(session.isPendingResponse(reply.id))
        #expect(session.isResponseActive)
        #expect(!session.isCurrent(reply.id))
        #expect(!session.isStreaming)
        #expect(session.demoStatus == "Sending")
        #expect(reply.agentRun == nil && reply.responseStartedAt == nil)
        #expect(!reply.isThinking && reply.text.isEmpty)
        // An unrelated completion, step, or fixture cannot release the gate.
        session.startPendingSend(for: UUID())
        session.stepDemo()
        session.runDemo()
        session.revealDemoPhotos()
        await Task.yield()
        #expect(session.pendingSendUserID == user.id)
        #expect(session.messages.last?.agentRun == nil)
        #expect(session.demoCursor == 0)

        let arrival = Date()
        session.startPendingSend(for: user.id)
        #expect(session.pendingSendUserID == nil)
        #expect(session.isCurrent(reply.id))
        #expect(session.isStreaming)
        #expect(session.demoStatus == "Thinking")
        let active = try #require(session.messages.last)
        let started = try #require(active.responseStartedAt)
        #expect(started >= arrival)
        #expect(active.agentRun != nil && active.isThinking)
        #expect(active.text.isEmpty)
        #expect(active.id == reply.id)
        session.startPendingSend(for: user.id)
        #expect(session.messages.last?.responseStartedAt == started)
    }

    @Test func cancellationCannotBeRevivedByOldAnimationCompletion() throws {
        let session = LabSession()
        session.send("Cancelled send", deferResponse: true)
        let old = try #require(session.pendingSendUserID)
        let oldReply = try #require(session.messages.last?.id)
        session.stop()
        #expect(!session.isResponseActive)
        #expect(session.pendingSendUserID == nil)
        #expect(!session.messages.contains(where: { $0.id == oldReply }))
        #expect(session.messages.last?.id == old)
        session.send("Second send", deferResponse: true)
        let current = try #require(session.pendingSendUserID)
        session.startPendingSend(for: old)
        #expect(session.pendingSendUserID == current)
        #expect(session.messages.last?.agentRun == nil)
        session.deleteMessage(current)
        session.startPendingSend(for: current)
        #expect(!session.isResponseActive)
        #expect(session.pendingSendUserID == nil)
        #expect(session.messages.last?.id == old)
    }

    @Test func explicitImmediateSendAndDemoRemainIndependent() throws {
        let session = LabSession()
        defer { session.stop() }
        session.send("Immediate host send")
        #expect(session.pendingSendUserID == nil)
        #expect(session.isStreaming)
        #expect(session.messages.last?.agentRun != nil)
        session.stop()
        session.runDemo()
        #expect(session.pendingSendUserID == nil)
        #expect(session.messages.last?.agentRun != nil)
    }
}

@MainActor @Suite("Selected chat components", .serialized)
struct LabSelectedComponentTests {
    @Test func directionalThinkingGlowIsExclusiveAndBoundedAtEveryDepth() {
        let levels = [0.0, 0.25, 0.5, 0.75, 1.0]
        for from in levels {
            for to in levels {
                let motion = HanlinThinkingDepthTransition(from: from, to: to, previousSelection: from)
                let expected: HanlinThinkingDepthTransition.Mode =
                    to == from ? .none : to < from ? .decrease : to == 1 ? .deep : .increase
                #expect(motion.mode == expected)
                for i in 0...200 {
                    let sample = motion.sample(elapsed: motion.duration * Double(i) / 200)
                    #expect(sample.fraction >= min(from, to)-0.000001)
                    #expect(sample.fraction <= max(from, to)+0.000001)
                    #expect(sample.edgeOpacity >= 0 && sample.edgeOpacity <= 1)
                    #expect(sample.fullOpacity >= 0 && sample.fullOpacity <= 1)
                    if expected != .increase { #expect(sample.edgeOpacity == 0) }
                    if expected != .deep { #expect(sample.fullOpacity == 0) }
                    if sample.edgeOpacity > 0 {
                        #expect(sample.edgeStart >= from)
                        #expect(sample.edgeStart < sample.fraction)
                        #expect(sample.fraction-sample.edgeStart <= 0.160001)
                    }
                    if sample.fullOpacity > 0 {
                        #expect(sample.fraction == 1)
                        #expect(sample.edgeOpacity == 0)
                    }
                }
                let final = motion.sample(elapsed: motion.duration + 0.01)
                #expect(final.fraction == to && final.edgeOpacity == 0 && final.fullOpacity == 0)
            }
        }
    }

    @Test func deepAndInterruptedMotionKeepOnlyTheApprovedEffect() {
        let deep = HanlinThinkingDepthTransition(from: 0.25, to: 1, previousSelection: 0.25)
        #expect(deep.sample(elapsed: 0.25).fraction < 1)
        #expect(deep.sample(elapsed: 0.25).edgeOpacity == 0)
        #expect(deep.sample(elapsed: 0.25).fullOpacity == 0)
        let complete = deep.sample(elapsed: 0.9)
        #expect(complete.fraction == 1 && complete.fullOpacity > 0.99 && complete.edgeOpacity == 0)
        #expect(deep.sample(elapsed: 1.1).rotation > complete.rotation)
        let mid = HanlinThinkingDepthTransition(from: 0, to: 0.75, previousSelection: 0)
        let visible = mid.sample(elapsed: 0.15).fraction
        // Direction is the user's selection change, not the lagging display.
        let downgrade = HanlinThinkingDepthTransition(from: visible, to: 0.5, previousSelection: 0.75)
        #expect(downgrade.mode == .decrease)
        #expect(downgrade.sample(elapsed: 0).fraction == visible)
        #expect(downgrade.sample(elapsed: 0.24).edgeOpacity == 0)
        #expect(downgrade.sample(elapsed: 0.24).fullOpacity == 0)
        #expect(downgrade.sample(elapsed: 0.48).fraction == 0.5)
        #expect(HanlinThinkingDepthTransition(from: 1, to: 1, previousSelection: 1).mode == .none)
    }

    @Test func thinkingRingTracksEveryDepthAndClamps() {
        #expect(LabThinkingDepthControl.fraction(enabled:false,length:3) == 0)
        #expect((0...3).map { LabThinkingDepthControl.fraction(enabled:true,length:$0) } == [0.25,0.5,0.75,1])
        #expect(LabThinkingDepthControl.fraction(enabled:true,length:-99) == 0.25)
        #expect(LabThinkingDepthControl.fraction(enabled:true,length:99) == 1)
    }

    @Test func variableBlurFadesWithoutCoveringTheThinkingIcon() throws {
        #expect(HanlinThinkingBlurProfile.strength(x:0,y:0) == 1)
        #expect(HanlinThinkingBlurProfile.strength(x:0.5,y:0) > HanlinThinkingBlurProfile.strength(x:0.8,y:0))
        #expect(HanlinThinkingBlurProfile.strength(x:1,y:0) == 0)
        #expect(HanlinThinkingBlurProfile.strength(x:1,y:1) == 0)
        let viewport = CGRect(x:0,y:0,width:768,height:1024)
        let anchor = CGRect(x:600,y:920,width:44,height:44)
        let frame = HanlinThinkingOverlayGeometry.frame(anchor:anchor,viewport:viewport)
        let area = HanlinThinkingBlurProfile.region(around:frame,viewport:viewport,anchor:anchor)
        #expect(viewport.contains(area))
        #expect(area.contains(frame))
        #expect(!area.intersects(anchor))
        let image = try #require(HanlinThinkingBlurProfile.mask(width:101,height:101,center:CGPoint(x:50.5,y:50.5),radii:CGSize(width:49,height:49)))
        let data = try #require(image.dataProvider?.data)
        let bytes = try #require(CFDataGetBytePtr(data))
        #expect(bytes[50*101+50] == 255)
        #expect(bytes[50*101] == 0)
        #expect(bytes[0] == 0)
    }

    @Test func floatingThinkingOverlayStaysWithinViewportAndAboveSource() {
        let view = CGRect(x:25,y:100,width:700,height:780)
        for x in [40.0,350.0,690.0] {
            let source = CGRect(x:x,y:820,width:44,height:44)
            let result = HanlinThinkingOverlayGeometry.frame(anchor:source,viewport:view)
            #expect(view.contains(result))
            #expect(result.width == 320)
            #expect(result.maxY == source.minY-10)
        }
        let narrow = CGRect(x:0,y:0,width:230,height:320)
        let source = CGRect(x:190,y:20,width:40,height:40)
        let result = HanlinThinkingOverlayGeometry.frame(anchor:source,viewport:narrow)
        #expect(narrow.contains(result))
        #expect(result.width == 206)
        #expect(result.minY == source.maxY+10)
    }

    @Test func fixedNativePopoverSizeSurvivesCatalogNavigation() {
        let coordinator = HanlinComposerPopupCoordinator(fixedModelPopoverSize: CGSize(width:286,height:324))
        coordinator.measuredContainerSize = CGSize(width:700,height:900)
        coordinator.open(.model)
        let compact = coordinator.modelPopoverSize
        coordinator.pushModelSubroute(.allModels)
        #expect(coordinator.modelPopoverSize == compact)
        #expect(coordinator.modelNavigationPath == [.allModels])
        coordinator.popModelSubroute()
        #expect(coordinator.modelPopoverSize == compact)
        coordinator.close(.model)
        #expect(!coordinator.isModelPresented)
        coordinator.measuredContainerSize = CGSize(width:240,height:280)
        #expect(coordinator.modelPopoverSize.width <= 220)
        #expect(coordinator.modelPopoverSize.height <= 252)
    }

    @Test func selectedModelSnapshotsAndGatesThinking() {
        let store = LabPluginStore()
        store.selectModel(.reasoning)
        store.thinkingEnabled = true
        let sent = store.inferenceSnapshot
        #expect(store.modeCount == 0, "Thinking is a model setting, not a drawer attachment")
        #expect(sent.modelID == "reasoning")
        #expect(sent.thinkingEnabled)
        store.selectModel(.standard)
        #expect(store.inferenceSnapshot.modelID == "standard")
        #expect(!store.inferenceSnapshot.thinkingEnabled)
        #expect(sent.thinkingEnabled)
        store.selectModel(.reasoning)
    }

    @Test func parameterRangesSnapClampAndPreserveSentSettings() {
        let store = LabPluginStore()
        store.temperature = 1.13
        store.topP = 0.81
        store.tokenBudget = 16_384
        let sent = store.inferenceSnapshot
        #expect(sent.temperature == 1.15)
        #expect(sent.topP == 0.8)
        #expect(sent.maxTokens == 16_384)
        #expect(LabInferenceContract.temperature.normalized(-100) == 0)
        #expect(LabInferenceContract.temperature.normalized(.infinity) == 0.7)
        #expect(LabInferenceContract.maxTokens.normalized(99_999) == 32_768)
        #expect(store.parametersChanged)
        store.resetParameters()
        #expect(!store.parametersChanged)
        #expect(sent.maxTokens == 16_384)
    }

    @Test func indexClampsAndUsesStableIdentity() {
        let ids = (0..<12).map { _ in UUID() }
        #expect(HanlinMessageIndex.index(at: -0.5,count: ids.count) == 0)
        #expect(HanlinMessageIndex.index(at: 1.1,count: ids.count) == 11)
        #expect(HanlinMessageIndex.index(at: 0.5,count: ids.count) == 6)
        #expect(HanlinMessageIndex.index(at: .nan,count: ids.count) == nil)
        #expect(HanlinMessageIndex.index(at: 0.4,count: 0) == nil)
        let entries = ids.map { HanlinMessageIndexEntry(id: $0,preview: "Repeated text") }
        #expect(Set(entries.map(\.id)).count == 12)
    }

    @Test func planFollowsActualPhaseAndNeverLeaksPrivateReasoning() {
        var run = LabActivityReceipts.begin(groupID: UUID(),startedAt: .now)
        LabActivityReceipts.publicReasoning(in: &run)
        LabActivityReceipts.publishSamplePlan(in: &run,hebrew: true,now: .now)
        let before = HanlinPublicWorkPlan(run: run)
        #expect(before.steps.count == 3)
        #expect(before.steps.map(\.status) == [.running,.pending,.pending])
        LabActivityReceipts.advanceSamplePlan(to: 1,in: &run)
        let during = HanlinPublicWorkPlan(run: run)
        #expect(during.steps.map(\.id) == before.steps.map(\.id))
        #expect(during.steps.map(\.status) == [.completed,.running,.pending])
        LabActivityReceipts.finish(.cancelled,in: &run)
        #expect(HanlinPublicWorkPlan(run: run).steps.map(\.status) == [.completed,.cancelled,.cancelled])
    }

    @Test func historyShowsSkeletonOnlyWithoutCacheAndIgnoresStaleRequests() async throws {
        let history = LabRemoteHistory()
        history.request(clearCache: true)
        #expect(history.showsSkeleton)
        let first = try #require(history.requestID)
        await history.load(first,hebrew: true,delay: .milliseconds(1))
        #expect(history.phase == .loaded)
        #expect(!history.showsSkeleton)
        let ids = history.records.map(\.id)
        #expect(ids.count == 5)
        history.request(clearCache: false,outcome: .failure)
        #expect(!history.showsSkeleton)
        let failed = try #require(history.requestID)
        await history.load(first,hebrew: true,delay: .zero)
        #expect(history.phase == .loading)
        await history.load(failed,hebrew: true,delay: .zero)
        #expect(history.phase == .failed)
        #expect(history.records.map(\.id) == ids)
        history.request(clearCache: true,outcome: .empty)
        await history.load(try #require(history.requestID),hebrew: true,delay: .zero)
        #expect(history.phase == .loaded && history.records.isEmpty && !history.showsSkeleton)
    }

    @Test func manualPlanStartsOnlyAfterSendArrival() throws {
        let session = LabSession()
        session.plugins.selectModel(.reasoning)
        session.plugins.thinkingEnabled = true
        session.plugins.temperature = 1.15
        session.plugins.topP = 0.8
        session.plugins.tokenBudget = 16384
        session.send("שלום",deferResponse: true)
        let id = try #require(session.pendingSendUserID)
        #expect(session.messages.last?.agentRun == nil)
        #expect(session.messages.dropLast().last?.inferenceSettings?.maxTokens == 16_384)
        session.startPendingSend(for: id)
        let run = try #require(session.messages.last?.agentRun)
        #expect(HanlinPublicWorkPlan(run: run).steps.count == 3)
        session.stop()
    }
}
