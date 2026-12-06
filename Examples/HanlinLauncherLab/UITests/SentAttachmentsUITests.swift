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

    private func launch(_ fixture: String, english: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = english ? [fixture, "-LabSentLTR"] : [fixture]
        app.launch()
        XCTAssertTrue(app.buttons["lab-drawer-handle"].waitForExistence(timeout: 25))
        return app
    }

    private func assertRightEdge(_ target: XCUIElement, in scroll: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let expected = scroll.frame.midX + min(820, scroll.frame.width) / 2 - 16
        XCTAssertEqual(target.frame.maxX, expected, accuracy: 24,
                       "Sent attachment must be anchored to physical right", file: file, line: line)
    }

    private func assertGallery(_ app: XCUIApplication, count: Int, file: StaticString = #filePath, line: UInt = #line) {
        // The single-child SwiftUI accessibility group can fold into
        // the outer message. Measure the actual individual controls.
        let photos = (0..<count).map { app.buttons["hanlin-sent-image-\($0)"] }
        XCTAssertTrue(photos[0].waitForExistence(timeout: 15), file: file, line: line)
        for photo in photos { XCTAssertTrue(photo.exists, file: file, line: line) }
        guard photos.allSatisfy({ $0.exists }) else { return }
        let gallery = photos.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        let side = photos[0].frame.width
        XCTAssertGreaterThan(side, 55, file: file, line: line)
        XCTAssertLessThanOrEqual(side, 137, file: file, line: line)
        for photo in photos {
            XCTAssertEqual(photo.frame.width, side, accuracy: 1.5, file: file, line: line)
            XCTAssertEqual(photo.frame.height, side, accuracy: 1.5, file: file, line: line)
        }
        for start in stride(from: 0, to: count, by: 3) {
            let row = photos[start..<min(count, start + 3)].map(\.frame)
            for frame in row {
                XCTAssertEqual(frame.minY, row[0].minY, accuracy: 1.5, file: file, line: line)
            }
            XCTAssertEqual(row.map(\.maxX).max()!, gallery.maxX, accuracy: 2,
                           "Incomplete rows must also hug the right edge", file: file, line: line)
            if start > 0 {
                XCTAssertEqual(row[0].minY - photos[start - 3].frame.minY, side + 5, accuracy: 2, file: file, line: line)
            }
        }
        let expectedHeight = CGFloat((count + 2) / 3) * side + CGFloat((count + 2) / 3 - 1) * 5
        XCTAssertEqual(gallery.height, expectedHeight, accuracy: 3, file: file, line: line)
        let scroll = app.scrollViews["lab-transcript-scroll"]
        let right = scroll.frame.midX + min(820, scroll.frame.width) / 2 - 16
        XCTAssertEqual(gallery.maxX, right, accuracy: 24, file: file, line: line)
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
        XCTAssertLessThanOrEqual(photo.frame.height, 274)
        assertRightEdge(photo, in: app.scrollViews["lab-transcript-scroll"])
        XCTAssertGreaterThan(photo.frame.height, 140)
        capture("30-single-portrait-sent", app)
        let scroll = app.scrollViews["lab-transcript-scroll"]
        waitUntilHittable(photo, in: scroll)
        XCTAssertTrue(photo.isHittable)
        photo.tap()
        let done = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["Done","סגור"])).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.navigationBars.firstMatch.frame.width, app.windows.firstMatch.frame.width * 0.9)
        capture("30-sent-photo-fullscreen", app)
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
        // JPG imported through Files joins the two photos in the same
        // three-column gallery, rather than becoming a document row.
        assertGallery(app, count: 3)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-sent-file", "ImportedPhoto.jpg")).firstMatch.exists)
        XCTAssertTrue(pdf.exists && js.exists)
        assertRightEdge(pdf, in: scroll)
        assertRightEdge(js, in: scroll)
        XCTAssertLessThanOrEqual(pdf.frame.height, 52)
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        let bubble = element(app, "hanlin-user-bubble")
        XCTAssertTrue(bubble.exists)
        XCTAssertGreaterThan(bubble.frame.width, 180)
        capture("30-mixed-media-sent", app)
        waitUntilHittable(pdf, in: scroll)
        XCTAssertTrue(pdf.isHittable)
        pdf.tap()
        let close = app.buttons["lab-quicklook-done"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        // The retained PDF is a real readable copy, not just its filename.
        XCTAssertTrue(app.navigationBars["Report.pdf"].exists || app.navigationBars["Report"].exists || app.staticTexts["Report"].exists || app.staticTexts["Report.pdf"].exists)
        capture("30-sent-pdf-quicklook", app)
        close.tap()
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
    }

    func testNinePhotosUseThreeCompactRowsRTL() {
        let app = launch("-LabSentNinePhotosFixture")
        app.buttons["lab-send"].tap()
        assertGallery(app, count: 9)
        capture("30-nine-photos-rtl", app)
    }

    func testFivePhotosAlignIncompleteRowLTR() {
        let app = launch("-LabSentFivePhotosFixture", english: true)
        app.buttons["lab-send"].tap()
        assertGallery(app, count: 5)
        capture("30-five-photos-ltr", app)
    }

}
