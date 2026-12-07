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

    func testSendAnchorsNearTopAndPreservesPositionDuringResponse() {
        let app = XCUIApplication()
        app.launchArguments = ["-LabScrollStabilityFixture", "-LabSentLTR"]
        app.launch()
        let editor = app.textViews["hanlin-chat-input"]
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        editor.tap()
        let text = "A new message after reading the previous reply"
        editor.typeText(text)
        let scroll = app.scrollViews["lab-transcript-scroll"]
        let send = app.buttons["lab-send"]
        XCTAssertTrue(send.isHittable)
        let sourceY = editor.frame.midY
        send.tap()
        let bubble = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-user-bubble", text)).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 12))
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard bubble.exists, bubble.isHittable else { return false }
            let y = bubble.frame.minY - scroll.frame.minY
            return y >= -5 && y <= max(95, scroll.frame.height * 0.22)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 7), .completed,
                       "New message should arrive near the top, not remain at the composer")
        XCTAssertLessThan(bubble.frame.midY, sourceY - 50)
        let anchoredY = bubble.frame.minY
        capture("31-send-near-top", app)
        // Streaming the reply must not immediately pull the sent row back down.
        let status = app.staticTexts["motion-status"]
        if status.exists {
            let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"), object: status)
            _ = XCTWaiter.wait(for: [done], timeout: 12)
        } else { Thread.sleep(forTimeInterval: 3) }
        XCTAssertTrue(bubble.exists)
        XCTAssertEqual(bubble.frame.minY, anchoredY, accuracy: 28)
        capture("31-send-after-stream", app)
    }


    func testSendDurationSliderPersistsAndSlowRTLFlightSettles() {
        let app = XCUIApplication()
        app.launchArguments = ["-LabScrollStabilityFixture"]
        app.launch()
        let settings = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", "Animation settings", "motion-settings")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        let slider = app.sliders.matching(NSPredicate(format: "identifier == %@ OR label IN %@", "motion-send-duration",
            ["משך אנימציית השליחה", "Send animation duration"])).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        let reset = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@", "motion-send-duration-reset",
            ["800 ms · ברירת מחדל", "800 ms · Default"])).firstMatch
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reset.tap()
        XCTAssertEqual(slider.value as? String, "800 ms")
        // AX normalized-slider adjustment does not handle the custom
        // milliseconds value and mirrored SwiftUI slider reliably.
        // Exercise the real physical RTL thumb gesture instead.
        let thumb = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        let slowEnd = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        thumb.press(forDuration: 0.15, thenDragTo: slowEnd, withVelocity: .slow, thenHoldForDuration: 0.12)
        let selected = slider.value as? String ?? ""
        let milliseconds = Int(selected.filter { $0.isASCII && $0.isNumber }) ?? 0
        XCTAssertGreaterThanOrEqual(milliseconds, 2350, "Actual RTL drag must select the slow end: \(selected)")
        capture("32-slider-maximum", app)
        app.terminate()
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 12))
        settings.tap()
        XCTAssertTrue(slider.waitForExistence(timeout: 8))
        XCTAssertEqual(slider.value as? String, selected)
        settings.tap()
        let editor = app.textViews["hanlin-chat-input"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        // The native editor preserves bidirectional shaping for mixed prompts.
        editor.typeText("RTL send 32?")
        let sourceY = editor.frame.midY
        app.buttons["lab-send"].tap()
        let bubble = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-user-bubble", "RTL send 32?")).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 12))
        XCTAssertLessThan(bubble.frame.midY, sourceY - 50)
        let scroll = app.scrollViews["lab-transcript-scroll"]
        XCTAssertLessThanOrEqual(bubble.frame.minY-scroll.frame.minY, max(95,scroll.frame.height*0.22))
        capture("32-slow-rtl-flight-settled", app)
        settings.tap()
        XCTAssertTrue(reset.waitForExistence(timeout: 8))
        reset.tap()
        XCTAssertEqual(slider.value as? String, "800 ms")
    }


    // Exercise the actual native renderer at deterministic intermediate
    // samples. The simulator-only launch flag holds the real send flight
    // without substituting a mock view or starting the model.
    func testLiquidSendIntermediateFrames() {
        for sample in [24, 36, 64] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabScrollStabilityFixture", "-LabLiquidFrame=0." + String(sample)]
            app.launch()
            let editor = app.textViews["hanlin-chat-input"]
            XCTAssertTrue(editor.waitForExistence(timeout: 15))
            editor.tap()
            editor.typeText("Hello, Hanlin!")
            let send = app.buttons["lab-send"]
            send.tap()
            let ready = NSPredicate(format: "value == %@", "liquid-sample-" + String(sample))
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: send)], timeout: 10), .completed)
            capture("36-native-liquid-frame-" + String(sample), app)
            app.terminate()
        }
    }


    func testSendPolishFrozenNativeFrames() {
        // Prefill the real native editor; avoid unrelated keyboard typing
        // animation/AX stalls while capturing the actual mid-flight view.
        for (kind, sample) in [("short", 36), ("short", 96), ("short", 100), ("long", 96), ("english", 96)] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabSendPolishFixture=" + kind, "-LabLiquidFrame=" + String(Double(sample)/100)]
            app.launch()
            let grip = app.buttons["lab-drawer-handle"]
            XCTAssertTrue(grip.waitForExistence(timeout: 20))
            let send = app.buttons["lab-send"]
            XCTAssertTrue(send.waitForExistence(timeout: 10) && send.isEnabled)
            send.tap()
            let ready = NSPredicate(format: "value == %@", "liquid-sample-" + String(sample) + "-chips-2")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: send)], timeout: 12), .completed,
                "Both actual chip frames must be retained in the flight")
            capture("38-" + kind + "-sample-" + String(sample), app)
            app.terminate()
        }
    }

    func testSendPolishSettledShortWithTools() {
        let app = XCUIApplication()
        app.launchArguments = ["-LabSendPolishFixture=short"]
        app.launch()
        let grip = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(grip.waitForExistence(timeout: 20))
        app.buttons["lab-send"].tap()
        let bubble = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label == %@", "hanlin-user-bubble", "מדוע?")).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 15))
        let chipRow = element(app, "sent-plugin-snapshot")
        XCTAssertTrue(chipRow.waitForExistence(timeout: 8))
        XCTAssertLessThan(chipRow.frame.maxY, bubble.frame.minY + 1)
        XCTAssertFalse(grip.exists)
        capture("38-short-settled", app)
    }

}
