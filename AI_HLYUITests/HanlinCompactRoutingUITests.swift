import XCTest

/// Run on an iPhone or an iPad resized to the real compact workspace.
@MainActor
final class HanlinCompactRoutingUITests: XCTestCase {
    private let app = XCUIApplication()

    func testEnglishCompactConversationOrigins() { exercise(hebrew: false) }
    func testHebrewCompactConversationOrigins() { exercise(hebrew: true) }

    private func exercise(hebrew: Bool) {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 15))
        XCTAssertLessThan(window.frame.width, 640)
        let all = app.descendants(matching: .any)
        let back = app.navigationBars.buttons["BackButton"].firstMatch
        let viewAll = app.buttons["hanlin-compact-view-all-button"].firstMatch
        let library = all["hanlin-compact-conversation-library"].firstMatch
        let done = app.buttons["hanlin-history-done"].firstMatch
        let chat = all["hanlin-chat-row-Architecture Review Notes"].firstMatch
        let transcript = all["hanlin-chat-transcript"].firstMatch
        tap(viewAll)
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        XCTAssertFalse(done.exists)
        XCTAssertGreaterThan(library.frame.width, window.frame.width * 0.9)
        capture("all-conversations")
        tap(chat)
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        let history = app.buttons["hanlin-history-open"].firstMatch
        requireHittable(history, "secondary-history")
        requireHittable(back, "secondary-back")
        capture("secondary-chat")
        tap(history)
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertLessThan(library.frame.width, window.frame.width * 0.9)
        capture("secondary-chat-history")
        tap(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        requireHittable(history, "restored-history")
        requireHittable(back, "restored-back")
        tap(back)
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        tap(back)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10))

        tap(app.buttons["hanlin-history-open"].firstMatch)
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertLessThan(library.frame.width, window.frame.width * 0.9)
        capture("sidebar")
        library.swipeUp()
        capture("sidebar-scrolled")
        library.swipeDown()
        tap(chat)
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        // The disappearing drawer and incoming navigation bar complete
        // separate transitions. Require a real hit target before swiping.
        requireHittable(history, "primary-history")
        XCTAssertFalse(back.exists)
        capture("primary-chat")
        let start = window.coordinate(withNormalizedOffset: .init(dx: hebrew ? 0.99 : 0.01, dy: 0.45))
        let end = window.coordinate(withNormalizedOffset: .init(dx: hebrew ? 0.1 : 0.9, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10))
    }

    private func requireHittable(_ element: XCUIElement, _ name: String) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == YES AND hittable == YES"), object: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 10)
        if result != .completed {
            capture("\(name)-unavailable")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "\(name)-hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        XCTAssertEqual(result, .completed)
        XCTAssertTrue(element.isHittable)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        element.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
