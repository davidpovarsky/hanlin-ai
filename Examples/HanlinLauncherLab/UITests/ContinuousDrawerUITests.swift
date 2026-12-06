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
        let drawer = element(app, "hanlin-organizer-drawer-material")
        let contents = element(app, "hanlin-organizer-drawer")
        let body = element(app, "hanlin-organizer-input-body")
        let plus = app.buttons["hanlin-composer-general-menu"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 8), "Actual rear material not exposed", file: file, line: line)
        XCTAssertTrue(contents.exists && body.exists, file: file, line: line)
        let rear = drawer.frame
        let front = body.frame
        XCTAssertGreaterThanOrEqual(rear.minX, front.minX + 2, "Rear left edge protrudes", file: file, line: line)
        XCTAssertLessThanOrEqual(rear.maxX, front.maxX - 2, "Rear right edge protrudes", file: file, line: line)
        XCTAssertLessThan(rear.minY, front.minY, file: file, line: line)
        XCTAssertGreaterThan(rear.maxY, front.minY + 8, "Drawer detached", file: file, line: line)
        XCTAssertLessThan(rear.maxY, front.maxY - 8, "Rear bottom protrudes", file: file, line: line)
        XCTAssertFalse(rear.intersects(plus.frame), "Drawer must not extend behind plus", file: file, line: line)
        XCTAssertLessThanOrEqual(contents.frame.maxY, front.minY + 2,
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
        capture("18-single-skill-aligned", app)
        let edit = button(app, prefix: "hanlin-capability-edit-")
        XCTAssertTrue(edit.exists && edit.isHittable)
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
        capture("18-automatic-aligned", app)

        drag(handle, by: -60)
        XCTAssertTrue(handle.exists)
        XCTAssertFalse(app.buttons["hanlin-active-drawer-return-handle"].exists)
        XCTAssertGreaterThan(height(handle), automatic + 10)
        assertBodyAligned(app)
        assertSameForeground(app, baseline)
        capture("18-small-drag", app)

        // A pull beyond the resize phase, but below the commit threshold,
        // must spring back without replacing the grip or moving the input.
        drag(handle, by: -105)
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["hanlin-active-drawer-return-handle"].exists)
        assertSameForeground(app, baseline)
        assertBodyAligned(app)
        capture("18-partial-pull-return", app)

        drag(handle, by: -280)
        let returnHandle = app.buttons["hanlin-active-drawer-return-handle"]
        XCTAssertTrue(returnHandle.waitForExistence(timeout: 12))
        XCTAssertFalse(handle.exists)
        XCTAssertTrue(element(app, "morphing-action-panel").exists)
        XCTAssertTrue(app.staticTexts["פריטים פעילים"].exists || app.staticTexts["Active items"].exists)
        XCTAssertTrue(button(app, prefix: "hanlin-capability-edit-").exists)
        XCTAssertTrue(button(app, prefix: "lab-preview-image-").exists)
        XCTAssertTrue(button(app, prefix: "lab-preview-file-").exists)
        capture("18-native-active-items", app)

        // An incomplete reverse drag settles back to the same active page.
        drag(returnHandle, by: 40)
        XCTAssertTrue(returnHandle.waitForExistence(timeout: 5))
        XCTAssertFalse(handle.exists)
        capture("18-partial-reverse-return", app)
        drag(returnHandle, by: 160)
        XCTAssertTrue(handle.waitForExistence(timeout: 12))
        XCTAssertFalse(returnHandle.exists)
        assertBodyAligned(app)
        assertSameForeground(app, baseline)
        XCTAssertTrue(button(app, prefix: "hanlin-capability-edit-").exists)
        capture("18-returned-drawer", app)
        let image = button(app, prefix: "lab-preview-image-")
        XCTAssertTrue(image.exists && image.isHittable)
        image.tap()
        XCTAssertTrue(app.navigationBars.buttons["סגור"].waitForExistence(timeout: 10) || app.navigationBars.buttons["Done"].exists)
        if app.navigationBars.buttons["סגור"].exists { app.navigationBars.buttons["סגור"].tap() }
        else { app.navigationBars.buttons["Done"].tap() }
        let file = button(app, prefix: "lab-preview-file-")
        XCTAssertTrue(file.waitForExistence(timeout: 8) && file.isHittable)
        file.tap()
        XCTAssertTrue(app.staticTexts["Report.pdf"].waitForExistence(timeout: 8) || app.navigationBars["Report.pdf"].exists)
        capture("18-file-preview", app)
    }
}
