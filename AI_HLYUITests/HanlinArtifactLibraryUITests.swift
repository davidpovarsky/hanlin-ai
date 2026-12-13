import XCTest

/// The simulator fixture supplies a deterministic assistant turn. Creation,
/// registry lookup and preview all use the original application and SDK.
@MainActor
final class HanlinArtifactLibraryUITests: XCTestCase {
    private let app = XCUIApplication()

    func testEnglishArtifactLibrary() { exercise(hebrew: false) }
    func testHebrewArtifactLibrary() { exercise(hebrew: true) }

    private func exercise(hebrew: Bool) {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let all = app.descendants(matching: .any)
        XCTAssertTrue(all["hanlin-root-content"].firstMatch.waitForExistence(timeout: 20))
        selectChat()
        let input = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        tap(input)
        input.typeText("PROMPT_UI02_CLASSIC_BUBBLES")
        tap(app.buttons["hanlin-chat-send"].firstMatch)
        let answer = all.matching(NSPredicate(format: "label CONTAINS 'UI02_CLASSIC_COMPLETE'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 45))

        let library = app.buttons[hebrew ? "תוצרים" : "Artifacts"].firstMatch
        if !library.exists || !library.isHittable {
            let more = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@ OR identifier == 'ellipsis.circle'",
                ["More", "More Actions", "More Options", "עוד", "אפשרויות נוספות", "פעולות נוספות"]
            )).firstMatch
            tap(more)
        }
        tap(library)
        let empty = app.staticTexts[hebrew ? "עדיין אין תוצרים" : "No artifacts yet"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        capture("empty")
        tap(app.buttons[hebrew ? "פעולות בסביבת העבודה" : "Workspace actions"].firstMatch)
        tap(app.buttons[hebrew ? "תוצר חדש" : "New artifact"].firstMatch)
        let title = app.textFields["hanlin-artifact-title"].firstMatch
        tap(title)
        title.typeText("Report")
        let editor = app.textViews["hanlin-artifact-content"].firstMatch
        tap(editor)
        editor.typeText("Original document content")
        tap(app.buttons["hanlin-artifact-save"].firstMatch)
        let item = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-artifact-' AND label CONTAINS 'Report'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 15))
        XCTAssertFalse(empty.exists)
        XCTAssertFalse(item.label.contains("ref_"))
        XCTAssertNil(item.label.range(of: "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
                                     options: .regularExpression))
        capture("library")
        tap(item)
        XCTAssertTrue(app.staticTexts["Original document content"].firstMatch.waitForExistence(timeout: 15))
        capture("original-content")
        let list = all["hanlin-artifact-detail-list"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let export = app.buttons[hebrew ? "ייצוא קובץ" : "Export file"].firstMatch
        // The iPad sheet virtualizes rows below the preview. Scroll the actual
        // detail list and require a reachable action and a completed receipt.
        for _ in 0..<4 {
            if export.exists && export.isHittable { break }
            list.swipeUp()
        }
        XCTAssertTrue(export.exists && export.isHittable)
        tap(export)
        let confirm = app.navigationBars.buttons[hebrew ? "ייצוא" : "Export"].firstMatch
        tap(confirm)
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 15))
        let receipt = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@",
            hebrew ? "ייצואי קבצים שהושלמו" : "Completed file exports")).firstMatch
        for _ in 0..<4 {
            if receipt.exists && receipt.frame.intersects(list.frame) { break }
            list.swipeUp()
        }
        XCTAssertTrue(receipt.waitForExistence(timeout: 10))
        XCTAssertTrue(receipt.frame.intersects(list.frame))
        capture("completed-export")
    }

    private func selectChat() {
        let row = app.descendants(matching: .any)["hanlin-chat-row-Agent Acceptance Chat"].firstMatch
        let recent = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'hanlin-compact-recent-row-' AND label CONTAINS 'Agent Acceptance Chat'")).firstMatch
        if recent.exists && recent.isHittable { tap(recent); return }
        if row.exists && row.isHittable { tap(row); return }
        if app.navigationBars["Agent Acceptance Chat"].exists { return }
        let history = app.buttons["hanlin-history-open"].firstMatch
        let viewAll = app.buttons["hanlin-compact-view-all-button"].firstMatch
        if history.exists && history.isHittable { tap(history) }
        else if viewAll.exists && viewAll.isHittable { tap(viewAll) }
        else {
            tap(app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"])).firstMatch)
        }
        tap(row)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 12))
        element.tap()
    }

    private func capture(_ stage: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "artifacts-" + stage
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
