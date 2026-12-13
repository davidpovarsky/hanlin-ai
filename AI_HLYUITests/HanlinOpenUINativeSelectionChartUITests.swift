import UIKit
import XCTest

/// Original app/editor/Home route. Only the existing metadata fixture is used;
/// no alternate renderer, provider, model row or persistent agent edit is added.
/// The required Debug/HANLIN_TESTING fixture and Apple target membership must be
/// qualified by the original native acceptance runner.
@MainActor
final class HanlinOpenUINativeSelectionChartUITests: XCTestCase {
    private let app = XCUIApplication()

    private enum Language: Equatable {
        case english, hebrew
        var code: String { self == .english ? "en" : "he" }
        var locale: String { self == .english ? "en_US" : "he_IL" }
        var agentTitle: String { self == .english ? "Agent" : "סוכן" }
        var previewTitle: String { self == .english ? "Preview home" : "תצוגה מקדימה של דף הבית" }
        var interactivePage: String { self == .english ? "Interactive page" : "דף אינטראקטיבי" }
        var selected: String { self == .english ? "Selected" : "נבחר" }
        var unselected: String { self == .english ? "Not selected" : "לא נבחר" }
        var visible: String { self == .english ? "Visible" : "מוצג" }
        var hidden: String { self == .english ? "Hidden" : "מוסתר" }
        var valueTitle: String { self == .english ? "Value" : "ערך" }
    }

    func testOriginalNativeSelectionsAndPolarChartsInEnglish() throws {
        try exercise(language: .english)
    }

    func testOriginalNativeSelectionsAndPolarChartsInHebrew() throws {
        try exercise(language: .hebrew)
    }

    private func exercise(language: Language) throws {
        continueAfterFailure = false
        let orientation = XCUIDevice.shared.orientation
        let arguments = app.launchArguments, environment = app.launchEnvironment
        defer {
            app.terminate()
            app.launchArguments = arguments
            app.launchEnvironment = environment
            if [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight].contains(orientation) {
                XCUIDevice.shared.orientation = orientation
            }
        }
        XCUIDevice.shared.orientation = .portrait
        let fixtureID = UUID()
        let marker = "NATIVE_SELECTION_" + String(fixtureID.uuidString.prefix(8))
        let source = """
        red = ChipItem("red", "אדום Red")
        blue = ChipItem("blue", "כחול Blue")
        locked = ChipItem("locked", "Locked choice", null, true)
        chips = Chips("choices", "multiple", [red, blue, locked], {required: true}, "red")
        first = OptionCard("a", "**First card**", "Original subtitle")
        second = OptionCard("b", "Second card", "Second subtitle")
        cards = OptionCards("cards", "single", [first, second], {required: true})
        defaults = OptionCards("defaultCard", "single", [first, second], null, "a")
        submit = Button("Use native choices", @ToAssistant("\(marker)"))
        form = Form("choicesForm", Buttons([submit]), [FormControl("Choices", chips), FormControl("Cards", cards), FormControl("Default", defaults)])
        radar = RadarChart(["צפון North", "East", "South"], [Series("Actual series", [10, 0, 5]), Series("Second series", [2, 4, 6])])
        radial = RadialChart(["Quarter", "Half", "Zero"], [25, 50, 0])
        root = Stack([form, radar, radial])
        """
        launch(fixtureID: fixtureID, language: language)
        openModels()
        openEditAgent(id: fixtureID, language: language)
        openConfiguration()
        let kind = item("hanlin-agent-home-kind")
        reveal(kind, in: "hanlin-agent-configuration-form")
        tap(kind)
        tap(app.buttons[language.interactivePage].firstMatch)
        let editor = app.textViews["hanlin-agent-home-source"].firstMatch
        reveal(editor, in: "hanlin-agent-configuration-form")
        tap(editor)
        XCTAssertEqual(editor.value as? String, "")
        editor.typeText(source)
        assertValue(editor, equals: source)
        openPreview(language: language)

        let red = option("Chips", field: "choices", index: 0)
        let blue = option("Chips", field: "choices", index: 1)
        let locked = option("Chips", field: "choices", index: 2)
        let first = option("OptionCards", field: "cards", index: 0)
        let second = option("OptionCards", field: "cards", index: 1)
        let defaultFirst = option("OptionCards", field: "defaultCard", index: 0)
        XCTAssertTrue(red.waitForExistence(timeout: 30), "The actual native mapping must mount.")
        reveal(red, in: "hanlin-agent-home-preview-screen")
        assertValue(red, equals: language.selected)
        assertValue(blue, equals: language.unselected)
        assertValue(first, equals: language.unselected)
        assertValue(defaultFirst, equals: language.selected)
        XCTAssertFalse(locked.isEnabled, "An original disabled item must remain disabled.")
        XCTAssertGreaterThanOrEqual(red.frame.height, 44)
        XCTAssertFalse(item("hanlin-openui-unsupported-component").exists)
        assertPreviewDraftRemainsAbsent(message: "Mounting the original preview must not create a draft.")

        // Deliver actual rapid native events through two original buttons,
        // without per-event waits or direct calls to a view/helper/bridge.
        // Each double toggle must return to its original selection. The SDK's
        // pending-input owner must preserve the first event before rerender.
        reveal(blue, in: "hanlin-agent-home-preview-screen")
        blue.doubleTap()
        red.doubleTap()
        assertValue(red, equals: language.selected)
        assertValue(blue, equals: language.unselected)
        assertPreviewDraftRemainsAbsent(message: "Rapid selection changes must not invoke the draft action.")

        let submit = app.buttons["Use native choices"].firstMatch
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        tap(submit)
        assertPreviewDraftRemainsAbsent(message: "Original required OptionCards must reject the empty form.")

        reveal(blue, in: "hanlin-agent-home-preview-screen")
        tap(blue)
        assertValue(red, equals: language.selected)
        assertValue(blue, equals: language.selected)
        tap(red)
        assertValue(red, equals: language.unselected)
        assertValue(blue, equals: language.selected)
        reveal(first, in: "hanlin-agent-home-preview-screen")
        tap(first)
        assertValue(first, equals: language.selected)
        tap(second)
        assertValue(first, equals: language.unselected)
        assertValue(second, equals: language.selected)
        // A no-default single field clears; the defaulted field deliberately
        // retains the original settled re-application behavior.
        tap(second)
        assertValue(second, equals: language.unselected)
        reveal(defaultFirst, in: "hanlin-agent-home-preview-screen")
        tap(defaultFirst)
        assertValue(defaultFirst, equals: language.selected)
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        tap(submit)
        assertPreviewDraftRemainsAbsent(message: "A cleared required single selection must still block the action.")
        reveal(second, in: "hanlin-agent-home-preview-screen")
        tap(second)
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        tap(submit)
        assertValue(previewDraft(), equals: marker)
        screenshot(language.code + "-native-selection-values-and-local-draft")

        for chart in ["RadarChart", "RadialChart"] {
            let plot = item("openui-native-" + chart + "-plot")
            reveal(plot, in: "hanlin-agent-home-preview-screen", requiresHit: false)
            XCTAssertTrue(plot.exists, "The existing chart must use its actual native data.")
            XCTAssertFalse(item("openui-native-" + chart + "-data-fallback").exists)
            XCTAssertFalse(item("openui-native-" + chart + "-empty").exists)
        }
        for (chart, row, series, category, seriesLabel, expected) in [
            ("RadarChart", 0, 0, "צפון North", "Actual series", "10"),
            ("RadarChart", 1, 0, "East", "Actual series", "0"),
            ("RadarChart", 2, 0, "South", "Actual series", "5"),
            ("RadarChart", 0, 1, "צפון North", "Second series", "2"),
            ("RadarChart", 1, 1, "East", "Second series", "4"),
            ("RadarChart", 2, 1, "South", "Second series", "6"),
            ("RadialChart", 0, 0, "Quarter", language.valueTitle, "25"),
            ("RadialChart", 1, 0, "Half", language.valueTitle, "50"),
            ("RadialChart", 2, 0, "Zero", language.valueTitle, "0")
        ] {
            let value = item("openui-native-\(chart)-value-\(row)-\(series)")
            reveal(value, in: "hanlin-agent-home-preview-screen", requiresHit: false)
            XCTAssertEqual(value.label, category + ", " + seriesLabel)
            assertValue(value, equals: expected)
        }
        let legend = app.buttons["openui-native-RadialChart-series-0"].firstMatch
        reveal(legend, in: "hanlin-agent-home-preview-screen")
        assertValue(legend, equals: language.visible)
        tap(legend)
        assertValue(legend, equals: language.hidden)
        assertValue(previewDraft(), equals: marker)
        let retainedData = item("openui-native-RadialChart-value-0-0")
        reveal(retainedData, in: "hanlin-agent-home-preview-screen", requiresHit: false)
        XCTAssertEqual(retainedData.label, "Quarter, " + language.valueTitle)
        assertValue(retainedData, equals: "25")
        screenshot(language.code + "-native-polar-original-data")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForLandscape())
        reveal(second, in: "hanlin-agent-home-preview-screen")
        assertValue(second, equals: language.selected)
        assertValue(blue, equals: language.selected)
        assertValue(previewDraft(), equals: marker)
        screenshot(language.code + "-native-selection-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(waitForPortrait())
        let draft = previewDraft()
        reveal(draft, in: "hanlin-agent-home-preview-screen")
        tap(draft)
        draft.typeText(" manual טיוטה")
        assertValue(draft, equals: marker + " manual טיוטה")
        leavePreview(language: language)
        openPreview(language: language)
        XCTAssertTrue(red.waitForExistence(timeout: 30))
        assertValue(red, equals: language.selected)
        assertValue(first, equals: language.unselected)
        assertValue(previewDraft(), equals: marker + " manual טיוטה")
        screenshot(language.code + "-native-reopened-defaults-and-retained-editor-draft")
        leavePreview(language: language)
        tap(item("hanlin-agent-configuration-done"))
        tap(item("hanlin-agent-edit-cancel"))
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))
    }

    private func option(_ type: String, field: String, index: Int) -> XCUIElement {
        app.buttons["openui-native-\(type)-\(field)-option-\(index)"].firstMatch
    }

    private func launch(fixtureID: UUID, language: Language) {
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = fixtureID.uuidString
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launch()
    }

    private func openPreview(language: Language) {
        let preview = item("hanlin-agent-home-preview-open")
        reveal(preview, in: "hanlin-agent-configuration-form")
        tap(preview)
        XCTAssertTrue(item("hanlin-agent-home-preview-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-home").waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars[language.previewTitle].exists)
    }

    private func leavePreview(language: Language) {
        let bar = app.navigationBars[language.previewTitle].firstMatch
        let back = bar.buttons.matching(NSPredicate(format: "identifier != %@", "hanlin-agent-configuration-done"))
        XCTAssertEqual(back.count, 1)
        tap(back.firstMatch)
        XCTAssertTrue(item("hanlin-agent-home-preview-screen").waitForNonExistence(timeout: 10))
    }

    private func previewDraft() -> XCUIElement {
        let textView = app.textViews["hanlin-agent-home-preview-draft"].firstMatch
        let textField = app.textFields["hanlin-agent-home-preview-draft"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in textView.exists || textField.exists }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        return textView.exists ? textView : textField
    }

    private func assertPreviewDraftRemainsAbsent(message: String,
                                                file: StaticString = #filePath, line: UInt = #line) {
        // The original editor mounts this field only for a nonempty draft.
        // Require the real preview to stay mounted so a missing screen cannot
        // satisfy this negative assertion. A later valid action must create the
        // same identified field with the exact marker, using previewDraft().
        let screen = item("hanlin-agent-home-preview-screen")
        let home = item("hanlin-agent-home")
        let draft = item("hanlin-agent-home-preview-draft")
        XCTAssertTrue(screen.exists, "The original preview must be mounted.", file: file, line: line)
        XCTAssertTrue(home.exists, "The original Home must be mounted.", file: file, line: line)
        XCTAssertFalse(draft.exists, message, file: file, line: line)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            draft.exists || !screen.exists || !home.exists
        }, object: app)
        changed.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 1), .completed,
                       message, file: file, line: line)
    }

    private func waitForLandscape() -> Bool {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width > self.app.frame.height
        }, object: app)
        return XCTWaiter.wait(for: [changed], timeout: 10) == .completed
    }

    private func waitForPortrait() -> Bool {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.height > self.app.frame.width
        }, object: app)
        return XCTWaiter.wait(for: [changed], timeout: 10) == .completed
    }

    private func openModels() {
        let settingsList = item("hanlin-settings-list")
        if !settingsList.exists {
            let settings = app.buttons["hanlin-settings-tab"].firstMatch
            let history = app.buttons["hanlin-history-open"].firstMatch
            let showSidebar = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
            )).firstMatch
            let route = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                [settings, history, showSidebar].contains {
                    $0.exists && $0.isEnabled && $0.isHittable
                }
            }, object: app)
            let ready = XCTWaiter.wait(for: [route], timeout: 15)
            XCTAssertEqual(ready, .completed, "The original Settings or sidebar reveal must be reachable.")
            guard ready == .completed else { return }
            if !(settings.exists && settings.isHittable) {
                if history.exists && history.isHittable { tap(history) }
                else { tap(showSidebar) }
            }
            tap(settings)
        }
        XCTAssertTrue(settingsList.waitForExistence(timeout: 10))
        let models = item("hanlin-models-tab")
        reveal(models, in: "hanlin-settings-list")
        tap(models)
        XCTAssertTrue(item("hanlin-models-list").waitForExistence(timeout: 10))
    }

    private func openEditAgent(id: UUID, language: Language) {
        let identity = app.segmentedControls["hanlin-models-identity-picker"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 10))
        let named = identity.buttons["hanlin-models-identity-agent"].firstMatch
        let option = named.exists ? named : identity.buttons[language.agentTitle].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertEqual(option.label, language.agentTitle)
        tap(option)
        let suffix = id.uuidString.lowercased()
        // The row identifier is inherited by decorative descendants. Scope the
        // native title to this fixture's original UUID-bound scroll view.
        let row = app.scrollViews["hanlin-model-row-" + suffix]
            .staticTexts["Presentation Preview Agent"].firstMatch
        reveal(row, in: "hanlin-models-list")
        if language == .hebrew { row.swipeLeft() }
        else { row.swipeRight() }
        tap(app.buttons["hanlin-model-edit-" + suffix].firstMatch)
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForExistence(timeout: 10))
    }

    private func openConfiguration() {
        let configuration = item("hanlin-agent-configuration")
        reveal(configuration, in: "hanlin-agent-edit-form")
        tap(configuration)
        XCTAssertTrue(item("hanlin-agent-configuration-form").waitForExistence(timeout: 10))
    }

    private func item(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func assertValue(_ target: XCUIElement, equals expected: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expected), object: target)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed,
                       "The original native control must retain its exact value.",
                       file: file, line: line)
    }

    private func tap(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let reachable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            target.exists && target.isEnabled && target.isHittable
        }, object: target)
        let result = XCTWaiter.wait(for: [reachable], timeout: 10)
        XCTAssertEqual(result, .completed, "Actual control is not reachable: " + target.identifier,
                       file: file, line: line)
        guard result == .completed else { return }
        target.tap()
    }

    private func reveal(_ target: XCUIElement, in identifier: String, requiresHit: Bool = true,
                        file: StaticString = #filePath, line: UInt = #line) {
        let container = item(identifier)
        XCTAssertTrue(container.waitForExistence(timeout: 10), "Missing original container: " + identifier,
                      file: file, line: line)
        for attempt in 0..<14 {
            let frame = container.frame
            var visible = frame.intersection(app.frame)
            guard frame.width.isFinite, frame.height.isFinite,
                  !visible.isNull, !visible.isEmpty, frame.height > 0 else { break }
            for bar in app.navigationBars.allElementsBoundByIndex where bar.frame.intersects(visible) {
                if bar.frame.minY < visible.midY {
                    let top = min(visible.maxY, max(visible.minY, bar.frame.maxY))
                    visible = CGRect(x: visible.minX, y: top, width: visible.width, height: visible.maxY - top)
                }
            }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists && keyboard.frame.intersects(visible) {
                visible.size.height = max(0, min(visible.maxY, keyboard.frame.minY) - visible.minY)
            }
            guard visible.height > 30 else { break }
            let targetFrame = target.exists ? target.frame : .null
            if target.exists {
                if requiresHit && target.isHittable { return }
                if !requiresHit && !targetFrame.isNull && !targetFrame.isEmpty
                    && visible.contains(CGPoint(x: targetFrame.midX, y: targetFrame.midY)) { return }
            }
            let above = !targetFrame.isNull && !targetFrame.isEmpty && targetFrame.midY.isFinite
                ? targetFrame.midY < visible.midY : attempt >= 7
            let low = (visible.minY + visible.height * 0.25 - frame.minY) / frame.height
            let high = (visible.minY + visible.height * 0.8 - frame.minY) / frame.height
            let start = container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? low : high))
            let end = container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? high : low))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "unreachable-" + target.identifier
        tree.lifetime = .keepAlways
        add(tree)
        XCTFail("Original control is not visible: " + target.identifier, file: file, line: line)
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
