import XCTest

@MainActor
final class SeparateDrawerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func button(_ app: XCUIApplication, prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func readHeight(_ handle: XCUIElement) -> Double {
        let string = handle.value as? String ?? ""
        return Double(string.split(separator: " ").first ?? "") ?? -1
    }

    private func foreground(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "hanlin-organizer-foreground-row").firstMatch
    }

    private func geometry(_ app: XCUIApplication) -> [CGRect] {
        [foreground(app).frame, app.buttons["hanlin-composer-general-menu"].frame,
         app.buttons["lab-send"].frame]
    }

    private func assertSameForeground(_ app: XCUIApplication, _ baseline: [CGRect],
                                      file: StaticString = #filePath, line: UInt = #line) {
        for (index, pair) in zip(geometry(app), baseline).enumerated() {
            for (actual, expected) in [(pair.0.minX, pair.1.minX), (pair.0.minY, pair.1.minY),
                                       (pair.0.width, pair.1.width), (pair.0.height, pair.1.height)] {
                XCTAssertEqual(actual, expected, accuracy: 1.5,
                               "Foreground frame changed at index \(index)", file: file, line: line)
            }
        }
    }

    private func assertConnected(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let drawer = app.descendants(matching: .any).matching(identifier: "hanlin-organizer-drawer").firstMatch
        XCTAssertTrue(drawer.waitForExistence(timeout: 8), "SDK rear layer missing", file: file, line: line)
        // The accessible drawer is the content viewport. Only the glass
        // behind it extends under the foreground editor.
        let handle = app.buttons["lab-drawer-handle"]
        let front = foreground(app).frame
        let content = drawer.frame
        XCTAssertLessThanOrEqual(content.maxY, front.minY + 2, file: file, line: line)
        guard let rear = handle.measuredDrawerMaterial else {
            XCTFail("Missing measured drawer material", file: file, line: line)
            return
        }
        XCTAssertEqual(rear.minY, content.minY, accuracy: 1.5, file: file, line: line)
        XCTAssertLessThan(rear.minY, front.minY, "Drawer must rise from behind composer", file: file, line: line)
        XCTAssertGreaterThan(rear.maxY, front.minY + 8, "No attached rear overlap", file: file, line: line)
        XCTAssertLessThan(rear.maxY, front.maxY - 8, "Rear surface must stop before foreground silhouette", file: file, line: line)
        XCTAssertGreaterThanOrEqual(rear.minX + 2, front.minX, file: file, line: line)
        XCTAssertLessThanOrEqual(rear.maxX - 2, front.maxX, file: file, line: line)
        XCTAssertTrue(rear.intersects(front), file: file, line: line)
    }

    func testCleanComposerAndExactSkillEdit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-LabDrawerGeometryQA"]
        app.launch()
        let launcher = app.buttons["hanlin-composer-general-menu"]
        XCTAssertTrue(launcher.waitForExistence(timeout: 25))
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        XCTAssertFalse(app.buttons["plugin-composer-picker"].exists)
        XCTAssertFalse(app.buttons["lab-model-settings"].exists)
        XCTAssertTrue(foreground(app).waitForExistence(timeout: 8))
        let baseline = geometry(app)
        let rowBounds = baseline[0].insetBy(dx: -1.5, dy: -1.5)
        for control in baseline.dropFirst() {
            XCTAssertFalse(control.isEmpty)
            XCTAssertTrue(rowBounds.contains(control), "The accessible row must contain both launcher and send controls")
        }
        capture("12-empty-foreground", app)
        launcher.tap()
        let hub = app.buttons["inline-plugins-home"]
        XCTAssertTrue(hub.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["lab-tile-tools"].exists)
        XCTAssertTrue(app.buttons["lab-tile-search"].exists)
        capture("12-unified-action-hub", app)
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
        XCTAssertGreaterThan(readHeight(handle), 32)
        XCTAssertLessThanOrEqual(readHeight(handle), 160)
        let edit = button(app, prefix: "hanlin-capability-edit-")
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        assertConnected(app)
        assertSameForeground(app, baseline)
        capture("12-single-skill-drawer", app)
        handle.tap()
        XCTAssertLessThanOrEqual(readHeight(handle), 33)
        assertConnected(app)
        assertSameForeground(app, baseline)
        capture("12-collapsed-connected-drawer", app)
        handle.tap()
        XCTAssertGreaterThan(readHeight(handle), 32)
        assertConnected(app)
        XCTAssertTrue(edit.waitForExistence(timeout: 8) && edit.isHittable)
        edit.tap()
        XCTAssertTrue(app.buttons["hanlin-capability-configuration-done"].waitForExistence(timeout: 10))
        capture("12-exact-skill-settings", app)
        app.buttons["hanlin-capability-configuration-done"].tap()
        let remove = button(app, prefix: "hanlin-capability-remove-")
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        XCTAssertFalse(handle.exists)
        assertSameForeground(app, baseline)
        capture("12-foreground-after-removal", app)
        let more = app.buttons["hanlin-chat-more-menu"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let library = app.buttons["lab-top-plugin-center"]
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        XCTAssertTrue(app.textFields["plugin-library-search"].waitForExistence(timeout: 10))
        capture("12-library-retained", app)
    }

    func testMeasuredDrawerDragAndMediaPreview() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(foreground(app).waitForExistence(timeout: 25))
        let baseline = geometry(app)
        app.terminate()
        app.launchArguments = ["-LabDrawerFixture", "-LabDrawerGeometryQA"]
        app.launch()
        let handle = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 25))
        let automatic = readHeight(handle)
        XCTAssertGreaterThan(automatic, 32)
        XCTAssertLessThanOrEqual(automatic, 160)
        assertConnected(app)
        assertSameForeground(app, baseline)
        capture("12-automatic-cap", app)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: -210))
        start.press(forDuration: 0.1, thenDragTo: end)
        let expanded = readHeight(handle)
        XCTAssertGreaterThan(expanded, automatic + 30)
        assertConnected(app)
        assertSameForeground(app, baseline)
        capture("12-manual-expanded-drawer", app)
        let image = button(app, prefix: "lab-preview-image-")
        XCTAssertTrue(image.waitForExistence(timeout: 8) && image.isHittable)
        image.tap()
        XCTAssertTrue(app.navigationBars.buttons["סגור"].waitForExistence(timeout: 10) || app.navigationBars.buttons["Done"].exists)
        capture("12-image-preview", app)
        if app.navigationBars.buttons["סגור"].exists { app.navigationBars.buttons["סגור"].tap() }
        else { app.navigationBars.buttons["Done"].tap() }
        let file = button(app, prefix: "lab-preview-file-")
        XCTAssertTrue(file.waitForExistence(timeout: 8) && file.isHittable)
        file.tap()
        XCTAssertTrue(app.staticTexts["Report.pdf"].waitForExistence(timeout: 8) || app.navigationBars["Report.pdf"].exists)
        capture("12-file-preview", app)
    }
}

private extension XCUIElement {
    @MainActor
    var measuredDrawerMaterial: CGRect? {
        guard let value = value as? String else { return nil }
        let samples = value.split(separator: "|", omittingEmptySubsequences: false)
        guard samples.count == 4 else { return nil }
        let fields = samples[1].split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count == 4, let x = Double(fields[0]), let y = Double(fields[1]),
              let width = Double(fields[2]), let height = Double(fields[3]),
              x.isFinite, y.isFinite, width.isFinite, height.isFinite,
              width > 0, height > 0 else { return nil }
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
