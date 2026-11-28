import XCTest
import UIKit

/// Product regressions reported from build 149201. Geometry is measured in the
/// real application window; this suite never supplies a simulated container width.
@MainActor
final class HanlinPost149201NavigationUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    private var editor: XCUIElement {
        app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
    }

    private func launch(hebrew: Bool, longChat: Bool = false, canvas: Bool = false) {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        if longChat { app.launchEnvironment["HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE"] = "1" }
        if canvas { app.launchEnvironment["HANLIN_CANVAS_ACCEPTANCE_FIXTURES"] = "1" }
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-root-content"]
            .firstMatch.waitForExistence(timeout: 15))
    }

    private func tap(_ identifier: String) {
        let element = app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), identifier)
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 10)
        if result != .completed {
            let matches = app.buttons.matching(identifier: identifier).allElementsBoundByIndex
            let controls = matches.enumerated().map { index, control in
                "\(index): enabled=\(control.isEnabled), hittable=\(control.isHittable), frame=\(control.frame)"
            }.joined(separator: "\n")
            let context = """
            Requested control: \(identifier)
            Matching controls: \(matches.count)
            \(controls)
            Window: \(app.windows.firstMatch.frame)
            Selected element:
            \(element.debugDescription)
            Application:
            \(app.debugDescription)
            """
            let diagnostic = XCTAttachment(string: context)
            diagnostic.name = "interaction-unavailable-\(identifier)-hierarchy"
            diagnostic.lifetime = .keepAlways
            add(diagnostic)
            attach("interaction-unavailable-\(identifier)")
        }
        XCTAssertEqual(result, .completed, identifier)
        element.tap()
    }

    private func openSidebar() {
        let profile = app.buttons["hanlin-sidebar-profile"].firstMatch
        if profile.exists && profile.isHittable { return }
        let compact = app.buttons["hanlin-history-open"].firstMatch
        if compact.exists && compact.isHittable {
            compact.tap()
        } else {
            let show = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"])).firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 5) && show.isHittable)
            show.tap()
        }
        XCTAssertTrue(profile.waitForExistence(timeout: 10) && profile.isHittable)
    }

    private func showConversationAfterDestination() {
        // Compact history intentionally retains its state under a covering
        // destination. Close its real control before inspecting the obscured
        // editor; wide native split view keeps both columns accessible.
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        if historyDone.exists {
            tap("hanlin-history-done")
            XCTAssertTrue(historyDone.waitForNonExistence(timeout: 10))
        }
        XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isHittable)
    }

    private func selectSeededChat() {
        let recent = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", "Agent Acceptance Chat")).firstMatch
        if recent.exists && recent.isHittable {
            recent.tap()
        } else {
            openSidebar()
            let row = app.descendants(matching: .any)["hanlin-chat-row-Agent Acceptance Chat"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10) && row.isHittable)
            row.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-transcript"]
            .firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isEnabled)
    }

    private func assertWindowFilled(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let content = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 10), file: file, line: line)
        let frame = content.frame
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.width, 0, file: file, line: line)
        XCTAssertEqual(frame.minX, window.minX, accuracy: 3, file: file, line: line)
        XCTAssertEqual(frame.maxX, window.maxX, accuracy: 3, file: file, line: line)
        // System status/navigation safe areas remain legitimate. A retained app
        // tab strip or inset sheet would create a substantially larger gap.
        XCTAssertLessThanOrEqual(frame.minY - window.minY, 64, file: file, line: line)
        XCTAssertLessThanOrEqual(window.maxY - frame.maxY, 40, file: file, line: line)
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Primary navigation belongs to the sidebar",
                       file: file, line: line)
    }

    private func attach(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func exerciseDestinations(hebrew: Bool, temporary: Bool = false) {
        launch(hebrew: hebrew)
        assertWindowFilled("hanlin-root-content")
        if temporary {
            // New Chat does not imply temporary mode. Enable the real mode
            // explicitly and leave the message unsent before opening a modal.
            openSidebar()
            tap("hanlin-new-chat-button")
            XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isEnabled)
            tap("hanlin-temporary-chat-toggle")
            assertTemporaryMode()
        } else {
            selectSeededChat()
        }
        let draft = "POST149201_UNSENT_" + UUID().uuidString
        XCTAssertTrue(editor.isHittable)
        editor.tap()
        editor.typeText(draft)

        openSidebar()
        tap("hanlin-settings-tab")
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(settings.frame.minX, window.minX, accuracy: 3,
                       "Settings must not use the former inset sheet")
        XCTAssertEqual(settings.frame.maxX, window.maxX, accuracy: 3)
        XCTAssertGreaterThan(settings.frame.height, window.height * 0.75)
        attach(hebrew ? "post149201-settings-fullscreen-he" : "post149201-settings-fullscreen-en")
        tap("hanlin-profile-done")
        XCTAssertTrue(settings.waitForNonExistence(timeout: 10))
        showConversationAfterDestination()
        XCTAssertEqual(editor.value as? String, draft)
        if temporary { assertTemporaryMode() }

        openSidebar()
        tap("hanlin-sidebar-profile")
        tap("hanlin-sidebar-library")
        let library = app.descendants(matching: .any)["hanlin-personal-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertEqual(library.frame.minX, window.minX, accuracy: 3)
        XCTAssertEqual(library.frame.maxX, window.maxX, accuracy: 3)
        attach(hebrew ? "post149201-library-fullscreen-he" : "post149201-library-fullscreen-en")
        tap("hanlin-library-done")
        XCTAssertTrue(library.waitForNonExistence(timeout: 10))
        showConversationAfterDestination()
        XCTAssertEqual(editor.value as? String, draft)
        if temporary { assertTemporaryMode() }
        assertWindowFilled("hanlin-root-content")
    }

    func testEnglishSidebarOwnsFullScreenDestinationsAndPreservesDraft() {
        exerciseDestinations(hebrew: false)
    }

    func testHebrewSidebarOwnsFullScreenDestinationsAndPreservesDraft() {
        exerciseDestinations(hebrew: true)
    }

    private func assertTemporaryMode(file: StaticString = #filePath, line: UInt = #line) {
        let toggle = app.buttons["hanlin-temporary-chat-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertEqual(toggle.value as? String, "on", "The actual temporary mode must stay enabled",
                       file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-temporary-chat-mode"].firstMatch.exists,
                      file: file, line: line)
    }

    func testTemporaryChatIsDeletedWhenLibrarySelectsAnotherConversation() {
        launch(hebrew: false, canvas: true)
        openSidebar()
        let original = app.descendants(matching: .any)["hanlin-chat-row-Architecture Review Notes"].firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 10) && original.isHittable)
        original.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        tap("hanlin-temporary-chat-toggle")
        assertTemporaryMode()
        editor.tap()
        editor.typeText("Temporary draft must leave with its original chat")

        openSidebar()
        tap("hanlin-sidebar-profile")
        tap("hanlin-sidebar-library")
        tap("hanlin-library-canvas")
        let canvasList = app.descendants(matching: .any)["hanlin-canvas-library"].firstMatch
        XCTAssertTrue(canvasList.waitForExistence(timeout: 10))
        let destination = canvasList.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-library-canvas-")).firstMatch
        XCTAssertTrue(destination.waitForExistence(timeout: 10) && destination.isHittable)
        destination.tap()
        XCTAssertTrue(canvasList.waitForNonExistence(timeout: 10))
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["hanlin-temporary-chat-toggle"].firstMatch.value as? String, "off")
        XCTAssertNotEqual(editor.value as? String, "Temporary draft must leave with its original chat")
        openSidebar()
        XCTAssertTrue(original.waitForNonExistence(timeout: 10),
                      "Actual departure through the library must delete the temporary original conversation")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-row-Agent Acceptance Chat"].firstMatch.exists,
                      "The selected destination must remain its original persistent conversation")
        attach("post149201-temporary-chat-deleted-on-actual-library-departure")
    }

    func testTemporaryUnsentChatSurvivesFullScreenSettingsAndLibrary() {
        exerciseDestinations(hebrew: false, temporary: true)
    }

    private func exerciseArrowBounds(hebrew: Bool) {
        launch(hebrew: hebrew, longChat: true)
        selectSeededChat()
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        let arrow = app.buttons["hanlin-chat-follow-latest"].firstMatch
        transcript.swipeDown()
        transcript.swipeDown()
        XCTAssertTrue(arrow.waitForExistence(timeout: 10) && arrow.isHittable)
        let viewport = transcript.frame.intersection(app.windows.firstMatch.frame)
        XCTAssertFalse(viewport.isEmpty)
        XCTAssertTrue(viewport.insetBy(dx: -2, dy: -2).contains(arrow.frame),
                      "Follow-latest must remain inside the real chat column in both layout directions")
        let visibleRows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-chat-row-"))
            .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        let arrowCenter = CGPoint(x: arrow.frame.midX, y: arrow.frame.midY)
        for row in visibleRows {
            XCTAssertFalse(row.frame.contains(arrowCenter), "The chat arrow must not cover a sidebar row")
        }
        attach(hebrew ? "post149201-arrow-owned-viewport-he" : "post149201-arrow-owned-viewport-en")
        arrow.tap()
        XCTAssertTrue(arrow.waitForNonExistence(timeout: 12),
                      "The button must perform its real scroll action and disappear at the bottom")
        assertWindowFilled("hanlin-root-content")
    }

    func testEnglishFollowLatestBelongsToChatColumn() {
        exerciseArrowBounds(hebrew: false)
    }

    func testHebrewFollowLatestBelongsToChatColumn() {
        exerciseArrowBounds(hebrew: true)
    }
}
