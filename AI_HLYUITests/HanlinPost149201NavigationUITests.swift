import XCTest
import UIKit

/// Product regressions reported from build 149201. Geometry is measured in the
/// real application window; this suite never supplies a simulated container width.
@MainActor
final class HanlinPost149201NavigationUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws {
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    private var editor: XCUIElement {
        app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
    }

    private func launch(hebrew: Bool, longChat: Bool = false, canvas: Bool = false) {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        if longChat { app.launchEnvironment["HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE"] = "1" }
        if canvas { app.launchEnvironment["HANLIN_CANVAS_ACCEPTANCE_FIXTURES"] = "1" }
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-root-content"]
            .firstMatch.waitForExistence(timeout: 15))
    }

    private func tap(_ identifier: String) {
        let element = app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), identifier)
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 10)
        if result != .completed {
            let matches = app.buttons.matching(identifier: identifier).allElementsBoundByIndex
            let controls = matches.enumerated().map { index, control in
                "\(index): enabled=\(control.isEnabled), hittable=\(control.isHittable), frame=\(control.frame)"
            }.joined(separator: "\n")
            let context = """
            Requested control: \(identifier)
            Matching controls: \(matches.count)
            \(controls)
            Window: \(app.windows.firstMatch.frame)
            Selected element:
            \(element.debugDescription)
            Application:
            \(app.debugDescription)
            """
            let diagnostic = XCTAttachment(string: context)
            diagnostic.name = "interaction-unavailable-\(identifier)-hierarchy"
            diagnostic.lifetime = .keepAlways
            add(diagnostic)
            attach("interaction-unavailable-\(identifier)")
        }
        XCTAssertEqual(result, .completed, identifier)
        element.tap()
    }

    func testEnglishSidebarWidthAndDirectVision() throws {
        try verifySidebarWidthAndDirectVision(hebrew: false)
    }

    func testHebrewSidebarWidthAndDirectVision() throws {
        try verifySidebarWidthAndDirectVision(hebrew: true)
    }

    private func verifySidebarWidthAndDirectVision(hebrew: Bool) throws {
        launch(hebrew: hebrew)
        openSidebar()
        let actions = app.descendants(matching: .any)["hanlin-sidebar-actions"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        XCTAssertEqual(actions.buttons.count, 2, "The sidebar has only Settings and direct Vision")
        XCTAssertFalse(app.buttons["hanlin-sidebar-profile"].firstMatch.exists)
        for id in ["hanlin-vision-tab", "hanlin-settings-tab"] {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.isHittable, id)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, id)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, id)
        }
        try assertSidebarRowUsesAvailableWidth(hebrew ? "sidebar-width-he" : "sidebar-width-en")
        tap("hanlin-vision-tab")
        let close = app.buttons["hanlin-vision-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10), "One tap must mount the original Vision screen")
        attach(hebrew ? "sidebar-direct-vision-he" : "sidebar-direct-vision-en")
        if close.isHittable {
            tap("hanlin-vision-close")
        } else {
            // A fixture without a multimodal model uses the original Vision
            // unavailable-model alert. It must return through its real action.
            let unavailable = app.alerts.firstMatch
            XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
            XCTAssertEqual(unavailable.buttons.count, 1)
            unavailable.buttons.firstMatch.tap()
        }
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))
        openSidebar()
        tap("hanlin-settings-tab")
        XCTAssertTrue(app.buttons["hanlin-settings-library"].firstMatch.waitForExistence(timeout: 10))
        tap("hanlin-settings-library")
        let library = app.descendants(matching: .any)["hanlin-personal-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-settings-list"].firstMatch.exists,
                       "The original presentation owner must replace Settings with Library")
        tap("hanlin-library-done")
        XCTAssertTrue(library.waitForNonExistence(timeout: 10))
        openSidebar()
    }

    private func assertSidebarRowUsesAvailableWidth(_ name: String,
                                                    file: StaticString = #filePath,
                                                    line: UInt = #line) throws {
        let compact = app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
        let sidebar = compact.exists ? compact
            : app.descendants(matching: .any)["hanlin-sidebar-conversation-library"].firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10), file: file, line: line)
        let row = try XCTUnwrap(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-chat-row-")).allElementsBoundByIndex
            .first(where: { $0.exists && $0.isHittable }), file: file, line: line)
        let left = row.frame.minX - sidebar.frame.minX
        let right = sidebar.frame.maxX - row.frame.maxX
        let frames = XCTAttachment(string: "window=\(app.windows.firstMatch.frame) sidebar=\(sidebar.frame) row=\(row.frame) left=\(left) right=\(right)")
        frames.name = name + "-frames"
        frames.lifetime = .keepAlways
        add(frames)
        attach(name)
        XCTAssertGreaterThanOrEqual(left, -1, "Row must stay inside the sidebar", file: file, line: line)
        XCTAssertGreaterThanOrEqual(right, -1, "Row must stay inside the sidebar", file: file, line: line)
        XCTAssertLessThanOrEqual(left, 12, "No accumulated outer and row margins", file: file, line: line)
        XCTAssertLessThanOrEqual(right, 12, "Selection and row content use the full available column", file: file, line: line)
        XCTAssertEqual(left, right, accuracy: 2, "Native margins remain balanced in RTL and LTR", file: file, line: line)
    }

    func testStandaloneHasNoHostBridgeEnglish() { verifyClientOnly(hebrew: false) }
    func testStandaloneHasNoHostBridgeHebrew() { verifyClientOnly(hebrew: true) }

    private func verifyClientOnly(hebrew: Bool) {
        launch(hebrew: hebrew)
        let elements = app.descendants(matching: .any)
        func assertNoHostControls() {
            for identifier in ["hanlin.bridge.settings", "hanlin.bridge.activity",
                               "hanlin.bridge.statusStrip", "hanlin.bridge.hostNotice"] {
                XCTAssertFalse(elements[identifier].firstMatch.exists, identifier)
            }
        }
        assertNoHostControls()
        attach(hebrew ? "client-chat-he" : "client-chat-en")
        openSidebar()
        tap("hanlin-settings-tab")
        let list = elements["hanlin-settings-list"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let mcp = elements["hanlin-mcp-servers-link"].firstMatch
        for _ in 0..<8 {
            assertNoHostControls()
            if mcp.isHittable { break }
            list.swipeUp()
        }
        XCTAssertTrue(mcp.isHittable)
        assertNoHostControls()
        attach(hebrew ? "client-settings-he" : "client-settings-en")
        tap("hanlin-profile-done")
        XCTAssertTrue(list.waitForNonExistence(timeout: 10))
        assertNoHostControls()
    }

    func testEnglishIconPreference() { verifyIconPreference(hebrew: false) }
    func testHebrewIconPreference() { verifyIconPreference(hebrew: true) }

    private func verifyIconPreference(hebrew: Bool) {
        let language = hebrew ? "he" : "en"
        func openEditor() {
            launch(hebrew: hebrew)
            openSidebar()
            tap("hanlin-settings-tab")
            let list = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
            XCTAssertTrue(list.waitForExistence(timeout: 10))
            let weather = app.buttons["hanlin-weather-settings"].firstMatch
            for _ in 0..<8 {
                if weather.isHittable { break }
                list.swipeUp()
            }
            XCTAssertTrue(weather.isHittable)
            if hebrew { XCTAssertTrue(weather.label.contains("אוויר"), weather.label) }
            attach("settings-icons-" + language)
            weather.tap()
            let disclosure = app.buttons[hebrew ? "סמל" : "Icon"].firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
            disclosure.tap()
        }
        openEditor()
        let choice = app.buttons["hanlin-icon-symbol-book.closed.fill"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertFalse(choice.isSelected)
        choice.tap()
        XCTAssertTrue(choice.isSelected)
        attach("icon-editor-" + language)
        app.terminate()
        openEditor()
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        XCTAssertTrue(choice.isSelected)
        tap("hanlin-icon-reset")
        XCTAssertFalse(choice.isSelected)
    }

    private func openSidebar() {
        let vision = app.buttons["hanlin-vision-tab"].firstMatch
        if vision.exists && vision.isHittable { return }
        let compact = app.buttons["hanlin-history-open"].firstMatch
        if compact.exists && compact.isHittable {
            compact.tap()
        } else {
            let show = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"])).firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 5) && show.isHittable)
            show.tap()
        }
        XCTAssertTrue(vision.waitForExistence(timeout: 10) && vision.isHittable)
    }

    private func showConversationAfterDestination() {
        // Compact history intentionally retains its state under a covering
        // destination. Close its real control before inspecting the obscured
        // editor; wide native split view keeps both columns accessible.
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        if historyDone.exists {
            tap("hanlin-history-done")
            XCTAssertTrue(historyDone.waitForNonExistence(timeout: 10))
        }
        XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isHittable)
    }

    private func selectSeededChat() {
        let recent = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", "Agent Acceptance Chat")).firstMatch
        if recent.exists && recent.isHittable {
            recent.tap()
        } else {
            openSidebar()
            let row = app.descendants(matching: .any)["hanlin-chat-row-Agent Acceptance Chat"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10) && row.isHittable)
            row.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-transcript"]
            .firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isEnabled)
    }

    private func assertWindowFilled(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let content = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 10), file: file, line: line)
        let frame = content.frame
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.width, 0, file: file, line: line)
        XCTAssertEqual(frame.minX, window.minX, accuracy: 3, file: file, line: line)
        XCTAssertEqual(frame.maxX, window.maxX, accuracy: 3, file: file, line: line)
        // System status/navigation safe areas remain legitimate. A retained app
        // tab strip or inset sheet would create a substantially larger gap.
        XCTAssertLessThanOrEqual(frame.minY - window.minY, 64, file: file, line: line)
        XCTAssertLessThanOrEqual(window.maxY - frame.maxY, 40, file: file, line: line)
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Primary navigation belongs to the sidebar",
                       file: file, line: line)
    }

    private func attach(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func attachWindowState(_ name: String, application: XCUIApplication? = nil) {
        let application = application ?? app
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = name
        screen.lifetime = .keepAlways
        add(screen)
        let hierarchy = XCTAttachment(string:
            "Window frames: \(application.windows.allElementsBoundByIndex.map(\.frame))\n"
            + application.debugDescription)
        hierarchy.name = name + "-frames-and-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    private func tapOSSetting(_ label: String, in settings: XCUIApplication) throws {
        attachWindowState("ipad-settings-before-\(label)", application: settings)
        let element = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", label)).firstMatch
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"),
            object: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 10)
        if result != .completed {
            attachWindowState("ipad-settings-missing-\(label)", application: settings)
        }
        let control = try XCTUnwrap(result == .completed ? element : nil,
            "The documented Settings control must match its actual OS label: \(label)")
        control.tap()
    }

    private func prepareWideWindow(_ name: String) -> CGRect {
        // iPadOS preserves the previous size across languages and failed runs.
        // Use the physical display in points, never a simulated container width.
        let display = UIScreen.main.bounds
        if app.windows.firstMatch.frame.width < 700 {
            resizeOSWindow(to: CGPoint(x: display.maxX, y: display.maxY),
                           compact: false, name: name)
        }
        return app.windows.firstMatch.frame
    }

    private func resizeOSWindow(to corner: CGPoint, compact: Bool, name: String) {
        let window = app.windows.firstMatch
        attachWindowState(name + "-before-corner-drag")
        // After a drag iPadOS can snap and recenter the window. For example,
        // a 375pt window at x=230 reaches only 645pt at the screen edge.
        // Continue from the new physical handle until the requested width is real.
        for attempt in 1...4 {
            let frame = window.frame
            XCTAssertGreaterThan(frame.width, 100)
            XCTAssertGreaterThan(frame.height, 100)
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: frame.width - 6, dy: frame.height - 6))
            let end = origin.withOffset(CGVector(
                dx: corner.x - frame.minX - 6, dy: corner.y - frame.minY - 6))
            let geometry = XCTAttachment(string:
                "Original window: \(frame)\nRequested physical corner: \(corner)\n"
                + "Gesture begins 6 points inside the measured bottom-right corner.")
            geometry.name = name + "-physical-drag-geometry-\(attempt)"
            geometry.lifetime = .keepAlways
            add(geometry)
            start.press(forDuration: 0.2, thenDragTo: end)
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let width = window.frame.width
                return width > 0 && (compact ? width < 700 : width > frame.width + 1)
            }, object: nil)
            let result = XCTWaiter.wait(for: [moved], timeout: 15)
            let width = window.frame.width
            if width > 0 && (compact ? width < 700 : width >= 700) {
                attachWindowState(name + "-after-corner-drag")
                return
            }
            attachWindowState(name + "-intermediate-\(attempt)")
            if result != .completed { break }
        }
        XCTFail("The OS must resize the actual app window. Measured \(window.frame)")
    }

    private func exerciseDestinations(hebrew: Bool, temporary: Bool = false) {
        launch(hebrew: hebrew)
        assertWindowFilled("hanlin-root-content")
        if temporary {
            // New Chat does not imply temporary mode. Enable the real mode
            // explicitly and leave the message unsent before opening a modal.
            openSidebar()
            tap("hanlin-new-chat-button")
            XCTAssertTrue(editor.waitForExistence(timeout: 10) && editor.isEnabled)
            tap("hanlin-temporary-chat-toggle")
            assertTemporaryMode()
        } else {
            selectSeededChat()
        }
        let draft = "POST149201_UNSENT_" + UUID().uuidString
        XCTAssertTrue(editor.isHittable)
        editor.tap()
        editor.typeText(draft)
        attachWindowState(hebrew ? "post149201-keyboard-and-composer-he" : "post149201-keyboard-and-composer-en")
        assertWindowFilled("hanlin-root-content")

        openSidebar()
        tap("hanlin-settings-tab")
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(settings.frame.minX, window.minX, accuracy: 3,
                       "Settings must not use the former inset sheet")
        XCTAssertEqual(settings.frame.maxX, window.maxX, accuracy: 3)
        XCTAssertGreaterThan(settings.frame.height, window.height * 0.75)
        attach(hebrew ? "post149201-settings-fullscreen-he" : "post149201-settings-fullscreen-en")
        attachWindowState(hebrew ? "post149201-settings-whole-screen-he" : "post149201-settings-whole-screen-en")
        tap("hanlin-profile-done")
        XCTAssertTrue(settings.waitForNonExistence(timeout: 10))
        showConversationAfterDestination()
        XCTAssertEqual(editor.value as? String, draft)
        if temporary { assertTemporaryMode() }

        openSidebar()
        tap("hanlin-settings-tab")
        tap("hanlin-settings-library")
        let library = app.descendants(matching: .any)["hanlin-personal-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertEqual(library.frame.minX, window.minX, accuracy: 3)
        XCTAssertEqual(library.frame.maxX, window.maxX, accuracy: 3)
        attach(hebrew ? "post149201-library-fullscreen-he" : "post149201-library-fullscreen-en")
        attachWindowState(hebrew ? "post149201-library-whole-screen-he" : "post149201-library-whole-screen-en")
        tap("hanlin-library-done")
        XCTAssertTrue(library.waitForNonExistence(timeout: 10))
        showConversationAfterDestination()
        XCTAssertEqual(editor.value as? String, draft)
        if temporary { assertTemporaryMode() }
        assertWindowFilled("hanlin-root-content")
    }

    func testEnglishSidebarOwnsFullScreenDestinationsAndPreservesDraft() {
        exerciseDestinations(hebrew: false)
    }

    func testHebrewSidebarOwnsFullScreenDestinationsAndPreservesDraft() {
        exerciseDestinations(hebrew: true)
    }

    /// Real iPadOS Windowed Apps, not an injected width or trait collection.
    /// https://support.apple.com/guide/ipad/ipad08c9970c/ipados
    func testIPadWindowedAppsKeepsHebrewSidebarAndDraftAcrossRealResize() throws {
        XCTAssertEqual(UIDevice.current.userInterfaceIdiom, .pad, "Run this selector only on the owned iPad")
        XCTAssertNil(ProcessInfo.processInfo.environment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCTAssertNil(app.launchEnvironment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCUIDevice.shared.orientation = .portrait
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        settings.launch()
        defer { settings.terminate() }
        try tapOSSetting("Multitasking & Gestures", in: settings)
        try tapOSSetting("Windowed Apps", in: settings)
        attachWindowState("ipad-settings-windowed-apps-selected", application: settings)
        settings.terminate()

        launch(hebrew: true)
        let originalFrame = prepareWideWindow("ipad-hebrew-initial-wide")
        XCTAssertGreaterThanOrEqual(originalFrame.width, 700)
        let reveal = app.descendants(matching: .any)["hanlin-sidebar-reveal"].firstMatch
        XCTAssertFalse(reveal.exists, "The initial wide iPad must use native split navigation")
        resizeOSWindow(to: CGPoint(
            x: originalFrame.minX + min(560, originalFrame.width * 0.6),
            y: originalFrame.minY + originalFrame.height * 0.8),
            compact: true, name: "ipad-hebrew-wide-to-narrow")
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))

        // The ordinary relaunch must retain the real OS window size.
        // Reuse the original Settings/Library routes and exact draft assertions.
        exerciseDestinations(hebrew: true)
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 700)
        XCTAssertTrue(reveal.exists)
        let draft = try XCTUnwrap(editor.value as? String)
        XCTAssertFalse(draft.isEmpty)
        openSidebar()
        let library = app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        let narrowFrame = app.windows.firstMatch.frame
        XCTAssertEqual(library.frame.maxX, narrowFrame.maxX, accuracy: 3,
                       "The actual narrow Hebrew iPad must reveal history from the right")
        XCTAssertLessThan(library.frame.width, narrowFrame.width * 0.9)
        XCTAssertTrue(app.buttons["hanlin-vision-tab"].firstMatch.isHittable)
        XCTAssertTrue(app.buttons["hanlin-settings-tab"].firstMatch.isHittable)
        attachWindowState("ipad-narrow-hebrew-sidebar-vision-and-settings")
        tap("hanlin-history-done")
        XCTAssertEqual(editor.value as? String, draft)

        resizeOSWindow(to: CGPoint(x: UIScreen.main.bounds.maxX, y: UIScreen.main.bounds.maxY),
                       compact: false, name: "ipad-hebrew-narrow-to-original-wide")
        XCTAssertTrue(reveal.waitForNonExistence(timeout: 10),
                      "Wide iPad must restore native split navigation, without compact reveal")
        openSidebar()
        XCTAssertTrue(app.buttons["hanlin-vision-tab"].firstMatch.isHittable)
        XCTAssertTrue(app.buttons["hanlin-settings-tab"].firstMatch.isHittable)
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, draft, "OS resizing must preserve the original conversation draft")
        assertWindowFilled("hanlin-root-content")
        attachWindowState("ipad-restored-wide-native-sidebar-and-preserved-draft")
    }

    /// English counterpart uses the same real Settings, physical drag and measured OS window.
    func testIPadWindowedAppsKeepsEnglishSidebarAndDraftAcrossRealResize() throws {
        XCTAssertEqual(UIDevice.current.userInterfaceIdiom, .pad, "Run this selector only on the owned iPad")
        XCTAssertNil(ProcessInfo.processInfo.environment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCTAssertNil(app.launchEnvironment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCUIDevice.shared.orientation = .portrait
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        settings.launch()
        defer { settings.terminate() }
        try tapOSSetting("Multitasking & Gestures", in: settings)
        try tapOSSetting("Windowed Apps", in: settings)
        attachWindowState("ipad-settings-windowed-apps-selected-en", application: settings)
        settings.terminate()

        launch(hebrew: false)
        let originalFrame = prepareWideWindow("ipad-english-initial-wide")
        XCTAssertGreaterThanOrEqual(originalFrame.width, 700)
        let reveal = app.descendants(matching: .any)["hanlin-sidebar-reveal"].firstMatch
        XCTAssertFalse(reveal.exists, "The initial wide iPad must use native split navigation")
        resizeOSWindow(to: CGPoint(
            x: originalFrame.minX + min(560, originalFrame.width * 0.6),
            y: originalFrame.minY + originalFrame.height * 0.8),
            compact: true, name: "ipad-english-wide-to-narrow")
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))

        // The ordinary relaunch must retain the real OS window size.
        // Reuse the original Settings/Library routes and exact draft assertions.
        exerciseDestinations(hebrew: false)
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 700)
        XCTAssertTrue(reveal.exists)
        let draft = try XCTUnwrap(editor.value as? String)
        XCTAssertFalse(draft.isEmpty)
        openSidebar()
        let library = app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        let narrowFrame = app.windows.firstMatch.frame
        XCTAssertEqual(library.frame.minX, narrowFrame.minX, accuracy: 3,
                       "The actual narrow English iPad must reveal history from the left")
        XCTAssertLessThan(library.frame.width, narrowFrame.width * 0.9)
        XCTAssertTrue(app.buttons["hanlin-vision-tab"].firstMatch.isHittable)
        XCTAssertTrue(app.buttons["hanlin-settings-tab"].firstMatch.isHittable)
        attachWindowState("ipad-narrow-english-sidebar-vision-and-settings")
        tap("hanlin-history-done")
        XCTAssertEqual(editor.value as? String, draft)

        resizeOSWindow(to: CGPoint(x: UIScreen.main.bounds.maxX, y: UIScreen.main.bounds.maxY),
                       compact: false, name: "ipad-english-narrow-to-original-wide")
        XCTAssertTrue(reveal.waitForNonExistence(timeout: 10),
                      "Wide iPad must restore native split navigation, without compact reveal")
        openSidebar()
        XCTAssertTrue(app.buttons["hanlin-vision-tab"].firstMatch.isHittable)
        XCTAssertTrue(app.buttons["hanlin-settings-tab"].firstMatch.isHittable)
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, draft, "OS resizing must preserve the original conversation draft")
        assertWindowFilled("hanlin-root-content")
        attachWindowState("ipad-restored-wide-native-sidebar-and-preserved-draft-en")
    }

    private func assertTemporaryMode(file: StaticString = #filePath, line: UInt = #line) {
        let toggle = app.buttons["hanlin-temporary-chat-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertEqual(toggle.value as? String, "on", "The actual temporary mode must stay enabled",
                       file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-temporary-chat-mode"].firstMatch.exists,
                      file: file, line: line)
    }

    private struct UpgradedStoreInput {
        let storeID: UUID
        let chatID: UUID
        let title: String
        let modelIndex: Int
        let modelID: UUID
        let modelName: String
        let originalDraft: String
    }

    private func requiredUpgradeInput(_ name: String, allowsEmpty: Bool = false) throws -> String {
        let value = try XCTUnwrap(ProcessInfo.processInfo.environment[name],
            "The original-store runner must supply TEST_RUNNER_\(name)")
        if !allowsEmpty {
            XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name)
        }
        return value
    }

    private func upgradedStoreInput() throws -> UpgradedStoreInput {
        let original = UpgradedStoreInput(
            storeID: try XCTUnwrap(UUID(uuidString: try requiredUpgradeInput("HANLIN_UPGRADE_STORE_ID"))),
            chatID: try XCTUnwrap(UUID(uuidString: try requiredUpgradeInput("HANLIN_UPGRADE_CHAT_ID"))),
            title: try requiredUpgradeInput("HANLIN_UPGRADE_CHAT_TITLE"),
            modelIndex: try XCTUnwrap(Int(try requiredUpgradeInput("HANLIN_UPGRADE_MODEL_INDEX"))),
            modelID: try XCTUnwrap(UUID(uuidString: try requiredUpgradeInput("HANLIN_UPGRADE_MODEL_ID"))),
            modelName: try requiredUpgradeInput("HANLIN_UPGRADE_MODEL_NAME"),
            originalDraft: try requiredUpgradeInput("HANLIN_UPGRADE_ORIGINAL_DRAFT", allowsEmpty: true))
        XCTAssertGreaterThanOrEqual(original.modelIndex, 0)
        let contract = XCTAttachment(string: """
        Imported store: \(original.storeID.uuidString)
        Original conversation: \(original.chatID.uuidString)
        Original title: \(original.title)
        Original picker index: \(original.modelIndex)
        Expected original model UUID (requires external store readback): \(original.modelID.uuidString)
        Original model name: \(original.modelName)
        Original draft length: \(original.originalDraft.count)
        """)
        contract.name = "post149201-original-store-selection-contract"
        contract.lifetime = .keepAlways
        add(contract)
        return original
    }

    private func assertOriginalUpgradeDraft(_ expected: String) throws {
        let value = try XCTUnwrap(editor.value as? String, "The original editor must expose its preserved draft")
        // NativeMultilineTextEditor uses its exact placeholder as UITextView.text
        // while empty and unfocused. This journey explicitly launches in English.
        // The external WAL-aware check still requires the original raw DB draft.
        if expected.isEmpty {
            XCTAssertTrue(value.isEmpty || value == "Ask any questions.",
                          "An empty original draft may expose only its canonical English placeholder")
        } else {
            XCTAssertEqual(value, expected, "The imported conversation must retain its original draft")
        }
    }

    private func launchUpgradedConversation(_ original: UpgradedStoreInput) throws {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // This nonce identifies the authenticated imported store. Never use the
        // fresh-fixture launch helper or generate a replacement store here.
        app.launchEnvironment = [
            "HANLIN_UNIT_TEST_HOST": "0",
            "HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE": "1",
            "HANLIN_CONTEXTUAL_TEXT_ACCEPTANCE": "1",
            "HANLIN_PHASE2_STORE_ID": original.storeID.uuidString
        ]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-root-content"]
            .firstMatch.waitForExistence(timeout: 15))
        openSidebar()
        let row = app.descendants(matching: .any)["hanlin-chat-row-\(original.title)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10) && row.isHittable)
        XCTAssertTrue(row.label.contains(original.title), "The original conversation title must remain visible")
        row.tap()
        showConversationAfterDestination()
        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 15))
        XCTAssertEqual(try XCTUnwrap(UUID(uuidString: identity.label)), original.chatID,
                       "A title match alone cannot identify the imported conversation")
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].firstMatch.label, "0")
        try assertOriginalUpgradeDraft(original.originalDraft)
    }

    /// Phase one: the first chat mount stabilizes the legacy selection, and the
    /// original picker reselects that same model. The native wrapper MUST verify
    /// the saved UUID with a WAL-aware snapshot after termination, before phase two.
    func testUpgradedOriginalStoreModelSelectionPersistsBeforeReopen() throws {
        let original = try upgradedStoreInput()
        try launchUpgradedConversation(original)
        let picker = app.buttons["hanlin-composer-model-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains(original.modelName), "The original legacy selection must still resolve")
        tap("hanlin-composer-model-picker")
        let optionID = "hanlin-model-picker-option-\(original.modelIndex)"
        let option = app.buttons[optionID].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        XCTAssertTrue(option.label.contains(original.modelName),
                      "The index must identify the verified original model")
        // The real callback runs even when the legacy index is unchanged.
        tap(optionID)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-model-picker-popover"]
            .firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains(original.modelName))
        try assertOriginalUpgradeDraft(original.originalDraft)
        attach("post149201-original-store-model-selected")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    /// Phase two runs separately only after the wrapper proves the persisted
    /// UUID. Reopening cannot be used to repair a failed phase-one save silently.
    func testUpgradedOriginalStoreModelSelectionSurvivesColdReopen() throws {
        let original = try upgradedStoreInput()
        try launchUpgradedConversation(original)
        let picker = app.buttons["hanlin-composer-model-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains(original.modelName),
                      "The original model selection must survive a new application process")
        attach("post149201-original-store-model-cold-reopened")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    func testTemporaryChatIsDeletedWhenLibrarySelectsAnotherConversation() {
        launch(hebrew: false, canvas: true)
        openSidebar()
        let original = app.descendants(matching: .any)["hanlin-chat-row-Architecture Review Notes"].firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 10) && original.isHittable)
        original.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        tap("hanlin-temporary-chat-toggle")
        assertTemporaryMode()
        editor.tap()
        editor.typeText("Temporary draft must leave with its original chat")

        openSidebar()
        tap("hanlin-settings-tab")
        tap("hanlin-settings-library")
        tap("hanlin-library-canvas")
        let canvasList = app.descendants(matching: .any)["hanlin-canvas-library"].firstMatch
        XCTAssertTrue(canvasList.waitForExistence(timeout: 10))
        let destination = canvasList.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-library-canvas-")).firstMatch
        XCTAssertTrue(destination.waitForExistence(timeout: 10) && destination.isHittable)
        destination.tap()
        XCTAssertTrue(canvasList.waitForNonExistence(timeout: 10))
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["hanlin-temporary-chat-toggle"].firstMatch.value as? String, "off")
        XCTAssertNotEqual(editor.value as? String, "Temporary draft must leave with its original chat")
        openSidebar()
        XCTAssertTrue(original.waitForNonExistence(timeout: 10),
                      "Actual departure through the library must delete the temporary original conversation")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-row-Agent Acceptance Chat"].firstMatch.exists,
                      "The selected destination must remain its original persistent conversation")
        attach("post149201-temporary-chat-deleted-on-actual-library-departure")
    }

    func testTemporaryUnsentChatSurvivesFullScreenSettingsAndLibrary() {
        exerciseDestinations(hebrew: false, temporary: true)
    }

    private func exerciseArrowBounds(hebrew: Bool) {
        launch(hebrew: hebrew, longChat: true)
        selectSeededChat()
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        let arrow = app.buttons["hanlin-chat-follow-latest"].firstMatch
        transcript.swipeDown()
        transcript.swipeDown()
        XCTAssertTrue(arrow.waitForExistence(timeout: 10) && arrow.isHittable)
        let viewport = transcript.frame.intersection(app.windows.firstMatch.frame)
        XCTAssertFalse(viewport.isEmpty)
        XCTAssertTrue(viewport.insetBy(dx: -2, dy: -2).contains(arrow.frame),
                      "Follow-latest must remain inside the real chat column in both layout directions")
        let visibleRows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-chat-row-"))
            .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        let arrowCenter = CGPoint(x: arrow.frame.midX, y: arrow.frame.midY)
        for row in visibleRows {
            XCTAssertFalse(row.frame.contains(arrowCenter), "The chat arrow must not cover a sidebar row")
        }
        attach(hebrew ? "post149201-arrow-owned-viewport-he" : "post149201-arrow-owned-viewport-en")
        arrow.tap()
        XCTAssertTrue(arrow.waitForNonExistence(timeout: 12),
                      "The button must perform its real scroll action and disappear at the bottom")
        assertWindowFilled("hanlin-root-content")
    }

    func testEnglishFollowLatestBelongsToChatColumn() {
        exerciseArrowBounds(hebrew: false)
    }

    func testHebrewFollowLatestBelongsToChatColumn() {
        exerciseArrowBounds(hebrew: true)
    }
}

extension HanlinPost149201NavigationUITests {
    /// DIAGNOSTIC ONLY. Never part of the original acceptance matrix.
    /// The retained application is unchanged; one physical tap distinguishes
    /// a working product action from the original failed AX reachability check.
    @objc func testDiagnosticOnlyIPadWindowedVisionPhysicalCenter() throws {
        XCTAssertEqual(UIDevice.current.userInterfaceIdiom, .pad,
                       "Run this selector only on the owned iPad")
        XCTAssertNil(ProcessInfo.processInfo.environment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCTAssertNil(app.launchEnvironment["HANLIN_SIMULATE_CONTAINER_WIDTH"])
        XCUIDevice.shared.orientation = .portrait
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        settings.launch()
        defer { settings.terminate() }
        try tapOSSetting("Multitasking & Gestures", in: settings)
        try tapOSSetting("Windowed Apps", in: settings)
        attachWindowState("diagnostic-vision-settings-windowed", application: settings)
        settings.terminate()

        // Reuse the failed case's real OS resize and original seeded-chat path.
        launch(hebrew: false)
        let originalFrame = prepareWideWindow("diagnostic-vision-initial-wide")
        XCTAssertGreaterThanOrEqual(originalFrame.width, 700)
        let reveal = app.descendants(matching: .any)["hanlin-sidebar-reveal"].firstMatch
        XCTAssertFalse(reveal.exists)
        resizeOSWindow(to: CGPoint(
            x: originalFrame.minX + min(560, originalFrame.width * 0.6),
            y: originalFrame.minY + originalFrame.height * 0.8),
            compact: true, name: "diagnostic-vision-wide-to-narrow")
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))

        // Original exerciseDestinations(hebrew: false) prefix through History.
        launch(hebrew: false)
        assertWindowFilled("hanlin-root-content")
        selectSeededChat()
        let draft = "POST149201_UNSENT_" + UUID().uuidString
        XCTAssertTrue(editor.isHittable)
        editor.tap()
        editor.typeText(draft)
        attachWindowState("diagnostic-vision-keyboard-and-composer")
        assertWindowFilled("hanlin-root-content")
        tap("hanlin-history-open")

        let matches = app.buttons.matching(identifier: "hanlin-vision-tab")
        let vision = matches.firstMatch
        XCTAssertTrue(vision.waitForExistence(timeout: 10))
        XCTAssertEqual(matches.count, 1, "Refuse ambiguous Vision identity")
        let close = app.buttons["hanlin-vision-close"].firstMatch
        XCTAssertFalse(close.exists, "The original Vision destination must start unmounted")
        let window = app.windows.firstMatch
        let initialWindow = window.frame
        let initialVision = vision.frame
        let originalAXHittable = vision.isHittable
        let originalEnabled = vision.isEnabled
        attachWindowState("diagnostic-vision-before-physical-center")

        let windowFrame = window.frame
        let visionFrame = vision.frame
        func finiteNonempty(_ frame: CGRect) -> Bool {
            !frame.isNull && !frame.isInfinite && !frame.isEmpty
                && [frame.minX, frame.minY, frame.width, frame.height].allSatisfy { $0.isFinite }
        }
        func sameFrame(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
            abs(lhs.minX - rhs.minX) <= 0.5 && abs(lhs.minY - rhs.minY) <= 0.5
                && abs(lhs.width - rhs.width) <= 0.5 && abs(lhs.height - rhs.height) <= 0.5
        }
        func record(_ stage: String, _ details: String) {
            let attachment = XCTAttachment(string: "DIAGNOSTIC ONLY; NO ACCEPTANCE CREDIT\n"
                + details + "\n" + vision.debugDescription)
            attachment.name = "diagnostic-vision-" + stage
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        record("queried-geometry",
               "initialWindow=\(initialWindow) initialVision=\(initialVision)\n"
               + "window=\(windowFrame) vision=\(visionFrame)\n"
               + "AXHittable=\(originalAXHittable) enabled=\(originalEnabled) count=\(matches.count)")
        guard abs(windowFrame.width - 375) <= 0.5, !originalAXHittable else {
            record("not-reproduced",
                   "NOT_REPRODUCED; no tap. Required real OS width375 +/-0.5pt and AXHittable=false; "
                   + "actualWidth=\(windowFrame.width) AXHittable=\(originalAXHittable)")
            XCTFail("Diagnostic did not reproduce the retained375pt AX-unreachable state")
            return
        }
        guard finiteNonempty(windowFrame), finiteNonempty(visionFrame),
              windowFrame.contains(visionFrame),
              sameFrame(initialWindow, windowFrame), sameFrame(initialVision, visionFrame),
              originalEnabled, matches.count == 1 else {
            XCTFail("Diagnostic refused: ambiguous, moving, disabled, or non-global contained target")
            return
        }

        let center = CGPoint(x: visionFrame.midX, y: visionFrame.midY)
        let physical = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: center.x - windowFrame.minX, dy: center.y - windowFrame.minY))
        let resolved = physical.screenPoint
        record("physical-coordinate",
               "globalCenter=\(center) resolvedScreenPoint=\(resolved)\n"
               + "windowLocalOffset=(\(center.x-windowFrame.minX),\(center.y-windowFrame.minY))")
        guard resolved.x.isFinite, resolved.y.isFinite,
              abs(resolved.x - center.x) <= 0.5, abs(resolved.y - center.y) <= 0.5,
              sameFrame(window.frame, windowFrame), sameFrame(vision.frame, visionFrame) else {
            XCTFail("Diagnostic refused: coordinate conversion or last-moment frame mismatch")
            return
        }

        guard !vision.isHittable,
              abs(window.frame.width - 375) <= 0.5,
              sameFrame(window.frame, windowFrame), sameFrame(vision.frame, visionFrame) else {
            record("not-reproduced", "NOT_REPRODUCED; last-moment AX/375pt geometry changed; no tap.")
            XCTFail("Diagnostic state changed before the physical tap")
            return
        }

        // Exactly ONE physical Vision tap. Do not replace any original gate.
        physical.tap()
        let mounted = close.waitForExistence(timeout: 10)
        attachWindowState("diagnostic-vision-after-physical-center")
        record("outcome", "preTapAXHittable=\(originalAXHittable) originalVisionMounted=\(mounted)")
        XCTAssertTrue(mounted, "One tap must mount the original Vision screen")
    }
}
