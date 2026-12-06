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
}
