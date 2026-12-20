import CoreGraphics
import HanlinPresentationKit
import SwiftUI
import Testing
@testable import AI_Hanlin

@Suite("Morph composer reference geometry")
struct HanlinMorphComposerTests {
    @Test("A single layout reserves the native controls inside the input glass")
    func unifiedInputAndPanelLayout() {
        let layout = HanlinMorphGeometry.layout(availableHeight: 400, accessoryNaturalHeight: 0,
            capabilitiesHeight: 0, naturalEditorHeight: 38, toolbarHeight: 44,
            isPanelExpanded: true, isEditorExpanded: true)
        #expect(layout.editorHeight == 127)
        #expect(layout.inputHeight == 191)
        #expect(layout.inputHeight - layout.editorHeight == HanlinMorphStyle.inputChromeHeight)
        #expect(HanlinMorphGeometry.pageBudget(availableHeight: 400,
            accessoryHeight: layout.hostOverhead, inputHeight: layout.inputHeight,
            toolbarHeight: 44) == 80)
    }

    @Test("Attachments cannot displace the controls or the open panel's minimum page")
    func unifiedAccessoryBudget() {
        let layout = HanlinMorphGeometry.layout(availableHeight: 400, accessoryNaturalHeight: 1000,
            capabilitiesHeight: 42, naturalEditorHeight: 38, toolbarHeight: 44,
            isPanelExpanded: true, isEditorExpanded: false)
        #expect(layout.editorHeight == 38)
        #expect(layout.inputHeight == 102)
        #expect(layout.accessoryHeight == 35)
        #expect(layout.hostOverhead == 89)
        #expect(HanlinMorphGeometry.pageBudget(availableHeight: 400,
            accessoryHeight: layout.hostOverhead, inputHeight: layout.inputHeight,
            toolbarHeight: 44) == 80)
    }

    @Test("Keyboard resize uses the host viewport once and restores the same local layout")
    func keyboardViewportRoundTrip() {
        func layout(_ height: CGFloat) -> HanlinMorphGeometry.Layout {
            HanlinMorphGeometry.layout(availableHeight: height, accessoryNaturalHeight: 62,
                capabilitiesHeight: 0, naturalEditorHeight: 160, toolbarHeight: 44,
                isPanelExpanded: true, isEditorExpanded: true)
        }
        let original = layout(800)
        let keyboard = layout(400)
        #expect(keyboard.inputHeight < original.inputHeight)
        #expect(keyboard.inputHeight - keyboard.editorHeight == original.inputHeight - original.editorHeight)
        #expect(layout(800) == original)
        #expect(keyboard.editorHeight >= HanlinMorphStyle.editorMinimumHeight)
    }

    @Test("Landscape keyboard makes room for a full accessibility line before decorative padding")
    func landscapeAccessibilityLine() {
        func layout(_ height: CGFloat) -> HanlinMorphGeometry.Layout {
            HanlinMorphGeometry.layout(availableHeight: height, accessoryNaturalHeight: 0,
                capabilitiesHeight: 36, naturalEditorHeight: 59, toolbarHeight: 44,
                isPanelExpanded: false, isEditorExpanded: false, minimumLineHeight: 80)
        }
        let compact = layout(178)
        #expect(compact.editorHeight >= 80)
        #expect(compact.editorMaximumHeight >= 80)
        #expect(compact.inputHeight >= compact.editorHeight + HanlinMorphStyle.inputControlHitSize)
        let outer = HanlinMorphStyle.topInset + HanlinMorphStyle.bottomInset
        #expect(compact.hostOverhead + compact.inputHeight + outer * compact.inputSpacingScale <= 178.001)
        #expect(layout(546).inputSpacingScale == 1)
    }

    @Test("Natural page height is bounded by the reference viewport")
    func heightAndOverflow() {
        let limit = HanlinMorphGeometry.viewportLimit(availableHeight: 500)
        #expect(limit == 360)
        #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: 180, maxHeight: limit) == 180)
        #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: 600, maxHeight: limit) == limit)
        #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: nil, maxHeight: limit) == nil)
        #expect(HanlinMorphGeometry.viewportLimit(availableHeight: 20) == 80)
    }

    @Test("Page budget accounts for keyboard-adjusted space, editor, accessories and toolbar")
    func remainingViewportBudget() {
        let ordinary = HanlinMorphGeometry.pageBudget(availableHeight: 800, accessoryHeight: 0, inputHeight: 120, toolbarHeight: 44)
        let expanded = HanlinMorphGeometry.pageBudget(availableHeight: 800, accessoryHeight: 130, inputHeight: 260, toolbarHeight: 44)
        let keyboard = HanlinMorphGeometry.pageBudget(availableHeight: 400, accessoryHeight: 130, inputHeight: 260, toolbarHeight: 60)
        #expect(ordinary == 551)
        #expect(expanded == 281)
        #expect(keyboard == 0)
        #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: 900, maxHeight: expanded) == expanded)
        #expect(HanlinMorphGeometry.accessoryBudget(availableHeight: 400, inputHeight: 260, toolbarHeight: 60, isExpanded: true) == 0)
        #expect(HanlinMorphGeometry.accessoryBudget(availableHeight: 800, inputHeight: 260, toolbarHeight: 44, isExpanded: true) == 325)
    }

    @Test("Editor budget shares the bubble viewport with measured controls, attachments and expanded panel")
    func editorAndShellShareViewport() {
        let roomy = HanlinMorphGeometry.editorBudget(availableHeight: 800, accessoryHeight: 60, inputHeight: 260, editorHeight: 180, toolbarHeight: 44, isExpanded: false)
        #expect(roomy == 634)
        #expect(roomy > 226, "A large font may grow past the old fixed composer cap")
        let keyboard = HanlinMorphGeometry.editorBudget(availableHeight: 400, accessoryHeight: 52, inputHeight: 104, editorHeight: 57, toolbarHeight: 44, isExpanded: true)
        #expect(keyboard == 92)
        // 183 = panel padding/gaps + 44pt header + the source's 80pt
        // minimum page viewport. The quick bar's 52pt is counted once.
        #expect(keyboard + (104 - 57) + 52 + 183 + 26 == 400)
        #expect(HanlinMorphGeometry.editorBudget(availableHeight: 100, accessoryHeight: 100, inputHeight: 300, editorHeight: 200, toolbarHeight: 60, isExpanded: true) == 0)
    }

    @Test("Panel glass reaches the launcher while the content remains above the editor")
    func originalLauncherConnection() {
        #expect(HanlinMorphStyle.panelInputSpacing == 13)
        #expect(HanlinMorphStyle.glassMergeDistance == 32)
        #expect(HanlinMorphGeometry.panelTrailingInset == 0)
        for inputHeight in [CGFloat(52), 70, 102, 150, 240, 500, 900] {
            #expect(HanlinMorphGeometry.panelGlassExtension(inputHeight: inputHeight) == 13 + inputHeight - 52)
            #expect(HanlinMorphGeometry.launcherPanelGap(inputHeight: inputHeight) == 2)
        }
        #expect(HanlinMorphStyle.launcherInputSpacing < HanlinMorphStyle.glassMergeDistance)
        #expect(HanlinMorphStyle.panelInputSpacing < HanlinMorphStyle.glassMergeDistance)
    }

    @Test("Native page viewport never adopts zero or non-finite geometry")
    func rejectsInvalidNativeBounds() {
        let invalidHeights: [CGFloat] = [0, 1, -1, .infinity, -.infinity, .nan]
        for invalid in invalidHeights {
            #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: invalid, maxHeight: 400) == nil)
            #expect(HanlinMorphGeometry.selectedHeight(naturalHeight: 300, maxHeight: invalid) == nil)
        }
        #expect(HanlinMorphGeometry.viewportLimit(availableHeight: .nan) == 80)
        #expect(HanlinMorphGeometry.pageBudget(availableHeight: .infinity, accessoryHeight: 0, inputHeight: 52, toolbarHeight: 44) == 0)
    }

    @Test("Keyboard-sized viewport reserves content before giving space to attachments")
    func attachmentsCannotConsumeTheOpenPage() {
        for available in [CGFloat(300), 400, 800] {
            let quickBar: CGFloat = 52
            let accessory = HanlinMorphGeometry.accessoryBudget(availableHeight: available - quickBar,
                                                               inputHeight: 52, toolbarHeight: 44, isExpanded: true)
            let external = quickBar + (accessory > 1 ? accessory + 6 : 0)
            let page = HanlinMorphGeometry.pageBudget(availableHeight: available, accessoryHeight: external,
                                                     inputHeight: 52, toolbarHeight: 44)
            #expect(page >= 67)
            if accessory > 1 { #expect(page == 80) }
            #expect(external + 52 + 44 + 85 + page <= available)
        }
    }

    @Test("Only a deliberate downward drag from the header closes the action center")
    func panelDismissal() {
        func result(_ x: CGFloat, _ y: CGFloat, header: Bool = true) -> HanlinMorphGeometry.PanelIntent? {
            HanlinMorphGeometry.panelIntent(translation: .init(width: x, height: y), fromHeader: header,
                hasParent: false, layoutDirection: .rightToLeft, committing: true)
        }
        #expect(result(10, 80) == .close)
        #expect(result(0, 100, header: false) == nil)
        #expect(result(0, 54) == nil)
        #expect(result(0, -100) == nil)
        #expect(result(80, 90) == nil)
        #expect(result(.nan, 80) == nil)
        #expect(result(0, .infinity) == nil)
    }

    @Test("Back swipes require a parent route and cannot begin as vertical scrolling",
          arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func panelNavigation(_ direction: LayoutDirection) {
        let sign: CGFloat = direction == .rightToLeft ? -1 : 1
        func intent(_ x: CGFloat, _ y: CGFloat, parent: Bool = true,
                    release: Bool = true) -> HanlinMorphGeometry.PanelIntent? {
            HanlinMorphGeometry.panelIntent(translation: .init(width: sign * x, height: y), fromHeader: false,
                hasParent: parent, layoutDirection: direction, committing: release)
        }
        #expect(intent(15, 1, release: false) == .back)
        #expect(intent(10, 25, release: false) == nil)
        #expect(intent(70, 8) == .back)
        #expect(intent(70, 8, parent: false) == nil)
        #expect(intent(-80, 1) == .back)
        #expect(intent(-65, 1) == nil)
        #expect(intent(-80, 1, parent: false) == nil)
        #expect(intent(25, 1) == nil)
        #expect(intent(85, 95) == nil)
    }

    @Test("The source back gesture requires a predominantly horizontal leftward drag")
    func backSwipeThreshold() {
        #expect(HanlinMorphGeometry.isBackSwipe(horizontal: -66, vertical: 10))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: -65, vertical: 10))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: 100, vertical: 0))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: -100, vertical: 90))
    }

    @Test("The actual leading edge accepts only inward Back movement in either layout", arguments: [false, true])
    func leadingEdgeBackSwipeUsesLayoutDirection(rightToLeft: Bool) {
        let direction: LayoutDirection = rightToLeft ? .rightToLeft : .leftToRight
        let inward: CGFloat = rightToLeft ? -1 : 1
        #expect(HanlinMorphGeometry.isBackSwipe(horizontal: inward * 66,
            vertical: 10, layoutDirection: direction))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: inward * 65,
            vertical: 10, layoutDirection: direction))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: -inward * 100,
            vertical: 0, layoutDirection: direction))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: inward * 100,
            vertical: 90, layoutDirection: direction))
        #expect(!HanlinMorphGeometry.isBackSwipe(horizontal: 0,
            vertical: 100, layoutDirection: direction))
        // Preserve the original callable API and its reference-direction contract.
        let legacy: (CGFloat, CGFloat) -> Bool = HanlinMorphGeometry.isBackSwipe(horizontal:vertical:)
        #expect(legacy(-66, 10))
        #expect(!legacy(66, 10))
    }

    @Test("Home and detail tags remain distinct across page changes")
    func pageIdentity() {
        let home = HanlinMorphPageID<String>.home
        let first = HanlinMorphPageID.detail("tools")
        let second = HanlinMorphPageID.detail("skills")
        #expect(home != first)
        #expect(first != second)
        #expect(first == HanlinMorphPageID.detail("tools"))
    }

    @MainActor
    @Test("Inner navigation returns through live coordinator without closing the bubble")
    func coordinatorNavigationPreservesOpenState() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.general)
        #expect(coordinator.morphRoute == nil)
        coordinator.pushGeneralSubroute(.prompts, reduceMotion: true)
        #expect(coordinator.morphRoute == .general(.prompts))
        coordinator.returnFromMorphPage()
        #expect(coordinator.morphRoute == nil)
        #expect(coordinator.activePopup == .general)

        coordinator.switchFromGeneralToTools()
        #expect(coordinator.morphRoute == .tools(nil))
        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: true)
        #expect(coordinator.morphRoute == .tools(.skillsCenter))
        coordinator.returnFromMorphPage()
        #expect(coordinator.morphRoute == .tools(nil))
        #expect(coordinator.activePopup == .tools)
        coordinator.returnFromMorphPage()
        #expect(coordinator.morphRoute == nil)
        #expect(coordinator.activePopup == .general)
    }

    @MainActor
    @Test("Each capability settings route stays in the same open bubble")
    func capabilityRoutesReturnToOpenHome() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.general)
        for route in [ComposerGeneralSubroute.search, .thinking, .creative, .miniApps] {
            coordinator.pushGeneralSubroute(route, reduceMotion: true)
            #expect(coordinator.morphRoute == .general(route))
            #expect(coordinator.activePopup == .general)
            coordinator.returnFromMorphPage()
            #expect(coordinator.morphRoute == nil)
            #expect(coordinator.activePopup == .general)
        }
        coordinator.switchFromGeneralToTools()
        coordinator.pushToolsSubroute(.mcpServers, reduceMotion: true)
        #expect(coordinator.morphRoute == .tools(.mcpServers))
        coordinator.returnFromMorphPage()
        #expect(coordinator.morphRoute == .tools(nil))
        #expect(coordinator.activePopup == .tools)
    }

    @Test("Expanded editor stays within the keyboard-adjusted remaining budget")
    func expandedEditorFitsRemainingViewport() {
        #expect(HanlinMorphGeometry.expandedEditorHeight(availableHeight: 900, editorBudget: 650) == 650)
        #expect(HanlinMorphGeometry.expandedEditorHeight(availableHeight: 400, editorBudget: 169) == 169)
        #expect(HanlinMorphGeometry.expandedEditorHeight(availableHeight: 200, editorBudget: 50) == 50)
        #expect(HanlinMorphGeometry.expandedEditorHeight(availableHeight: 0, editorBudget: 0) == 0)
        #expect(HanlinMorphGeometry.expandedEditorHeight(availableHeight: .nan, editorBudget: .infinity) == 0)
    }

    @MainActor
    @Test("Late native dismissal cannot close a reopened picker")
    func modelDismissalRespectsGeneration() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.tools)
        for _ in 0..<10 {
            coordinator.toggle(.model)
            let previous = coordinator.modelPresentationGeneration
            coordinator.pushModelSubroute()
            coordinator.toggle(.model)
            coordinator.toggle(.model)
            coordinator.modelDidDismiss(presentationID: previous)
            #expect(coordinator.isModelPresented)
            #expect(coordinator.modelNavigationPath.isEmpty)
            let current = coordinator.modelPresentationGeneration
            coordinator.modelDidDismiss(presentationID: current)
            coordinator.modelDidDismiss(presentationID: current)
            #expect(!coordinator.isModelPresented)
            #expect(coordinator.activePopup == .tools)
        }
    }

    @MainActor
    @Test("Custom provider labels preserve names and never expose generated IDs")
    func modelProviderLabels() {
        let code = "CUSTOM_ABC01234"
        let provider = APIKeys(name: "  My provider  ", company: code, from: .custom)
        #expect(HanlinModelPickerPopover.providerTitle(company: code, providers: [provider]) == "My provider")
        provider.name = code
        #expect(HanlinModelPickerPopover.providerTitle(company: code, providers: [provider]) != code)
        #expect(HanlinModelPickerPopover.providerTitle(company: code, providers: []) != code)
    }

    @MainActor
    @Test("Model presentation and editor focus preserve the exact open action page")
    func modelAndFocusKeepDrawerOpen() {
        let coordinator = HanlinComposerPopupCoordinator()
        coordinator.open(.tools)
        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: true)
        coordinator.open(.model)
        #expect(coordinator.isModelPresented)
        #expect(coordinator.activePopup == .tools)
        #expect(coordinator.morphRoute == .tools(.skillsCenter))
        coordinator.dockState.handleInputFocusChange(true, preserveExpandedDrawer: true)
        #expect(coordinator.dockState.mode == .tools)
        coordinator.close(.model)
        #expect(!coordinator.isModelPresented)
        #expect(coordinator.morphRoute == .tools(.skillsCenter))
        coordinator.open(.tools)
        #expect(coordinator.morphRoute == .tools(.skillsCenter), "An already-open tools control must not close or reset its page")

        coordinator.switchFromToolsToGeneral()
        coordinator.pushGeneralSubroute(.miniApps, reduceMotion: true)
        coordinator.binding(for: .model).wrappedValue = true
        coordinator.binding(for: .model).wrappedValue = false
        #expect(coordinator.morphRoute == .general(.miniApps))
        #expect(coordinator.dockState.mode == .general)
    }
}
