import XCTest

@MainActor
final class HanlinMorphComposerUITests: XCTestCase {
    func testLargeTextLongDraftFitsWithKeyboardAndAfterPalette() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPOSER_DELIVERY_COUNTS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        let input = app.descendants(matching: .any)["hanlin-chat-input"].firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
            ).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        input.tap()
        let draft = String(repeating: "Wrapped accessible draft text ", count: 32)
        input.typeText(draft)
        let window = app.windows.firstMatch
        XCTAssertGreaterThanOrEqual(input.frame.minY, window.frame.minY - 1)
        XCTAssertLessThanOrEqual(input.frame.maxY, window.frame.maxY + 1)
        XCTAssertEqual(input.value as? String, draft)
        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        XCTAssertTrue(app.descendants(matching: .any)["morphing-action-panel"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(input.frame.minY, window.frame.minY - 1)
        XCTAssertLessThanOrEqual(input.frame.maxY, window.frame.maxY + 1)
        plus.tap()
        XCTAssertEqual(input.value as? String, draft)
    }

    func testDismissModelPickerKeepsSelectedModelAndDraft() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        // The retained iOS 27.2 hierarchy exposes the real UIKit editor with
        // its parent surface ID. Keep the query typed and the draft assertions.
        let input = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
            ).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        input.tap()
        let draft = "Draft survives model picker cancellation"
        input.typeText(draft)
        let model = app.buttons["hanlin-composer-model-picker"].firstMatch
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        let originalLabel = model.label
        XCTAssertFalse(originalLabel.isEmpty)
        let picker = app.descendants(matching: .any)["hanlin-model-picker-popover"].firstMatch
        // Repeat the same edge tap across two native presentations. A stale
        // dismissal handler must neither reopen the picker nor close its successor.
        for cycle in 0..<2 {
            model.tap()
            XCTAssertTrue(picker.waitForExistence(timeout: 10))
            // The native popover exposes its dismissal region while its source
            // button is absent from AX. Cancel outside the current picker bounds.
            let dismissal = app.otherElements["PopoverDismissRegion"].firstMatch
            XCTAssertTrue(dismissal.exists)
            let point = CGPoint(x: dismissal.frame.maxX - 12, y: picker.frame.midY)
            XCTAssertFalse(picker.frame.contains(point))
            let evidence = XCTAttachment(screenshot: app.screenshot())
            evidence.name = "picker-before-outside-tap-\(cycle)"
            evidence.lifetime = .keepAlways
            add(evidence)
            dismissal.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: point.x - dismissal.frame.minX, dy: point.y - dismissal.frame.minY
            )).tap()
            XCTAssertTrue(picker.waitForNonExistence(timeout: 5))
            XCTAssertEqual(model.label, originalLabel)
            XCTAssertEqual(input.value as? String, draft)
            XCTAssertTrue(model.isHittable)
        }

        // The native morph removes the source from accessibility while open.
        // Tap its original screen position and verify it does not reopen.
        let source = model.frame
        let window = app.windows.firstMatch
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let keys = keyboard.frame
            // A floating keyboard can sit anywhere. For a full-width docked
            // keyboard, allow the system suggestion/accessory strip, but never
            // reserve an entire extra keyboard between the source and the keys.
            if keys.width >= window.frame.width - 1, keys.height > 0 {
                let gap = keys.minY - source.maxY
                XCTAssertGreaterThanOrEqual(gap, -1, "Keyboard covers the model control")
                XCTAssertLessThan(gap, keys.height, "Composer applied the keyboard inset twice")
            }
        }
        let sourceImage = XCTAttachment(screenshot: app.screenshot())
        sourceImage.name = "model-source-before-repeat"
        sourceImage.lifetime = .keepAlways
        add(sourceImage)
        model.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let openImage = XCTAttachment(screenshot: app.screenshot())
        openImage.name = "model-popover-before-repeat"
        openImage.lifetime = .keepAlways
        add(openImage)
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: source.midX - window.frame.minX, dy: source.midY - window.frame.minY
        )).tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5))

        XCTAssertEqual(model.label, originalLabel)
        XCTAssertEqual(input.value as? String, draft)

        let close = app.buttons["hanlin-model-picker-close"].firstMatch
        let catalog = app.buttons["hanlin-model-picker-all-models-button"].firstMatch
        let back = app.buttons["hanlin-model-picker-back-button"].firstMatch
        for cycle in 0..<4 {
            model.tap()
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            if cycle > 0 {
                catalog.tap()
                XCTAssertTrue(back.waitForExistence(timeout: 5))
                if cycle == 1 {
                    back.tap()
                    XCTAssertTrue(catalog.waitForExistence(timeout: 5))
                } else {
                    let search = app.descendants(matching: .any)["hanlin-model-picker-search"].firstMatch
                    XCTAssertTrue(search.waitForExistence(timeout: 5))
                    search.tap()
                }
            }
            close.tap()
            XCTAssertTrue(picker.waitForNonExistence(timeout: 5))
            XCTAssertEqual(model.label, originalLabel)
            XCTAssertEqual(input.value as? String, draft)
        }

        model.tap()
        let option = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-model-picker-option-' AND enabled == true"
        )).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, draft)
    }

    func testRTLToolChipKeepsLongDraftAndAccessibleLabel() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        let input = app.descendants(matching: .any)["hanlin-chat-input"].firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
            ).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        let tools = app.buttons["hanlin-composer-tools-direct"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 5))
        tools.tap()
        let toggle = app.descendants(matching: .any)["hanlin-tool-use-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if (toggle.value as? String) != "1" { toggle.tap() }
        tools.tap()

        let chip = app.buttons["composer-chip-tools"].firstMatch
        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "כלים", "Icon-only layout must retain the localized capability label")
        XCTAssertEqual(chip.value as? String, "מופעל")
        XCTAssertGreaterThan(plus.frame.midX, input.frame.midX, "Launcher must follow the RTL layout")
        input.tap()
        let draft = String(repeating: "Long accessible composer draft. ", count: 18)
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)
        chip.tap()
        XCTAssertFalse(chip.exists)
        tools.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, draft)
    }

    func testEnabledToolsChipOpensSettingsAndContextMenuDisables() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        let input = app.descendants(matching: .any)["hanlin-chat-input"].firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
            ).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        let toolsButton = app.buttons["hanlin-composer-tools-direct"].firstMatch
        XCTAssertTrue(toolsButton.waitForExistence(timeout: 5))
        toolsButton.tap()
        let toggle = app.descendants(matching: .any)["hanlin-tool-use-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Test requires a model that supports tool use")
        if (toggle.value as? String) != "1" { toggle.tap() }
        let catalog = app.buttons["hanlin-tools-open-catalog"].firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Enabled"), object: catalog)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed,
                       "Expanded tools must highlight the live enabled capability")
        XCTAssertFalse(app.buttons["composer-chip-tools"].exists, "Expanded bubble must not duplicate the external chips")
        toolsButton.tap()

        let row = app.descendants(matching: .any)["active-tool-chips-above-composer"].firstMatch
        let chip = app.buttons["composer-chip-tools"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "Tools")
        XCTAssertEqual(chip.value as? String, "Enabled")
        chip.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists, "Detached chips must be hidden while the bubble is open")
        toolsButton.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.press(forDuration: 1)
        let disable = app.buttons["Turn off tool use in this chat"].firstMatch
        XCTAssertTrue(disable.waitForExistence(timeout: 5))
        disable.tap()
        XCTAssertTrue(chip.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["composer-chip-skills"].exists)
        XCTAssertFalse(app.buttons["composer-chip-runtimes"].exists)
        XCTAssertFalse(app.buttons["composer-chip-mcp"].exists)
        toolsButton.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0", "Context menu must update the real chat binding")
    }

    func testCompactNavigationKeepsDraft() throws {
        try verifyNavigation(expectWide: false)
    }

    func testWideNavigationKeepsDraft() throws {
        try verifyNavigation(expectWide: true)
    }

    func testCompactLargeTextWithAttachment() throws {
        try verifyNavigation(expectWide: false, largeText: true)
    }

    func testParameterOverlayDismissesOnComposerBackground() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        let chat = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
        ).firstMatch
        XCTAssertTrue(chat.waitForExistence(timeout: 20))
        chat.tap()
        let input = app.descendants(matching: .any)["hanlin-chat-input"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap()
        let draft = "Preserved while dismissing parameters"
        input.typeText(draft)
        let navigationButtons = app.navigationBars.buttons
        XCTAssertGreaterThan(navigationButtons.count, 0)
        navigationButtons.element(boundBy: navigationButtons.count - 1).tap()
        let parameters = app.buttons["调整模型参数"].firstMatch
        XCTAssertTrue(parameters.waitForExistence(timeout: 5))
        parameters.tap()
        let temperature = app.buttons["调整采样温度"].firstMatch
        XCTAssertTrue(temperature.waitForExistence(timeout: 5))
        temperature.tap()
        let overlay = app.descendants(matching: .any)["hanlin-temperature-overlay"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 5))
        let surface = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 5))
        // The top trailing corner now contains Expand. Tap the actual leading
        // material inset between the glass edge and the UIKit text view.
        let editor = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        let point = CGPoint(x: editor.frame.minX - 5, y: editor.frame.midY)
        XCTAssertTrue(window.frame.contains(point))
        XCTAssertFalse(editor.frame.contains(point))
        let expand = app.buttons["hanlin-composer-expand-editor"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        let initialHeight = editor.frame.height
        XCTAssertFalse(expand.frame.contains(point))
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: point.x - window.frame.minX, dy: point.y - window.frame.minY
        )).tap()
        XCTAssertTrue(overlay.waitForNonExistence(timeout: 5))
        XCTAssertEqual(editor.frame.height, initialHeight, accuracy: 1)
        XCTAssertEqual(input.value as? String, draft)
    }

    func testEnglishWideLeadingEdgeBackKeepsPanelAndDraft() throws {
        try verifyWideLeadingEdgeBack(hebrew: false)
    }

    func testHebrewWideLeadingEdgeBackKeepsPanelAndDraft() throws {
        try verifyWideLeadingEdgeBack(hebrew: true)
    }

    private func verifyWideLeadingEdgeBack(hebrew: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                                "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }

        let input = HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(window.frame.width, 900,
            "Use the original wide iPad cohort; an outward gesture must stay on screen.")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-compact-chat-workspace"].exists,
            "Wide selector must use the wide workspace")
        XCTAssertGreaterThan(input.frame.width, 400,
            "The actual editor frame must be wide enough to exercise the wide layout")
        input.tap()
        let addition = "Leading edge keeps this draft — שלום " + UUID().uuidString
        input.typeText(addition)
        let draft = try XCTUnwrap(input.value as? String)
        XCTAssertTrue(draft.contains(addition), "The actual native editor must receive the unique draft.")

        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        XCTAssertTrue(plus.isHittable)
        plus.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        let prompts = app.buttons["hanlin-general-prompts-button"].firstMatch
        tapInComposer(prompts, in: app, requireRowToFit: true)
        let back = app.buttons["hanlin-general-subpage-back"].firstMatch
        let close = app.buttons["composer-toolbar-close"].firstMatch
        let viewport = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(viewport.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable && close.isHittable)
        XCTAssertEqual(back.frame.midX > close.frame.midX, hebrew,
            "The mounted toolbar must actually use the requested leading side.")

        func expectUnchangedDetail() throws {
            XCTAssertTrue(back.exists && back.isHittable)
            XCTAssertTrue(panel.exists)
            XCTAssertEqual(Array(try XCTUnwrap(input.value as? String).utf8), Array(draft.utf8))
        }

        func dragFromActualLeadingEdge(horizontal: CGFloat) {
            let bounds = viewport.frame
            XCTAssertTrue([bounds.minX, bounds.minY, bounds.width, bounds.height].allSatisfy(\.isFinite))
            XCTAssertGreaterThan(bounds.width, 180)
            XCTAssertGreaterThan(bounds.height, 24)
            XCTAssertTrue(window.frame.contains(bounds), "The original page viewport must be visible.")
            // The original overlay owns 24pt of the measured page's leading edge.
            // Use its center, never a guessed screen edge or an off-screen pointer.
            let start = CGPoint(x: hebrew ? bounds.maxX - 12 : bounds.minX + 12,
                                y: bounds.midY)
            let end = CGPoint(x: start.x + horizontal, y: start.y)
            XCTAssertTrue(bounds.contains(start))
            XCTAssertTrue(window.frame.contains(start) && window.frame.contains(end),
                "Both real drag endpoints must remain in the current wide window.")
            let origin = window.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: start.x - window.frame.minX,
                                       dy: start.y - window.frame.minY))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(
                    dx: end.x - window.frame.minX, dy: end.y - window.frame.minY)))
        }

        let inward: CGFloat = hebrew ? -1 : 1
        capture(hebrew ? "morph-rtl-detail-before-drag" : "morph-ltr-detail-before-drag", in: app)
        dragFromActualLeadingEdge(horizontal: inward * 45)
        try expectUnchangedDetail()
        dragFromActualLeadingEdge(horizontal: -inward * 90)
        try expectUnchangedDetail()
        dragFromActualLeadingEdge(horizontal: inward * 110)
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "Only the inward long drag returns to home.")
        XCTAssertTrue(panel.exists, "Returning from a detail must keep the original action panel open.")
        XCTAssertTrue(prompts.waitForExistence(timeout: 5))
        XCTAssertEqual(Array(try XCTUnwrap(input.value as? String).utf8), Array(draft.utf8))
        capture(hebrew ? "morph-rtl-home-after-drag" : "morph-ltr-home-after-drag", in: app)
        plus.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        XCTAssertEqual(Array(try XCTUnwrap(input.value as? String).utf8), Array(draft.utf8))
    }

    func testEnglishToolbarTargetsKeepPanelAndDraft() throws {
        try verifyToolbarTargets(hebrew: false)
    }

    func testHebrewToolbarTargetsKeepPanelAndDraft() throws {
        try verifyToolbarTargets(hebrew: true)
    }

    private func verifyToolbarTargets(hebrew: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                                "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }

        let input = HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertTrue(input.isHittable)
        input.tap()
        let addition = "Toolbar target keeps this draft — שלום " + UUID().uuidString
        input.typeText(addition)
        let draft = try XCTUnwrap(input.value as? String)
        XCTAssertTrue(draft.contains(addition), "The actual editor must receive the unique draft.")

        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        XCTAssertTrue(plus.isHittable)
        plus.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        let prompts = app.buttons["hanlin-general-prompts-button"].firstMatch
        tapInComposer(prompts, in: app, requireRowToFit: true)
        let back = app.buttons["hanlin-general-subpage-back"].firstMatch
        let close = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame.midX > close.frame.midX, hebrew,
            "The actual toolbar must use the requested layout direction.")

        func tapAddedTargetArea(_ button: XCUIElement) {
            XCTAssertTrue(button.exists && button.isEnabled && button.isHittable)
            let bounds = button.frame
            XCTAssertTrue([bounds.minX, bounds.minY, bounds.width, bounds.height].allSatisfy(\.isFinite))
            XCTAssertGreaterThanOrEqual(bounds.width, 44)
            XCTAssertGreaterThanOrEqual(bounds.height, 44)
            XCTAssertTrue(window.frame.contains(bounds))
            XCTAssertTrue(panel.frame.contains(bounds))
            // This measured point is inside the current native target but
            // beyond the former centered 30pt label. A center tap is insufficient.
            let point = CGPoint(x: bounds.midX, y: bounds.midY - 19)
            let oldLabel = CGRect(x: bounds.midX - 15, y: bounds.midY - 15,
                                  width: 30, height: 30)
            XCTAssertTrue(bounds.contains(point) && window.frame.contains(point))
            XCTAssertFalse(oldLabel.contains(point))
            window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: point.x - window.frame.minX, dy: point.y - window.frame.minY
            )).tap()
        }

        capture(hebrew ? "morph-rtl-toolbar-targets" : "morph-ltr-toolbar-targets", in: app)
        tapAddedTargetArea(back)
        XCTAssertTrue(back.waitForNonExistence(timeout: 5))
        XCTAssertTrue(panel.exists, "The real Back action must keep the original panel open.")
        XCTAssertTrue(prompts.waitForExistence(timeout: 5))
        XCTAssertEqual(Array(try XCTUnwrap(input.value as? String).utf8), Array(draft.utf8))

        XCTAssertTrue(close.waitForExistence(timeout: 5))
        tapAddedTargetArea(close)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "The real Close action must dismiss the panel.")
        XCTAssertTrue(plus.exists && plus.isHittable)
        XCTAssertEqual(Array(try XCTUnwrap(input.value as? String).utf8), Array(draft.utf8))
        capture(hebrew ? "morph-rtl-toolbar-closed" : "morph-ltr-toolbar-closed", in: app)
    }

    private func verifyNavigation(expectWide: Bool, largeText: Bool = false) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
        defer { app.terminate() }

        let input = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'")
            ).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        let actualWidth = window.frame.width
        if expectWide {
            XCTAssertGreaterThanOrEqual(actualWidth, 900, "Run the wide selector on a real wide iPad viewport")
            XCTAssertFalse(app.descendants(matching: .any)["hanlin-compact-chat-workspace"].exists, "Wide selector must use the wide workspace")
            XCTAssertGreaterThan(input.frame.width, 400, "The actual editor frame must be wide enough to exercise the wide layout")
        } else {
            XCTAssertLessThan(actualWidth, 640, "Run the compact selector on an actual narrow viewport")
            XCTAssertTrue(app.descendants(matching: .any)["hanlin-compact-chat-workspace"].waitForExistence(timeout: 5))
        }
        let initialHierarchy = XCTAttachment(string: app.debugDescription)
        initialHierarchy.name = "original-composer-before-keyboard"
        add(initialHierarchy)
        XCTAssertGreaterThan(input.frame.height, 0, "The unfocused editor must retain visible height")
        XCTAssertGreaterThanOrEqual(input.frame.minY, window.frame.minY - 1)
        XCTAssertLessThanOrEqual(input.frame.maxY, window.frame.maxY + 1,
            "The editor must be inside the real viewport before requesting keyboard focus")
        XCTAssertTrue(input.isHittable, "The original editor must be reachable before typing")
        input.tap()
        let emptyHeight = input.frame.height
        var draft = "Morph keeps this draft"
        input.typeText(draft)
        let grown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.frame.height > emptyHeight + 5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [grown], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, draft)
        let focusedHierarchy = XCTAttachment(string: app.debugDescription)
        focusedHierarchy.name = "original-composer-with-keyboard"
        add(focusedHierarchy)

        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(input.frame.height, 0, "The focused editor must retain visible height")
        XCTAssertTrue(plus.isHittable, "The keyboard must not cover the persistent composer launcher")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(plus.frame.maxY, keyboard.frame.minY + 1,
                "The native composer must sit above the keyboard")
        }
        plus.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        let sampleImage = app.buttons["hanlin-attach-sample-image"].firstMatch
        tapInComposer(sampleImage, in: app)
        let attachment = app.descendants(matching: .any)["hanlin-composer-image-attachment"].firstMatch
        XCTAssertTrue(attachment.waitForExistence(timeout: 5))
        let expand = app.buttons["hanlin-composer-expand-editor"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        let compactHeight = input.frame.height
        expand.tap()
        let expanded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.isHittable && input.frame.height > compactHeight + 5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, draft)
        XCTAssertTrue(attachment.exists)
        let expandedHeight = input.frame.height
        input.tap()
        let edit = " edited"
        input.typeText(edit)
        let edited = try XCTUnwrap(input.value as? String)
        XCTAssertTrue(edited.contains(edit))
        XCTAssertEqual(edited.replacingOccurrences(of: edit, with: ""), draft)
        draft = edited
        capture("inline-expanded-with-image", in: app)
        expand.tap()
        let collapsed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.isHittable && input.frame.height < expandedHeight - 5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, draft)
        XCTAssertTrue(attachment.exists)
        capture("inline-collapsed-with-image", in: app)
        plus.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(panel.frame.minY, window.frame.minY - 1)
        XCTAssertLessThanOrEqual(panel.frame.maxY, window.frame.maxY + 1)
        XCTAssertGreaterThanOrEqual(panel.frame.minX, window.frame.minX - 1)
        XCTAssertLessThanOrEqual(panel.frame.maxX, window.frame.maxX + 1)
        XCTAssertGreaterThanOrEqual(input.frame.minX, window.frame.minX - 1)
        XCTAssertLessThanOrEqual(input.frame.maxX, window.frame.maxX + 1)
        XCTAssertLessThanOrEqual(input.frame.maxY, window.frame.maxY + 1)
        capture("compact-panel-with-image", in: app)
        let remove = app.buttons["hanlin-remove-image-attachment"].firstMatch
        XCTAssertTrue(remove.isHittable, "Attachment removal must remain reachable above the expanded panel")
        let statusBar = app.statusBars.firstMatch
        if statusBar.exists {
            XCTAssertGreaterThanOrEqual(remove.frame.minY, statusBar.frame.maxY - 1,
                                        "Attachment removal overlaps the status bar")
        }
        let prompts = app.buttons["hanlin-general-prompts-button"].firstMatch
        tapInComposer(prompts, in: app, requireRowToFit: true)
        let back = app.buttons["hanlin-general-subpage-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(panel.exists, "Internal navigation must retain the panel")
        back.tap()
        XCTAssertTrue(panel.exists)
        plus.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, draft)
        XCTAssertTrue(attachment.exists)

        let tools = app.buttons["hanlin-composer-tools-direct"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 5))
        tools.tap()
        let skills = app.buttons["hanlin-tools-open-skills"].firstMatch
        tapInComposer(skills, in: app)
        let toolsBack = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(toolsBack.waitForExistence(timeout: 5))
        XCTAssertTrue(panel.exists)
        let manage = app.buttons["hanlin-tools-open-full-skill-center"].firstMatch
        tapInComposer(manage, in: app)
        let management = app.descendants(matching: .any)["hanlin-tools-management-skills"].firstMatch
        XCTAssertTrue(management.waitForExistence(timeout: 10))
        app.buttons["hanlin-tools-management-done"].firstMatch.tap()
        XCTAssertTrue(management.waitForNonExistence(timeout: 5))
        toolsBack.tap()
        XCTAssertTrue(skills.waitForExistence(timeout: 5))
        tools.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, draft)

        if !expectWide {
            let history = app.buttons["hanlin-history-open"].firstMatch
            XCTAssertTrue(history.waitForExistence(timeout: 5))
            history.tap()
            XCTAssertTrue(app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch.waitForExistence(timeout: 10))
            app.buttons["hanlin-history-done"].firstMatch.tap()
            XCTAssertEqual(input.value as? String, draft, "Closing History must retain the original compact draft")
            XCTAssertTrue(attachment.exists)
        }
        func tap(_ id: String) {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), id)
            let ready = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: button)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, id)
            button.tap()
        }
        func openSidebar() {
            let vision = app.buttons["hanlin-vision-tab"].firstMatch
            if vision.exists && vision.isHittable { return }
            if expectWide {
                let show = app.navigationBars.buttons["Show Sidebar"].firstMatch
                XCTAssertTrue(show.waitForExistence(timeout: 5))
                show.tap()
            } else {
                tap("hanlin-history-open")
            }
            XCTAssertTrue(vision.waitForExistence(timeout: 10))
        }
        func verifyReturnedDraft() {
            let done = app.buttons["hanlin-history-done"].firstMatch
            if done.exists {
                tap("hanlin-history-done")
                XCTAssertTrue(done.waitForNonExistence(timeout: 10))
            }
            XCTAssertTrue(input.waitForExistence(timeout: 10) && input.isHittable)
            XCTAssertEqual(input.value as? String, draft)
            XCTAssertTrue(attachment.waitForExistence(timeout: 5))
        }
        openSidebar()
        tap("hanlin-settings-tab")
        tap("hanlin-settings-library")
        let library = app.descendants(matching: .any)["hanlin-personal-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["hanlin-library-knowledge"].firstMatch.waitForExistence(timeout: 5))
        tap("hanlin-library-done")
        XCTAssertTrue(library.waitForNonExistence(timeout: 10))
        verifyReturnedDraft()
        openSidebar()
        tap("hanlin-settings-tab")
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        tap("hanlin-profile-done")
        XCTAssertTrue(settings.waitForNonExistence(timeout: 10))
        verifyReturnedDraft()
        capture("returned-draft-with-image", in: app)
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tapInComposer(_ element: XCUIElement, in app: XCUIApplication, requireRowToFit: Bool = false) {
        let viewport = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        let window = app.windows.firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout: 5))
        for _ in 0..<10 {
            let bounds = viewport.frame.intersection(window.frame)
            XCTAssertFalse(bounds.isEmpty)
            guard element.exists else {
                viewport.swipeUp()
                continue
            }
            // With accessibility text a row can be taller than the viewport.
            // XCTest reports it hittable even when the center of its full AX
            // frame lies behind the fixed toolbar. Tap the visible part only.
            let row = element.frame
            if requireRowToFit {
                XCTAssertGreaterThanOrEqual(bounds.height + 1, row.height,
                    "The panel must have room to read the complete Saved Prompts row with an image attached")
            }
            let visible = row.intersection(bounds)
            if element.isHittable, !visible.isEmpty,
               visible.height >= min(30, row.height), visible.width >= min(30, row.width) {
                let point = CGPoint(x: visible.midX, y: visible.midY)
                XCTAssertTrue(row.contains(point) && bounds.contains(point))
                window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: point.x - window.frame.minX, dy: point.y - window.frame.minY
                )).tap()
                return
            }
            if row.midY < bounds.midY {
                viewport.swipeDown()
            } else {
                viewport.swipeUp()
            }
        }
        XCTFail("Could not reach a visible tap target for \(element.identifier)")
    }
}
