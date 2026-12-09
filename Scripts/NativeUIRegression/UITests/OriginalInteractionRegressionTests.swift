import XCTest

@MainActor final class OriginalInteractionRegressionTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testChartAcceptsHorizontalInspectionAndReleasesVerticalScrollLTR() {
        verifyChart(rtl: false)
    }

    func testChartAcceptsHorizontalInspectionAndReleasesVerticalScrollRTL() {
        verifyChart(rtl: true)
    }

    private func verifyChart(rtl: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-chart"] + (rtl ? ["-rtl", "-dark"] : [])
        app.launch()
        let plot = app.descendants(matching: .any).matching(identifier: "hanlin-data-chart-plot").firstMatch
        XCTAssertTrue(plot.waitForExistence(timeout: 15))
        XCTAssertTrue(plot.isHittable)
        let value = app.descendants(matching: .any).matching(identifier: "hanlin-chart-inspected-value").firstMatch
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)).tap()
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        let firstValue = value.label
        let initialFrame = plot.frame
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)).tap()
        expectation(for: NSPredicate(format: "label != %@", firstValue), evaluatedWith: value)
        waitForExpectations(timeout: 5)
        let secondValue = value.label
        XCTAssertNotEqual(firstValue, secondValue)
        XCTAssertEqual(plot.frame.minY, initialFrame.minY, accuracy: 2)
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: plot.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45)),
                   withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertNotEqual(value.label, secondValue, "The original chart must still inspect a horizontal drag")
        XCTAssertEqual(plot.frame.minY, initialFrame.minY, accuracy: 8)
        capture(app, rtl ? "chart-rtl-inspected" : "chart-ltr-inspected")
        let beforeScroll = plot.frame.minY
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: plot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)),
                   withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertGreaterThan(plot.frame.minY, beforeScroll + 80,
                             "A vertical drag starting inside the original chart must scroll its transcript")
        capture(app, rtl ? "chart-rtl-vertical-scroll" : "chart-ltr-vertical-scroll")
        let expand = app.buttons["hanlin-chart-expand"]
        if expand.isHittable {
            expand.tap()
            XCTAssertTrue(app.buttons["hanlin-chart-expanded-close"].waitForExistence(timeout: 5))
            capture(app, "expanded-chart")
            app.buttons["hanlin-chart-expanded-close"].tap()
        }
    }

    func testOriginalPhotoDotIdentifiersAndFullscreenInspection() {
        let app = XCUIApplication()
        app.launchArguments = ["-rtl", "-dark"]
        app.launch()
        let dot = app.buttons["hanlin-depth-select-planet-2"]
        XCTAssertTrue(dot.waitForExistence(timeout: 10))
        XCTAssertTrue(dot.isHittable)
        XCTAssertGreaterThanOrEqual(dot.frame.width, 44)
        XCTAssertGreaterThanOrEqual(dot.frame.height, 44)
        dot.tap()
        expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: dot)
        waitForExpectations(timeout: 5)
        let photo = app.buttons["hanlin-depth-photo-planet-2"]
        XCTAssertTrue(photo.isHittable)
        capture(app, "original-depth-photo-selected")
        photo.tap()
        let close = app.buttons["openui-native-gallery-preview-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let image = app.descendants(matching: .any).matching(identifier: "openui-native-gallery-preview-image").firstMatch
        XCTAssertTrue(image.exists)
        capture(app, "original-photo-fullscreen")
        image.doubleTap()
        capture(app, "original-photo-zoom")
        close.tap()
        XCTAssertTrue(dot.waitForExistence(timeout: 5))
    }

    func testOriginalInferenceControlWritesHostBindingRTL() {
        let app = XCUIApplication()
        app.launchArguments = ["-inference", "-rtl", "-dark"]
        app.launch()
        let control = app.descendants(matching: .any).matching(identifier: "regression-inference").firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        let value = app.staticTexts["regression-bound-value"]
        XCTAssertEqual(value.label, "0.80")
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: control.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)),
                   withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertGreaterThan(Double(value.label) ?? -1, 1.5)
        XCTAssertEqual(control.value as? String, value.label)
        capture(app, "original-inference-rtl-green-host-binding")
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)),
                   withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertLessThan(Double(value.label) ?? 3, 0.4)
        XCTAssertEqual(control.value as? String, value.label)
        capture(app, "original-inference-rtl-decrement")
    }

    func testOriginalQuickLookOpensDocumentAndRetainsFileAfterDismissal() {
        let app = XCUIApplication()
        app.launchArguments = ["-quicklook", "-rtl", "-dark"]
        app.launch()
        let open = app.buttons["regression-open-document"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        let status = app.staticTexts["regression-document-status"]
        expectation(for: NSPredicate(format: "label == %@", "File ready"), evaluatedWith: status)
        waitForExpectations(timeout: 5)
        for iteration in 0..<2 {
            open.tap()
            let close = app.buttons["hanlin-file-quicklook-close"]
            XCTAssertTrue(close.waitForExistence(timeout: 10))
            XCTAssertEqual(close.label, "Close document")
            let title = app.navigationBars.matching(
                NSPredicate(format: "identifier CONTAINS[cd] %@", "hanlin-native-quicklook")).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10), "The original Quick Look must load the supplied local file")
            XCTAssertGreaterThan(title.frame.width, app.frame.width * 0.9)
            XCTAssertLessThan(title.frame.minY, app.frame.height * 0.15)
            let documentText = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@",
                            "Hanlin native document content", "Hanlin native document content")).firstMatch
            XCTAssertTrue(documentText.waitForExistence(timeout: 10), "Quick Look must render real document contents")
            capture(app, "original-native-quicklook-open-\(iteration)")
            close.tap()
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            XCTAssertEqual(status.label, "File retained")
        }
        capture(app, "original-native-quicklook-dismissed-file-retained")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
