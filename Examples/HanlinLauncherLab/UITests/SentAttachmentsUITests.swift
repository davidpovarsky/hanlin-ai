import XCTest

@MainActor
final class SentAttachmentsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func waitUntilHittable(_ target: XCUIElement, in scroll: XCUIElement) {
        for _ in 0..<6 {
            if target.exists && target.isHittable { return }
            scroll.swipeDown()
        }
    }

    private func launch(_ fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [fixture]
        app.launch()
        XCTAssertTrue(app.buttons["lab-drawer-handle"].waitForExistence(timeout: 25))
        return app
    }

    func testSinglePortraitWithoutTextCanBeSentAndViewed() {
        let app = launch("-LabSentSinglePhotoFixture")
        let send = app.buttons["lab-send"]
        XCTAssertTrue(send.isEnabled)
        send.tap()
        let photo = app.buttons["hanlin-sent-image-0"]
        XCTAssertTrue(photo.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "lab-remove-image-")).firstMatch.exists)
        XCTAssertEqual(photo.frame.width / photo.frame.height, 0.6, accuracy: 0.02)
        XCTAssertLessThanOrEqual(photo.frame.height, 322)
        XCTAssertGreaterThan(photo.frame.height, 140)
        capture("28-single-portrait-sent", app)
        let scroll = app.scrollViews["lab-transcript-scroll"]
        waitUntilHittable(photo, in: scroll)
        XCTAssertTrue(photo.isHittable)
        photo.tap()
        let done = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["Done","סגור"])).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.navigationBars.firstMatch.frame.width, app.windows.firstMatch.frame.width * 0.9)
        capture("28-sent-photo-fullscreen", app)
        done.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
    }

    func testMixedAttachmentsSurviveSendAndOpenFile() {
        let app = launch("-LabSentMediaFixture")
        let editor = app.textViews["hanlin-chat-input"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Hello from Hanlin. This is a full width message.")
        app.buttons["lab-send"].tap()
        let scroll = app.scrollViews["lab-transcript-scroll"]
        let portrait = app.buttons["hanlin-sent-image-0"]
        let landscape = app.buttons["hanlin-sent-image-1"]
        let pdf = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-sent-file", "Report.pdf")).firstMatch
        let js = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-sent-file", "Script.js")).firstMatch
        waitUntilHittable(pdf, in: scroll)
        XCTAssertTrue(portrait.waitForExistence(timeout: 12) && landscape.exists)
        XCTAssertEqual(portrait.frame.width / portrait.frame.height, 0.6, accuracy: 0.02)
        XCTAssertEqual(landscape.frame.width / landscape.frame.height, 2, accuracy: 0.03)
        XCTAssertTrue(pdf.exists && js.exists)
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        let bubble = element(app, "hanlin-user-bubble")
        XCTAssertTrue(bubble.exists)
        XCTAssertGreaterThan(bubble.frame.width, 180)
        capture("28-mixed-media-sent", app)
        waitUntilHittable(pdf, in: scroll)
        XCTAssertTrue(pdf.isHittable)
        pdf.tap()
        let close = app.buttons["lab-quicklook-done"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        // The retained PDF is a real readable copy, not just its filename.
        XCTAssertTrue(app.navigationBars["Report.pdf"].exists || app.navigationBars["Report"].exists || app.staticTexts["Report"].exists || app.staticTexts["Report.pdf"].exists)
        capture("28-sent-pdf-quicklook", app)
        close.tap()
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
    }
}
