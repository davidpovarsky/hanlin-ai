import XCTest

@MainActor
final class ReferenceConsumerUITests: XCTestCase {
    func testNativeApprovalAndSources() {
        let app = XCUIApplication()
        app.launch()
        let picker = app.buttons["motion-fixture-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 15))
        picker.tap()
        app.buttons["Activity · Tool approval"].tap()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@", ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 8))
        run.tap()
        let allow = app.buttons["hanlin-tool-consent-allow-once"]
        XCTAssertTrue(allow.waitForExistence(timeout: 15), app.debugDescription)
        allow.tap()
        let sources = app.buttons["hanlin-all-sources"].firstMatch
        picker.tap()
        app.buttons["Activity · Web search & sources"].tap()
        run.tap()
        XCTAssertTrue(sources.waitForExistence(timeout: 20), app.debugDescription)
        sources.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-source-lab-source-a"].firstMatch.waitForExistence(timeout: 8))
    }
}
