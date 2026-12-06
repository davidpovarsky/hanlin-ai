import XCTest

@MainActor
final class ReferenceConsumerUITests: XCTestCase {
    func testNativeApprovalAndSources() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        // SwiftUI's inline-controls accessibility group propagates its ID to
        // the native menu, Run button and settings. Identify the actual menu
        // by its current fixture label, not the non-unique group ID.
        func picker(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label == %@", ["motion-fixture-picker", "motion-inline-controls"], label)).firstMatch
        }
        let initial = picker("עברית · תשובה קצרה")
        XCTAssertTrue(initial.waitForExistence(timeout: 15), app.debugDescription)
        initial.tap()
        app.buttons["Activity · Tool approval"].tap()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@", ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 8))
        run.tap()
        let allow = app.buttons["hanlin-tool-consent-allow-once"]
        XCTAssertTrue(allow.waitForExistence(timeout: 15), app.debugDescription)
        allow.tap()
        let sources = app.buttons["hanlin-all-sources"].firstMatch
        let approvalPicker = picker("Activity · Tool approval")
        XCTAssertTrue(approvalPicker.waitForExistence(timeout: 8), app.debugDescription)
        approvalPicker.tap()
        app.buttons["Activity · Web search & sources"].tap()
        run.tap()
        XCTAssertTrue(sources.waitForExistence(timeout: 20), app.debugDescription)
        sources.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-source-lab-source-a"].firstMatch.waitForExistence(timeout: 8))
    }

    func testOrbUsesCanonicalActivityRootAndRetires() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabOrbActivityFixture"]
        app.launch()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@",
            ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 15))
        run.tap()
        let initial = app.descendants(matching: .any)["hanlin-model-request-status"].firstMatch
        XCTAssertTrue(initial.waitForExistence(timeout: 6), app.debugDescription)
        // Native DisclosureGroup owns the accessibility identifier of its
        // descendants. The real AX tree exposes the Canvas as a 72pt square
        // and the elapsed clock as a StaticText in the canonical root.
        let clockPredicate = NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}")
        let clocks = app.staticTexts.matching(clockPredicate)
        XCTAssertTrue(clocks.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(clocks.count, 1)
        func assertSingleOrb(in root: XCUIElement) {
            XCTAssertTrue(root.exists, app.debugDescription)
            let canvas = root.descendants(matching: .other).allElementsBoundByIndex.filter {
                abs($0.frame.width - 72) < 1 && abs($0.frame.height - 72) < 1
            }
            XCTAssertEqual(canvas.count, 1, app.debugDescription)
            XCTAssertEqual(root.staticTexts.matching(clockPredicate).count, 1)
            XCTAssertEqual(clocks.count, 1)
        }
        // Root stays the original canonical DisclosureGroup once tools arrive.
        let root = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(root.staticTexts["Searching the web"].waitForExistence(timeout: 5), app.debugDescription)
        assertSingleOrb(in: root)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = "Canonical Orb during search"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        let reading = root.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Reading")).firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 16), app.debugDescription)
        assertSingleOrb(in: root)
        let next = XCTAttachment(screenshot: app.screenshot())
        next.name = "Canonical Orb during source reading"
        next.lifetime = .keepAlways
        add(next)
        let stop = app.buttons["motion-stop"]
        XCTAssertTrue(stop.exists)
        stop.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: clocks.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 6), .completed)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
    }

    private func runPresentationFixture(_ argument: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [argument]
        app.launch()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@",
            ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 15), app.debugDescription)
        run.tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"),
            object: app.staticTexts["motion-status"])
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 25), .completed, app.debugDescription)
        return app
    }

    func testToolFreePublicReasoningHistory() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabReasoningOnlyFixture")
        let header = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(header.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Worked for")).firstMatch.exists,
            app.debugDescription)
        XCTAssertTrue(header.isEnabled)
        header.tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "The local demonstration compares the requested options")).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-agent-activity-lab-")).count, 0)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Tool-free public reasoning history"
        image.lifetime = .keepAlways; add(image)
        header.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: text)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 6), .completed)
    }

    func testDurationOnlyHistoryDoesNotInventDetails() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabTimingOnlyFixture")
        let header = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(header.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Worked for")).firstMatch.exists,
            app.debugDescription)
        XCTAssertFalse(header.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-reasoning-expanded-text"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}")).firstMatch.exists)
    }

    func testLongToolDetailsExpandInOuterTranscript() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabLongToolDetailsFixture")
        let root = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 6), app.debugDescription)
        root.tap()
        let tool = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
            "hanlin-agent-activity-lab-", "-terminal")).firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 6), app.debugDescription)
        let button = tool.buttons.firstMatch
        XCTAssertTrue(button.exists, app.debugDescription)
        button.tap()
        let output = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "End of local sample output.")).firstMatch
        XCTAssertTrue(output.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertGreaterThan(output.frame.height, 480, "Full text must use its natural height, not the former 280pt viewport")
        // Measuring only the text's AX frame is insufficient. The old nested
        // hosting scope clipped a tall text frame inside a short ancestor.
        // Wait for the outer disclosure to report and lay out its full height.
        let activity = app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch
        XCTAssertTrue(activity.exists)
        let deadline = Date().addingTimeInterval(6)
        while activity.frame.maxY < output.frame.maxY - 2 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        XCTAssertGreaterThanOrEqual(activity.frame.maxY + 2, output.frame.maxY,
            "The outer activity layout must contain the complete expanded tool result")
        // The text is a direct child in the disclosure tree, not a nested scroll.
        XCTAssertEqual(tool.scrollViews.count, 0, app.debugDescription)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Long tool result natural height"
        image.lifetime = .keepAlways; add(image)
        // Growing the content may scroll the chat toward its bottom. Return
        // to the tool header through the outer transcript before collapsing.
        let transcript = app.scrollViews.allElementsBoundByIndex.max {
            $0.frame.height < $1.frame.height
        }
        for _ in 0..<5 where !button.isHittable {
            transcript?.swipeDown()
        }
        XCTAssertTrue(button.isHittable, app.debugDescription)
        button.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: output)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 8), .completed)
    }


    func testCompletedPhotoAndCodeRowRemainsStableOnScrollReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabScrollStabilityFixture"]
        app.launch()
        let named = app.scrollViews["lab-transcript-scroll"].firstMatch
        let transcript = named.waitForExistence(timeout: 10) ? named :
            app.scrollViews.allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }!
        let carousel = app.descendants(matching: .any)["motion-photo-carousel"].firstMatch
        // The fixture is inserted after launch; the initial scroll anchor may
        // resolve at either end. Establish the top before searching forward.
        func visible(_ element: XCUIElement) -> Bool {
            guard element.exists else { return false }
            let intersection = element.frame.intersection(transcript.frame)
            return !intersection.isNull && intersection.height > 100
        }
        func move(towardBottom: Bool) {
            let start = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardBottom ? 0.72 : 0.28))
            let end = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardBottom ? 0.28 : 0.72))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        for _ in 0..<9 { transcript.swipeDown(velocity: .fast) }
        func seekCarousel(towardBottom: Bool) {
            for _ in 0..<22 {
                if visible(carousel) { return }
                move(towardBottom: towardBottom)
            }
            XCTAssertTrue(visible(carousel), app.debugDescription)
        }
        seekCarousel(towardBottom: true)
        let height = carousel.frame.height
        XCTAssertGreaterThan(height, 200)
        let initial = XCTAttachment(screenshot: app.screenshot())
        initial.name = "Completed rich row on first scroll"; initial.lifetime = .keepAlways; add(initial)
        for _ in 0..<9 { transcript.swipeUp(velocity: .fast) }
        XCTAssertFalse(visible(carousel), "Rich row must leave the viewport")
        seekCarousel(towardBottom: false)
        XCTAssertEqual(carousel.frame.height, height, accuracy: 1)
        let returned = XCTAttachment(screenshot: app.screenshot())
        returned.name = "Completed rich row on return"; returned.lifetime = .keepAlways; add(returned)
    }
}
