import XCTest

/// Exercises the actual application target with the existing seeded acceptance chat.
/// The service fixture supplies data; controls and navigation remain application UI.
@MainActor
final class HanlinSimulatorAcceptanceUITests: XCTestCase {
    private let app = XCUIApplication()

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "Final application screen"
        capture.lifetime = .keepAlways
        add(capture)
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(language: String, locale: String, largeText: Bool = false) throws {
        let cohort = try XCTUnwrap(ProcessInfo.processInfo.environment["HANLIN_SIM_ACCEPTANCE_LOCALE"],
                                   "Runner must supply the test-bundle locale cohort")
        try XCTSkipIf(cohort != language, "This fixed-language case requires the \(language) cohort; received \(cohort)")
        app.launchArguments += ["-AppleLanguages", "(\(cohort))", "-AppleLocale", locale]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()
    }

    private func openAcceptanceChat() -> XCUIElement {
        // Home also mounts the persistent editor. Enter the actual seeded
        // conversation before exercising rotation or the large-text palette.
        HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
    }

    private func assertInsideWindow(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertGreaterThan(element.frame.height, 0, file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.minY, window.frame.minY - 1, file: file, line: line)
        XCTAssertLessThanOrEqual(element.frame.maxY, window.frame.maxY + 1, file: file, line: line)
    }

    private func enterDraft(_ draft: String, in input: XCUIElement) {
        input.tap()
        if let existing = input.value as? String, !existing.isEmpty {
            input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 1))
        }
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)
    }

    func testEnglishDraftSurvivesPortraitLandscapeRoundTrip() throws {
        try launch(language: "en", locale: "en_US")
        let input = openAcceptanceChat()
        let draft = "Rotation draft " + UUID().uuidString
        enterDraft(draft, in: input)
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let landscape = expectation(for: NSPredicate { _, _ in
            guard XCUIDevice.shared.orientation.isLandscape,
                  window.frame.width > window.frame.height else { return false }
            let imageSize = XCUIScreen.main.screenshot().image.size
            return imageSize.width > imageSize.height
        }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed, "A landscape viewport is required")
        XCTAssertEqual(input.value as? String, draft)
        assertInsideWindow(input)
        // Capture the actual screen after rotation; the application snapshot can
        // retain its portrait crop even while its native window is landscape.
        let screenCapture = XCUIScreen.main.screenshot()
        XCTAssertGreaterThan(screenCapture.image.size.width, screenCapture.image.size.height,
                             "The retained full-screen capture must show the observed landscape orientation")
        let capture = XCTAttachment(screenshot: screenCapture)
        capture.name = "Landscape chat with preserved draft"
        capture.lifetime = .keepAlways
        add(capture)
        XCUIDevice.shared.orientation = .portrait
        let portrait = expectation(for: NSPredicate { _, _ in window.frame.height > window.frame.width }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 10), .completed, "The viewport must return to portrait")
        XCTAssertEqual(input.value as? String, draft)
        assertInsideWindow(input)
    }

    func testHebrewLargeTextPanelRoundTripPreservesDraft() throws {
        try launch(language: "he", locale: "he_IL", largeText: true)
        let input = openAcceptanceChat()
        let draft = "RTL accessible draft " + UUID().uuidString
        enterDraft(draft, in: input)
        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(launcher.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(launcher.frame.midX, input.frame.midX, "The actual launcher must appear on the RTL side")
        launcher.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        assertInsideWindow(panel)
        launcher.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, draft)
        assertInsideWindow(input)
    }

    func testDraftSurvivesLeavingAndReturningToSeededChat() throws {
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        try launch(language: "en", locale: "en_US")
        let navigation = HanlinSidebarAcceptanceNavigation(app: app)
        let input = navigation.openSeededConversation()
        let draft = "Restored draft " + UUID().uuidString
        enterDraft(draft, in: input)

        let settings = navigation.openSettings()
        let window = app.windows.firstMatch.frame
        XCTAssertFalse(input.isHittable,
                       "The original Settings destination must actually cover the chat.")
        XCTAssertEqual(settings.frame.minX, window.minX, accuracy: 3,
                       "Settings must use the original full-screen destination.")
        XCTAssertEqual(settings.frame.maxX, window.maxX, accuracy: 3)
        XCTAssertGreaterThan(settings.frame.height, window.height * 0.75)
        XCTAssertFalse(app.tabBars.firstMatch.exists,
                       "The original navigation belongs to the sidebar.")
        let destination = XCTAttachment(screenshot: app.screenshot())
        destination.name = "Draft roundtrip — original full-screen Settings"
        destination.lifetime = .keepAlways
        add(destination)

        navigation.dismissSettings()
        let returnedInput = navigation.openSeededConversation()
        XCTAssertTrue(returnedInput.waitForExistence(timeout: 15))
        XCTAssertEqual(returnedInput.value as? String, draft,
                       "Returning to the exact same seeded chat must restore the complete draft.")
        assertInsideWindow(returnedInput)
    }
}
