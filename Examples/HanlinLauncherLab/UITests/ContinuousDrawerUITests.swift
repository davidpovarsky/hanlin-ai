import XCTest

final class ContinuousDrawerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func button(_ app: XCUIApplication, prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func height(_ handle: XCUIElement) -> Double {
        Double((handle.value as? String ?? "").split(separator: " ").first ?? "") ?? -1
    }

    private func geometry(_ app: XCUIApplication) -> [CGRect] {
        [element(app, "hanlin-organizer-input-body").frame,
         app.buttons["hanlin-composer-general-menu"].frame, app.buttons["lab-send"].frame]
    }

    private func assertSameForeground(_ app: XCUIApplication, _ baseline: [CGRect],
                                      file: StaticString = #filePath, line: UInt = #line) {
        for (index, pair) in zip(geometry(app), baseline).enumerated() {
            for (actual, expected) in [(pair.0.minX, pair.1.minX), (pair.0.minY, pair.1.minY),
                                       (pair.0.width, pair.1.width), (pair.0.height, pair.1.height)] {
                XCTAssertEqual(actual, expected, accuracy: 1.5, "Foreground changed at index \(index)", file: file, line: line)
            }
        }
    }

    private func assertBodyAligned(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let grip = app.buttons["lab-drawer-handle"]
        let contents = element(app, "hanlin-organizer-drawer")
        let body = element(app, "hanlin-organizer-input-body")
        XCTAssertTrue(grip.exists && contents.exists && body.exists, file: file, line: line)
        func measuredFrames() -> [CGRect] {
            let parts = (grip.value as? String ?? "").split(separator: "|").dropFirst()
            return parts.compactMap { part in
                let v = part.split(separator: ",").compactMap { Double($0) }
                guard v.count == 4 else { return nil }
                return CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
            }
        }
        let ready = NSPredicate { _, _ in
            let frames = measuredFrames()
            return frames.count == 3 && frames.allSatisfy { !$0.isEmpty }
                && frames[0].minY < frames[1].minY
        }
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed,
                       "Actual material and foreground frame samples missing", file: file, line: line)
        let frames = measuredFrames()
        guard frames.count == 3 else { XCTFail("Missing frame samples", file: file, line: line); return }
        let rear = frames[0], front = frames[1], plus = frames[2]
        XCTAssertGreaterThanOrEqual(rear.minX, front.minX + 2, "Rear left edge protrudes", file: file, line: line)
        XCTAssertLessThanOrEqual(rear.maxX, front.maxX - 2, "Rear right edge protrudes", file: file, line: line)
        XCTAssertLessThan(rear.minY, front.minY, file: file, line: line)
        XCTAssertGreaterThan(rear.maxY, front.minY + 8, "Drawer detached", file: file, line: line)
        XCTAssertLessThan(rear.maxY, front.maxY - 8, "Rear bottom protrudes", file: file, line: line)
        XCTAssertFalse(rear.intersects(plus), "Drawer must not extend behind plus", file: file, line: line)
        XCTAssertLessThanOrEqual(contents.frame.maxY, body.frame.minY + 2,
            "Attachment content itself must stay above the editor", file: file, line: line)
    }

    private func drag(_ handle: XCUIElement, by distance: CGFloat) {
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.12, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }

    @MainActor
    func testOneSkillAndBodyAlignment() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-LabDrawerGeometryQA"]
        app.launch()
        let launcher = app.buttons["hanlin-composer-general-menu"]
        XCTAssertTrue(launcher.waitForExistence(timeout: 25))
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        XCTAssertTrue(element(app, "hanlin-organizer-input-body").exists)
        let baseline = geometry(app)
        launcher.tap()
        let hub = app.buttons["inline-plugins-home"]
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        hub.tap()
        XCTAssertTrue(app.textFields["inline-plugin-search"].waitForExistence(timeout: 12))
        app.buttons["inline-recent-sentinel"].tap()
        let skill = app.buttons["inline-select-sentinel-cleanup"]
        for _ in 0..<4 where !skill.isHittable { app.scrollViews["hanlin-composer-page-scroll"].swipeUp() }
        XCTAssertTrue(skill.exists && skill.isHittable)
        skill.tap()
        app.buttons["composer-toolbar-close"].tap()
        let handle = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
        assertBodyAligned(app)
        assertSameForeground(app, baseline)
        capture("23-single-skill-aligned", app)
        let edit = button(app, prefix: "hanlin-capability-edit-")
        XCTAssertTrue(edit.waitForExistence(timeout: 8))
        XCTAssertTrue(edit.isHittable)
        edit.tap()
        XCTAssertTrue(app.buttons["hanlin-capability-configuration-done"].waitForExistence(timeout: 10))
        app.buttons["hanlin-capability-configuration-done"].tap()
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
        let remove = button(app, prefix: "hanlin-capability-remove-")
        XCTAssertTrue(remove.exists && remove.isHittable)
        remove.tap()
        XCTAssertFalse(handle.exists)
        assertSameForeground(app, baseline)
    }

    @MainActor
    func testSmallDragFullMorphAndReturn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-LabDrawerFixture", "-LabDrawerGeometryQA"]
        app.launch()
        let handle = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 25))
        let baseline = geometry(app)
        let automatic = height(handle)
        XCTAssertGreaterThan(automatic, 32)
        XCTAssertLessThanOrEqual(automatic, 160)
        assertBodyAligned(app)
        capture("23-automatic-aligned", app)

        drag(handle, by: -60)
        XCTAssertTrue(handle.exists)
        XCTAssertFalse(element(app, "hanlin-active-drawer-return-region").exists)
        XCTAssertGreaterThan(height(handle), automatic + 10)
        assertBodyAligned(app)
        assertSameForeground(app, baseline)
        capture("23-small-drag", app)

        // A pull beyond the resize phase, but below the commit threshold,
        // must spring back without replacing the grip or moving the input.
        drag(handle, by: -105)
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "hanlin-active-drawer-return-region").exists)
        assertSameForeground(app, baseline)
        assertBodyAligned(app)
        capture("23-partial-pull-return", app)

        drag(handle, by: -280)
        let returnHandle = element(app, "hanlin-active-drawer-return-region")
        XCTAssertTrue(returnHandle.waitForExistence(timeout: 12))
        XCTAssertFalse(handle.exists)
        XCTAssertTrue(element(app, "morphing-action-panel").exists)
        XCTAssertTrue(element(app, "hanlin-active-drawer-return-region").label.contains("קבצים שצורפו") || element(app, "hanlin-active-drawer-return-region").label.contains("Attached files"))
        XCTAssertTrue(button(app, prefix: "hanlin-capability-edit-").exists)
        XCTAssertTrue(button(app, prefix: "lab-preview-image-").exists)
        XCTAssertTrue(button(app, prefix: "lab-preview-file-").exists)
        let pdf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "Report.pdf")).firstMatch
        let js = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "Script.js")).firstMatch
        for tile in [pdf, js] {
            XCTAssertTrue(tile.waitForExistence(timeout: 10))
            let ready = NSPredicate(format: "value IN %@", ["quick-look-thumbnail", "system-icon"])
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: tile)], timeout: 12), .completed, "Apple thumbnail or document icon was not generated")
            XCTAssertEqual(tile.frame.width, 80, accuracy: 2)
            XCTAssertEqual(tile.frame.height, 80, accuracy: 2)
        }
        XCTAssertEqual(pdf.frame.minY, js.frame.minY, accuracy: 2)
        capture("23-native-active-items", app)

        // An incomplete reverse drag settles back to the same active page.
        drag(returnHandle, by: 40)
        XCTAssertTrue(returnHandle.waitForExistence(timeout: 5))
        XCTAssertFalse(handle.exists)
        capture("23-partial-reverse-return", app)
        drag(returnHandle, by: 160)
        XCTAssertTrue(handle.waitForExistence(timeout: 12))
        XCTAssertFalse(returnHandle.exists)
        assertBodyAligned(app)
        assertSameForeground(app, baseline)
        XCTAssertTrue(button(app, prefix: "hanlin-capability-edit-").exists)
        capture("23-returned-drawer", app)
        let image = button(app, prefix: "lab-preview-image-")
        XCTAssertTrue(image.waitForExistence(timeout: 8))
        XCTAssertTrue(image.isHittable)
        image.tap()
        XCTAssertTrue(app.navigationBars.buttons["סגור"].waitForExistence(timeout: 10) || app.navigationBars.buttons["Done"].exists)
        if app.navigationBars.buttons["סגור"].exists { app.navigationBars.buttons["סגור"].tap() }
        else { app.navigationBars.buttons["Done"].tap() }
        let file = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "Report.pdf")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 8) && file.isHittable)
        file.tap()
        XCTAssertTrue(app.staticTexts["Report.pdf"].waitForExistence(timeout: 8) || app.navigationBars["Report.pdf"].exists)
        let done = app.buttons["lab-quicklook-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(app.navigationBars.firstMatch.frame.width, app.windows.firstMatch.frame.width * 0.9)
        XCTAssertLessThan(app.navigationBars.firstMatch.frame.minY, app.windows.firstMatch.frame.minY + 100)
        capture("23-fullscreen-file-preview", app)
        done.tap()
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
    }

    @MainActor
    func testFileOnlyMorphWithKeyboard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-LabDrawerFileOnlyFixture", "-LabDrawerGeometryQA"]
        app.launch()
        let handle = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 25))
        let pdf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "Report.pdf")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "Software keyboard did not open")
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
        capture("23-file-only-keyboard-start", app)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -240)),
                    withVelocity: .slow, thenHoldForDuration: 0.1)
        let back = element(app, "hanlin-active-drawer-return-region")
        XCTAssertTrue(back.waitForExistence(timeout: 12))
        XCTAssertTrue(element(app, "hanlin-active-drawer-return-region").label.contains("קבצים שצורפו") || element(app, "hanlin-active-drawer-return-region").label.contains("Attached files"))
        capture("23-file-only-keyboard-open", app)
        drag(back, by: 160)
        XCTAssertTrue(handle.waitForExistence(timeout: 12))
        capture("23-file-only-keyboard-return", app)
    }


    @MainActor
    func testNativeHeaderBackAndIPAIcon() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-LabDrawerIPAFixture", "-LabDrawerGeometryQA"]
        app.launch()
        let grip = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(grip.waitForExistence(timeout: 25))
        drag(grip, by: -260)
        let title = element(app, "hanlin-active-drawer-return-region")
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertFalse(grip.exists)
        XCTAssertFalse(app.buttons["hanlin-active-drawer-return-handle"].exists)
        let ipa = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "AppIconTest.ipa")).firstMatch
        XCTAssertTrue(ipa.waitForExistence(timeout: 12))
        let ready = NSPredicate(format: "value == %@", "ipa-app-icon")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: ipa)], timeout: 15), .completed)
        XCTAssertEqual(ipa.frame.width, 80, accuracy: 2)
        let iconless = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "IconlessBuild.ipa")).firstMatch
        XCTAssertTrue(iconless.waitForExistence(timeout: 12))
        let fallback = NSPredicate(format: "value == %@", "ipa-handler-fallback")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: fallback, object: iconless)], timeout: 15), .completed)
        XCTAssertEqual(iconless.frame.width, 80, accuracy: 2)
        capture("23-ipa-actual-and-handler-icons", app)
        let back = app.buttons["lab-composer-back"]
        XCTAssertTrue(back.exists && back.isHittable)
        back.tap()
        let hub = app.buttons["inline-plugins-home"]
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        XCTAssertTrue(hub.isHittable)
        XCTAssertFalse(title.exists)
        capture("23-back-to-native-home", app)
        app.buttons["composer-toolbar-close"].tap()
        XCTAssertTrue(grip.waitForExistence(timeout: 12))
        drag(grip, by: -260)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertTrue(ipa.waitForExistence(timeout: 10))
        XCTAssertEqual(ipa.value as? String, "ipa-app-icon")
        let pdf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "lab-preview-file-", "Report.pdf")).firstMatch
        XCTAssertTrue(pdf.exists && pdf.isHittable)
        pdf.tap()
        let done = app.buttons["lab-quicklook-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 12))
        XCTAssertTrue(["סגור", "Close"].contains(done.label))
        XCTAssertGreaterThan(app.navigationBars.firstMatch.frame.width, app.windows.firstMatch.frame.width * 0.9)
        capture("23-preview-from-native-panel", app)
        done.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
    }

}
