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
        let profile = app.buttons["hanlin-sidebar-profile"].firstMatch
        let history = app.buttons["hanlin-history-open"].firstMatch
        // ToggleSidebar also identifies Hide Sidebar; use only the actual Show action.
        let show = app.navigationBars.buttons.matching(NSPredicate(
            format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
        )).firstMatch
        let available = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            [profile, history, show].contains { $0.exists && $0.isHittable && $0.isEnabled }
        }, object: app)
        let result = XCTWaiter.wait(for: [available], timeout: 20)
        XCTAssertEqual(result, .completed, "Original sidebar navigation is unavailable.", file: file, line: line)
        guard result == .completed else { return }
        if profile.exists && profile.isHittable { return }
        if history.exists && history.isHittable { tap(history, file: file, line: line) }
        else { tap(show, file: file, line: line) }
        waitUntilReachable(profile, timeout: 10, file: file, line: line)
    }

    @discardableResult
    func openSeededConversation(named name: String = "Agent Acceptance Chat",
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let recent = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", name
        )).firstMatch
        if recent.exists && recent.isHittable {
            tap(recent, file: file, line: line)
        } else {
            revealSidebar(file: file, line: line)
            let row = app.descendants(matching: .any)["hanlin-chat-row-" + name].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 15),
                          "The exact original seeded conversation must be present.", file: file, line: line)
            tap(row, file: file, line: line)
        }
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 15), file: file, line: line)
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        if historyDone.exists && historyDone.isHittable {
            tap(historyDone, file: file, line: line)
            XCTAssertTrue(historyDone.waitForNonExistence(timeout: 10), file: file, line: line)
        }
        waitUntilReachable(editor, timeout: 15, file: file, line: line)
        return editor
    }

    @discardableResult
    func openSettings(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        revealSidebar(file: file, line: line)
        tap(app.buttons["hanlin-settings-tab"].firstMatch, file: file, line: line)
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        // The collection is a layout container. Its center can be covered by
        // one of its own rows. Require the actual row and dismissal controls.
        XCTAssertTrue(settings.waitForExistence(timeout: 10), file: file, line: line)
        waitUntilReachable(settings.buttons.firstMatch, timeout: 10, file: file, line: line)
        waitUntilReachable(app.buttons["hanlin-profile-done"].firstMatch,
                           timeout: 10, file: file, line: line)
        return settings
    }

    func dismissSettings(file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons["hanlin-profile-done"].firstMatch, file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
            .waitForNonExistence(timeout: 10), file: file, line: line)
    }

    private func tap(_ element: XCUIElement, file: StaticString, line: UInt) {
        waitUntilReachable(element, timeout: 10, file: file, line: line)
        guard element.exists && element.isHittable && element.isEnabled else { return }
        element.tap()
    }

    private func waitUntilReachable(_ element: XCUIElement, timeout: TimeInterval,
                                    file: StaticString, line: UInt) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"),
            object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: timeout), .completed,
                       "Original control must be reachable: " + element.identifier,
                       file: file, line: line)
    }
}
