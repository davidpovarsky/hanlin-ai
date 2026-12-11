import XCTest

/// Exercise the original SDK action bar through its existing app host and
/// Release-compatible UI02 fixture. No replacement view or accessibility hook.
@MainActor
final class HanlinMessageActionBarAccessibilityUITests: XCTestCase {
    func testEnglishDirectMessageActionsHaveLocalizedLabels() throws {
        try verifyDirectActionLabels(language: "en", locale: "en_US",
                                     selectLabel: "Select Text",
                                     knowledgeLabel: "Save as Knowledge")
    }

    func testHebrewDirectMessageActionsHaveLocalizedLabels() throws {
        try verifyDirectActionLabels(language: "he", locale: "he_IL",
                                     selectLabel: "בחירת טקסט",
                                     knowledgeLabel: "שמירה כידע")
    }

    private func verifyDirectActionLabels(language: String, locale: String,
                                          selectLabel: String, knowledgeLabel: String) throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }

        let input = HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
        XCTAssertTrue(input.isEnabled && input.isHittable)
        input.tap()
        let focus = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == YES"), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [focus], timeout: 10), .completed)
        let prompt = "PROMPT_UI02_CLASSIC_BUBBLES"
        input.typeText(prompt)
        XCTAssertEqual(input.value as? String, prompt)
        let send = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertTrue(send.isEnabled && send.isHittable)
        send.tap()

        let answer = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            "UI02_CLASSIC_COMPLETE", "UI02_CLASSIC_COMPLETE")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 120),
                      "The original completed assistant message must exist before inspecting its actions.")
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@", "hanlin-action-buttons-row"))
        let row = rows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 1,
                       "The isolated UI02 turn must expose exactly one original action row.")
        let selectButtons = row.buttons.matching(NSPredicate(
            format: "identifier == %@", "hanlin-action-select"))
        let knowledgeButtons = row.buttons.matching(NSPredicate(
            format: "identifier == %@", "hanlin-action-knowledge"))
        let select = selectButtons.firstMatch
        let knowledge = knowledgeButtons.firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 10))
        XCTAssertTrue(knowledge.waitForExistence(timeout: 10))
        XCTAssertEqual(selectButtons.count, 1)
        XCTAssertEqual(knowledgeButtons.count, 1)
        XCTAssertTrue(select.isEnabled && select.isHittable)
        XCTAssertTrue(knowledge.isEnabled && knowledge.isHittable)
        XCTAssertEqual(select.label, selectLabel,
                       "The action must announce Select Text, not the underlying symbol.")
        XCTAssertEqual(knowledge.label, knowledgeLabel,
                       "The action must announce Save as Knowledge, not a backpack symbol.")

        let labels = XCTAttachment(string:
            "language=\(language)\nselect=\(String(reflecting: select.label))"
            + "\nknowledge=\(String(reflecting: knowledge.label))")
        labels.name = "original-action-bar-accessibility-labels-\(language)"
        labels.lifetime = .keepAlways
        add(labels)
        attachScreenshot("original-action-bar-localized-labels-\(language)", in: app)

        // The named control must retain its original host action.
        select.tap()
        let done = app.buttons["hanlin-text-selection-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertTrue(done.isEnabled && done.isHittable)
        attachScreenshot("original-selection-from-labelled-action-\(language)", in: app)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        XCTAssertTrue(select.waitForExistence(timeout: 10))
        XCTAssertEqual(select.label, selectLabel)
        XCTAssertEqual(knowledge.label, knowledgeLabel)
        XCTAssertTrue(answer.exists, "Dismissing selection must retain the original message.")
    }

    private func attachScreenshot(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
