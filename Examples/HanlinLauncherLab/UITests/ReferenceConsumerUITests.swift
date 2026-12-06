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
        let orb = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-activity-orb-"))
        XCTAssertTrue(orb.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let breathing = orb.matching(identifier: "hanlin-activity-orb-3").firstMatch
        XCTAssertTrue(breathing.exists, app.debugDescription)
        XCTAssertEqual(orb.count, 1)
        let searching = orb.matching(identifier: "hanlin-activity-orb-0").firstMatch
        XCTAssertTrue(searching.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
        XCTAssertEqual(orb.count, 1)
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = "Canonical Orb during search"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        let gathering = orb.matching(identifier: "hanlin-activity-orb-5").firstMatch
        XCTAssertTrue(gathering.waitForExistence(timeout: 14), app.debugDescription)
        XCTAssertEqual(orb.count, 1)
        let stop = app.buttons["motion-stop"]
        XCTAssertTrue(stop.exists)
        stop.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: orb.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 6), .completed)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
    }
}
