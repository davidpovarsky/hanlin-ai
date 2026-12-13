import XCTest

/// Runs against the shipping MiniApps companion built from the reviewed M2/M5 source.
@MainActor
final class HanlinTextStudioUITests: XCTestCase {
    private let mini = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
        mini.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        mini.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
    }

    override func tearDownWithError() throws {
        if mini.state == .runningForeground {
            let screenshot = XCTAttachment(screenshot: mini.screenshot())
            screenshot.name = "Text Studio final state"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            if testRun?.hasSucceeded == false {
                let tree = XCTAttachment(string: mini.debugDescription)
                tree.name = "Text Studio failure accessibility"
                tree.lifetime = .keepAlways
                add(tree)
            }
        }
        if mini.state != .notRunning { mini.terminate() }
    }

    func testStandaloneCopyLabelAndClipboardRoundTrip() {
        let editor = openTextStudio()
        tap(button("Clear"))
        assertEditorValue("", in: editor)

        let copy = button("Copy")
        XCTAssertEqual(copy.label, "Copy")
        XCTAssertFalse(copy.isEnabled)

        let payload = "Text Studio Copy " + UUID().uuidString
        tap(editor)
        editor.typeText(payload)
        assertEditorValue(payload, in: editor)
        XCTAssertTrue(copy.isEnabled)
        captureState("Text Studio Copy available")

        tap(copy)
        tap(button("Clear"))
        assertEditorValue("", in: editor)
        XCTAssertFalse(copy.isEnabled)
        tap(button("Paste"))
        assertEditorValue(payload, in: editor)
        captureState("Text Studio same-app clipboard round trip")
    }

    func testCompletedEmptyTransformExposesResultActions() {
        let editor = openTextStudio()
        tap(button("Clear"))
        assertEditorValue("", in: editor)
        tap(editor)
        editor.typeText(" \n ")
        assertEditorValue(" \n ", in: editor)

        tap(button("Transform"))
        let pending = mini.staticTexts["Run a transformation to see the result."].firstMatch
        reveal(pending, swipeUp: true)
        XCTAssertEqual(buttons("Replace Draft with Result").count, 0)
        XCTAssertEqual(buttons("Copy Result").count, 0)

        let run = buttons("Run Transformation").firstMatch
        reveal(run, swipeUp: false)
        XCTAssertEqual(buttons("Run Transformation").count, 1)
        tap(run)

        let copyResult = buttons("Copy Result").firstMatch
        reveal(copyResult, swipeUp: true)
        XCTAssertEqual(buttons("Copy Result").count, 1)
        XCTAssertEqual(buttons("Replace Draft with Result").count, 1)
        let replace = buttons("Replace Draft with Result").firstMatch
        XCTAssertTrue(copyResult.isEnabled)
        XCTAssertTrue(replace.isEnabled)
        XCTAssertFalse(pending.exists)
        reveal(replace, swipeUp: false)
        captureState("Text Studio completed empty result actions")

        tap(replace)
        tap(button("Editor"))
        assertEditorValue("", in: editor)
    }

    private func openTextStudio() -> XCUIElement {
        mini.launch()
        let catalog = mini.descendants(matching: .any)
            .matching(identifier: "hanlin-apps-catalog").firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 90))
        let search = mini.searchFields["Search Apps"].firstMatch
        if !search.isHittable { mini.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        XCTAssertEqual(mini.searchFields.matching(identifier: "Search Apps").count, 1)
        tap(search)
        search.typeText("Text Studio")
        let cards = mini.buttons.matching(identifier: "hanlin-package-card-Text Studio")
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 90))
        XCTAssertEqual(cards.count, 1)
        tap(card)
        let editors = mini.textViews.matching(identifier: "miniapps.textstudio.editor")
        let editor = editors.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        XCTAssertEqual(editors.count, 1)
        return editor
    }

    private func buttons(_ label: String) -> XCUIElementQuery {
        mini.buttons.matching(NSPredicate(format: "label == %@", label))
    }

    private func button(
        _ label: String, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let query = buttons(label)
        let element = query.firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 15), file: file, line: line)
        XCTAssertEqual(query.count, 1, "Required control must be unique: \(label)",
                       file: file, line: line)
        return element
    }

    private func tap(
        _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
    ) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "exists == true AND enabled == true AND hittable == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed,
                       file: file, line: line)
        element.tap()
    }

    private func reveal(
        _ element: XCUIElement, swipeUp: Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        for _ in 0..<6 {
            if element.exists && element.isHittable { break }
            if swipeUp { mini.swipeUp() } else { mini.swipeDown() }
        }
        XCTAssertTrue(element.waitForExistence(timeout: 15), file: file, line: line)
        XCTAssertTrue(element.isHittable, file: file, line: line)
    }

    private func assertEditorValue(
        _ expected: String, in editor: XCUIElement,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "exists == true AND value == %@", expected), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 15), .completed,
                       file: file, line: line)
        guard let actual = editor.value as? String else {
            XCTFail("The actual editor value must be a String.", file: file, line: line)
            return
        }
        XCTAssertEqual(actual, expected, file: file, line: line)
    }

    private func captureState(_ name: String) {
        let screenshot = XCTAttachment(screenshot: mini.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: mini.debugDescription)
        tree.name = name + " accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
