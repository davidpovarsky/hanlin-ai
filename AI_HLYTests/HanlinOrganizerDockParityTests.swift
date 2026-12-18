//
//  HanlinOrganizerDockParityTests.swift
//  AI_HLYTests
//
//  Comprehensive unit test suites (§7A.1 – §7A.9) verifying the source-faithful
//  InteriorOrganizer V3.3 OrganizerDock, compact recent chats, zoom transitions,
//  session bridge, pending first turn state machine, and non-regression of original chat files.
//

import CryptoKit
import Foundation
import HanlinPresentationKit
import SwiftUI
import SwiftData
import Testing
import UIKit
#if canImport(HanlinAgentCore)
import HanlinAgentCore
import HanlinChatCore
#endif
@testable import AI_Hanlin
@testable import HanlinChatUI

@Suite("Composer live refresh identity")
struct ComposerRefreshIdentityTests {
    @Test("Old chats, temporary sessions, revisions, configuration and cancellations cannot publish")
    func staleRequestsAreRejected() {
        let chat = UUID()
        let request = HanlinComposerRefreshContext(chatID: chat, temporary: false, selectionRevision: 7, globallyEnabled: true, serverStates: ["server:true"])
        #expect(request.canPublish(current: request, currentSelectionRevision: 7, isCancelled: false))
        #expect(!request.canPublish(current: request, currentSelectionRevision: 7, isCancelled: true))
        #expect(!request.canPublish(current: request, currentSelectionRevision: 8, isCancelled: false))
        #expect(!request.canPublish(current: nil, currentSelectionRevision: 7, isCancelled: false))
        let otherChat = HanlinComposerRefreshContext(chatID: UUID(), temporary: false, selectionRevision: 7, globallyEnabled: true, serverStates: ["server:true"])
        let temporary = HanlinComposerRefreshContext(chatID: chat, temporary: true, selectionRevision: 7, globallyEnabled: true, serverStates: ["server:true"])
        let disabled = HanlinComposerRefreshContext(chatID: chat, temporary: false, selectionRevision: 7, globallyEnabled: false, serverStates: ["server:true"])
        #expect(!request.canPublish(current: otherChat, currentSelectionRevision: 7, isCancelled: false))
        #expect(!request.canPublish(current: temporary, currentSelectionRevision: 7, isCancelled: false))
        #expect(!request.canPublish(current: disabled, currentSelectionRevision: 7, isCancelled: false))
    }
}

@MainActor
@Suite("Composer asynchronous selection publication")
struct ComposerSelectionRefreshTests {
    private enum ReadError: Error { case failed }
    private final class DelayedRead {
        var continuation: CheckedContinuation<Set<UUID>, Error>?
        func read() async throws -> Set<UUID> {
            try await withCheckedThrowingContinuation { continuation = $0 }
        }
    }

    private final class IntentDelay {
        var continuation: CheckedContinuation<Void, Never>?
        func wait() async { await withCheckedContinuation { continuation = $0 } }
    }

    @Test("Rapid UI server intents retain both selections after a delayed first action")
    func delayedUIToggleIntentsPreserveBothSelections() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-ui-intents-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let runtimeLayout = RuntimeFileLayout(root: root)
        let environment = RuntimeEnvironmentStore(fileLayout: runtimeLayout)
        let runtime = NodeRuntimeService(fileLayout: runtimeLayout, environment: environment)
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        let store = MCPChatSelectionStore(fileLayout: layout)
        let provider = MCPRuntimeProvider(runtime: runtime, fileLayout: layout, runtimeEnvironment: environment, selectionStore: store)
        await provider.loadIfNeeded(startHost: false)
        let chatID = UUID(), firstID = UUID(), secondID = UUID()
        let delay = IntentDelay()
        let first = Task { @MainActor in
            await delay.wait()
            return try await HanlinComposerToolsRootView.applyServerSelection(provider: provider, serverID: firstID, isSelected: true, chatID: chatID, temporary: true)
        }
        while delay.continuation == nil { await Task.yield() }
        let second = Task { @MainActor in
            try await HanlinComposerToolsRootView.applyServerSelection(provider: provider, serverID: secondID, isSelected: true, chatID: chatID, temporary: true)
        }
        let secondResult = await second.result
        delay.continuation?.resume()
        let firstResult = await first.result
        _ = try secondResult.get()
        _ = try firstResult.get()
        #expect(try await provider.readSelection(chatID: chatID, temporary: true) == [firstID, secondID])
        #expect(try await store.selection(chatID: chatID, temporary: true) == [firstID, secondID])
    }

    @Test("A failed server intent remains visible after another server succeeds")
    func delayedFailureSurvivesOtherServerCommit() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-ui-errors-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let runtimeLayout = RuntimeFileLayout(root: root)
        let environment = RuntimeEnvironmentStore(fileLayout: runtimeLayout)
        let runtime = NodeRuntimeService(fileLayout: runtimeLayout, environment: environment)
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        let store = MCPChatSelectionStore(fileLayout: layout)
        let provider = MCPRuntimeProvider(runtime: runtime, fileLayout: layout, runtimeEnvironment: environment, selectionStore: store)
        await provider.loadIfNeeded(startHost: false)
        let scope = MCPChatSelectionScope(chatID: UUID(), temporary: true)
        let firstID = UUID(), secondID = UUID()
        let feedback = HanlinMCPIntentFeedback()
        var currentScope: MCPChatSelectionScope? = scope
        var displayed: Set<UUID> = []
        let delay = IntentDelay()
        let firstRequest = feedback.begin(serverID: firstID, scope: scope)
        let first = Task { @MainActor in
            await HanlinComposerToolsRootView.performServerSelection(
                serverID: firstID, isSelected: true, scope: scope, requestID: firstRequest,
                feedback: feedback, isCurrentScope: { currentScope == scope },
                apply: { await delay.wait(); throw ReadError.failed },
                read: { try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) },
                revision: { provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary) },
                publish: { displayed = $0 })
        }
        while delay.continuation == nil { await Task.yield() }
        let secondRequest = feedback.begin(serverID: secondID, scope: scope)
        await HanlinComposerToolsRootView.performServerSelection(
            serverID: secondID, isSelected: true, scope: scope, requestID: secondRequest,
            feedback: feedback, isCurrentScope: { currentScope == scope },
            apply: { try await HanlinComposerToolsRootView.applyServerSelection(provider: provider, serverID: secondID, isSelected: true, chatID: scope.chatID, temporary: scope.temporary) },
            read: { try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) },
            revision: { provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary) },
            publish: { displayed = $0 })
        delay.continuation?.resume()
        await first.value
        #expect(try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) == [secondID])
        #expect(displayed == [secondID])
        #expect(feedback.message(for: firstID) != nil)
        #expect(feedback.message(for: secondID) == nil)

        let refreshed = HanlinComposerRefreshContext(chatID: scope.chatID, temporary: scope.temporary, selectionRevision: provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary), globallyEnabled: false, serverStates: [])
        await HanlinComposerSelectionRefresh.perform(request: refreshed, current: { refreshed },
            revision: { provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary) },
            read: { try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) },
            publish: { if case .success(let value) = $0 { displayed = value } })
        #expect(feedback.message(for: firstID) != nil)

        let supersededDelay = IntentDelay()
        let older = feedback.begin(serverID: firstID, scope: scope)
        let oldTask = Task { @MainActor in
            await HanlinComposerToolsRootView.performServerSelection(
                serverID: firstID, isSelected: true, scope: scope, requestID: older,
                feedback: feedback, isCurrentScope: { currentScope == scope },
                apply: { await supersededDelay.wait(); throw ReadError.failed },
                read: { try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) },
                revision: { provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary) },
                publish: { displayed = $0 })
        }
        while supersededDelay.continuation == nil { await Task.yield() }
        let newer = feedback.begin(serverID: firstID, scope: scope)
        await HanlinComposerToolsRootView.performServerSelection(
            serverID: firstID, isSelected: true, scope: scope, requestID: newer,
            feedback: feedback, isCurrentScope: { currentScope == scope },
            apply: { try await HanlinComposerToolsRootView.applyServerSelection(provider: provider, serverID: firstID, isSelected: true, chatID: scope.chatID, temporary: scope.temporary) },
            read: { try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) },
            revision: { provider.selectionRevision(chatID: scope.chatID, temporary: scope.temporary) },
            publish: { displayed = $0 })
        supersededDelay.continuation?.resume()
        await oldTask.value
        #expect(feedback.message(for: firstID) == nil)
        #expect(try await provider.readSelection(chatID: scope.chatID, temporary: scope.temporary) == [firstID, secondID])
        let switched = feedback.begin(serverID: firstID, scope: scope)
        currentScope = MCPChatSelectionScope(chatID: UUID(), temporary: true)
        feedback.setScope(currentScope)
        feedback.finish(serverID: firstID, scope: scope, requestID: switched, error: "wrong chat")
        #expect(feedback.message(for: firstID) == nil)
    }

    @Test("A delayed old-chat result and error are discarded, while a current failure is published")
    func delayedChatSwitchAndReadFailure() async {
        let first = HanlinComposerRefreshContext(chatID: UUID(), temporary: false, selectionRevision: 1, globallyEnabled: true, serverStates: [])
        let second = HanlinComposerRefreshContext(chatID: UUID(), temporary: true, selectionRevision: 0, globallyEnabled: true, serverStates: [])
        for shouldFail in [false, true] {
            let gate = DelayedRead()
            var current: HanlinComposerRefreshContext? = first
            var publications = 0
            let task = Task {
                await HanlinComposerSelectionRefresh.perform(request: first, current: { current }, revision: { 1 }, read: { try await gate.read() }, publish: { _ in publications += 1 })
            }
            while gate.continuation == nil { await Task.yield() }
            current = second
            if shouldFail { gate.continuation?.resume(throwing: ReadError.failed) }
            else { gate.continuation?.resume(returning: [UUID()]) }
            await task.value
            #expect(publications == 0)
        }
        let gate = DelayedRead()
        var didPublishFailure = false
        let task = Task {
            await HanlinComposerSelectionRefresh.perform(request: first, current: { first }, revision: { 1 }, read: { try await gate.read() }, publish: { result in
                if case .failure = result { didPublishFailure = true }
            })
        }
        while gate.continuation == nil { await Task.yield() }
        gate.continuation?.resume(throwing: ReadError.failed)
        await task.value
        #expect(didPublishFailure)
    }

    @Test("Cancellation discards a delayed read without canceling the service")
    func canceledReadDoesNotPublish() async {
        let request = HanlinComposerRefreshContext(chatID: UUID(), temporary: false, selectionRevision: 1, globallyEnabled: true, serverStates: [])
        let gate = DelayedRead()
        var publications = 0
        let task = Task {
            await HanlinComposerSelectionRefresh.perform(request: request, current: { request }, revision: { 1 }, read: { try await gate.read() }, publish: { _ in publications += 1 })
        }
        while gate.continuation == nil { await Task.yield() }
        task.cancel()
        gate.continuation?.resume(returning: [])
        await task.value
        #expect(publications == 0)
    }
}

// MARK: - 7A.1 OrganizerDockStateTests

@MainActor
@Suite("7A.1 OrganizerDockState — Source Height Formulas, Drag & Resize Thresholds", .serialized)
struct OrganizerDockStateTests {

    @Test("1.1 Default collapsed state matches InteriorOrganizerV3_3 formulas (126pt composer, 161pt panel, 140pt editorMax)")
    func defaultCollapsedStateMatchesSourceFormulas() {
        let state = HanlinOrganizerDockState()
        #expect(state.mode == .collapsed)
        #expect(state.lastExpandedMode == .general)
        #expect(!state.isExpanded)
        #expect(state.measuredInputHeight == 26)
        #expect(state.autoComposerHeight == 126) // min(226, max(126, max(26, 26) + 99))
        #expect(state.maxComposerHeight == 515)  // min(515, max(200, 780) * 0.76)
        #expect(state.composerHeight == 126)
        #expect(state.panelHeight == 161)        // composerHeight + 35
        #expect(state.editorMaxHeight == 140)    // max(140, 126 - 88)
    }

    @Test("1.2 Multiline measuredInputHeight growth (up to 226pt base) and attachment overhead (up to 310pt)")
    func multilineDraftAndAttachmentHeightFormulas() {
        let state = HanlinOrganizerDockState()
        state.measuredInputHeight = 68
        #expect(state.autoComposerHeight == 167) // 68 + 99
        #expect(state.composerHeight == 167)
        #expect(state.panelHeight == 202)        // 167 + 35

        // Large input clamps base to 226, plus attachmentOverheadHeight (62pt) -> 288pt
        state.measuredInputHeight = 180
        state.attachmentOverheadHeight = 62
        #expect(state.autoComposerHeight == 288) // min(310, 226 + 62)
        #expect(state.composerHeight == 288)
        #expect(state.panelHeight == 323)        // 288 + 35
        #expect(state.editorMaxHeight == 140)    // max(140, 288 - 88 - 62 = 138) -> 140
    }

    @Test("1.3 Expanded state sets panelHeight to min(max(composerHeight + 36, effectiveAvailable - 10), composerHeight + 321)")
    func expandedStatePanelAndComposerHeight() {
        let state = HanlinOrganizerDockState()
        state.manualComposerHeight = 320
        #expect(state.composerHeight == 320)
        #expect(state.editorMaxHeight == 232) // max(140, 320 - 88)

        state.openMode(.general)
        #expect(state.isExpanded)
        #expect(state.mode == .general)
        #expect(state.panelHeight == 641) // min(max(320 + 36, 780 - 10), 320 + 321) = 641
    }

    @Test("1.4 Drawer drag gesture threshold (< -34 expands to lastExpandedMode, > 34 collapses, -34...34 no-op)")
    func drawerDragThresholdsMatchSource() {
        let state = HanlinOrganizerDockState()
        state.lastExpandedMode = .tools

        // Within threshold (-34...34): remains collapsed
        state.handleDrawerDragEnded(translationHeight: -34)
        #expect(state.mode == .collapsed)

        // Strictly < -34: expands to lastExpandedMode (.tools)
        state.handleDrawerDragEnded(translationHeight: -35)
        #expect(state.mode == .tools)
        #expect(state.isExpanded)

        // Within threshold while expanded: remains expanded
        state.handleDrawerDragEnded(translationHeight: 34)
        #expect(state.mode == .tools)

        // Strictly > 34: collapses and preserves lastExpandedMode
        state.handleDrawerDragEnded(translationHeight: 35)
        #expect(state.mode == .collapsed)
        #expect(state.lastExpandedMode == .tools)
    }

    @Test("1.5 Composer resize handle drag and +/-72pt accessibility step with snap-to-auto (<= auto + 6pt)")
    func composerResizeDragAndAccessibilityAdjustment() {
        let state = HanlinOrganizerDockState()
        #expect(state.composerHeight == 126)

        // Drag up by 60pt -> composerHeight becomes 186pt
        state.handleComposerResizeChanged(translationHeight: -60)
        #expect(state.composerHeight == 186)
        #expect(state.editorMaxHeight == 140) // max(140, 186 - 88 = 98)

        // End gesture clears gestureStartHeight
        state.handleComposerResizeEnded()
        #expect(state.gestureStartHeight == nil)

        // Accessibility increment (+72pt)
        state.adjustComposerHeightByAccessibility(increment: true)
        #expect(state.composerHeight == 258) // 186 + 72
        #expect(state.editorMaxHeight == 170) // 258 - 88

        // Accessibility decrement (-72pt twice back to 126pt auto snap)
        state.adjustComposerHeightByAccessibility(increment: false)
        #expect(state.composerHeight == 186)
        state.adjustComposerHeightByAccessibility(increment: false)
        #expect(state.composerHeight == 126)
        #expect(state.manualComposerHeight == nil)
    }

    @Test("1.6 Focus and draft changes preserve manual size; a context change resets it")
    func focusAndLifecycleResets() {
        let state = HanlinOrganizerDockState()
        state.openMode(.general)
        state.manualComposerHeight = 220

        // Focusing input collapses drawer automatically while keeping manual height
        state.handleInputFocusChange(true)
        #expect(state.mode == .collapsed)
        #expect(state.manualComposerHeight == 220)

        // Clearing the draft preserves the deliberate manual size.
        state.handleDraftTextChange("")
        #expect(state.manualComposerHeight == 220)
        state.handleDraftTextChange("new draft")
        #expect(state.manualComposerHeight == 220)

        // Switching context key collapses drawer and resets transient measurements
        state.openMode(.tools)
        state.manualComposerHeight = 240
        state.handleContextKeyChange("chat-123")
        #expect(state.contextKey == "chat-123")
        #expect(state.mode == .collapsed)
        #expect(state.manualComposerHeight == nil)
    }

    @Test("1.7 Manual composer resize expands and shrinks effectiveEditorFrameHeight monotonically")
    func manualResizeExpandsInnerEditorFrameHeight() {
        let state = HanlinOrganizerDockState()
        #expect(state.effectiveEditorFrameHeight(intrinsicHeight: 38, minimumInteractiveHeight: 44) == 44)
        #expect(state.effectiveEditorFrameHeight(intrinsicHeight: 240, minimumInteractiveHeight: 44) == 240)

        // Drag up by 60pt (composerHeight = 186pt) -> inner editor frame expands to 98pt
        state.handleComposerResizeChanged(translationHeight: -60)
        state.handleComposerResizeEnded()
        #expect(state.composerHeight == 186)
        #expect(state.effectiveEditorFrameHeight(intrinsicHeight: 38, minimumInteractiveHeight: 44) == 98)

        // Drag up further by 72pt (composerHeight = 258pt) -> inner editor frame expands to 170pt
        state.adjustComposerHeightByAccessibility(increment: true)
        #expect(state.composerHeight == 258)
        #expect(state.effectiveEditorFrameHeight(intrinsicHeight: 38, minimumInteractiveHeight: 44) == 170)

        // Step back down to auto height -> inner editor frame returns to 44pt
        state.adjustComposerHeightByAccessibility(increment: false)
        state.adjustComposerHeightByAccessibility(increment: false)
        #expect(state.manualComposerHeight == nil)
        #expect(state.effectiveEditorFrameHeight(intrinsicHeight: 38, minimumInteractiveHeight: 44) == 44)
    }

    @Test("1.8 Keyboard overlap updates keyboardHeight without double-subtracting when container already shrunk")
    func keyboardOverlapAvoidsDoubleSubtraction() {
        let state = HanlinOrganizerDockState()
        state.availableHeight = 780

        // Container not shrunk by safe area -> full 300pt keyboard overlap applied
        state.updateKeyboardOverlap(300, baselineContainerHeight: 780)
        #expect(state.keyboardHeight == 300)

        // Container already shrunk by 300pt safe area (780 -> 480) -> keyboardHeight is 0 (no double-subtraction)
        state.availableHeight = 480
        state.updateKeyboardOverlap(300, baselineContainerHeight: 780)
        #expect(state.keyboardHeight == 0)

        // Keyboard hidden -> resets to 0
        state.availableHeight = 780
        state.updateKeyboardOverlap(0, baselineContainerHeight: 780)
        #expect(state.keyboardHeight == 0)
    }
}

// MARK: - 7A.2 HanlinComposerDrawerRouteTests

@MainActor
@Suite("7A.2 HanlinComposerDrawerRouteTests — Unified Drawer Modes & Direct Tools Shortcut", .serialized)
struct HanlinComposerDrawerRouteTests {

    @Test("2.1 Tapping `+` and `Tools` swaps drawer modes in-place within the single dock without closing/reopening")
    func switchingPlusAndToolsSwapsModeInSameDock() {
        let coordinator = HanlinComposerPopupCoordinator()
        #expect(coordinator.activePopup == nil)
        #expect(coordinator.dockState.mode == .collapsed)

        // 1 tap on `+` opens .general in the dock
        coordinator.toggle(.general)
        #expect(coordinator.activePopup == .general)
        #expect(coordinator.dockState.mode == .general)
        #expect(coordinator.dockState.isExpanded)

        // Push a subroute inside General, then tap Tools -> swaps directly to .tools and clears generalNavigationPath
        coordinator.pushGeneralSubroute(.prompts, reduceMotion: true)
        #expect(coordinator.generalNavigationPath == [.prompts])

        coordinator.toggle(.tools)
        #expect(coordinator.activePopup == .tools)
        #expect(coordinator.dockState.mode == .tools)
        #expect(coordinator.dockState.isExpanded)
        #expect(coordinator.generalNavigationPath.isEmpty)
        #expect(coordinator.toolsNavigationPath.isEmpty)

        // Push a subroute inside Tools, then tap `+` -> swaps directly to .general and clears toolsNavigationPath
        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: true)
        #expect(coordinator.toolsNavigationPath == [.skillsCenter])

        coordinator.toggle(.general)
        #expect(coordinator.activePopup == .general)
        #expect(coordinator.dockState.mode == .general)
        #expect(coordinator.dockState.isExpanded)
        #expect(coordinator.toolsNavigationPath.isEmpty)

        // Tapping `+` again while .general is open collapses the dock
        coordinator.toggle(.general)
        #expect(coordinator.activePopup == nil)
        #expect(coordinator.dockState.mode == .collapsed)
        #expect(!coordinator.dockState.isExpanded)
        #expect(coordinator.dockState.lastExpandedMode == .general)
    }

    @Test("2.2 Direct 1-tap Tools button opens Tools root immediately from collapsed state")
    func directOneTapToolsOpensToolsRootImmediately() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.presentDirectTools()
        #expect(coordinator.activePopup == .tools)
        #expect(coordinator.dockState.mode == .tools)
        #expect(coordinator.dockState.lastExpandedMode == .tools)
        #expect(coordinator.toolsNavigationPath.isEmpty)

        // Tapping Tools again collapses and remembers .tools as lastExpandedMode for drawer handle tap
        coordinator.toggle(.tools)
        #expect(coordinator.dockState.mode == .collapsed)
        #expect(coordinator.dockState.lastExpandedMode == .tools)

        coordinator.dockState.handleDrawerHandleTap()
        #expect(coordinator.dockState.mode == .tools)
    }

    @Test("2.3 Model presentation and dismissal preserve the open tools page")
    func modelPickerPreservesDrawer() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.presentDirectTools()
        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: true)

        coordinator.toggle(.model)
        #expect(coordinator.isModelPresented)
        #expect(coordinator.activePopup == .tools)
        #expect(coordinator.dockState.mode == .tools)
        #expect(coordinator.dockState.isExpanded)
        #expect(coordinator.toolsNavigationPath == [.skillsCenter])

        coordinator.binding(for: .model).wrappedValue = false
        #expect(!coordinator.isModelPresented)
        #expect(coordinator.activePopup == .tools)
        #expect(coordinator.toolsNavigationPath == [.skillsCenter])
        #expect(coordinator.dockState.isExpanded)
    }

}

// MARK: - 7A.3 CompactRecentConversationsTests

@MainActor
@Suite("7A.3 CompactRecentConversationsTests — Strictly 3 Most Recently Edited Saved Chats", .serialized)
struct CompactRecentConversationsTests {

    @Test("History search does not reuse indices after Unicode case folding changes byte length")
    func historySnippetKeepsOriginalStringIndices() {
        let message = "İ" + String(repeating: "x", count: 60) + "END"
        #expect(message.utf8.count != message.lowercased().utf8.count)
        #expect(ListView.messageSearchSnippet(in: message, searchText: "end")
                == String(repeating: "x", count: 40) + "END")
    }

    @Test("History snippet retains complete emoji graphemes and pointed Hebrew at both context boundaries")
    func historySnippetPreservesUnicodeContext() {
        let before = "👩🏽‍💻"
        let after = "🧑‍🚀"
        let match = "שלוֹם"
        let message = String(repeating: before, count: 60) + match + String(repeating: after, count: 60)
        #expect(ListView.messageSearchSnippet(in: message, searchText: match)
                == String(repeating: before, count: 40) + match + String(repeating: after, count: 40))
    }

    @Test("History snippet returns original short text and rejects absent or empty queries")
    func historySnippetHandlesShortAndAbsentMatches() {
        #expect(ListView.messageSearchSnippet(in: "Before HeLLo אחרי", searchText: "hello") == "Before HeLLo אחרי")
        #expect(ListView.messageSearchSnippet(in: "שלום", searchText: "absent") == nil)
        #expect(ListView.messageSearchSnippet(in: "שלום", searchText: "") == nil)
    }

    @Test("3.1 Selects at most 3 persisted chat records sorted strictly by lastEdited descending, ignoring isPinned")
    func selectsTopThreeByLastEditedIgnoringPinnedAndTemp() {
        let now = Date()
        let chatNewest = ChatRecords(
            id: UUID(),
            name: "Newest Unpinned",
            type: "chat",
            lastEdited: now,
            isPinned: false
        )
        let chatSecond = ChatRecords(
            id: UUID(),
            name: "Second Recent",
            type: "chat",
            lastEdited: now.addingTimeInterval(-60),
            isPinned: false
        )
        let chatThird = ChatRecords(
            id: UUID(),
            name: "Third Recent",
            type: "chat",
            lastEdited: now.addingTimeInterval(-120),
            isPinned: false
        )
        let chatOldPinned = ChatRecords(
            id: UUID(),
            name: "Old Pinned Thread",
            type: "chat",
            lastEdited: now.addingTimeInterval(-3600),
            isPinned: true
        )
        let tempID = UUID()
        let tempChat = ChatRecords(
            id: tempID,
            name: "Unsaved Temporary Chat",
            type: "chat",
            lastEdited: now.addingTimeInterval(60),
            isPinned: false
        )
        let nonChat = ChatRecords(
            id: UUID(),
            name: "Welcome Banner",
            type: "welcome",
            lastEdited: now.addingTimeInterval(120),
            isPinned: true
        )

        let recent = HanlinCompactRecentChats.recentConversations(
            from: [chatOldPinned, chatThird, tempChat, nonChat, chatNewest, chatSecond],
            temporaryChatIDs: [tempID]
        )

        #expect(recent.count == 3)
        #expect(recent.map { $0.name ?? "" } == [
            "Newest Unpinned",
            "Second Recent",
            "Third Recent"
        ])
    }
}

// MARK: - 7A.4 CompactChatRouteTests

@MainActor
@Suite("7A.4 CompactChatRouteTests — Width Threshold (< 640pt) & Workspace Route Identity", .serialized)
struct CompactChatRouteTests {

    @Test("4.1 Compact workspace activates on iPhone and narrow iPad (< 640pt), preserving SplitView on wide iPad (>= 640pt)")
    func compactWorkspaceThresholdMatchesSpec() {
        // iPhone always uses compact workspace
        #expect(HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: true,
            horizontalSizeClass: .compact,
            availableWidth: 393
        ))
        #expect(HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: true,
            horizontalSizeClass: .regular,
            availableWidth: 852
        ))

        // Narrow iPad (Slide Over / 1/3 Split View / narrow Stage Manager < 640pt) uses compact workspace
        #expect(HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: false,
            horizontalSizeClass: .compact,
            availableWidth: 320
        ))
        #expect(HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: false,
            horizontalSizeClass: .regular,
            availableWidth: 639.5
        ))

        // Wide iPad (>= 640pt with regular horizontalSizeClass) keeps NavigationSplitView
        #expect(!HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: false,
            horizontalSizeClass: .regular,
            availableWidth: 640
        ))
        #expect(!HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: false,
            horizontalSizeClass: .regular,
            availableWidth: 1024
        ))
    }

    @Test("4.2 Workspace route distinguishes .allConversations library (composer hidden) from .chat(UUID) (composer visible)")
    func workspaceRouteIdentity() {
        let idA = UUID()
        let idB = UUID()
        let routeLibrary = HanlinCompactWorkspaceRoute.allConversations
        let routeChatA = HanlinCompactWorkspaceRoute.chat(idA)
        let routeChatB = HanlinCompactWorkspaceRoute.chat(idB)

        #expect(routeLibrary != routeChatA)
        #expect(routeChatA != routeChatB)
        #expect(routeChatA == .chat(idA))

        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: []))
        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: [routeChatA]))
        #expect(!HanlinCompactChatWorkspace.isComposerVisible(for: [routeLibrary]))
        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: [routeLibrary, routeChatA]))

        #expect(HanlinCompactChatWorkspace.activeComposerKey(for: []) == "new")
        #expect(HanlinCompactChatWorkspace.activeComposerKey(for: [routeChatA]) == idA.uuidString)
    }
}

// MARK: - 7A.5 ChatComposerSessionBridgeTests

@MainActor
@Suite("7A.5 ChatComposerSessionBridgeTests — Live Endpoint Registration, Stale Unregister Guard & Per-Chat Drafts", .serialized)
struct ChatComposerSessionBridgeTests {

    private static func makeTestEndpoint(
        sessionID: UUID,
        token: UUID = UUID(),
        isReadyToSend: Bool = true,
        message: Binding<String>,
        selectedImages: Binding<[UIImage]> = .constant([]),
        selectedDocumentURLs: Binding<[URL]> = .constant([]),
        ifSearch: Binding<Bool> = .constant(false),
        ifKnowledge: Binding<Bool> = .constant(false),
        ifThink: Binding<Bool> = .constant(false),
        thinkingLength: Binding<Int> = .constant(0),
        ifPlanning: Binding<Bool> = .constant(false),
        ifAudio: Binding<Bool> = .constant(false),
        ifToolUse: Binding<Bool> = .constant(false),
        onSendUser: @escaping () -> Void = {},
        onSendObserve: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {}
    ) -> HanlinActiveComposerSessionBridge.Endpoint {
        let record = ChatRecords(id: sessionID, name: "Test Chat", type: "chat", lastEdited: Date())
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")
        return HanlinActiveComposerSessionBridge.Endpoint(
            sessionID: sessionID,
            registrationToken: token,
            isReadyToSend: isReadyToSend,
            chatRecord: record,
            modelTemp: [model],
            temporaryRecord: false,
            respondIndex: 0,
            selectedModelIndex: .constant(0),
            showScrollToBottomButton: .constant(false),
            needScrollToBottomButton: .constant(false),
            isMultiSelectMode: .constant(false),
            selectedMessageIDs: .constant([]),
            chatTemps: .constant([]),
            showTemperatureSlider: .constant(false),
            temperature: .constant(0.7),
            showTopPSlider: .constant(false),
            topP: .constant(0.95),
            showMaxTokensSlider: .constant(false),
            maxTokens: .constant(2048),
            showMaxMessagesNumSlider: .constant(false),
            maxMessagesNum: .constant(12),
            message: message,
            selectedImages: selectedImages,
            selectedDocumentURLs: selectedDocumentURLs,
            selectedURLs: .constant([]),
            selectedPrompts: .constant([]),
            showPhotoSourceOptions: .constant(false),
            showModelSuggestions: .constant(false),
            filteredModels: .constant([]),
            isResponding: .constant(false),
            isFeedBack: .constant(false),
            ifKnowledge: ifKnowledge,
            ifSearch: ifSearch,
            ifToolUse: ifToolUse,
            ifThink: ifThink,
            ifAudio: ifAudio,
            ifPlanning: ifPlanning,
            thinkingLength: thinkingLength,
            showKnowledgeAlert: .constant(false),
            knowledgeAlertMessage: .constant(""),
            showSearchAlert: .constant(false),
            selectedImageSize: .constant("1024x1024"),
            imageReversePrompt: .constant(""),
            onSelectModel: { _ in },
            onSendUser: onSendUser,
            onSendObserve: onSendObserve,
            onCancel: onCancel
        )
    }

    @Test("Only the current compact conversation registration may release focus after admission")
    func admittedSendFocusRequiresCurrentRegistration() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chat = UUID(), token = UUID()
        bridge.expectedActiveSessionID = chat
        #expect(!bridge.ownsAdmittedComposer(sessionID: chat, token: token))
        bridge.register(endpoint: Self.makeTestEndpoint(sessionID: chat, token: token, message: .constant("text")))
        #expect(bridge.ownsAdmittedComposer(sessionID: chat, token: token))
        #expect(!bridge.ownsAdmittedComposer(sessionID: chat, token: UUID()))
        #expect(!bridge.ownsAdmittedComposer(sessionID: UUID(), token: token))
        bridge.expectedActiveSessionID = UUID()
        #expect(!bridge.ownsAdmittedComposer(sessionID: chat, token: token))
    }

    @Test("5.1 Registers, dispatches send/observe/cancel, and guards against stale unregister from previous ChatView")
    func endpointRegistrationAndStaleUnregisterGuard() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatA = UUID()
        let tokenA = UUID()
        let chatB = UUID()
        let tokenB = UUID()

        var sentUserA = 0
        var sentObserveA = 0
        var cancelledA = 0
        var textA = "Draft A"

        let endpointA = Self.makeTestEndpoint(
            sessionID: chatA,
            token: tokenA,
            message: Binding(get: { textA }, set: { textA = $0 }),
            onSendUser: { sentUserA += 1 },
            onSendObserve: { sentObserveA += 1 },
            onCancel: { cancelledA += 1 }
        )

        bridge.register(endpoint: endpointA)
        #expect(bridge.activeEndpoint?.sessionID == chatA)

        #expect(bridge.performSendUser(expectedSessionID: chatA))
        #expect(bridge.performSendObserve(expectedSessionID: chatA))
        #expect(bridge.performCancel(expectedSessionID: chatA))
        #expect(sentUserA == 1)
        #expect(sentObserveA == 1)
        #expect(cancelledA == 1)

        // Register chatB BEFORE chatA's onDisappear runs -> unregister(chatA) must NOT clear chatB
        var textB = "Draft B"
        let endpointB = Self.makeTestEndpoint(
            sessionID: chatB,
            token: tokenB,
            message: Binding(get: { textB }, set: { textB = $0 })
        )
        bridge.register(endpoint: endpointB)
        #expect(bridge.activeEndpoint?.sessionID == chatB)

        bridge.unregister(sessionID: chatA, token: tokenA)
        #expect(bridge.activeEndpoint?.sessionID == chatB)

        bridge.unregister(sessionID: chatB, token: tokenB)
        #expect(bridge.activeEndpoint == nil)
    }

    @Test("Current draft owner prevents stale render snapshots from restoring or caching old text")
    func liveDraftOwnerKeepsBridgeSnapshotsCurrent() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatID = UUID()
        let draft = HanlinComposerDraft(text: "Cached older draft")
        var endpoint = Self.makeTestEndpoint(
            sessionID: chatID,
            message: Binding(get: { "" }, set: { draft.text = $0 })
        )
        endpoint.readCurrentMessageState = { draft.snapshot }
        bridge.snapshotDraft(from: endpoint)

        draft.text = "Latest native edit"
        bridge.register(endpoint: endpoint)
        #expect(draft.text == "Latest native edit")
        #expect(bridge.activeEndpoint?.currentMessage == "Latest native edit")
        #expect(bridge.perChatDrafts[chatID]?.message == "Latest native edit")

        // Send clears the original owner before any render acknowledges it.
        draft.text = ""
        bridge.update(endpoint: endpoint)
        #expect(bridge.perChatDrafts[chatID]?.message.isEmpty == true)
        bridge.unregister(sessionID: chatID, token: endpoint.registrationToken)
        #expect(bridge.perChatDrafts[chatID]?.message.isEmpty == true)
    }

    @Test("5.2 Per-chat draft snapshots isolate text, attachments, and toggles across Chat A and Chat B")
    func perChatDraftSnapshotsIsolateState() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatA = UUID()
        let chatB = UUID()
        let docURL = URL(fileURLWithPath: "/tmp/docA.txt")

        var textA = "Draft in A"
        var docsA = [docURL]
        var searchA = true
        let endpointA = Self.makeTestEndpoint(
            sessionID: chatA,
            message: Binding(get: { textA }, set: { textA = $0 }),
            selectedDocumentURLs: Binding(get: { docsA }, set: { docsA = $0 }),
            ifSearch: Binding(get: { searchA }, set: { searchA = $0 })
        )
        bridge.snapshotDraft(from: endpointA)

        var textB = "Draft in B"
        var knowledgeB = true
        let endpointB = Self.makeTestEndpoint(
            sessionID: chatB,
            message: Binding(get: { textB }, set: { textB = $0 }),
            ifKnowledge: Binding(get: { knowledgeB }, set: { knowledgeB = $0 })
        )
        bridge.snapshotDraft(from: endpointB)

        #expect(bridge.perChatDrafts[chatA]?.message == "Draft in A")
        #expect(bridge.perChatDrafts[chatA]?.selectedDocumentURLs == [docURL])
        #expect(bridge.perChatDrafts[chatA]?.ifSearch == true)

        #expect(bridge.perChatDrafts[chatB]?.message == "Draft in B")
        #expect(bridge.perChatDrafts[chatB]?.selectedDocumentURLs.isEmpty == true)
        #expect(bridge.perChatDrafts[chatB]?.ifKnowledge == true)

        // Restoring into a fresh Chat A endpoint restores Chat A's snapshot
        var restoredTextA = ""
        var restoredDocsA: [URL] = []
        var restoredSearchA = false
        let freshEndpointA = Self.makeTestEndpoint(
            sessionID: chatA,
            message: Binding(get: { restoredTextA }, set: { restoredTextA = $0 }),
            selectedDocumentURLs: Binding(get: { restoredDocsA }, set: { restoredDocsA = $0 }),
            ifSearch: Binding(get: { restoredSearchA }, set: { restoredSearchA = $0 })
        )
        bridge.register(endpoint: freshEndpointA)
        #expect(restoredTextA == "Draft in A")
        #expect(restoredDocsA == [docURL])
        #expect(restoredSearchA == true)
    }


    @Test("Quote-only drafts return to their original chat in either registration order", arguments: [false, true])
    func quoteOnlyDraftSurvivesConversationSwitch(registersBeforeDisappearance: Bool) throws {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatA = UUID(), chatB = UUID()
        let excerpt = "שלום 👩🏽‍💻"
        let rendered = excerpt + " — " + excerpt
        let range = (rendered as NSString).range(of: excerpt, options: .backwards)
        let quoteA = try #require(HanlinMessageQuote(conversationID: chatA, messageID: UUID(),
            text: excerpt, sourceBlockID: "original-block", sourcePartID: "original-part",
            renderedText: rendered, range: range))
        let quoteB = try #require(HanlinMessageQuote(conversationID: chatB, messageID: UUID(), text: "Only in B"))

        let draftA = HanlinComposerDraft()
        var endpointA = Self.makeTestEndpoint(sessionID: chatA, message: .constant(""))
        endpointA.capabilityDraft = draftA
        endpointA.chatRecord.messages = [ChatMessages(id: quoteA.messageID, role: "assistant",
            text: rendered, record: endpointA.chatRecord)]
        bridge.expectedActiveSessionID = chatA
        bridge.register(endpoint: endpointA)
        // Quote-only changes occur on the mounted draft without an endpoint update.
        #expect(draftA.attachQuote(quoteA))
        #expect(draftA.attachQuote(quoteB))

        let draftB = HanlinComposerDraft()
        var endpointB = Self.makeTestEndpoint(sessionID: chatB, message: .constant(""))
        endpointB.capabilityDraft = draftB
        bridge.expectedActiveSessionID = chatB
        if registersBeforeDisappearance { bridge.register(endpoint: endpointB) }
        bridge.unregister(sessionID: chatA, token: endpointA.registrationToken)
        if !registersBeforeDisappearance { bridge.register(endpoint: endpointB) }
        #expect(draftB.quoteSnapshot.isEmpty)
        #expect(draftB.attachQuote(quoteB))

        let reopenedA = HanlinComposerDraft()
        var remountedA = Self.makeTestEndpoint(sessionID: chatA, message: .constant(""))
        remountedA.chatRecord = endpointA.chatRecord
        remountedA.capabilityDraft = reopenedA
        bridge.expectedActiveSessionID = chatA
        bridge.register(endpoint: remountedA)
        #expect(reopenedA.text.isEmpty)
        #expect(reopenedA.quoteSnapshot == [quoteA])
        #expect(reopenedA.quoteSnapshot.first?.hasExactRenderedRange == true)
        #expect(draftB.quoteSnapshot == [quoteB])

        reopenedA.removeQuote(id: quoteA.id)
        bridge.register(endpoint: remountedA)
        #expect(reopenedA.quoteSnapshot.isEmpty)
        bridge.unregister(sessionID: chatA, token: remountedA.registrationToken)
        var emptyRemount = Self.makeTestEndpoint(sessionID: chatA, message: .constant(""))
        emptyRemount.chatRecord = remountedA.chatRecord
        emptyRemount.capabilityDraft = HanlinComposerDraft()
        let emptyDraft = try #require(emptyRemount.capabilityDraft)
        #expect(bridge.restorableQuotes(sessionID: chatA, record: emptyRemount.chatRecord, draft: emptyDraft) == [])
        bridge.register(endpoint: emptyRemount)
        #expect(emptyRemount.capabilityDraft?.quoteSnapshot.isEmpty == true)
        #expect(emptyDraft.hasEditedQuotes)
    }

    @Test("Same-row handoff reads live quotes before unregister", arguments: [false, true])
    func liveOwnerPrecedesStaleSnapshot(removesLast: Bool) throws {
        let bridge = HanlinActiveComposerSessionBridge()
        let id = UUID()
        bridge.expectedActiveSessionID = id
        var first = Self.makeTestEndpoint(sessionID: id, message: .constant(""))
        let row = first.chatRecord
        let owner = HanlinComposerDraft()
        first.capabilityDraft = owner
        let quote = try #require(HanlinMessageQuote(conversationID: id, messageID: UUID(), text: "שלום 🐳"))
        row.messages = [ChatMessages(id: quote.messageID, role: "assistant", text: quote.text, record: row)]
        if removesLast { owner.attachQuote(quote) }
        bridge.register(endpoint: first)
        if removesLast { owner.removeQuote(id: quote.id) } else { owner.attachQuote(quote) }

        let fresh = HanlinComposerDraft()
        var second = Self.makeTestEndpoint(sessionID: id, message: .constant(""))
        second.chatRecord = row
        second.capabilityDraft = fresh
        let expected = removesLast ? [] : [quote]
        #expect(bridge.restorableQuotes(sessionID: id, record: row, draft: fresh) == expected)
        bridge.register(endpoint: second)
        bridge.unregister(sessionID: id, token: first.registrationToken)
        #expect(fresh.hasEditedQuotes && fresh.quoteSnapshot == expected)

        bridge.unregister(sessionID: id, token: second.registrationToken)
        var unavailable = Self.makeTestEndpoint(sessionID: id, message: .constant(""))
        unavailable.chatRecord = row
        unavailable.isReadyToSend = false
        unavailable.capabilityDraft = HanlinComposerDraft()
        #expect(bridge.registerUnavailableEndpointIfVacant(unavailable))
        let next = HanlinComposerDraft()
        #expect(bridge.restorableQuotes(sessionID: id, record: row, draft: next) == expected)
        bridge.unregister(sessionID: id, token: unavailable.registrationToken)
        #expect(bridge.restorableQuotes(sessionID: id, record: row, draft: next) == expected)
        row.messages = []
        #expect(bridge.restorableQuotes(sessionID: id, record: row, draft: next) == [])
    }

    @Test("An unavailable endpoint before first mount leaves durable quotes eligible")
    func unavailableProjectionDoesNotCountAsRemovingTheLastQuote() {
        let bridge = HanlinActiveComposerSessionBridge()
        let id = UUID()
        bridge.expectedActiveSessionID = id
        var unavailable = Self.makeTestEndpoint(sessionID: id, message: .constant(""))
        unavailable.isReadyToSend = false
        unavailable.capabilityDraft = HanlinComposerDraft()
        #expect(bridge.registerUnavailableEndpointIfVacant(unavailable))
        let fresh = HanlinComposerDraft()
        #expect(bridge.perChatDrafts[id] != nil)
        #expect(bridge.restorableQuotes(sessionID: id, record: unavailable.chatRecord, draft: fresh) == nil)
        bridge.unregister(sessionID: id, token: unavailable.registrationToken)
        #expect(bridge.restorableQuotes(sessionID: id, record: unavailable.chatRecord, draft: fresh) == nil)
    }

    @Test("Quote cache rejects a replacement row and stays cleared after temporary deletion", arguments: [false, true])
    func quoteCacheCannotBorrowOriginalRowOrRecreateClearedDraft(clearsTemporaryDraft: Bool) throws {
        let bridge = HanlinActiveComposerSessionBridge()
        let chat = UUID(), otherChat = UUID()
        let quote = try #require(HanlinMessageQuote(conversationID: chat, messageID: UUID(), text: "Original quote"))
        var endpoint = Self.makeTestEndpoint(sessionID: chat, message: .constant(""))
        endpoint.temporaryRecord = clearsTemporaryDraft
        let originalDraft = HanlinComposerDraft()
        endpoint.capabilityDraft = originalDraft
        #expect(originalDraft.attachQuote(quote))
        bridge.expectedActiveSessionID = chat
        bridge.register(endpoint: endpoint)

        if clearsTemporaryDraft { bridge.clearCachedDraft(for: chat) }
        bridge.expectedActiveSessionID = otherChat
        bridge.register(endpoint: Self.makeTestEndpoint(sessionID: otherChat, message: .constant("")))
        bridge.unregister(sessionID: chat, token: endpoint.registrationToken)
        if clearsTemporaryDraft { #expect(bridge.perChatDrafts[chat] == nil) }

        var replacement = Self.makeTestEndpoint(sessionID: chat, message: .constant(""))
        if clearsTemporaryDraft { replacement.chatRecord = endpoint.chatRecord }
        let draft = HanlinComposerDraft()
        replacement.capabilityDraft = draft
        bridge.expectedActiveSessionID = chat
        #expect(bridge.restorableQuotes(sessionID: chat, record: replacement.chatRecord, draft: draft) == nil)
        bridge.register(endpoint: replacement)
        #expect(draft.quoteSnapshot.isEmpty)
    }

    @Test("Draft restoration preserves the UUID-resolved model after catalog reorder or deletion", arguments: [false, true])
    func cachedDraftKeepsStableModelSelection(selectedModelWasDeleted: Bool) {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatID = UUID()
        let chosen = AllModels(name: "chosen", displayName: "Chosen model", position: 0, company: "OPENAI")
        let other = AllModels(name: "other", displayName: "Other model", position: 1, company: "OPENAI")
        let image = UIImage()
        let document = URL(fileURLWithPath: "/tmp/stable-model-draft.txt")
        var cachedEndpoint = Self.makeTestEndpoint(
            sessionID: chatID, message: .constant("Original unsent draft"),
            selectedImages: .constant([image]), selectedDocumentURLs: .constant([document]),
            ifSearch: .constant(true), ifThink: .constant(true), thinkingLength: .constant(2048),
            ifPlanning: .constant(true), ifAudio: .constant(true), ifToolUse: .constant(false)
        )
        cachedEndpoint.modelTemp = [chosen, other]
        cachedEndpoint.chatRecord.selectedModelID = chosen.id
        bridge.snapshotDraft(from: cachedEndpoint)
        #expect(bridge.perChatDrafts[chatID]?.selectedModelIndex == 0)

        // ChatView resolves UUID before registering its remounted endpoint.
        // The old cached index remains valid, but now identifies the other model.
        var selectedIndex = selectedModelWasDeleted ? -1 : 1
        let resolvedIndex = selectedIndex
        var restoredText = ""
        var restoredImages: [UIImage] = []
        var restoredDocuments: [URL] = []
        var restoredSearch = false, restoredThink = false, restoredPlanning = false
        var restoredAudio = false, restoredToolUse = true
        var restoredThinkingLength = 0
        var remounted = Self.makeTestEndpoint(
            sessionID: chatID, message: Binding(get: { restoredText }, set: { restoredText = $0 }),
            selectedImages: Binding(get: { restoredImages }, set: { restoredImages = $0 }),
            selectedDocumentURLs: Binding(get: { restoredDocuments }, set: { restoredDocuments = $0 }),
            ifSearch: Binding(get: { restoredSearch }, set: { restoredSearch = $0 }),
            ifThink: Binding(get: { restoredThink }, set: { restoredThink = $0 }),
            thinkingLength: Binding(get: { restoredThinkingLength }, set: { restoredThinkingLength = $0 }),
            ifPlanning: Binding(get: { restoredPlanning }, set: { restoredPlanning = $0 }),
            ifAudio: Binding(get: { restoredAudio }, set: { restoredAudio = $0 }),
            ifToolUse: Binding(get: { restoredToolUse }, set: { restoredToolUse = $0 })
        )
        remounted.chatRecord = cachedEndpoint.chatRecord
        remounted.modelTemp = selectedModelWasDeleted ? [other] : [other, chosen]
        remounted.selectedModelIndex = Binding(get: { selectedIndex }, set: { selectedIndex = $0 })
        bridge.register(endpoint: remounted)

        #expect(selectedIndex == resolvedIndex)
        #expect(bridge.activeEndpoint?.selectedModelIndex.wrappedValue == resolvedIndex)
        #expect(bridge.perChatDrafts[chatID]?.selectedModelIndex == resolvedIndex)
        #expect(remounted.chatRecord.selectedModelID == chosen.id)
        #expect(restoredText == "Original unsent draft")
        #expect(restoredImages.count == 1 && restoredImages.first === image)
        #expect(restoredDocuments == [document])
        #expect(restoredSearch && restoredThink && restoredPlanning && restoredAudio && !restoredToolUse)
        #expect(restoredThinkingLength == 2048)
    }

    @Test("Legacy drafts without a UUID retain their cached model-index restoration")
    func cachedDraftRetainsLegacyIndexRestoration() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatID = UUID()
        let first = AllModels(name: "first", displayName: "First", position: 0, company: "OPENAI")
        let second = AllModels(name: "second", displayName: "Second", position: 1, company: "OPENAI")
        var original = Self.makeTestEndpoint(sessionID: chatID, message: .constant("Legacy unsent draft"))
        original.modelTemp = [first, second]
        original.selectedModelIndex = .constant(1)
        #expect(original.chatRecord.selectedModelID == nil)
        bridge.snapshotDraft(from: original)

        var selectedIndex = 0
        var restoredText = ""
        var remounted = Self.makeTestEndpoint(
            sessionID: chatID, message: Binding(get: { restoredText }, set: { restoredText = $0 })
        )
        remounted.modelTemp = [first, second]
        remounted.selectedModelIndex = Binding(get: { selectedIndex }, set: { selectedIndex = $0 })
        bridge.register(endpoint: remounted)

        #expect(selectedIndex == 1)
        #expect(bridge.perChatDrafts[chatID]?.selectedModelIndex == 1)
        #expect(remounted.chatRecord.selectedModelID == nil)
        #expect(restoredText == "Legacy unsent draft")
    }

    @Test("Turning off the current chat's tool-use binding preserves another chat's setting")
    func toolUseBindingRemainsScopedToItsChat() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatA = UUID(), chatB = UUID()
        var textA = "A", textB = "B"
        var toolsA = true, toolsB = true
        let endpointA = Self.makeTestEndpoint(
            sessionID: chatA, message: Binding(get: { textA }, set: { textA = $0 }),
            ifToolUse: Binding(get: { toolsA }, set: { toolsA = $0 })
        )
        let endpointB = Self.makeTestEndpoint(
            sessionID: chatB, message: Binding(get: { textB }, set: { textB = $0 }),
            ifToolUse: Binding(get: { toolsB }, set: { toolsB = $0 })
        )
        bridge.snapshotDraft(from: endpointB)
        endpointA.ifToolUse.wrappedValue = false
        bridge.snapshotDraft(from: endpointA)
        #expect(!toolsA)
        #expect(toolsB)
        #expect(bridge.perChatDrafts[chatA]?.ifToolUse == false)
        #expect(bridge.perChatDrafts[chatB]?.ifToolUse == true)
    }

    @Test("Clearing one temporary chat's MCP selection leaves the other chat intact")
    func temporaryMCPSelectionClearDoesNotCrossChats() async throws {
        let store = MCPChatSelectionStore()
        let chatA = UUID(), chatB = UUID(), serverA = UUID(), serverB = UUID()
        try await store.setSelection([serverA], chatID: chatA, temporary: true)
        try await store.setSelection([serverB], chatID: chatB, temporary: true)
        try await store.setSelection([], chatID: chatA, temporary: true)
        let a = try await store.selection(chatID: chatA, temporary: true)
        let b = try await store.selection(chatID: chatB, temporary: true)
        #expect(a == [])
        #expect(b == [serverB])
    }

    @Test("5.3 Out-of-order stale endpoint registration is rejected when expectedActiveSessionID does not match")
    func outOfOrderStaleRegistrationRejected() {
        let bridge = HanlinActiveComposerSessionBridge()
        let chatA = UUID()
        let chatB = UUID()
        bridge.expectedActiveSessionID = chatB

        var textA = "Stale A"
        let endpointA = Self.makeTestEndpoint(
            sessionID: chatA,
            message: Binding(get: { textA }, set: { textA = $0 })
        )
        bridge.register(endpoint: endpointA)
        #expect(bridge.activeEndpoint == nil)

        var textB = "Active B"
        let endpointB = Self.makeTestEndpoint(
            sessionID: chatB,
            message: Binding(get: { textB }, set: { textB = $0 })
        )
        bridge.register(endpoint: endpointB)
        #expect(bridge.activeEndpoint?.sessionID == chatB)
    }

    @Test("5.4 Layout mode transition guard preserves temporary chat state across width transitions")
    func layoutModeTransitionPreservesTemporaryChat() {
        let bridge = HanlinActiveComposerSessionBridge()
        let tempChatID = UUID()

        bridge.setTemporaryChat(true, for: tempChatID)
        #expect(bridge.isTemporaryChat(tempChatID))
        #expect(bridge.temporaryChatIDs.contains(tempChatID))

        bridge.beginLayoutModeTransition()
        #expect(bridge.isTransitioningLayoutMode == true)
        #expect(bridge.isTemporaryChat(tempChatID))

        bridge.endLayoutModeTransition()
        #expect(bridge.isTransitioningLayoutMode == false)
        #expect(bridge.isTemporaryChat(tempChatID))

        bridge.clearCachedDraft(for: tempChatID)
        #expect(!bridge.isTemporaryChat(tempChatID))
    }
}

// MARK: - 7A.6 PendingFirstTurnTests

@MainActor
@Suite("7A.6 PendingFirstTurnTests — Home First-Send State Machine & Cancellation", .serialized)
struct PendingFirstTurnTests {

    @Test("6.1 Sending from Home creates chat, transitions to .awaitingEndpoint, and dispatches once ChatView registers")
    func homeFirstTurnDispatchesOnEndpointRegistration() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Hello from compact Home"
        let createdChatID = UUID()
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")

        let returnedID = bridge.beginHomeFirstTurn(availableModels: [model]) { selectedModelID in
            #expect(selectedModelID == model.id)
            return ChatRecords(id: createdChatID, name: "New Chat", type: "chat", lastEdited: Date())
        }
        #expect(returnedID == createdChatID)
        #expect(bridge.homeMessage.isEmpty)
        #expect(bridge.pendingFirstTurn?.targetChatID == createdChatID)
        #expect(bridge.pendingFirstTurn?.status == .awaitingEndpoint(targetChatID: createdChatID))
        #expect(bridge.pendingFirstTurn?.isPendingHandoff == true)

        var transferredText = ""
        var userSendDispatched = 0
        let record = ChatRecords(id: createdChatID, name: "New Chat", type: "chat", lastEdited: Date())
        let endpoint = HanlinActiveComposerSessionBridge.Endpoint(
            sessionID: createdChatID,
            registrationToken: UUID(),
            isReadyToSend: true,
            chatRecord: record,
            modelTemp: [model],
            temporaryRecord: false,
            respondIndex: 0,
            selectedModelIndex: .constant(0),
            showScrollToBottomButton: .constant(false),
            needScrollToBottomButton: .constant(false),
            isMultiSelectMode: .constant(false),
            selectedMessageIDs: .constant([]),
            chatTemps: .constant([]),
            showTemperatureSlider: .constant(false),
            temperature: .constant(0.7),
            showTopPSlider: .constant(false),
            topP: .constant(0.95),
            showMaxTokensSlider: .constant(false),
            maxTokens: .constant(2048),
            showMaxMessagesNumSlider: .constant(false),
            maxMessagesNum: .constant(12),
            message: Binding(get: { transferredText }, set: { transferredText = $0 }),
            selectedImages: .constant([]),
            selectedDocumentURLs: .constant([]),
            selectedURLs: .constant([]),
            selectedPrompts: .constant([]),
            showPhotoSourceOptions: .constant(false),
            showModelSuggestions: .constant(false),
            filteredModels: .constant([]),
            isResponding: .constant(false),
            isFeedBack: .constant(false),
            ifKnowledge: .constant(false),
            ifSearch: .constant(false),
            ifToolUse: .constant(false),
            ifThink: .constant(false),
            ifAudio: .constant(false),
            ifPlanning: .constant(false),
            thinkingLength: .constant(0),
            showKnowledgeAlert: .constant(false),
            knowledgeAlertMessage: .constant(""),
            showSearchAlert: .constant(false),
            selectedImageSize: .constant("1024x1024"),
            imageReversePrompt: .constant(""),
            onSelectModel: { _ in },
            onSendUser: { userSendDispatched += 1 },
            onSendObserve: {},
            onCancel: {}
        )

        bridge.register(endpoint: endpoint)
        #expect(transferredText == "Hello from compact Home")
        #expect(userSendDispatched == 1)
        #expect(bridge.pendingFirstTurn?.status == .dispatched(targetChatID: createdChatID))
        #expect(bridge.pendingFirstTurn?.isPendingHandoff == false)
    }

    @Test("Imported MiniApp repair uses the mounted composer once and preserves Home and conversation settings")
    func importedMiniAppRepairDispatchesOnceAndPreservesDraftAndSettings() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Unsent Home draft"
        bridge.homeSelectedURLs = ["https://example.com/unsent"]
        bridge.homeIfThink = true
        let createdChatID = UUID()
        let submissionID = UUID()
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")
        #expect(bridge.beginImportedFirstTurn(submissionID: submissionID,
            text: "Repair the attached source with the original compiler", documentURLs: [],
            targetChatID: createdChatID, selectedModelIndex: 0))
        #expect(bridge.pendingFirstTurn?.status == .awaitingEndpoint(targetChatID: createdChatID))
        #expect(bridge.homeMessage == "Unsent Home draft")
        #expect(bridge.homeSelectedURLs == ["https://example.com/unsent"])
        var transferredText = ""
        var userSendDispatched = 0
        var temperature = 0.45
        var maxTokens = 16384
        var thinks = true
        var usesTools = false
        let record = ChatRecords(id: createdChatID, name: "MiniApp repair", type: "chat", lastEdited: Date())
        let endpoint = HanlinActiveComposerSessionBridge.Endpoint(
            sessionID: createdChatID,
            registrationToken: UUID(),
            isReadyToSend: true,
            chatRecord: record,
            modelTemp: [model],
            temporaryRecord: false,
            respondIndex: 0,
            selectedModelIndex: .constant(0),
            showScrollToBottomButton: .constant(false),
            needScrollToBottomButton: .constant(false),
            isMultiSelectMode: .constant(false),
            selectedMessageIDs: .constant([]),
            chatTemps: .constant([]),
            showTemperatureSlider: .constant(false),
            temperature: Binding(get: { temperature }, set: { temperature = $0 }),
            showTopPSlider: .constant(false),
            topP: .constant(0.95),
            showMaxTokensSlider: .constant(false),
            maxTokens: Binding(get: { maxTokens }, set: { maxTokens = $0 }),
            showMaxMessagesNumSlider: .constant(false),
            maxMessagesNum: .constant(12),
            message: Binding(get: { transferredText }, set: { transferredText = $0 }),
            selectedImages: .constant([]),
            selectedDocumentURLs: .constant([]),
            selectedURLs: .constant([]),
            selectedPrompts: .constant([]),
            showPhotoSourceOptions: .constant(false),
            showModelSuggestions: .constant(false),
            filteredModels: .constant([]),
            isResponding: .constant(false),
            isFeedBack: .constant(false),
            ifKnowledge: .constant(false),
            ifSearch: .constant(false),
            ifToolUse: Binding(get: { usesTools }, set: { usesTools = $0 }),
            ifThink: Binding(get: { thinks }, set: { thinks = $0 }),
            ifAudio: .constant(false),
            ifPlanning: .constant(false),
            thinkingLength: .constant(0),
            showKnowledgeAlert: .constant(false),
            knowledgeAlertMessage: .constant(""),
            showSearchAlert: .constant(false),
            selectedImageSize: .constant("1024x1024"),
            imageReversePrompt: .constant(""),
            onSelectModel: { _ in },
            onSendUser: { userSendDispatched += 1 },
            onSendObserve: {},
            onCancel: {}
        )

        bridge.register(endpoint: endpoint)
        #expect(transferredText == "Repair the attached source with the original compiler")
        #expect(userSendDispatched == 1)
        #expect(bridge.pendingFirstTurn?.status == .dispatched(targetChatID: createdChatID))
        #expect(temperature == 0.45)
        #expect(maxTokens == 16384)
        #expect(thinks)
        #expect(usesTools)
        #expect(bridge.homeMessage == "Unsent Home draft")
        #expect(bridge.homeSelectedURLs == ["https://example.com/unsent"])
        #expect(bridge.homeIfThink)
        #expect(bridge.beginImportedFirstTurn(submissionID: submissionID, text: "Duplicate delivery",
            documentURLs: [], targetChatID: createdChatID, selectedModelIndex: 0))
        bridge.register(endpoint: endpoint)
        #expect(userSendDispatched == 1)
        #expect(transferredText == "Repair the attached source with the original compiler")
    }

    @Test("Cancelled MiniApp handoff preserves the unrelated Home draft and rejects a second in-flight repair")
    func cancelledMiniAppRepairPreservesHomeDraft() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Unrelated unsent text"
        bridge.homeIfSearch = true
        let firstID = UUID()
        let chatID = UUID()
        #expect(bridge.beginImportedFirstTurn(submissionID: firstID, text: "Repair request",
            documentURLs: [], targetChatID: chatID, selectedModelIndex: 0))
        #expect(!bridge.beginImportedFirstTurn(submissionID: UUID(), text: "Second request",
            documentURLs: [], targetChatID: UUID(), selectedModelIndex: 0))
        #expect(bridge.pendingFirstTurn?.submissionID == firstID)
        bridge.cancelPendingFirstTurn()
        #expect(bridge.pendingFirstTurn?.status == .cancelled(reason: "Cancelled by navigation"))
        #expect(bridge.homeMessage == "Unrelated unsent text")
        #expect(bridge.homeIfSearch)
    }

    @Test("6.2 Cancelling pending first turn before endpoint registration prevents late execution")
    func cancellingPendingFirstTurnPreventsExecution() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Cancel before mount"
        let createdChatID = UUID()
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")

        _ = bridge.beginHomeFirstTurn(availableModels: [model]) { selectedModelID in
            #expect(selectedModelID == model.id)
            return ChatRecords(id: createdChatID, name: "New Chat", type: "chat", lastEdited: Date())
        }
        #expect(bridge.pendingFirstTurn?.isPendingHandoff == true)

        bridge.cancelPendingFirstTurn()
        #expect(bridge.pendingFirstTurn?.status == .cancelled(reason: "Cancelled by navigation"))
        #expect(bridge.pendingFirstTurn?.isPendingHandoff == false)
        #expect(bridge.homeMessage == "Cancel before mount")
    }

    @Test("6.3 Rejected send rolls back to .failed and restores all Home draft fields including URLs and mode flags")
    func rejectedSendRollsBackAndRestoresHomeDraft() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Recoverable Home Turn"
        bridge.homeSelectedURLs = ["https://example.com/spec"]
        bridge.homeSelectedDocumentURLs = [URL(fileURLWithPath: "/tmp/spec.pdf")]
        bridge.homeIfSearch = true
        bridge.homeIfThink = true
        let createdChatID = UUID()
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")

        let returnedID = bridge.beginHomeFirstTurn(availableModels: [model]) { selectedModelID in
            #expect(selectedModelID == model.id)
            return ChatRecords(id: createdChatID, name: "New Chat", type: "chat", lastEdited: Date())
        }
        #expect(returnedID == createdChatID)
        #expect(bridge.homeMessage.isEmpty)
        #expect(bridge.homeSelectedURLs.isEmpty)

        var transferredText = ""
        let record = ChatRecords(id: createdChatID, name: "New Chat", type: "chat", lastEdited: Date())
        let rejectingEndpoint = HanlinActiveComposerSessionBridge.Endpoint(
            sessionID: createdChatID,
            registrationToken: UUID(),
            isReadyToSend: true,
            chatRecord: record,
            modelTemp: [model],
            temporaryRecord: false,
            respondIndex: 0,
            selectedModelIndex: .constant(0),
            showScrollToBottomButton: .constant(false),
            needScrollToBottomButton: .constant(false),
            isMultiSelectMode: .constant(false),
            selectedMessageIDs: .constant([]),
            chatTemps: .constant([]),
            showTemperatureSlider: .constant(false),
            temperature: .constant(0.7),
            showTopPSlider: .constant(false),
            topP: .constant(0.95),
            showMaxTokensSlider: .constant(false),
            maxTokens: .constant(2048),
            showMaxMessagesNumSlider: .constant(false),
            maxMessagesNum: .constant(12),
            message: Binding(get: { transferredText }, set: { transferredText = $0 }),
            selectedImages: .constant([]),
            selectedDocumentURLs: .constant([]),
            selectedURLs: .constant([]),
            selectedPrompts: .constant([]),
            showPhotoSourceOptions: .constant(false),
            showModelSuggestions: .constant(false),
            filteredModels: .constant([]),
            isResponding: .constant(false),
            isFeedBack: .constant(false),
            ifKnowledge: .constant(false),
            ifSearch: .constant(false),
            ifToolUse: .constant(false),
            ifThink: .constant(false),
            ifAudio: .constant(false),
            ifPlanning: .constant(false),
            thinkingLength: .constant(0),
            showKnowledgeAlert: .constant(false),
            knowledgeAlertMessage: .constant(""),
            showSearchAlert: .constant(false),
            selectedImageSize: .constant("1024x1024"),
            imageReversePrompt: .constant(""),
            onSelectModel: { _ in },
            onSendUser: {},
            onSendObserve: {},
            onCancel: {},
            validateSendAcceptance: { false }
        )

        bridge.register(endpoint: rejectingEndpoint)
        #expect(bridge.pendingFirstTurn?.status == .failed(reason: "Target ChatView rejected first-turn send."))
        #expect(bridge.pendingFirstTurn?.isAccepted == false)
        #expect(bridge.homeMessage == "Recoverable Home Turn")
        #expect(bridge.homeSelectedURLs == ["https://example.com/spec"])
        #expect(bridge.homeSelectedDocumentURLs == [URL(fileURLWithPath: "/tmp/spec.pdf")])
        #expect(bridge.homeIfSearch == true)
        #expect(bridge.homeIfThink == true)
    }


    @Test("Cancelled or failed first-turn handoffs preserve newer Home choices", arguments: [false, true])
    func recoveredFirstTurnPreservesNewHomeSettings(cancelled: Bool) throws {
        let bridge = HanlinActiveComposerSessionBridge()
        let models = [
            AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI"),
            AllModels(name: "gpt-4o", displayName: "GPT-4o", position: 1, company: "OPENAI")
        ]
        bridge.homeMessage = "Original Home turn"
        bridge.homeSelectedURLs = ["https://example.com/original"]
        bridge.homeIfSearch = true
        bridge.homeIfKnowledge = true
        bridge.homeIfToolUse = false
        bridge.homeIfThink = true
        bridge.homeThinkingLength = 1024
        bridge.homeIfPlanning = true
        bridge.homeIfAudio = true
        bridge.homeSelectedImageSize = "portrait"
        bridge.homeImageReversePrompt = "Original image prompt"
        let targetID = UUID()
        var creations = 0
        let returnedID = bridge.beginHomeFirstTurn(availableModels: models) { modelID in
            creations += 1
            #expect(modelID == models[0].id)
            return ChatRecords(id: targetID, name: "New Chat", type: "chat", lastEdited: Date())
        }
        let original = try #require(bridge.pendingFirstTurn)
        #expect(returnedID == targetID)
        #expect(original.status == .awaitingEndpoint(targetChatID: targetID))
        #expect(bridge.homeMessage.isEmpty)
        #expect(bridge.homeSelectedURLs.isEmpty)
        // Handoff clears payload only; preferences remain live for the next draft.
        #expect(bridge.homeIfSearch)
        #expect(bridge.homeSelectedImageSize == "portrait")

        bridge.homeMessage = "טיוטה חדשה"
        bridge.homeSelectedURLs = ["https://example.com/new"]
        bridge.homeSelectedModelIndex = 1
        bridge.homeIfSearch = false
        bridge.homeIfKnowledge = false
        bridge.homeIfToolUse = true
        bridge.homeIfThink = false
        bridge.homeThinkingLength = 2048
        bridge.homeIfPlanning = false
        bridge.homeIfAudio = false
        bridge.homeSelectedImageSize = "landscape"
        bridge.homeImageReversePrompt = "הנחיה חדשה"
        if cancelled {
            bridge.cancelPendingFirstTurn(reason: "Left the pending conversation")
        } else {
            bridge.failPendingFirstTurn(reason: "Target became unavailable")
        }

        let finished = try #require(bridge.pendingFirstTurn)
        #expect(creations == 1)
        #expect(finished.submissionID == original.submissionID)
        #expect(finished.status == (cancelled
            ? .cancelled(reason: "Left the pending conversation")
            : .failed(reason: "Target became unavailable")))
        #expect(!finished.isPendingHandoff)
        #expect(!finished.isAccepted)
        #expect(finished.text == "Original Home turn")
        #expect(finished.selectedURLs == ["https://example.com/original"])
        #expect(finished.selectedModelIndex == 0)
        #expect(finished.ifSearch)
        #expect(bridge.homeMessage == "טיוטה חדשה")
        #expect(bridge.homeSelectedURLs == ["https://example.com/new"])
        #expect(bridge.homeSelectedModelIndex == 1)
        #expect(!bridge.homeIfSearch)
        #expect(!bridge.homeIfKnowledge)
        #expect(bridge.homeIfToolUse)
        #expect(!bridge.homeIfThink)
        #expect(bridge.homeThinkingLength == 2048)
        #expect(!bridge.homeIfPlanning)
        #expect(!bridge.homeIfAudio)
        #expect(bridge.homeSelectedImageSize == "landscape")
        #expect(bridge.homeImageReversePrompt == "הנחיה חדשה")
    }

    @Test("6.4 Invalid or hidden homeSelectedModelIndex is strictly refused without silent fallback")
    func invalidHomeSelectedModelIndexRefused() {
        let bridge = HanlinActiveComposerSessionBridge()
        bridge.homeMessage = "Should not silently switch model"
        bridge.homeSelectedModelIndex = 5 // Out of bounds
        let model = AllModels(name: "gpt-4o-mini", displayName: "GPT-4o Mini", position: 0, company: "OPENAI")

        let returnedID = bridge.beginHomeFirstTurn(availableModels: [model]) { selectedModelID in
            #expect(selectedModelID == model.id)
            return ChatRecords(id: UUID(), name: "New Chat", type: "chat", lastEdited: Date())
        }
        #expect(returnedID == nil)
        #expect(bridge.homeMessage == "Should not silently switch model")
        #expect(bridge.pendingFirstTurn == nil)
    }
}

// MARK: - 7A.7 ModelPopoverZoomOrderTests

@MainActor
@Suite("7A.7 ModelPopoverZoomOrderTests — One Native Resize and Stable Independent Presentation", .serialized)
struct ModelPopoverZoomOrderTests {
    @Test("The real native catalog registration feeds the existing picker without index drift")
    func nativeCatalogRegistrationFeedsExistingPickerWithoutIndexDrift() throws {
        #if canImport(HanlinAgentCore)
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let first = AllModels(name: "first", displayName: "First", position: 3, company: "OPENAI")
        let hidden = AllModels(name: "hidden", displayName: "Hidden", position: 5, company: "CUSTOM", isHidden: true)
        let selected = AllModels(name: "selected", displayName: "Selected", position: 8, company: "CUSTOM")
        context.insert(first)
        context.insert(hidden)
        context.insert(selected)
        try context.save()
        let descriptor = FetchDescriptor<AllModels>(sortBy: [SortDescriptor(\.position)])
        let original = try context.fetch(descriptor)
        let selectedIndex = try #require(original.firstIndex(where: { $0.id == selected.id }))

        let native = try HanlinAppleModelCatalogAdapter.register(in: context)
        let repeated = try HanlinAppleModelCatalogAdapter.register(in: context)
        let models = try context.fetch(descriptor)
        let nativeIndex = try #require(models.firstIndex(where: { $0.id == native.id }))
        #expect(native.id == HanlinAppleModelCatalogAdapter.catalogID)
        #expect(native.id == repeated.id)
        #expect(native.name == HanlinAppleOnDeviceProvider.modelID)
        #expect(models.count == original.count + 1)
        #expect(Array(models.prefix(original.count)).map(\.id) == original.map(\.id))
        #expect(models[selectedIndex].id == selected.id)
        #expect(nativeIndex == original.count)

        let available = HanlinAppleOnDeviceProvider.availability == .available
        let actual = HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: HanlinAppleModelCatalogAdapter.catalogID, nativeAvailable: available)
        #expect(actual.contains(nativeIndex) == available)
        #expect(actual.contains(selectedIndex))
        #expect(!actual.contains(1)) // Hidden row retains its original array slot.
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: HanlinAppleModelCatalogAdapter.catalogID, nativeAvailable: false) == [0, 2])
        #expect(HanlinModelPickerPopover.visibleModelIndices(models,
            nativeID: HanlinAppleModelCatalogAdapter.catalogID, nativeAvailable: true) == [0, 2, 3])
        #expect(models[nativeIndex].id == native.id) // Unavailable does not rewrite a saved selection.
        #else
        Issue.record("Native picker integration requires HanlinAgentCore linked into the app and test target.")
        #endif
    }

    @Test("Native generation keeps default behavior and honors supplied temperature and token limits")
    func nativeGenerationConfigurationPreservesOriginalSettings() {
        #if canImport(HanlinAgentCore)
        let native = HanlinAppleOnDeviceProvider.configuration()
        let defaults = HanlinAppleModelCatalogAdapter.generationConfiguration()
        #expect(defaults.temperature == native.temperature)
        #expect(defaults.topP == native.topP)
        #expect(defaults.maxTokens == native.maxTokens)

        let requested = HanlinAppleModelCatalogAdapter.generationConfiguration(
            temperature: 0.45, maxTokens: 768)
        #expect(requested.temperature == 0.45)
        #expect(requested.maxTokens == 768)
        #expect(requested.topP == HanlinChatGenerationDefaults.topP)
        #expect(requested.modelID == native.modelID)
        #expect(requested.baseModelID == native.baseModelID)
        #expect(requested.endpoint == native.endpoint)
        #expect(requested.apiKey.isEmpty)
        #expect(!requested.supportsToolUse)
        #expect(!requested.supportsReasoning)
        #else
        Issue.record("Native configuration requires the original HanlinAgentCore and HanlinChatCore modules.")
        #endif
    }

    @Test("Explicit native top-P reaches the real provider's unsupported-setting rejection")
    func nativeGenerationRejectsUnsupportedTopPThroughOriginalEngine() async throws {
        #if canImport(HanlinAgentCore)
        let configuration = HanlinAppleModelCatalogAdapter.generationConfiguration(
            temperature: 0.45, topP: 0.8, maxTokens: 768)
        // Fail before entering the actual provider if a regression drops top-P.
        // The original provider rejects this value before checking availability
        // or creating a FoundationModels session.
        try #require(configuration.topP == 0.8)
        let engine = HanlinAISDKAgentEngine(
            configuration: configuration, model: .v3(HanlinAppleLanguageModel()))
        let stream = try await engine.stream(
            messages: [.init(role: .user, text: "Unsupported setting admission")],
            baseSystemPrompt: nil, tools: [],
            prepareStep: { (_: Int) async in .init(activeToolAliases: []) })
        var visibleOutput = false
        do {
            for try await event in stream {
                if case .textDelta = event { visibleOutput = true }
            }
            Issue.record("The original native provider must reject explicit top-P.")
        } catch {
            #expect(error as? HanlinAppleProviderError == .unsupportedSettings)
        }
        #expect(!visibleOutput)
        #else
        Issue.record("Native settings admission requires the original HanlinAgentCore and HanlinChatCore modules.")
        #endif
    }

    @Test("New conversations use the available native row without requiring a remote credential")
    func nativeOnlyConversationCreationRespectsActualAvailabilityAndCatalogIndices() {
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 0, company: "OPENAI")
        let native = AllModels(id: HanlinAppleModelCatalogAdapter.catalogID,
            name: "apple-system-on-device", displayName: "On-device", position: 9, company: "APPLE", systemProvision: false)
        let models = [cloud, native]
        let originalIDs = models.map(\.id)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: true, downloadedLocalModels: []) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: false, downloadedLocalModels: []) == nil)
        let provider = APIKeys(company: "OPENAI", key: "fixture-only", isHidden: false)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: true, downloadedLocalModels: []) == 0)
        provider.isHidden = true
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [provider],
            nativeAvailable: true, downloadedLocalModels: []) == 1)
        native.isHidden = true
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [],
            nativeAvailable: true, downloadedLocalModels: []) == nil)
        #expect(models.map(\.id) == originalIDs)
    }

    @Test("Local-only creation requires the original enabled provider and an actual downloaded model")
    func downloadedLocalConversationCreationDoesNotTreatCatalogPresenceAsReadiness() {
        let missing = AllModels(name: "not-downloaded", displayName: "Not downloaded", position: 0, company: "LOCAL", systemProvision: false)
        let installed = AllModels(name: "installed", displayName: "Installed", position: 3, company: "LOCAL", systemProvision: false)
        let models = [missing, installed]
        let local = APIKeys(company: "LOCAL", key: "LOCAL", requestURL: "LOCAL", isHidden: false)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [local],
            nativeAvailable: false, downloadedLocalModels: ["installed"]) == 1)
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [local],
            nativeAvailable: false, downloadedLocalModels: []) == nil)
        local.isHidden = true
        #expect(HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: [local],
            nativeAvailable: false, downloadedLocalModels: ["installed"]) == nil)
    }

    @Test("Canvas presentation retains its original record and model across endpoint changes")
    func canvasPresentationRetainsItsOriginalOrigin() throws {
        let record = ChatRecords(name: "Original Canvas", type: "chat")
        var canvas = CanvasData()
        canvas.content = "print(6 * 7)"
        record.canvas = canvas
        let original = AllModels(name: "original", displayName: "Original", position: 0, company: "CUSTOM")
        var models = [original]
        let presentation = try #require(HanlinCanvasPresentation(record: record, models: models, selectedModelIndex: 0))
        models.removeAll()
        #expect(presentation.record === record)
        #expect(presentation.model === original)
        #expect(presentation.record.canvas?.content == "print(6 * 7)")
        #expect(HanlinCanvasPresentation(record: record, models: models, selectedModelIndex: 0) == nil)
        #expect(HanlinCanvasPresentation(record: record, models: [original], selectedModelIndex: -1) == nil)
        #expect(HanlinCanvasPresentation(record: record, models: [original], selectedModelIndex: 1) == nil)
    }

    @Test("Native picker visibility preserves original indices and explicit selection")
    func nativeVisibilityKeepsOriginalIndices() {
        let nativeID = UUID()
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 0, company: "OPENAI")
        let hidden = AllModels(name: "hidden", displayName: "Hidden", position: 1, company: "OPENAI", isHidden: true)
        let native = AllModels(id: nativeID, name: "native", displayName: "Native", position: 2, company: "APPLE")
        let next = AllModels(name: "next", displayName: "Next", position: 3, company: "OPENAI")
        let duplicate = AllModels(id: nativeID, name: "duplicate", displayName: "Duplicate", position: 4, company: "APPLE")
        let models = [cloud, hidden, native, next, duplicate]
        let selectedModelIndex = 2
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID, nativeAvailable: false) == [0, 3])
        #expect(HanlinModelPickerPopover.visibleModelIndices(models, nativeID: nativeID, nativeAvailable: true) == [0, 2, 3])
        #expect(models[selectedModelIndex] === native)
    }

    @Test("Compact picker exposes an available native row beyond favorites and preserves explicit indices")
    func compactNativeVisibilityKeepsFeaturedAndSelectedIndices() {
        let nativeID = UUID()
        let clouds = (0..<6).map { index in
            AllModels(name: "cloud-\(index)", displayName: "Cloud \(index)", position: index, company: "CUSTOM")
        }
        let native = AllModels(id: nativeID, name: "native", displayName: "Native", position: 10, company: "APPLE")
        let duplicate = AllModels(id: nativeID, name: "duplicate", displayName: "Duplicate", position: 11, company: "APPLE")
        let models = clouds + [native, duplicate]
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: 5,
            nativeID: nativeID, nativeAvailable: true) == [5, 0, 1, 2, 6])
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: 5,
            nativeID: nativeID, nativeAvailable: false) == [5, 0, 1, 2])
        let selectedNativeIndex = 6
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: selectedNativeIndex,
            nativeID: nativeID, nativeAvailable: true) == [6, 0, 1, 2])
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(models, selectedModelIndex: selectedNativeIndex,
            nativeID: nativeID, nativeAvailable: false) == [0, 1, 2, 3])
        #expect(models[selectedNativeIndex] === native)
        native.isHidden = true
        #expect(HanlinModelPickerPopover.compactFeaturedIndices(Array(models.dropLast()), selectedModelIndex: 5,
            nativeID: nativeID, nativeAvailable: true) == [5, 0, 1, 2])
    }


    @Test("Native resize callbacks leave the SwiftUI update and reject a superseded delivery")
    func nativeCallbacksAreDeferredAndSuperseded() async {
        let host = HanlinModelSizingHost(content: HanlinModelHostedView(
            content: Text("Model picker"), environment: EnvironmentValues()))
        var oldCallbacks = 0
        var currentCallbacks = 0
        let target = CGSize(width: 344, height: 472)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            host.resize(to: CGSize(width: 286, height: 324), animated: false) { oldCallbacks += 1 }
            host.resize(to: target, animated: false) {
                currentCallbacks += 1
                done.resume()
            }
            #expect(oldCallbacks == 0)
            #expect(currentCallbacks == 0)
        }
        #expect(host.preferredContentSize == target)
        #expect(oldCallbacks == 0)
        #expect(currentCallbacks == 1)
    }

    @Test("All Models enters once together with the native target size")
    func singleEntryUpdatesRouteAndSizeTogether() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.measuredContainerSize = CGSize(width: 500, height: 768)
        coordinator.open(.model)
        coordinator.pushModelSubroute()
        coordinator.pushModelSubroute()
        #expect(coordinator.modelNavigationPath == [.allModels])
        #expect(coordinator.modelFrameExpanded)
        #expect(coordinator.isModelAnimatingExpand)
        let generation = coordinator.modelPresentationGeneration
        let expandedSize = coordinator.modelPopoverSize
        coordinator.modelFrameResizeDidComplete(presentationID: generation,
                                                size: CGSize(width: 286, height: 324))
        #expect(coordinator.isModelAnimatingExpand)
        coordinator.modelFrameResizeDidComplete(presentationID: generation, size: expandedSize)
        coordinator.modelFrameResizeDidComplete(presentationID: generation, size: expandedSize)
        #expect(coordinator.modelNavigationPath == [.allModels])
        #expect(!coordinator.isModelAnimatingExpand)
    }

    @Test("An old presentation cannot finish the reopened picker's native resize")
    func staleNativeResizeCannotCompleteReopenedPresentation() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.model)
        let previousGeneration = coordinator.modelPresentationGeneration
        coordinator.pushModelSubroute()
        coordinator.close(.model)
        coordinator.open(.model)
        coordinator.pushModelSubroute()
        coordinator.modelFrameResizeDidComplete(presentationID: previousGeneration, size: coordinator.modelPopoverSize)
        #expect(coordinator.modelNavigationPath == [.allModels])
        #expect(coordinator.isModelAnimatingExpand)
        coordinator.modelFrameResizeDidComplete(presentationID: coordinator.modelPresentationGeneration,
                                                size: coordinator.modelPopoverSize)
        #expect(!coordinator.isModelAnimatingExpand)
        #expect(coordinator.modelNavigationPath == [.allModels])
    }

    @Test("Back during native expansion immediately replaces route and target without a second entrance")
    func backDuringExpansionRejectsObsoleteTarget() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.measuredContainerSize = CGSize(width: 500, height: 768)
        coordinator.open(.model)
        coordinator.pushModelSubroute()
        let expandedSize = coordinator.modelPopoverSize
        coordinator.popModelSubroute()
        #expect(coordinator.modelNavigationPath.isEmpty)
        #expect(!coordinator.modelFrameExpanded)
        #expect(coordinator.modelDestinationDisappeared)
        coordinator.modelFrameResizeDidComplete(presentationID: coordinator.modelPresentationGeneration,
                                                size: expandedSize)
        #expect(coordinator.isModelAnimatingExpand)
        coordinator.modelFrameResizeDidComplete(presentationID: coordinator.modelPresentationGeneration,
                                                size: coordinator.modelPopoverSize)
        #expect(!coordinator.isModelAnimatingExpand)
        #expect(coordinator.modelNavigationPath.isEmpty)
    }

    @Test("Reentering during native shrink keeps one destination and ignores the old compact target")
    func reenterDuringShrinkKeepsOneDestination() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.measuredContainerSize = CGSize(width: 500, height: 768)
        coordinator.open(.model)
        let compactSize = coordinator.modelPopoverSize
        coordinator.pushModelSubroute()
        coordinator.popModelSubroute()
        coordinator.pushModelSubroute()
        coordinator.modelFrameResizeDidComplete(presentationID: coordinator.modelPresentationGeneration,
                                                size: compactSize)
        #expect(coordinator.modelFrameExpanded)
        #expect(coordinator.modelNavigationPath == [.allModels])
        #expect(coordinator.isModelAnimatingExpand)
    }

    @Test("Popover dimensions remain inside narrow and short measured containers")
    func popoverFitsSmallContainer() {
        let coordinator = HanlinComposerPopupCoordinator()
        let target = CGSize(width: 344, height: 472)
        #expect(coordinator.responsiveSize(target: target,
            availableContainerSize: CGSize(width: 220, height: 220)) == CGSize(width: 200, height: 192))
        #expect(coordinator.responsiveSize(target: target,
            availableContainerSize: CGSize(width: 500, height: 400)) == CGSize(width: 344, height: 372))
        #expect(coordinator.responsiveSize(target: target,
            availableContainerSize: CGSize(width: 1024, height: 768)) == target)
    }

    @Test("Dismissing during expansion leaves no pending route that can reopen the picker")
    func dismissedResizeCannotReopenPicker() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.model)
        coordinator.pushModelSubroute()
        let oldGeneration = coordinator.modelPresentationGeneration
        let expandedSize = coordinator.modelPopoverSize
        coordinator.close(.model)
        coordinator.modelFrameResizeDidComplete(presentationID: oldGeneration, size: expandedSize)
        #expect(!coordinator.isModelPresented)
        #expect(coordinator.modelNavigationPath.isEmpty)
        #expect(!coordinator.modelFrameExpanded)
        #expect(!coordinator.isModelAnimatingExpand)
    }

    @Test("7.3 With Reduce Motion enabled, expansion and .allModels navigation happen immediately")
    func reduceMotionNavigatesImmediately() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.toggle(.model)
        coordinator.pushModelSubroute(.allModels, reduceMotion: true)
        #expect(coordinator.modelFrameExpanded)
        #expect(coordinator.modelNavigationPath == [.allModels])

        coordinator.popModelSubroute(reduceMotion: true)
        #expect(!coordinator.modelFrameExpanded)
        #expect(coordinator.modelNavigationPath.isEmpty)
    }
}

// MARK: - 7A.8 ComposerActionsParityTests

@MainActor
@Suite("7A.8 ComposerActionsParityTests — Capability Truth Table & Classic Badge/Chip Parity", .serialized)
struct ComposerActionsParityTests {

    @Test("8.1 Capability snapshot and active mode chips use classic hammer.fill and truthful counts")
    func capabilityAndChipsUseClassicVocabulary() {
        let model = AllModels(
            name: "gpt-4o-mini",
            displayName: "GPT-4o Mini",
            position: 0,
            company: "OPENAI",
            supportsSearch: true,
            supportsTextGen: true,
            supportsMultimodal: true,
            supportsReasoning: true,
            supportReasoningChange: true,
            supportsToolUse: true
        )
        let cap = HanlinComposerActionBridge.capabilitySnapshot(for: model)
        #expect(cap.hasModel)
        #expect(cap.supportsSearch)
        #expect(cap.supportsToolUse)
        #expect(cap.supportsThinkingLengthMenu)

        let chips = HanlinComposerActionBridge.activeModeChips(
            capability: cap,
            ifSearch: true,
            ifKnowledge: false,
            ifThink: true,
            thinkingLength: 2,
            ifPlanning: false,
            ifAudio: false,
            ifToolUse: true,
            activeMCPServerCount: 2,
            selectedImageSize: "1024x1024"
        )
        let toolsChip = chips.first { $0.kind == .tools }
        #expect(toolsChip != nil)
        #expect(toolsChip?.systemImage == "hammer.fill")

        let shortcutCount = HanlinComposerActionBridge.activeToolsShortcutCount(
            capability: cap,
            ifToolUse: true,
            activeMCPServerCount: 2
        )
        #expect(shortcutCount == 3)
    }

    @Test("Detached groups reflect enabled model-supported modes and MCP configuration")
    func detachedCapabilitiesProjectRealModeState() {
        let model = AllModels(name: "test", displayName: "Test", position: 0, company: "OPENAI",
                              supportsSearch: true, supportsTextGen: true, supportsMultimodal: true,
                              supportsReasoning: true, supportReasoningChange: true, supportsToolUse: true)
        let cap = HanlinComposerActionBridge.capabilitySnapshot(for: model)
        func project(search: Bool, knowledge: Bool, thinking: Bool, planning: Bool, tools: Bool, mcp: Int, mcpEnabled: Bool, skills: Bool = false, runtimes: Bool = false) -> [HanlinDetachedCapability] {
            let chips = HanlinComposerActionBridge.activeModeChips(
                capability: cap, ifSearch: search, ifKnowledge: knowledge, ifThink: thinking,
                thinkingLength: 0, ifPlanning: planning, ifAudio: false, ifToolUse: tools,
                activeMCPServerCount: mcp, selectedImageSize: "1:1"
            )
            return HanlinDetachedCapability.enabled(from: chips, mcpEnabled: mcpEnabled, hasModel: cap.hasModel,
                                                     toolUseEnabled: tools && cap.supportsToolUse,
                                                     toolsEligible: true, skillsEligible: skills, runtimesEligible: runtimes)
        }
        #expect(project(search: false, knowledge: false, thinking: false, planning: false, tools: false, mcp: 0, mcpEnabled: true).isEmpty)
        #expect(project(search: false, knowledge: true, thinking: false, planning: false, tools: false, mcp: 0, mcpEnabled: true) == [.search])
        #expect(project(search: true, knowledge: true, thinking: true, planning: true, tools: true, mcp: 2, mcpEnabled: true, skills: true, runtimes: true) == [.search, .thinking, .tools, .skills, .mcp, .runtimes])
        #expect(project(search: false, knowledge: false, thinking: false, planning: false, tools: false, mcp: 2, mcpEnabled: false).isEmpty)
        #expect(project(search: false, knowledge: false, thinking: false, planning: false, tools: false, mcp: 2, mcpEnabled: true, skills: true, runtimes: true).isEmpty)
        #expect(!project(search: false, knowledge: false, thinking: false, planning: false, tools: true, mcp: 2, mcpEnabled: false).contains(.mcp))

        let unsupported = HanlinComposerActionBridge.capabilitySnapshot(for: nil)
        let unsupportedChips = HanlinComposerActionBridge.activeModeChips(
            capability: unsupported, ifSearch: true, ifKnowledge: false, ifThink: true,
            thinkingLength: 0, ifPlanning: false, ifAudio: true, ifToolUse: true,
            activeMCPServerCount: 0, selectedImageSize: "1:1"
        )
        #expect(HanlinDetachedCapability.enabled(from: unsupportedChips, mcpEnabled: true, hasModel: false,
                                                  toolUseEnabled: false, toolsEligible: true, skillsEligible: true, runtimesEligible: true).isEmpty)

        let mandatory = AllModels(name: "fixed-reasoning", displayName: "Fixed", position: 1, company: "OPENAI",
                                  supportsSearch: false, supportsTextGen: true, supportsMultimodal: false,
                                  supportsReasoning: true, supportReasoningChange: false, supportsToolUse: false)
        let fixedChips = HanlinComposerActionBridge.activeModeChips(
            capability: HanlinComposerActionBridge.capabilitySnapshot(for: mandatory), ifSearch: false,
            ifKnowledge: false, ifThink: true, thinkingLength: 0, ifPlanning: true,
            ifAudio: false, ifToolUse: false, activeMCPServerCount: 0, selectedImageSize: "1:1"
        )
        #expect(HanlinDetachedCapability.enabled(from: fixedChips, mcpEnabled: true, hasModel: true,
                                                  toolUseEnabled: false, toolsEligible: false, skillsEligible: false, runtimesEligible: false) == [.thinking])
        #expect(!HanlinDetachedCapability.thinking.canDisable(from: fixedChips))
        let imageModel = AllModels(name: "image", displayName: "Image", position: 2, company: "OPENAI", supportsImageGen: true)
        let imageChips = HanlinComposerActionBridge.activeModeChips(
            capability: HanlinComposerActionBridge.capabilitySnapshot(for: imageModel), ifSearch: false,
            ifKnowledge: false, ifThink: false, thinkingLength: 0, ifPlanning: false,
            ifAudio: false, ifToolUse: false, activeMCPServerCount: 0, selectedImageSize: "1:1"
        )
        #expect(HanlinDetachedCapability.enabled(from: imageChips, mcpEnabled: false, hasModel: true,
                                                  toolUseEnabled: false, toolsEligible: false, skillsEligible: false, runtimesEligible: false) == [.creative])
        #expect(HanlinDetachedCapability.creative.contextAction(imageGenerationActive: true) == .chooseModel)
        #expect(HanlinDetachedCapability.creative.contextAction(imageGenerationActive: false) == .disableModes)
        #expect(HanlinDetachedCapability.skills.contextAction(imageGenerationActive: false) == .disableChatToolUse)
        #expect(HanlinDetachedCapability.runtimes.contextAction(imageGenerationActive: false) == .disableChatToolUse)
        #expect(HanlinDetachedCapability.mcp.contextAction(imageGenerationActive: false) == .clearChatMCPSelection)
        #expect(HanlinDetachedCapabilityChips.usesCompactLayout(width: 509))
        #expect(!HanlinDetachedCapabilityChips.usesCompactLayout(width: 510))
    }

    @Test("Closing model presentation leaves projection unchanged until selected model changes")
    func imageCapabilityFollowsActualModelAfterPickerCancellation() {
        let image = AllModels(name: "image", displayName: "Image", position: 0, company: "OPENAI", supportsImageGen: true)
        let text = AllModels(name: "text", displayName: "Text", position: 1, company: "OPENAI", supportsImageGen: false)
        var selected = image
        func visibleCapabilities() -> [HanlinDetachedCapability] {
            let snapshot = HanlinComposerActionBridge.capabilitySnapshot(for: selected)
            let chips = HanlinComposerActionBridge.activeModeChips(
                capability: snapshot, ifSearch: false, ifKnowledge: false, ifThink: false,
                thinkingLength: 0, ifPlanning: false, ifAudio: false, ifToolUse: false,
                activeMCPServerCount: 0, selectedImageSize: "1:1"
            )
            return HanlinDetachedCapability.enabled(from: chips, mcpEnabled: false, hasModel: snapshot.hasModel,
                                                     toolUseEnabled: false, toolsEligible: false,
                                                     skillsEligible: false, runtimesEligible: false)
        }
        let coordinator = HanlinComposerPopupCoordinator()
        #expect(visibleCapabilities() == [.creative])
        #expect(HanlinDetachedCapability.creative.contextAction(imageGenerationActive: true) == .chooseModel)
        coordinator.open(.model)
        coordinator.closeAll() // Cancellation changes only presentation, not selected model.
        #expect(visibleCapabilities() == [.creative])
        selected = text // Changes the test's selected model; this is not a UI interaction test.
        #expect(visibleCapabilities().isEmpty)
    }
}

// MARK: - 7A.9 OriginalSourceNonRegressionTests

@MainActor
@Suite("7A.9 OriginalSourceNonRegressionTests — Canonical Classic Chat Sources", .serialized)
struct OriginalSourceNonRegressionTests {
    private struct SourcePreservationContract: Decodable {
        struct File: Decodable {
            let normalizedBytes: Int
            let normalizedSHA256: String
        }
        let schemaVersion: Int
        let files: [String: File]
        let identifierOwners: [String: String]
        let appDelegations: [String]
    }

    private struct SourcePreservationAmendment: Decodable {
        struct Transition: Decodable {
            let path: String
            let from: SourcePreservationContract.File
            let to: SourcePreservationContract.File
        }
        let schemaVersion: Int
        let baseContractPath: String
        let baseContractSHA256: String
        let acceptedSourceCommit: String
        let approvedSourcePatchSHA256: String
        let transitions: [Transition]
    }

    private enum SourcePreservationAmendmentError: Error, Equatable {
        case invalidAuthority, invalidTransitionCount, invalidPath
        case invalidPreimage, invalidApprovedSource, digestMismatch
    }

    private func applyingApprovedAmendment(
        _ data: Data, to contract: SourcePreservationContract
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationAmendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.acceptedSourceCommit == "467cfcab9764334a44584f04dd9f0376cab8e6ed",
              amendment.approvedSourcePatchSHA256 == "6ce4f9667959c86a8f4bcde2d2556aa3e9713163295650feb53e03e41c0d8b68" else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == 1, let transition = amendment.transitions.first else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        guard transition.path == "AI_HLY/Services/ChatServices/APIManager.swift",
              let original = contract.files[transition.path] else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        guard transition.from.normalizedBytes == original.normalizedBytes,
              transition.from.normalizedSHA256 == original.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidPreimage
        }
        guard transition.to.normalizedBytes == 226115,
              transition.to.normalizedSHA256 == "fa423e890c1447a77dd8c978bc3124e9385d12098b04aec472303562d312be25" else {
            throw SourcePreservationAmendmentError.invalidApprovedSource
        }
        // Hash the entire amendment as delivered, including its approval metadata.
        // No source bytes under test can generate or amend an expected value.
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == "75c2332849daa13718451e8bdf6695901fe9e0af8176fbb70669d07523da2e8b" else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        files[transition.path] = transition.to
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

    // Each later transition is independently pinned. The original V2 and
    // 467cfcab amendment validators remain unchanged and run first.
    private struct ApprovedSourceFollowup {
        let documentPath: String
        let sourceCommit: String
        let sourcePatchSHA256: String
        let documentSHA256: String
        let from: SourcePreservationContract.File
        let to: SourcePreservationContract.File
    }

    private static let approvedSourceFollowups: [ApprovedSourceFollowup] = [
        .init(
            documentPath: "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_b8fbe35c.json",
            sourceCommit: "b8fbe35c424b7e43a6bf70b9f793e1637d8c9b54",
            sourcePatchSHA256: "d7440d8758f807b24b4f5828e10ab3aac599dfc76dd980ab5ef80b9feed3faf2",
            documentSHA256: "b47472c935494d4ffb756fed153f4ce14a7de27264ba50a6c4066bba1be53c3a",
            from: .init(normalizedBytes: 226115,
                        normalizedSHA256: "fa423e890c1447a77dd8c978bc3124e9385d12098b04aec472303562d312be25"),
            to: .init(normalizedBytes: 227762,
                      normalizedSHA256: "d7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02")
        ),
        .init(
            documentPath: "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_8afb193e.json",
            sourceCommit: "8afb193e3ee67492ca4e6b8b750bf76efe4ded0c",
            sourcePatchSHA256: "0b1d89172705b253c6d63e3180f3cb6fcd10de6d5151416e5985eea09a999eae",
            documentSHA256: "3091c78bfc4f6868a4bdb59d9e7846dc759e86398d4f9e64da116f2506ddd7c6",
            from: .init(normalizedBytes: 227762,
                        normalizedSHA256: "d7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02"),
            to: .init(normalizedBytes: 232119,
                      normalizedSHA256: "6830f2541fb965402b0f86ddbd9ce278591151a184314fcfcdd66a4010541d84")
        )
    ]

    private func applyingApprovedFollowupAmendment(
        _ data: Data, to contract: SourcePreservationContract,
        authority: ApprovedSourceFollowup
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationAmendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.acceptedSourceCommit == authority.sourceCommit,
              amendment.approvedSourcePatchSHA256 == authority.sourcePatchSHA256 else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == 1, let transition = amendment.transitions.first else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        guard transition.path == "AI_HLY/Services/ChatServices/APIManager.swift",
              let original = contract.files[transition.path] else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        guard original.normalizedBytes == authority.from.normalizedBytes,
              original.normalizedSHA256 == authority.from.normalizedSHA256,
              transition.from.normalizedBytes == original.normalizedBytes,
              transition.from.normalizedSHA256 == original.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidPreimage
        }
        guard transition.to.normalizedBytes == authority.to.normalizedBytes,
              transition.to.normalizedSHA256 == authority.to.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidApprovedSource
        }
        // This also pins the complete prior-amendment and source-review metadata.
        // Expected values never come from the protected file under test.
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == authority.documentSHA256 else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        files[transition.path] = transition.to
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

    // The W1 integration is a separate, exact three-file authority. All earlier
    // single-file amendment validators remain unchanged and must run first.
    private static let approvedIntegrationDocumentPath =
        "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_INTEGRATION_8dc44016.json"
    private static let approvedIntegrationDocumentSHA256 =
        "28a7b74ca02940a8146d8a92122d3766666fe2c3dbb8432292d58262026da3c4"
    private static let approvedIntegrationTransitions: [SourcePreservationAmendment.Transition] = [
        .init(
            path: "AI_HLY/Downstream/ChatPresentation/ChatMarkdownView.swift",
            from: .init(normalizedBytes: 9587,
                        normalizedSHA256: "ae38210d8943e7a76aab9695d3b545666349f45a47d0e6c2ec1e90ad4f0cf99c"),
            to: .init(normalizedBytes: 15236,
                      normalizedSHA256: "53d825c90beb61790cfb396e3896f754785d8c2a18647404a90ed0e6947b1016")
        ),
        .init(
            path: "AI_HLY/Services/ChatServices/APIManager.swift",
            from: .init(normalizedBytes: 232119,
                        normalizedSHA256: "6830f2541fb965402b0f86ddbd9ce278591151a184314fcfcdd66a4010541d84"),
            to: .init(normalizedBytes: 288024,
                      normalizedSHA256: "fc5950b411c026fafec5177ec380f05e3f33b1fe83eea8e485c766b22df1d8cf")
        ),
        .init(
            path: "AI_HLY/Views/Components/ChatViewComponents.swift",
            from: .init(normalizedBytes: 216385,
                        normalizedSHA256: "15875a20addac6bc43ada66e7c3b929118a0f8ad19159d91ace9a8274e9448c9"),
            to: .init(normalizedBytes: 213810,
                      normalizedSHA256: "70a0d9faad5188b7bd5afece8b8a733c9ea92ec1171ff498242043f5f7bd19b3")
        )
    ]

    private func applyingApprovedIntegrationAmendment(
        _ data: Data, to contract: SourcePreservationContract
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationAmendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.acceptedSourceCommit == "8dc4401633ab5427a4ed3c7ca18e807177ec7741",
              amendment.approvedSourcePatchSHA256 == "175889f3c004060c4a57b9d812aa257f2b9812458a6763fe8b58f7302e7c5223" else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == Self.approvedIntegrationTransitions.count else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        let paths = amendment.transitions.map(\.path)
        let approvedPaths = Set(Self.approvedIntegrationTransitions.map(\.path))
        guard Set(paths).count == paths.count, Set(paths) == approvedPaths else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        for authority in Self.approvedIntegrationTransitions {
            guard let original = contract.files[authority.path],
                  let transition = amendment.transitions.first(where: { $0.path == authority.path }) else {
                throw SourcePreservationAmendmentError.invalidPath
            }
            guard original.normalizedBytes == authority.from.normalizedBytes,
                  original.normalizedSHA256 == authority.from.normalizedSHA256,
                  transition.from.normalizedBytes == original.normalizedBytes,
                  transition.from.normalizedSHA256 == original.normalizedSHA256 else {
                throw SourcePreservationAmendmentError.invalidPreimage
            }
            guard transition.to.normalizedBytes == authority.to.normalizedBytes,
                  transition.to.normalizedSHA256 == authority.to.normalizedSHA256 else {
                throw SourcePreservationAmendmentError.invalidApprovedSource
            }
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == Self.approvedIntegrationDocumentSHA256 else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        for transition in amendment.transitions {
            files[transition.path] = transition.to
        }
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

    // W2 has its own exact two-path authority after the unchanged W1 chain.
    private struct SourcePreservationWave2Amendment: Decodable {
        let schemaVersion: Int
        let baseContractPath: String
        let baseContractSHA256: String
        let previousAmendmentPath: String
        let previousAmendmentSHA256: String
        let sourceBaseCommit: String
        let acceptedSourceCommit: String
        let approvedSourcePatchSHA256: String
        let transitions: [SourcePreservationAmendment.Transition]
    }

    private static let approvedWave2DocumentPath =
        "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_INTEGRATION_b67ce020.json"
    private static let approvedWave2DocumentSHA256 =
        "3822f59d4e0917a50e9587c11edab31636dc0e78ee6a552b4f4b6328f9bc5f2f"
    private static let approvedWave2Transitions: [SourcePreservationAmendment.Transition] = [
        .init(
            path: "AI_HLY/Services/ChatServices/APIManager.swift",
            from: .init(normalizedBytes: 288024,
                        normalizedSHA256: "fc5950b411c026fafec5177ec380f05e3f33b1fe83eea8e485c766b22df1d8cf"),
            to: .init(normalizedBytes: 298237,
                      normalizedSHA256: "ca9d721d836a981b1ee9e7c2c00c22bd1b3dd9553235eb5f89b1176aafc023e3")
        ),
        .init(
            path: "Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinMessageImageAttachments.swift",
            from: .init(normalizedBytes: 4536,
                        normalizedSHA256: "7d89b9d5a6996f9e6ae36b7d0ff43ed48a0160c1f7d3bd0ac69ae7eae82a4e0f"),
            to: .init(normalizedBytes: 4714,
                      normalizedSHA256: "57937e1357681156acc2314b787d8223083fd45d5129b4210a6ffc3e56b2e029")
        )
    ]

    private func applyingApprovedWave2Amendment(
        _ data: Data, to contract: SourcePreservationContract
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationWave2Amendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.previousAmendmentPath == Self.approvedIntegrationDocumentPath,
              amendment.previousAmendmentSHA256 == Self.approvedIntegrationDocumentSHA256,
              amendment.sourceBaseCommit == "8dc4401633ab5427a4ed3c7ca18e807177ec7741",
              amendment.acceptedSourceCommit == "b67ce020add6e11b77ec5291718978547aa033a6",
              amendment.approvedSourcePatchSHA256 == "b904554211ba794b054927bf623702c2b40ba5a4018639ae8df2bd1197c6069e" else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == Self.approvedWave2Transitions.count else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        let paths = amendment.transitions.map(\.path)
        let approvedPaths = Set(Self.approvedWave2Transitions.map(\.path))
        guard Set(paths).count == paths.count, Set(paths) == approvedPaths else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        for authority in Self.approvedWave2Transitions {
            guard let original = contract.files[authority.path],
                  let transition = amendment.transitions.first(where: { $0.path == authority.path }) else {
                throw SourcePreservationAmendmentError.invalidPath
            }
            guard original.normalizedBytes == authority.from.normalizedBytes,
                  original.normalizedSHA256 == authority.from.normalizedSHA256,
                  transition.from.normalizedBytes == original.normalizedBytes,
                  transition.from.normalizedSHA256 == original.normalizedSHA256 else {
                throw SourcePreservationAmendmentError.invalidPreimage
            }
            guard transition.to.normalizedBytes == authority.to.normalizedBytes,
                  transition.to.normalizedSHA256 == authority.to.normalizedSHA256 else {
                throw SourcePreservationAmendmentError.invalidApprovedSource
            }
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == Self.approvedWave2DocumentSHA256 else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        for transition in amendment.transitions {
            files[transition.path] = transition.to
        }
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

    // Document40 is a separately approved one-path transition after W2.
    // Its own preimage was unchanged by W1/W2, so require W2's postimages too.
    private static let approvedDocumentViewportDocumentPath =
        "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_INTEGRATION_ce50d122.json"
    private static let approvedDocumentViewportDocumentSHA256 =
        "c2348163d71ccd2f0605f604e7907eba898b39323aaa6ce8aa3deec10890c02d"
    private static let approvedDocumentViewportTransition = SourcePreservationAmendment.Transition(
        path: "Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinMessageDocumentAttachments.swift",
        from: .init(normalizedBytes: 4378,
                    normalizedSHA256: "02c3a8a8f3560afd95c6638a12ab07e6a05e028b5c0c962df06a2e82367ce733"),
        to: .init(normalizedBytes: 4411,
                  normalizedSHA256: "2a43941439a510070cf555efd3e0e1791421bee39b239520f98684e31c73c3fc")
    )

    private func applyingApprovedDocumentViewportAmendment(
        _ data: Data, to contract: SourcePreservationContract
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationWave2Amendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.previousAmendmentPath == Self.approvedWave2DocumentPath,
              amendment.previousAmendmentSHA256 == Self.approvedWave2DocumentSHA256,
              amendment.sourceBaseCommit == "2a6944467985d01068f727931630619a288a99e3",
              amendment.acceptedSourceCommit == "a77d4d94de155e21396bec3047b6df25e985299b",
              amendment.approvedSourcePatchSHA256 == "51525fc7f09db0d997736f42c018683ccc991fa6a60b9cc5fcbba644f47fab2b" else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == 1, let transition = amendment.transitions.first else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        let authority = Self.approvedDocumentViewportTransition
        guard transition.path == authority.path,
              let original = contract.files[authority.path] else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        guard original.normalizedBytes == authority.from.normalizedBytes,
              original.normalizedSHA256 == authority.from.normalizedSHA256,
              transition.from.normalizedBytes == original.normalizedBytes,
              transition.from.normalizedSHA256 == original.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidPreimage
        }
        // Check the already pinned preceding stage without changing its authority.
        for previous in Self.approvedWave2Transitions {
            guard let preceding = contract.files[previous.path],
                  preceding.normalizedBytes == previous.to.normalizedBytes,
                  preceding.normalizedSHA256 == previous.to.normalizedSHA256 else {
                throw SourcePreservationAmendmentError.invalidPreimage
            }
        }
        guard transition.to.normalizedBytes == authority.to.normalizedBytes,
              transition.to.normalizedSHA256 == authority.to.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidApprovedSource
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == Self.approvedDocumentViewportDocumentSHA256 else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        files[transition.path] = transition.to
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

    private func preservationContract(repoRoot: URL) throws -> SourcePreservationContract {
        let raw = try Data(contentsOf: repoRoot.appendingPathComponent(
            "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json"
        ))
        let data = Data(String(decoding: raw, as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n").utf8)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        // A reviewed, immutable expectation; CI never regenerates this from files under test.
        try #require(digest == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3")
        let contract = try JSONDecoder().decode(SourcePreservationContract.self, from: data)
        try #require(contract.schemaVersion == 2)
        try #require(contract.files.count == 19)
        try #require(contract.identifierOwners.count == 7)
        try #require(contract.appDelegations.count == 3)
        let amendmentData = try Data(contentsOf: repoRoot.appendingPathComponent(
            "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_467cfcab.json"
        ))
        var current = try applyingApprovedAmendment(amendmentData, to: contract)
        for authority in Self.approvedSourceFollowups {
            let followupData = try Data(contentsOf: repoRoot.appendingPathComponent(authority.documentPath))
            current = try applyingApprovedFollowupAmendment(followupData, to: current, authority: authority)
        }
        let integrationData = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedIntegrationDocumentPath
        ))
        current = try applyingApprovedIntegrationAmendment(integrationData, to: current)
        let wave2Data = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedWave2DocumentPath
        ))
        current = try applyingApprovedWave2Amendment(wave2Data, to: current)
        let documentViewportData = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedDocumentViewportDocumentPath
        ))
        current = try applyingApprovedDocumentViewportAmendment(documentViewportData, to: current)
        return current
    }

    @Test("9.1 Original bubble identifiers retain canonical app and shared SDK ownership")
    func chatViewComponentsAndChatAndFileRetainOriginalIdentifiers() throws {
        let repoRoot = try OriginalSourceFixtures.root()
        let contract = try preservationContract(repoRoot: repoRoot)
        let componentsPath = "AI_HLY/Views/Components/ChatViewComponents.swift"
        let componentsSource = try String(contentsOf: repoRoot.appendingPathComponent(componentsPath), encoding: .utf8)
        let chatAndFileSource = try String(contentsOf: repoRoot.appendingPathComponent(
            "AI_HLY/Views/Components/ChatandFile.swift"
        ), encoding: .utf8)
        let expectedIdentifiers: Set<String> = [
            "hanlin-user-bubble", "hanlin-assistant-bubble", "hanlin-search-bubble",
            "hanlin-info-bubble", "hanlin-action-buttons-row", "hanlin-code-block-row",
            "hanlin-html-web-bubble"
        ]
        #expect(Set(contract.identifierOwners.keys) == expectedIdentifiers)
        for identifier in expectedIdentifiers.sorted() {
            let owner = try #require(contract.identifierOwners[identifier])
            try #require(contract.files[owner] != nil)
            let ownerSource = try String(contentsOf: repoRoot.appendingPathComponent(owner), encoding: .utf8)
            #expect(ownerSource.contains(identifier), Comment(rawValue: identifier + " in " + owner))
        }
        for delegation in contract.appDelegations {
            #expect(componentsSource.contains(delegation), Comment(rawValue: delegation))
        }
        #expect(!chatAndFileSource.isEmpty)
    }

    @Test("9.2 Protected chat files and authoritative V3.3 reference metadata remain cryptographically intact")
    func protectedFilesAndReferenceMetadataRemainIntact() throws {
        let repoRoot = try OriginalSourceFixtures.root()
        let contract = try preservationContract(repoRoot: repoRoot)

        func normalizedSHA256AndLength(relativePath: String) throws -> (String, Int) {
            let url = repoRoot.appendingPathComponent(relativePath)
            let raw = try Data(contentsOf: url)
            let normalized = String(decoding: raw, as: UTF8.self)
                .replacingOccurrences(of: "\r\n", with: "\n")
            let data = Data(normalized.utf8)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            return (digest, data.count)
        }

        for relativePath in contract.files.keys.sorted() {
            let expected = try #require(contract.files[relativePath])
            let (digest, length) = try normalizedSHA256AndLength(relativePath: relativePath)
            #expect(length == expected.normalizedBytes, Comment(rawValue: relativePath))
            #expect(digest == expected.normalizedSHA256, Comment(rawValue: relativePath))
        }

        // This untouched original file keeps its original V1 assertions verbatim.
        let (chatAndFileSHA, chatAndFileBytes) = try normalizedSHA256AndLength(
            relativePath: "AI_HLY/Views/Components/ChatandFile.swift"
        )
        #expect(chatAndFileBytes == 1966)
        #expect(chatAndFileSHA == "3260125c5dece237c8775806b21c470275c9cb5a88328fa6fba2f283c8f3e26d")

        let sourceRefURL = repoRoot.appendingPathComponent("docs/hanlin-dock-v33-source-parity/SOURCE_REFERENCE_AND_SHA.md")
        let sourceRefText = try String(contentsOf: sourceRefURL, encoding: .utf8)
        #expect(sourceRefText.contains("8611c6f7f537296f6ddc365b349f4bf773c2de70728183a94c75ea5731705723"))
        #expect(sourceRefText.contains("9d9ebe09a5f2ec6c590b7ad52cc15db6c967951acca6be42e9044623c642a716"))
        #expect(sourceRefText.contains("1,810") || sourceRefText.contains("1810"))
    }


    @Test("9.3 Approved source amendment rejects wrong preimages, paths, extra entries and byte changes")
    func approvedSourceAmendmentRejectsUnreviewedTransitions() throws {
        let repoRoot = try OriginalSourceFixtures.root()
        _ = try preservationContract(repoRoot: repoRoot)
        let originalData = try Data(contentsOf: repoRoot.appendingPathComponent(
            "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json"
        ))
        let original = try JSONDecoder().decode(SourcePreservationContract.self, from: originalData)
        let data = try Data(contentsOf: repoRoot.appendingPathComponent(
            "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_467cfcab.json"
        ))
        let text = String(decoding: data, as: UTF8.self)

        let wrongPreimage = Data(text.replacingOccurrences(
            of: "1e65885f3fa5aa398cf6a315cd365705986f092de9838692eb305ce87dc78b12",
            with: String(repeating: "0", count: 64)
        ).utf8)
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedAmendment(wrongPreimage, to: original)
        }

        let wrongPath = Data(text.replacingOccurrences(
            of: "AI_HLY/Services/ChatServices/APIManager.swift",
            with: "AI_HLY/Views/Components/ChatandFile.swift"
        ).utf8)
        #expect(throws: SourcePreservationAmendmentError.invalidPath) {
            _ = try applyingApprovedAmendment(wrongPath, to: original)
        }

        var document = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let transitions = try #require(document["transitions"] as? [[String: Any]])
        document["transitions"] = transitions + transitions
        let extraEntry = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedAmendment(extraEntry, to: original)
        }

        var mutatedBytes = data
        mutatedBytes.append(0x0A)
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedAmendment(mutatedBytes, to: original)
        }

        // Preserve the original negative cases above and exercise both later,
        // explicitly approved transitions against their immutable preimages.
        var approvedCurrent = try applyingApprovedAmendment(data, to: original)
        for authority in Self.approvedSourceFollowups {
            let followupData = try Data(contentsOf: repoRoot.appendingPathComponent(authority.documentPath))
            let followupText = String(decoding: followupData, as: UTF8.self)
            let accepted = try applyingApprovedFollowupAmendment(
                followupData, to: approvedCurrent, authority: authority)

            let wrongAuthority = Data(followupText.replacingOccurrences(
                of: authority.sourceCommit, with: String(repeating: "0", count: 40)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidAuthority) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongAuthority, to: approvedCurrent, authority: authority)
            }
            let wrongFollowupPreimage = Data(followupText.replacingOccurrences(
                of: authority.from.normalizedSHA256, with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongFollowupPreimage, to: approvedCurrent, authority: authority)
            }
            let wrongFollowupPath = Data(followupText.replacingOccurrences(
                of: "AI_HLY/Services/ChatServices/APIManager.swift",
                with: "AI_HLY/Views/Components/ChatandFile.swift").utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPath) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongFollowupPath, to: approvedCurrent, authority: authority)
            }
            let wrongApprovedSource = Data(followupText.replacingOccurrences(
                of: authority.to.normalizedSHA256, with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidApprovedSource) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongApprovedSource, to: approvedCurrent, authority: authority)
            }
            var followupDocument = try #require(JSONSerialization.jsonObject(with: followupData) as? [String: Any])
            let followupTransitions = try #require(followupDocument["transitions"] as? [[String: Any]])
            followupDocument["transitions"] = followupTransitions + followupTransitions
            let extraFollowupEntry = try JSONSerialization.data(withJSONObject: followupDocument, options: [.sortedKeys])
            #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
                _ = try applyingApprovedFollowupAmendment(
                    extraFollowupEntry, to: approvedCurrent, authority: authority)
            }
            var changedFollowupBytes = followupData
            changedFollowupBytes.append(0x0A)
            #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
                _ = try applyingApprovedFollowupAmendment(
                    changedFollowupBytes, to: approvedCurrent, authority: authority)
            }
            // Skipping the preceding chain or applying the same transition twice
            // cannot silently reset a protected-file expectation.
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    followupData, to: original, authority: authority)
            }
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    followupData, to: accepted, authority: authority)
            }
            #expect(accepted.files.count == approvedCurrent.files.count)
            #expect(accepted.identifierOwners == approvedCurrent.identifierOwners)
            #expect(accepted.appDelegations == approvedCurrent.appDelegations)
            for (path, previous) in approvedCurrent.files
                where path != "AI_HLY/Services/ChatServices/APIManager.swift" {
                #expect(accepted.files[path]?.normalizedBytes == previous.normalizedBytes)
                #expect(accepted.files[path]?.normalizedSHA256 == previous.normalizedSHA256)
            }
            approvedCurrent = accepted
        }

        // The integrated baseline cannot add paths, skip its predecessor, replay
        // itself or change any unapproved source or approval-metadata bytes.
        let integrationData = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedIntegrationDocumentPath
        ))
        let integrationText = String(decoding: integrationData, as: UTF8.self)
        let integrated = try applyingApprovedIntegrationAmendment(
            integrationData, to: approvedCurrent)

        let wrongIntegrationAuthority = Data(integrationText.replacingOccurrences(
            of: "8dc4401633ab5427a4ed3c7ca18e807177ec7741",
            with: String(repeating: "0", count: 40)).utf8)
        #expect(throws: SourcePreservationAmendmentError.invalidAuthority) {
            _ = try applyingApprovedIntegrationAmendment(
                wrongIntegrationAuthority, to: approvedCurrent)
        }
        for authority in Self.approvedIntegrationTransitions {
            let wrongIntegrationPreimage = Data(integrationText.replacingOccurrences(
                of: authority.from.normalizedSHA256,
                with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedIntegrationAmendment(
                    wrongIntegrationPreimage, to: approvedCurrent)
            }
            let wrongIntegrationPostimage = Data(integrationText.replacingOccurrences(
                of: authority.to.normalizedSHA256,
                with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidApprovedSource) {
                _ = try applyingApprovedIntegrationAmendment(
                    wrongIntegrationPostimage, to: approvedCurrent)
            }
            let wrongIntegrationPath = Data(integrationText.replacingOccurrences(
                of: authority.path,
                with: "AI_HLY/Views/Components/ChatandFile.swift").utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPath) {
                _ = try applyingApprovedIntegrationAmendment(
                    wrongIntegrationPath, to: approvedCurrent)
            }
        }

        var integrationDocument = try #require(
            JSONSerialization.jsonObject(with: integrationData) as? [String: Any])
        let integrationTransitions = try #require(
            integrationDocument["transitions"] as? [[String: Any]])
        integrationDocument["transitions"] = integrationTransitions + integrationTransitions
        let extraIntegrationEntry = try JSONSerialization.data(
            withJSONObject: integrationDocument, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedIntegrationAmendment(
                extraIntegrationEntry, to: approvedCurrent)
        }
        integrationDocument["transitions"] = Array(integrationTransitions.dropLast())
        let missingIntegrationEntry = try JSONSerialization.data(
            withJSONObject: integrationDocument, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedIntegrationAmendment(
                missingIntegrationEntry, to: approvedCurrent)
        }
        var duplicatedPaths = integrationTransitions
        duplicatedPaths[1] = duplicatedPaths[0]
        integrationDocument["transitions"] = duplicatedPaths
        let duplicateIntegrationPath = try JSONSerialization.data(
            withJSONObject: integrationDocument, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidPath) {
            _ = try applyingApprovedIntegrationAmendment(
                duplicateIntegrationPath, to: approvedCurrent)
        }
        var changedIntegrationBytes = integrationData
        changedIntegrationBytes.append(0x0A)
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedIntegrationAmendment(
                changedIntegrationBytes, to: approvedCurrent)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedIntegrationAmendment(integrationData, to: original)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedIntegrationAmendment(integrationData, to: integrated)
        }
        #expect(integrated.schemaVersion == approvedCurrent.schemaVersion)
        #expect(integrated.files.count == approvedCurrent.files.count)
        #expect(integrated.identifierOwners == approvedCurrent.identifierOwners)
        #expect(integrated.appDelegations == approvedCurrent.appDelegations)
        let approvedIntegrationPaths = Set(Self.approvedIntegrationTransitions.map(\.path))
        for (path, previous) in approvedCurrent.files where !approvedIntegrationPaths.contains(path) {
            #expect(integrated.files[path]?.normalizedBytes == previous.normalizedBytes)
            #expect(integrated.files[path]?.normalizedSHA256 == previous.normalizedSHA256)
        }

        // The W2 document cannot borrow or rewrite W1 authority, skip that
        // predecessor, replay itself, or admit any third source transition.
        let wave2Data = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedWave2DocumentPath
        ))
        let wave2Text = String(decoding: wave2Data, as: UTF8.self)
        let wave2Document = try #require(
            JSONSerialization.jsonObject(with: wave2Data) as? [String: Any])
        let wave2Transitions = try #require(
            wave2Document["transitions"] as? [[String: Any]])
        let wave2Integrated = try applyingApprovedWave2Amendment(wave2Data, to: integrated)

        let invalidWave2Authorities: [(String, Any)] = [
            ("schemaVersion", 0),
            ("baseContractPath", "unapproved/base.json"),
            ("baseContractSHA256", String(repeating: "0", count: 64)),
            ("previousAmendmentPath", "unapproved/previous.json"),
            ("previousAmendmentSHA256", String(repeating: "0", count: 64)),
            ("sourceBaseCommit", String(repeating: "0", count: 40)),
            ("acceptedSourceCommit", String(repeating: "0", count: 40)),
            ("approvedSourcePatchSHA256", String(repeating: "0", count: 64))
        ]
        for (field, value) in invalidWave2Authorities {
            var document = wave2Document
            document[field] = value
            let wrongAuthority = try JSONSerialization.data(
                withJSONObject: document, options: [.sortedKeys])
            #expect(throws: SourcePreservationAmendmentError.invalidAuthority) {
                _ = try applyingApprovedWave2Amendment(wrongAuthority, to: integrated)
            }
        }

        func changedWave2Expectation(
            _ index: Int, side: String, field: String, value: Any
        ) throws -> Data {
            var document = wave2Document
            var transitions = wave2Transitions
            var transition = transitions[index]
            var expectation = try #require(transition[side] as? [String: Any])
            expectation[field] = value
            transition[side] = expectation
            transitions[index] = transition
            document["transitions"] = transitions
            return try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        }

        for (index, authority) in Self.approvedWave2Transitions.enumerated() {
            let invalidPreimages: [(String, Any)] = [
                ("normalizedBytes", authority.from.normalizedBytes + 1),
                ("normalizedSHA256", String(repeating: "0", count: 64))
            ]
            for (field, value) in invalidPreimages {
                let wrongPreimage = try changedWave2Expectation(
                    index, side: "from", field: field, value: value)
                #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                    _ = try applyingApprovedWave2Amendment(wrongPreimage, to: integrated)
                }
            }
            let invalidPostimages: [(String, Any)] = [
                ("normalizedBytes", authority.to.normalizedBytes + 1),
                ("normalizedSHA256", String(repeating: "0", count: 64))
            ]
            for (field, value) in invalidPostimages {
                let wrongPostimage = try changedWave2Expectation(
                    index, side: "to", field: field, value: value)
                #expect(throws: SourcePreservationAmendmentError.invalidApprovedSource) {
                    _ = try applyingApprovedWave2Amendment(wrongPostimage, to: integrated)
                }
            }
            let wrongPath = Data(wave2Text.replacingOccurrences(
                of: authority.path,
                with: "AI_HLY/Views/Components/ChatandFile.swift").utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPath) {
                _ = try applyingApprovedWave2Amendment(wrongPath, to: integrated)
            }
        }

        var wave2Mutation = wave2Document
        wave2Mutation["transitions"] = wave2Transitions + wave2Transitions
        let extraWave2Entry = try JSONSerialization.data(
            withJSONObject: wave2Mutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedWave2Amendment(extraWave2Entry, to: integrated)
        }
        wave2Mutation["transitions"] = Array(wave2Transitions.dropLast())
        let missingWave2Entry = try JSONSerialization.data(
            withJSONObject: wave2Mutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedWave2Amendment(missingWave2Entry, to: integrated)
        }
        wave2Mutation["transitions"] = [wave2Transitions[0], wave2Transitions[0]]
        let duplicateWave2Path = try JSONSerialization.data(
            withJSONObject: wave2Mutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidPath) {
            _ = try applyingApprovedWave2Amendment(duplicateWave2Path, to: integrated)
        }
        wave2Mutation["transitions"] = Array(wave2Transitions.reversed())
        let reorderedWave2Entries = try JSONSerialization.data(
            withJSONObject: wave2Mutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedWave2Amendment(reorderedWave2Entries, to: integrated)
        }
        wave2Mutation = wave2Document
        wave2Mutation["approvalEvidence"] = ["unapproved": true]
        let changedWave2Approval = try JSONSerialization.data(
            withJSONObject: wave2Mutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedWave2Amendment(changedWave2Approval, to: integrated)
        }
        var changedWave2Bytes = wave2Data
        changedWave2Bytes.append(0x0A)
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedWave2Amendment(changedWave2Bytes, to: integrated)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedWave2Amendment(wave2Data, to: approvedCurrent)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedWave2Amendment(wave2Data, to: wave2Integrated)
        }
        #expect(wave2Integrated.schemaVersion == integrated.schemaVersion)
        #expect(wave2Integrated.files.count == integrated.files.count)
        #expect(wave2Integrated.identifierOwners == integrated.identifierOwners)
        #expect(wave2Integrated.appDelegations == integrated.appDelegations)
        let approvedWave2Paths = Set(Self.approvedWave2Transitions.map(\.path))
        for (path, previous) in integrated.files where !approvedWave2Paths.contains(path) {
            #expect(wave2Integrated.files[path]?.normalizedBytes == previous.normalizedBytes)
            #expect(wave2Integrated.files[path]?.normalizedSHA256 == previous.normalizedSHA256)
        }

        // Document40 may only advance its one approved source after W2; earlier
        // contracts and every unrelated source/identifier/delegation stay intact.
        let documentViewportData = try Data(contentsOf: repoRoot.appendingPathComponent(
            Self.approvedDocumentViewportDocumentPath
        ))
        let documentViewportText = String(decoding: documentViewportData, as: UTF8.self)
        let documentViewportDocument = try #require(
            JSONSerialization.jsonObject(with: documentViewportData) as? [String: Any])
        let documentViewportTransitions = try #require(
            documentViewportDocument["transitions"] as? [[String: Any]])
        let documentViewportIntegrated = try applyingApprovedDocumentViewportAmendment(
            documentViewportData, to: wave2Integrated)
        let documentViewportAuthority = Self.approvedDocumentViewportTransition

        let invalidDocumentViewportAuthorities: [(String, Any)] = [
            ("schemaVersion", 0),
            ("baseContractPath", "unapproved/base.json"),
            ("baseContractSHA256", String(repeating: "0", count: 64)),
            ("previousAmendmentPath", "unapproved/previous.json"),
            ("previousAmendmentSHA256", String(repeating: "0", count: 64)),
            ("sourceBaseCommit", String(repeating: "0", count: 40)),
            ("acceptedSourceCommit", String(repeating: "0", count: 40)),
            ("approvedSourcePatchSHA256", String(repeating: "0", count: 64))
        ]
        for (field, value) in invalidDocumentViewportAuthorities {
            var document = documentViewportDocument
            document[field] = value
            let wrongAuthority = try JSONSerialization.data(
                withJSONObject: document, options: [.sortedKeys])
            #expect(throws: SourcePreservationAmendmentError.invalidAuthority) {
                _ = try applyingApprovedDocumentViewportAmendment(wrongAuthority, to: wave2Integrated)
            }
        }

        func changedDocumentViewportExpectation(
            side: String, field: String, value: Any
        ) throws -> Data {
            var document = documentViewportDocument
            var transitions = documentViewportTransitions
            var transition = try #require(transitions.first)
            var expectation = try #require(transition[side] as? [String: Any])
            expectation[field] = value
            transition[side] = expectation
            transitions[0] = transition
            document["transitions"] = transitions
            return try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        }

        let invalidDocumentViewportPreimages: [(String, Any)] = [
            ("normalizedBytes", documentViewportAuthority.from.normalizedBytes + 1),
            ("normalizedSHA256", String(repeating: "0", count: 64))
        ]
        for (field, value) in invalidDocumentViewportPreimages {
            let wrongPreimage = try changedDocumentViewportExpectation(
                side: "from", field: field, value: value)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedDocumentViewportAmendment(wrongPreimage, to: wave2Integrated)
            }
        }
        let invalidDocumentViewportPostimages: [(String, Any)] = [
            ("normalizedBytes", documentViewportAuthority.to.normalizedBytes + 1),
            ("normalizedSHA256", String(repeating: "0", count: 64))
        ]
        for (field, value) in invalidDocumentViewportPostimages {
            let wrongPostimage = try changedDocumentViewportExpectation(
                side: "to", field: field, value: value)
            #expect(throws: SourcePreservationAmendmentError.invalidApprovedSource) {
                _ = try applyingApprovedDocumentViewportAmendment(wrongPostimage, to: wave2Integrated)
            }
        }
        let wrongDocumentViewportPath = Data(documentViewportText.replacingOccurrences(
            of: documentViewportAuthority.path,
            with: "AI_HLY/Views/Components/ChatandFile.swift").utf8)
        #expect(throws: SourcePreservationAmendmentError.invalidPath) {
            _ = try applyingApprovedDocumentViewportAmendment(
                wrongDocumentViewportPath, to: wave2Integrated)
        }

        var documentViewportMutation = documentViewportDocument
        documentViewportMutation["transitions"] = documentViewportTransitions + documentViewportTransitions
        let duplicatedDocumentViewportEntry = try JSONSerialization.data(
            withJSONObject: documentViewportMutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedDocumentViewportAmendment(
                duplicatedDocumentViewportEntry, to: wave2Integrated)
        }
        documentViewportMutation["transitions"] = Array(documentViewportTransitions.dropLast())
        let missingDocumentViewportEntry = try JSONSerialization.data(
            withJSONObject: documentViewportMutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
            _ = try applyingApprovedDocumentViewportAmendment(
                missingDocumentViewportEntry, to: wave2Integrated)
        }
        documentViewportMutation = documentViewportDocument
        documentViewportMutation["approvalEvidence"] = ["unapproved": true]
        let changedDocumentViewportApproval = try JSONSerialization.data(
            withJSONObject: documentViewportMutation, options: [.sortedKeys])
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedDocumentViewportAmendment(
                changedDocumentViewportApproval, to: wave2Integrated)
        }
        var changedDocumentViewportBytes = documentViewportData
        changedDocumentViewportBytes.append(0x0A)
        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedDocumentViewportAmendment(
                changedDocumentViewportBytes, to: wave2Integrated)
        }

        var missingDocumentViewportFiles = wave2Integrated.files
        missingDocumentViewportFiles.removeValue(forKey: documentViewportAuthority.path)
        let missingDocumentViewportContract = SourcePreservationContract(
            schemaVersion: wave2Integrated.schemaVersion,
            files: missingDocumentViewportFiles,
            identifierOwners: wave2Integrated.identifierOwners,
            appDelegations: wave2Integrated.appDelegations)
        #expect(throws: SourcePreservationAmendmentError.invalidPath) {
            _ = try applyingApprovedDocumentViewportAmendment(
                documentViewportData, to: missingDocumentViewportContract)
        }
        let invalidDocumentViewportCurrentFiles: [SourcePreservationContract.File] = [
            .init(normalizedBytes: documentViewportAuthority.from.normalizedBytes + 1,
                  normalizedSHA256: documentViewportAuthority.from.normalizedSHA256),
            .init(normalizedBytes: documentViewportAuthority.from.normalizedBytes,
                  normalizedSHA256: String(repeating: "0", count: 64))
        ]
        for invalidFile in invalidDocumentViewportCurrentFiles {
            var files = wave2Integrated.files
            files[documentViewportAuthority.path] = invalidFile
            let invalidContract = SourcePreservationContract(
                schemaVersion: wave2Integrated.schemaVersion,
                files: files,
                identifierOwners: wave2Integrated.identifierOwners,
                appDelegations: wave2Integrated.appDelegations)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedDocumentViewportAmendment(
                    documentViewportData, to: invalidContract)
            }
        }
        for previous in Self.approvedWave2Transitions {
            var files = wave2Integrated.files
            files[previous.path] = previous.from
            let skippedPredecessor = SourcePreservationContract(
                schemaVersion: wave2Integrated.schemaVersion,
                files: files,
                identifierOwners: wave2Integrated.identifierOwners,
                appDelegations: wave2Integrated.appDelegations)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedDocumentViewportAmendment(
                    documentViewportData, to: skippedPredecessor)
            }
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedDocumentViewportAmendment(documentViewportData, to: original)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedDocumentViewportAmendment(documentViewportData, to: integrated)
        }
        #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
            _ = try applyingApprovedDocumentViewportAmendment(
                documentViewportData, to: documentViewportIntegrated)
        }
        #expect(documentViewportIntegrated.schemaVersion == wave2Integrated.schemaVersion)
        #expect(documentViewportIntegrated.files.count == wave2Integrated.files.count)
        #expect(documentViewportIntegrated.identifierOwners == wave2Integrated.identifierOwners)
        #expect(documentViewportIntegrated.appDelegations == wave2Integrated.appDelegations)
        #expect(documentViewportIntegrated.files[documentViewportAuthority.path]?.normalizedBytes == 4411)
        #expect(documentViewportIntegrated.files[documentViewportAuthority.path]?.normalizedSHA256 ==
                "2a43941439a510070cf555efd3e0e1791421bee39b239520f98684e31c73c3fc")
        for (path, previous) in wave2Integrated.files where path != documentViewportAuthority.path {
            #expect(documentViewportIntegrated.files[path]?.normalizedBytes == previous.normalizedBytes)
            #expect(documentViewportIntegrated.files[path]?.normalizedSHA256 == previous.normalizedSHA256)
        }

    }
}

@MainActor
@Suite("Compact keyboard ownership and intersection")
struct HanlinCompactKeyboardGeometryTests {
    @Test("A full-screen keyboard uses the workspace intersection, not the screen height")
    func dockedKeyboardUsesWorkspaceIntersection() {
        let overlap = HanlinCompactKeyboardGeometry.dockedOverlap(
            bounds: CGRect(x: 0, y: 0, width: 402, height: 778),
            keyboardFrameInView: CGRect(x: 0, y: 528, width: 402, height: 284),
            keyboardFrameInScreen: CGRect(x: 0, y: 590, width: 402, height: 284),
            screenBounds: CGRect(x: 0, y: 0, width: 402, height: 874), displayScale: 3)
        #expect(overlap == 250)
    }

    @Test("A translated smaller window uses only its local overlap")
    func translatedWindowUsesLocalIntersection() {
        let screen = CGRect(x: 0, y: 0, width: 1024, height: 1366)
        let keyboard = CGRect(x: 0, y: 1000, width: 1024, height: 366)
        #expect(HanlinCompactKeyboardGeometry.dockedOverlap(
            bounds: CGRect(x: 0, y: 0, width: 500, height: 500),
            keyboardFrameInView: keyboard.offsetBy(dx: -100, dy: -800),
            keyboardFrameInScreen: keyboard, screenBounds: screen, displayScale: 2) == 300)
        #expect(HanlinCompactKeyboardGeometry.dockedOverlap(
            bounds: CGRect(x: 0, y: 0, width: 500, height: 500),
            keyboardFrameInView: keyboard.offsetBy(dx: -100, dy: -100),
            keyboardFrameInScreen: keyboard, screenBounds: screen, displayScale: 2) == 0)
    }

    @Test("Floating, undocked, dismissed and invalid keyboard rectangles do not resize")
    func floatingDismissedAndInvalidFramesDoNotResize() {
        let bounds = CGRect(x: 0, y: 0, width: 1024, height: 1366)
        for frame in [
            CGRect(x: 700, y: 1166, width: 324, height: 200),
            CGRect(x: 0, y: 800, width: 1024, height: 300),
            CGRect(x: 0, y: 1366, width: 1024, height: 366),
            CGRect(x: 0, y: 1000, width: 1024, height: 0),
            CGRect(x: CGFloat.nan, y: 1000, width: 1024, height: 366)
        ] {
            #expect(HanlinCompactKeyboardGeometry.dockedOverlap(
                bounds: bounds, keyboardFrameInView: frame, keyboardFrameInScreen: frame,
                screenBounds: bounds, displayScale: 2) == 0)
        }
    }

    @Test("A late old editor detach cannot unregister the current workspace editor")
    func lateEditorDetachPreservesCurrentOwner() {
        let owner = HanlinCompactKeyboardOwner()
        let oldEditor = UITextView()
        let currentEditor = UITextView()
        owner.observe(oldEditor, event: .attached)
        owner.observe(currentEditor, event: .attached)
        owner.observe(oldEditor, event: .focusChanged(false))
        owner.observe(oldEditor, event: .detached)
        #expect(owner.editor === currentEditor)
        owner.observe(currentEditor, event: .detached)
        #expect(owner.editor == nil)
    }
}
