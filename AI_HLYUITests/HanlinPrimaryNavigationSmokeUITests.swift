import XCTest

/// Current original sidebar/settings navigation. Engine component
/// proofs and installed two-process round trips have separate selectors.
@MainActor
final class HanlinPrimaryNavigationSmokeUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        // Use the original opt-in conversation fixture to observe the same
        // workspace and an unsent draft throughout the real destination routes.
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
    }

    override func tearDownWithError() throws { app.terminate() }

    private func item(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func tap(_ identifier: String) {
        let target = item(identifier)
        XCTAssertTrue(target.waitForExistence(timeout: 15), "Missing product control: \(identifier)")
        XCTAssertTrue(target.isHittable, "Product control is not reachable: \(identifier)")
        target.tap()
    }

    private func revealSettings(_ identifier: String) {
        let list = item("hanlin-settings-list")
        for _ in 0..<6 {
            if item(identifier).isHittable { return }
            list.swipeUp()
        }
        XCTFail("Settings entry was not reachable: \(identifier)")
    }

    private func returnToLibrary() {
        let back = app.navigationBars.buttons["Library"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(item("hanlin-personal-library").waitForExistence(timeout: 5))
    }

    private func assertWorkspaceAndDraft(_ draft: String) {
        XCTAssertTrue(item("hanlin-root-content").waitForExistence(timeout: 10))
        // A full-screen destination returns to the same sidebar owner. Close
        // only the original compact history sheet if it is still presented.
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        if historyDone.exists && historyDone.isHittable { historyDone.tap() }
        XCTAssertTrue(item("hanlin-chat-transcript").waitForExistence(timeout: 10))
        let input = HanlinSidebarAcceptanceNavigation(app: app).editor
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, draft, "Navigation must retain the exact unsent draft in the original workspace")
    }

    func testWholeAppPrimaryNavigationSmoke() throws {
        app.launch()
        let navigation = HanlinSidebarAcceptanceNavigation(app: app)
        let input = navigation.openSeededConversation()
        let draft = "PRIMARY_NAV_UNSENT_" + UUID().uuidString
        input.tap()
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)

        navigation.revealSidebar()
        // Inspect every button in the actual shared footer, including unexpected
        // controls. Vision and Settings are the owner's only direct actions.
        let destinations: Set<String> = ["hanlin-vision-tab", "hanlin-settings-tab"]
        let primary = item("hanlin-sidebar-actions")
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        let permanentButtons = primary.buttons
        XCTAssertEqual(permanentButtons.count, 2, "Vision and Settings are the only direct sidebar actions")
        XCTAssertEqual(Set(permanentButtons.allElementsBoundByIndex.map(\.identifier)), destinations)
        for legacy in ["hanlin-home-tab", "hanlin-library-tab", "hanlin-models-tab", "hanlin-apps-tab",
                       "hanlin-workspace-actions", "hanlin-open-miniapps"] {
            XCTAssertFalse(primary.descendants(matching: .button)[legacy].exists, "A duplicate navigation action reappeared in the sidebar")
        }

        navigation.openSettings()
        revealSettings("hanlin-settings-library")
        tap("hanlin-settings-library")
        XCTAssertTrue(item("hanlin-personal-library").waitForExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-settings-list").waitForNonExistence(timeout: 10),
                      "Library must replace the original Settings presentation")
        for key in ["knowledge", "memory", "prompts", "canvas", "saved"] {
            XCTAssertTrue(item("hanlin-library-" + key).exists)
        }

        tap("hanlin-library-knowledge")
        XCTAssertTrue(item("hanlin-knowledge-list").waitForExistence(timeout: 10))
        tap("hanlin-library-knowledge-done")
        tap("hanlin-library-memory")
        XCTAssertTrue(item("hanlin-memory-archive").waitForExistence(timeout: 10))
        returnToLibrary()
        tap("hanlin-library-prompts")
        XCTAssertTrue(item("hanlin-prompt-library").waitForExistence(timeout: 10))
        returnToLibrary()
        tap("hanlin-library-canvas")
        XCTAssertTrue(item("hanlin-canvas-library").waitForExistence(timeout: 10))
        returnToLibrary()
        tap("hanlin-library-saved")
        XCTAssertTrue(app.navigationBars["Saved messages"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(item("hanlin-personal-library").waitForExistence(timeout: 10))
        tap("hanlin-library-done")
        XCTAssertTrue(item("hanlin-personal-library").waitForNonExistence(timeout: 10))
        assertWorkspaceAndDraft(draft)

        navigation.openSettings()
        XCTAssertTrue(item("hanlin-settings-list").waitForExistence(timeout: 10))
        revealSettings("hanlin-models-tab")
        tap("hanlin-models-tab")
        XCTAssertTrue(item("hanlin-models-list").waitForExistence(timeout: 10))
        tap("hanlin-models-done")
        revealSettings("hanlin-mcp-servers-link")
        XCTAssertTrue(item("hanlin-mcp-servers-link").isHittable)
        revealSettings("hanlin-skill-center-link")
        XCTAssertTrue(item("hanlin-skill-center-link").isHittable)
        navigation.dismissSettings()
        assertWorkspaceAndDraft(draft)

        navigation.revealSidebar()
        tap("hanlin-vision-tab")
        let visionClose = item("hanlin-vision-close")
        XCTAssertTrue(visionClose.waitForExistence(timeout: 10), "Direct Vision must mount the original destination")
        let missingModel = app.alerts.firstMatch
        if missingModel.waitForExistence(timeout: 5) {
            missingModel.buttons.firstMatch.tap()
        } else {
            tap("hanlin-vision-close")
        }
        XCTAssertTrue(visionClose.waitForNonExistence(timeout: 10))
        assertWorkspaceAndDraft(draft)

        // This fresh, AI-only simulator deliberately has no companion installed.
        // Settings must dismiss before the original missing-companion alert;
        // the conversation and its unsent draft stay in the original workspace.
        navigation.openSettings()
        revealSettings("hanlin-settings-miniapps")
        tap("hanlin-settings-miniapps")
        XCTAssertTrue(item("hanlin-settings-list").waitForNonExistence(timeout: 10))
        let missingCompanion = app.alerts["MiniApps unavailable"].firstMatch
        XCTAssertTrue(missingCompanion.waitForExistence(timeout: 10))
        missingCompanion.buttons["OK"].tap()
        assertWorkspaceAndDraft(draft)
    }


    func testComposeToolbarCreatesAnotherConversationWithoutClearingOriginal() throws {
        app.launchEnvironment["HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE"] = "1"
        app.launch()
        let navigation = HanlinSidebarAcceptanceNavigation(app: app)
        let input = navigation.openSeededConversation()
        let draft = "TOOLBAR_PRESERVE_" + UUID().uuidString
        input.tap()
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)
        let more = item("hanlin-chat-more-menu")
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        XCTAssertFalse(item("hanlin-temporary-chat-toggle").exists,
                       "A conversation with messages must expose New Chat in this slot")
        tap("hanlin-chat-compose-new")
        let privateEntry = app.navigationBars.buttons["hanlin-temporary-chat-toggle"].firstMatch
        XCTAssertTrue(privateEntry.waitForExistence(timeout: 10) && privateEntry.isHittable)
        XCTAssertFalse(privateEntry.isSelected)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            navigation.editor.exists && navigation.editor.isEnabled &&
                navigation.editor.value as? String != draft
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed)
        _ = navigation.openSeededConversation()
        assertWorkspaceAndDraft(draft)
    }
}
