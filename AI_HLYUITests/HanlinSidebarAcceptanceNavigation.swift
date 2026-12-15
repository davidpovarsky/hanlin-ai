import XCTest

/// Shared actions on the original compact/native sidebar and real app destinations.
/// No alternate view, synthetic navigation state or seeded success is supplied here.
@MainActor
struct HanlinSidebarAcceptanceNavigation {
    let app: XCUIApplication

    var editor: XCUIElement {
        app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
    }

    func revealSidebar(file: StaticString = #filePath, line: UInt = #line) {
        let vision = app.buttons["hanlin-vision-tab"].firstMatch
        let history = app.buttons["hanlin-history-open"].firstMatch
        // ToggleSidebar also identifies Hide Sidebar; use only the actual Show action.
        let show = app.navigationBars.buttons.matching(NSPredicate(
            format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
        )).firstMatch
        let available = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            [vision, history, show].contains { $0.exists && $0.isHittable && $0.isEnabled }
        }, object: app)
        let result = XCTWaiter.wait(for: [available], timeout: 20)
        XCTAssertEqual(result, .completed, "Original sidebar navigation is unavailable.", file: file, line: line)
        guard result == .completed else { return }
        if vision.exists && vision.isHittable { return }
        if history.exists && history.isHittable { tap(history, named: "hanlin-history-open", file: file, line: line) }
        else { tap(show, named: "Show Sidebar", file: file, line: line) }
        waitUntilReachable(vision, named: "hanlin-vision-tab", timeout: 10, file: file, line: line)
    }

    @discardableResult
    func openSeededConversation(named name: String = "Agent Acceptance Chat",
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let recent = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", name
        )).firstMatch
        if recent.exists && recent.isHittable {
            tap(recent, named: "recent conversation", file: file, line: line)
        } else {
            revealSidebar(file: file, line: line)
            let row = app.descendants(matching: .any)["hanlin-chat-row-" + name].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 15),
                          "The exact original seeded conversation must be present.", file: file, line: line)
            tap(row, named: "seeded conversation", file: file, line: line)
        }
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 15), file: file, line: line)
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        if historyDone.exists && historyDone.isHittable {
            tap(historyDone, named: "hanlin-history-done", file: file, line: line)
            XCTAssertTrue(historyDone.waitForNonExistence(timeout: 10), file: file, line: line)
        }
        waitUntilReachable(editor, named: "chat editor", timeout: 15, file: file, line: line)
        return editor
    }

    @discardableResult
    func openSettings(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        revealSidebar(file: file, line: line)
        tap(app.buttons["hanlin-settings-tab"].firstMatch, named: "hanlin-settings-tab", file: file, line: line)
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        // The collection is a layout container. Its center can be covered by
        // one of its own rows. Require the actual row and dismissal controls.
        XCTAssertTrue(settings.waitForExistence(timeout: 10), file: file, line: line)
        waitUntilReachable(settings.buttons.firstMatch, named: "Settings row", timeout: 10, file: file, line: line)
        waitUntilReachable(app.buttons["hanlin-profile-done"].firstMatch, named: "hanlin-profile-done",
                           timeout: 10, file: file, line: line)
        return settings
    }

    func dismissSettings(file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons["hanlin-profile-done"].firstMatch, named: "hanlin-profile-done", file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
            .waitForNonExistence(timeout: 10), file: file, line: line)
    }

    private func tap(_ element: XCUIElement, named name: String, file: StaticString, line: UInt) {
        guard waitUntilReachable(element, named: name, timeout: 10, file: file, line: line) else { return }
        guard element.exists && element.isHittable && element.isEnabled else { return }
        element.tap()
    }

    @discardableResult
    private func waitUntilReachable(_ element: XCUIElement, named name: String,
                                    timeout: TimeInterval, file: StaticString, line: UInt) -> Bool {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"),
            object: element)
        // Querying an absent element's identifier starts another AX lookup
        // after the timeout and can stall the remaining acceptance cases.
        let result = XCTWaiter.wait(for: [ready], timeout: timeout)
        XCTAssertEqual(result, .completed, "Original control must be reachable: " + name,
                       file: file, line: line)
        return result == .completed
    }
}
