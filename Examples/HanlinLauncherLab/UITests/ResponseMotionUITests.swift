import XCTest

@MainActor
final class ResponseMotionUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func openLab() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        let picker = app.buttons["motion-fixture-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 12), "Fixtures must be available in the main chat")
        XCTAssertTrue(app.buttons["lab-send"].exists, "Original composer remains on screen")
        XCTAssertFalse(app.navigationBars["Response Animation Lab"].exists, "No separate modal")
        return app
    }

    private func tapVisible(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 where !element.isHittable {
            app.scrollViews.allElementsBoundByIndex.last?.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable)
        element.tap()
    }

    private func waitStatus(_ text: String, app: XCUIApplication, timeout: TimeInterval = 12) {
        let status = app.staticTexts["motion-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: timeout), .completed)
    }

    func testIndependentSelectionRunStopAndReplay() {
        let app = openLab()
        app.buttons["motion-settings"].tap()
        let thinking = app.segmentedControls["motion-thinking-picker"]
        let stream = app.segmentedControls["motion-streaming-picker"]
        XCTAssertTrue(thinking.waitForExistence(timeout: 5))
        thinking.buttons["Dot Orb"].tap()
        stream.buttons["ML-231 Original"].tap()
        XCTAssertTrue(thinking.buttons["Dot Orb"].isSelected)
        XCTAssertTrue(stream.buttons["ML-231 Original"].isSelected)
        app.buttons["motion-settings"].tap()
        tapVisible(app.buttons["motion-run"], in: app)
        waitStatus("Thinking", app: app, timeout: 5)
        tapVisible(app.buttons["motion-stop"], in: app)
        waitStatus("Stopped", app: app)
        tapVisible(app.buttons["motion-run"], in: app)
        waitStatus("Finished", app: app, timeout: 15)
        app.buttons["motion-settings"].tap()
        stream.buttons["Original"].tap()
        XCTAssertTrue(thinking.buttons["Dot Orb"].isSelected)
        XCTAssertTrue(stream.buttons["Original"].isSelected)
    }

    func testHistoryAndImageFixtures() {
        let app = openLab()
        let picker = app.buttons["motion-fixture-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let history = app.buttons["History · completed, no replay"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        tapVisible(app.buttons["motion-run"], in: app)
        waitStatus("Finished", app: app)
        picker.tap()
        let images = app.buttons["Images · image-only reply"]
        XCTAssertTrue(images.waitForExistence(timeout: 5))
        images.tap()
        tapVisible(app.buttons["motion-run"], in: app)
        waitStatus("Finished", app: app, timeout: 15)
        let carousel = app.descendants(matching: .any)["motion-photo-carousel"].firstMatch
        XCTAssertTrue(carousel.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["lab-send"].exists)
        XCTAssertFalse(app.navigationBars["Response Animation Lab"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "ML231 image fixture"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testOriginalRendererInMainChatHebrewAndEnglish() {
        for english in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabML231OriginalFixture"] + (english ? ["-LabML231English"] : [])
            app.launch()
            // SwiftUI's inline-controls group propagates its identifier.
            // Query the actual visible, localized Run button.
            let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@", ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
            XCTAssertTrue(run.waitForExistence(timeout: 12))
            XCTAssertTrue(app.buttons["lab-send"].exists)
            run.tap()
            let original = app.descendants(matching: .any)["hanlin-ml231-original-answer"].firstMatch
            XCTAssertTrue(original.waitForExistence(timeout: 8), "Original SwiftUI view must be mounted in main chat")
            XCTAssertTrue(original.label.contains(english ? "Here" : "שלום"))
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = english ? "Original-English-live" : "Original-Hebrew-live"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            waitStatus("Finished", app: app, timeout: 25)
            XCTAssertFalse(original.exists, "Completed response returns to canonical selectable Markdown")
            XCTAssertTrue(app.buttons["lab-send"].exists)
            XCTAssertFalse(app.navigationBars["Response Animation Lab"].exists)
            let final = XCTAttachment(screenshot: app.screenshot())
            final.name = english ? "Original-English-finished" : "Original-Hebrew-finished"
            final.lifetime = .keepAlways
            add(final)
            app.terminate()
        }
    }
}
