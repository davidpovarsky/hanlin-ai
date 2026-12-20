import XCTest

/// Exercises the original Hanlin workspace. Run on an actual compact viewport
/// (iPhone or an OS-resized iPad window); no simulated app width is supplied.
@MainActor
final class HanlinSidebarNavigationUITests: XCTestCase {
    private let app = XCUIApplication()
    private var isRightToLeft = false

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app.terminate() }

    private var close: XCUIElement { app.buttons["hanlin-history-done"].firstMatch }
    private var library: XCUIElement {
        app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
    }
    private var editor: XCUIElement {
        app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
    }

    private func launch(language: String = "en", locale: String = "en_US") {
        isRightToLeft = language == "he"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 640,
            "Use a real compact device/window for this selector.")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-compact-chat-workspace"]
            .firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
    }

    private func waitUntilHittable(_ element: XCUIElement, _ expected: Bool = true) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == %@", NSNumber(value: expected)), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed)
    }

    private func tap(_ identifier: String) {
        let element = app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), identifier)
        waitUntilHittable(element)
        element.tap()
    }

    private func assertOpenLayout() {
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        waitUntilHittable(close)
        XCTAssertTrue(library.exists)
        let window = app.windows.firstMatch.frame
        if isRightToLeft {
            XCTAssertEqual(library.frame.maxX, window.maxX, accuracy: 2,
                "Hebrew history must reveal from the physical right edge.")
        } else {
            XCTAssertEqual(library.frame.minX, window.minX, accuracy: 2,
                "English history must reveal from the physical left edge.")
        }
        XCTAssertLessThan(library.frame.width, window.width * 0.9)
    }

    private func assertOpen() {
        assertOpenLayout()
        // A retained editor can have an on-screen hit point while interaction
        // is disabled. Check that permission here; the grouped-history test
        // also taps the exposed strip and verifies the actual no-edit/no-send behavior.
        XCTAssertFalse(editor.isEnabled, "The exposed workspace strip must not edit or send a chat.")
    }

    private func assertClosed() {
        waitUntilHittable(close, false)
        waitUntilHittable(editor)
        XCTAssertFalse(app.buttons["hanlin-history-delete-action"].firstMatch.isHittable)
    }

    private func drag(fromX: CGFloat, toX: CGFloat, y: CGFloat, in window: XCUIElement? = nil) {
        let viewport = (window ?? app).descendants(matching: .any)["hanlin-sidebar-reveal"].firstMatch
        XCTAssertTrue(viewport.exists)
        viewport.coordinate(withNormalizedOffset: CGVector(dx: fromX, dy: y))
            .press(forDuration: 0.05, thenDragTo:
                viewport.coordinate(withNormalizedOffset: CGVector(dx: toX, dy: y)))
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + "-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }


    private func attachEditorDiagnostics(_ name: String, allowedFixtureValues: Set<String>) {
        let matches = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        ))
        let historyExists = library.exists
        let historyFrameDescription = historyExists ? String(describing: library.frame) : "<not in AX>"
        var lines = [
            "matchingTextViewCount=\(matches.count)",
            "windowFrame=\(app.windows.firstMatch.frame)",
            "historyExists=\(historyExists) historyFrame=\(historyFrameDescription)",
            "historyCloseExists=\(close.exists)",
            "keyboardExists=\(app.keyboards.firstMatch.exists)"
        ]
        for (index, candidate) in matches.allElementsBoundByIndex.enumerated() {
            let value = candidate.value as? String
            let recordedValue: String
            if let value, allowedFixtureValues.contains(value) {
                recordedValue = String(reflecting: value)
            } else {
                recordedValue = "<unexpected value redacted; UTF16=\(value?.utf16.count ?? -1)>"
            }
            lines.append(
                "textView[\(index)] identifier=\(String(reflecting: candidate.identifier))"
                + " exists=\(candidate.exists) enabled=\(candidate.isEnabled)"
                + " hittable=\(candidate.isHittable) frame=\(candidate.frame) value=\(recordedValue)"
            )
        }
        let state = XCTAttachment(string: lines.joined(separator: "\n"))
        state.name = name + "-editor-attributes"
        state.lifetime = .keepAlways
        add(state)
        attach(name)
    }

    func testHistorySeparatesPinnedAndTodayWithoutDuplicatingChats() throws {
        launch()
        tap("hanlin-history-open")
        assertOpen()
        attachEditorDiagnostics("history-original-empty-draft", allowedFixtureValues: ["", "Message"])

        let pinned = app.staticTexts["hanlin-history-section-pinned"].firstMatch
        let today = app.staticTexts["hanlin-history-section-today"].firstMatch
        XCTAssertTrue(pinned.waitForExistence(timeout: 10))
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        XCTAssertLessThan(pinned.frame.minY, today.frame.minY)
        let pinnedRows = app.buttons.matching(identifier: "hanlin-chat-row-Older Archived Thread")
        XCTAssertEqual(pinnedRows.count, 1, "Pinned conversations must not be repeated in date sections.")
        XCTAssertTrue(pinnedRows.firstMatch.isHittable)
        let todayRow = app.buttons["hanlin-chat-row-Architecture Review Notes"].firstMatch
        XCTAssertTrue(todayRow.exists)
        XCTAssertGreaterThan(todayRow.frame.minY, today.frame.minY)
        XCTAssertGreaterThan(todayRow.frame.width, library.frame.width * 0.6)
        attach("grouped-history-pinned-and-today")
        tap("hanlin-history-done")
        assertClosed()

        let fixtureDraft = "Sidebar draft 149101"
        let home = app.descendants(matching: .any)["hanlin-compact-home-screen"].firstMatch
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Hanlin"].firstMatch.exists)
        XCTAssertFalse(transcript.exists)
        editor.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        editor.typeText(fixtureDraft)
        // UIKit may still be delivering this single burst after XCTest returns.
        // Observe the full draft without retyping or repairing any missing input.
        let delivered = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", fixtureDraft), object: editor)
        let delivery = XCTWaiter.wait(for: [delivered], timeout: 15)
        XCTAssertEqual(editor.value as? String, fixtureDraft)
        XCTAssertEqual(delivery, .completed)

        tap("hanlin-history-open")
        assertOpen()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10),
            "Opening history must dismiss the composer keyboard.")
        attachEditorDiagnostics("history-with-fixture-draft", allowedFixtureValues: [fixtureDraft])

        let windowElement = app.windows.firstMatch
        let windowFrame = windowElement.frame
        let historyFrame = library.frame
        let editorFrame = editor.frame
        let stripStart = max(windowFrame.minX, historyFrame.maxX)
        let exposedStrip = CGRect(
            x: stripStart, y: windowFrame.minY,
            width: max(0, windowFrame.maxX - stripStart), height: windowFrame.height)
        let visibleEditor = editorFrame.intersection(windowFrame).intersection(exposedStrip)
        guard !visibleEditor.isNull, !visibleEditor.isEmpty,
              visibleEditor.width > 4, visibleEditor.height > 4,
              [visibleEditor.minX, visibleEditor.minY, visibleEditor.maxX, visibleEditor.maxY]
                .allSatisfy({ $0.isFinite }) else {
            XCTFail("The test requires a measured, on-screen editor region in the exposed strip; no fallback tap is allowed.")
            return
        }
        let tapPoint = CGPoint(x: visibleEditor.midX, y: visibleEditor.midY)
        let geometry = XCTAttachment(string:
            "window=\(windowFrame) history=\(historyFrame) editor=\(editorFrame)"
            + " exposedStrip=\(exposedStrip) visibleEditor=\(visibleEditor) tapPoint=\(tapPoint)")
        geometry.name = "history-exposed-strip-physical-tap"
        geometry.lifetime = .keepAlways
        add(geometry)
        // Use the physical window point, not editor.tap(), which may scroll or
        // otherwise resolve a different hit point for the retained AX element.
        windowElement.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: tapPoint.x - windowFrame.minX, dy: tapPoint.y - windowFrame.minY))
            .tap()

        assertClosed()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Tapping the exposed workspace must only close history, without focusing the editor.")
        XCTAssertEqual(editor.value as? String, fixtureDraft,
            "Closing history through the exposed strip must not change or send the draft.")
        XCTAssertTrue(home.exists)
        XCTAssertTrue(app.navigationBars["Hanlin"].firstMatch.exists)
        XCTAssertFalse(transcript.exists, "The strip tap must not create or navigate to a chat.")
        XCTAssertFalse(app.buttons["hanlin-chat-stop"].firstMatch.exists,
            "The strip tap must not start a response.")
        attachEditorDiagnostics("history-closed-after-strip-tap", allowedFixtureValues: [fixtureDraft])

        // Positive control: the same retained editor must still accept a real
        // edit after history closes. A tap may place the caret within the draft,
        // so validate one exact insertion without assuming a caret position.
        XCTAssertTrue(editor.isEnabled)
        editor.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        editor.typeText("7")
        let editedDraft = try XCTUnwrap(editor.value as? String)
        XCTAssertEqual(editedDraft.utf16.count, fixtureDraft.utf16.count + 1)
        XCTAssertEqual(editedDraft.replacingOccurrences(of: "7", with: ""), fixtureDraft)
        XCTAssertFalse(transcript.exists)
        attachEditorDiagnostics("history-editor-positive-control", allowedFixtureValues: [editedDraft])
    }

    /// On a narrow phone the visible strip can contain the launcher while
    /// almost the entire editor lies offscreen. Exercise that exact control.
    /// The wider phone still runs the separate physical editor interception test.
    func testNarrowHistoryStripInterceptsLauncherAndKeepsDraft() throws {
        launch()
        let window = app.windows.firstMatch
        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        let keyboard = app.keyboards.firstMatch
        let history = app.buttons["hanlin-history-open"].firstMatch
        let draft = "Narrow sidebar draft"
        editor.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10))
        editor.typeText(draft)
        XCTAssertEqual(editor.value as? String, draft)
        waitUntilHittable(history)
        // A duplicated keyboard inset previously placed the editor over the
        // navigation bar, leaving a keyboard-sized blank area below the dock.
        XCTAssertGreaterThan(editor.frame.minY, history.frame.maxY)
        attach("narrow-keyboard-and-history")
        // On iOS 27, XCUI reports the keys and the system prediction strip
        // as separate siblings. Measure the visible keyboard's top edge.
        let focusedLauncher = plus.frame
        XCTAssertGreaterThanOrEqual(focusedLauncher.width, 44)
        XCTAssertEqual(focusedLauncher.width, 52, accuracy: 1)
        XCTAssertEqual(focusedLauncher.height, focusedLauncher.width, accuracy: 1)
        let keys = keyboard.frame
        var top = keys.minY
        let predictions = app.otherElements["Typing Predictions"].firstMatch
        if predictions.exists {
            let strip = predictions.frame
            XCTAssertGreaterThan(strip.height, 0)
            XCTAssertEqual(strip.maxY, keys.minY, accuracy: 1)
            XCTAssertTrue(strip.minX <= plus.frame.midX && strip.maxX >= plus.frame.midX)
            top = strip.minY
            print("Keyboard predictions \(strip), keys \(keys), launcher \(plus.frame)")
        }
        XCTAssertLessThanOrEqual(plus.frame.maxY, top + 1)
        XCTAssertLessThan(top - plus.frame.maxY, plus.frame.height)
        history.tap()
        assertOpen()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 10))
        // Opening history dismisses the keyboard. Measure this same draft's
        // launcher in its settled keyboard-down layout before translating it.
        // Its accessible bounds must stay on the circle after glass recomposes.
        tap("hanlin-history-done")
        assertClosed()
        XCTAssertFalse(keyboard.exists)
        XCTAssertEqual(editor.value as? String, draft)
        waitUntilHittable(plus)
        let closedWindow = window.frame
        let closedLauncher = plus.frame
        XCTAssertTrue(closedWindow.contains(closedLauncher))
        XCTAssertEqual(closedLauncher.width, focusedLauncher.width, accuracy: 1)
        XCTAssertEqual(closedLauncher.height, focusedLauncher.height, accuracy: 1)
        attach("narrow-launcher-before-reveal")

        history.tap()
        assertOpen()
        XCTAssertTrue(plus.exists)
        XCTAssertFalse(plus.isEnabled)
        let bounds = window.frame
        XCTAssertEqual(bounds, closedWindow)
        let drawer = library.frame
        let displacement = drawer.maxX - bounds.minX
        XCTAssertGreaterThan(displacement, 0)
        let strip = CGRect(x: drawer.maxX, y: bounds.minY,
                           width: bounds.maxX - drawer.maxX, height: bounds.height)
        let projected = closedLauncher.offsetBy(dx: displacement, dy: 0)
        let disabledLauncher = plus.frame
        XCTAssertEqual(disabledLauncher.minX, projected.minX, accuracy: 1)
        XCTAssertEqual(disabledLauncher.minY, projected.minY, accuracy: 1)
        XCTAssertEqual(disabledLauncher.width, projected.width, accuracy: 1)
        XCTAssertEqual(disabledLauncher.height, projected.height, accuracy: 1)
        let visible = projected.intersection(strip).intersection(bounds)
        let geometry = XCTAttachment(string:
            "window=\(bounds) drawer=\(drawer) closedLauncher=\(closedLauncher)"
            + " disabledAX=\(plus.frame) projected=\(projected) visible=\(visible)")
        geometry.name = "narrow-launcher-measured-geometry"
        geometry.lifetime = .keepAlways
        add(geometry)
        attach("narrow-exposed-launcher")
        guard !visible.isNull, visible.width > 4, visible.height > 4 else {
            XCTFail("The physical strip must expose a measurable part of the launcher.")
            return
        }
        let point = CGPoint(x: visible.midX, y: visible.midY)
        XCTAssertTrue(bounds.contains(point))
        XCTAssertGreaterThan(point.x, drawer.maxX)
        XCTAssertTrue(projected.contains(point))
        let localPoint = CGPoint(x: point.x - displacement, y: point.y)
        XCTAssertTrue(closedLauncher.contains(localPoint))
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: point.x - bounds.minX, dy: point.y - bounds.minY
        )).tap()
        assertClosed()
        waitUntilHittable(plus)
        XCTAssertTrue(plus.frame.contains(localPoint))
        XCTAssertFalse(panel.exists)
        XCTAssertFalse(keyboard.exists)
        XCTAssertFalse(app.buttons["hanlin-chat-stop"].firstMatch.exists)
        XCTAssertTrue(app.buttons["hanlin-compact-view-all-button"].firstMatch.exists)
        XCTAssertEqual(editor.value as? String, draft)

        // Positive control at the identical physical position on the launcher,
        // with only the measured drawer displacement removed.
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: localPoint.x - bounds.minX, dy: localPoint.y - bounds.minY
        )).tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        attach("narrow-launcher-positive-control")
        plus.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10))
        editor.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10))
        editor.typeText("7")
        let edited = try XCTUnwrap(editor.value as? String)
        XCTAssertEqual(edited.utf16.count, draft.utf16.count + 1)
        XCTAssertEqual(edited.replacingOccurrences(of: "7", with: ""), draft)
        attach("narrow-restored-editor")
    }

    func testHistoryRevealKeepsDraftAndOriginalProfileRoute() throws {
        launch()
        editor.tap()
        editor.typeText("Sidebar retains the original draft")
        tap("hanlin-history-open")
        assertOpen()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        attach("history-open-with-original-library")

        tap("hanlin-settings-tab")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-settings-list"]
            .firstMatch.waitForExistence(timeout: 10))
        tap("hanlin-profile-done")
        assertOpen()
        tap("hanlin-history-done")
        assertClosed()
        XCTAssertEqual(editor.value as? String, "Sidebar retains the original draft")

        for _ in 0..<2 {
            tap("hanlin-history-open")
            assertOpen()
            tap("hanlin-history-done")
            assertClosed()
        }
        XCTAssertEqual(editor.value as? String, "Sidebar retains the original draft")
        XCTAssertEqual(app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).count, 1, "The original persistent editor must not be duplicated.")
    }

    func testPhysicalDragsAndReactivationKeepGestureConfigurationCurrent() throws {
        launch()
        let starts: [(CGFloat, CGFloat)] = [(0.12, 0.20), (0.30, 0.42), (0.40, 0.68)]
        for (x, y) in starts {
            drag(fromX: x, toX: 0.95, y: y)
            assertOpen()
            // Close from the exposed workspace, outside the native row actions.
            drag(fromX: 0.96, toX: 0.08, y: y)
            assertClosed()
        }
        tap("hanlin-history-open")
        library.swipeUp()
        assertOpen()
        tap("hanlin-history-done")

        // The same mounted recognizer is disabled while inactive, then enabled
        // again without changing the app window or creating another recognizer.
        assertClosed()
        let window = app.windows.containing(.any, identifier: "hanlin-compact-chat-workspace").firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let previousFrame = window.frame
        XCUIDevice.shared.press(.home)
        app.activate()
        // UIKit exposes the Home zoom's intermediate window geometry even
        // after activate returns. Require the original interactive viewport.
        let history = window.buttons["hanlin-history-open"].firstMatch
        let foreground = app.wait(for: .runningForeground, timeout: 10)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            window.exists && abs(window.frame.width - previousFrame.width) <= 2 &&
                history.exists && history.isHittable
        }, object: nil)
        let result = XCTWaiter.wait(for: [restored], timeout: 10)
        guard foreground, result == .completed else {
            attach("reactivation-window-unavailable")
            XCTFail("Compact workspace did not recover its interactive window of width \(previousFrame.width)")
            return
        }
        XCTAssertEqual(window.frame.width, previousFrame.width, accuracy: 2)
        drag(fromX: 0.20, toX: 0.95, y: 0.25, in: window)
        assertOpen()
        attach("history-reopened-after-scene-reactivation")
        drag(fromX: 0.96, toX: 0.08, y: 0.25, in: window)
        assertClosed()
    }

    func testSearchSelectionAndNativeBackPreserveSeparateDrafts() throws {
        launch()
        editor.tap()
        editor.typeText("Retained home draft")
        tap("hanlin-history-open")
        assertOpen()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Architecture")
        let row = app.buttons["hanlin-chat-row-Architecture Review Notes"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        waitUntilHittable(row)
        row.tap()
        assertClosed()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10),
            "Closing the retained history layer must resign its native search.")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-transcript"]
            .firstMatch.waitForExistence(timeout: 10))
        XCTAssertNotEqual(editor.value as? String, "Retained home draft")

        editor.tap()
        editor.typeText("Retained selected chat draft")
        tap("hanlin-history-open")
        assertOpen()
        tap("hanlin-history-done")
        assertClosed()
        XCTAssertEqual(editor.value as? String, "Retained selected chat draft")

        // The physical left edge belongs to native back on this English route.
        drag(fromX: 0.01, toX: 0.90, y: 0.45)
        let recent = app.buttons["hanlin-compact-view-all-button"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        waitUntilHittable(recent)
        assertClosed()
        XCTAssertEqual(editor.value as? String, "Retained home draft")
        attach("native-back-retained-home-draft")
    }

    func testNativeHistoryRowSwipeRemainsAvailable() throws {
        launch()
        tap("hanlin-history-open")
        assertOpen()
        let row = app.buttons["hanlin-chat-row-Agent Acceptance Chat"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        waitUntilHittable(row)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo:
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.5)))
        let delete = app.buttons["hanlin-history-delete-action"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        waitUntilHittable(delete)
        XCTAssertTrue(row.exists, "A partial native row swipe must not delete the conversation.")
        assertOpen()
        attach("native-row-action-with-sidebar-still-open")
    }

    func testHebrewHistoryKeepsPhysicalRevealAndMirroredControls() throws {
        launch(language: "he", locale: "he_IL")
        drag(fromX: 0.80, toX: 0.05, y: 0.25)
        assertOpen()
        let vision = app.buttons["hanlin-vision-tab"].firstMatch
        XCTAssertTrue(vision.waitForExistence(timeout: 10) && vision.isHittable)
        XCTAssertFalse(app.buttons["hanlin-new-chat-button"].exists)
        XCTAssertLessThan(vision.frame.midX, close.frame.midX,
            "History contents and the reveal edge must both follow RTL.")
        tap("hanlin-settings-tab")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-settings-list"]
            .firstMatch.waitForExistence(timeout: 10))
        tap("hanlin-profile-done")
        assertOpen()
        attach("hebrew-history-physical-right")
        drag(fromX: 0.04, toX: 0.92, y: 0.25)
        assertClosed()
        drag(fromX: 0.80, toX: 0.05, y: 0.25)
        assertOpen()
        tap("hanlin-history-done")
        assertClosed()
    }
}
