import XCTest

@MainActor
final class HanlinEditablePromptUITests: XCTestCase {
    func testEnglishPromptInsertion() { checkInsertion(hebrew: false) }
    func testHebrewPromptInsertion() { checkInsertion(hebrew: true) }

    private func checkInsertion(hebrew: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let editor = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        if !editor.waitForExistence(timeout: 6) {
            let chat = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'"
            )).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        editor.tap()
        editor.typeText("Draft")
        app.buttons["hanlin-composer-general-menu"].firstMatch.tap()
        let prompts = app.buttons["hanlin-general-prompts-button"].firstMatch
        let scroll = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        for _ in 0..<6 {
            if prompts.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(prompts.isHittable)
        prompts.tap()
        // This user-created fixture must retain its original English in Hebrew too.
        let template = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-prompt-insert-' AND label CONTAINS 'Code Review Checklist'"
        )).firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: 10))
        template.tap()
        let expected = "Draft\nReview architecture boundaries and RTL layout parity."
        let inserted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [inserted], timeout: 10), .completed)
        editor.typeText("!")
        XCTAssertEqual(editor.value as? String, expected + "!")
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = hebrew ? "editable-prompt-he" : "editable-prompt-en"
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}
