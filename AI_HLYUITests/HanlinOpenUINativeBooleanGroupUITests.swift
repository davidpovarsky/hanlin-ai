import Foundation
import UIKit
import XCTest

/// Original Agent editor/Home preview and bundled native Toggle controls.
/// Native input/action/RTL screenshots are required on iPhone and iPad.
/// The source33 editor accessibility-hook and runner dependencies remain explicit.
@MainActor
final class HanlinOpenUINativeBooleanGroupUITests: XCTestCase {
    private let app = XCUIApplication()
    private let checkGroupID = "root/root/children/0/checks"
    private let switchGroupID = "root/root/children/1/switches"

    private enum Language: Equatable {
        case english, hebrew
        var code: String { self == .english ? "en" : "he" }
        var locale: String { self == .english ? "en_US" : "he_IL" }
        var agentTitle: String { self == .english ? "Agent" : "סוכן" }
        var previewTitle: String { self == .english ? "Preview home" : "תצוגה מקדימה של דף הבית" }
        var interactivePage: String { self == .english ? "Interactive page" : "דף אינטראקטיבי" }
    }

    func testOriginalBooleanGroupsInEnglish() throws {
        try exercise(language: .english)
    }

    func testOriginalBooleanGroupsInHebrew() throws {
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
        for (category, swiftUICategory) in [
            (UIContentSizeCategory.large, "large"),
            (.accessibilityExtraExtraExtraLarge, "accessibility5")
        ] {
            app.terminate()
            try exerciseSize(language: language, category: category, swiftUICategory: swiftUICategory)
        }
    }

    private func exerciseSize(language: Language, category: UIContentSizeCategory,
                              swiftUICategory: String) throws {
        XCUIDevice.shared.orientation = .portrait
        let fixtureID = UUID()
        let marker = "NATIVE_BOOLEANS_" + String(fixtureID.uuidString.prefix(8))
        let source = """
        $checks = {first: null, zero: false, removed: true}
        $switches = {first: null, zero: false, removed: true}
        cfirst = CheckBoxItem("ראשון First checkbox", "Checkbox first description", "first", true)
        csecond = CheckBoxItem("שני Second checkbox", "Untouched checkbox default", "second", true)
        czero = CheckBoxItem("False checkbox", "Stored false wins", "zero", true)
        cduplicateFirst = CheckBoxItem("First duplicate checkbox", "First duplicate description", "duplicate", true)
        cduplicateLast = CheckBoxItem("Last duplicate checkbox", "Last duplicate description", "duplicate", false)
        cempty = CheckBoxItem("Empty checkbox name", "Allowed empty name", "", true)
        checks = CheckBoxGroup("checks", [cfirst, csecond, czero, cduplicateFirst, cduplicateLast, cempty], null, $checks)
        sfirst = SwitchItem("ראשון First switch", "Switch first description", "first", true)
        ssecond = SwitchItem("שני Second switch", "Untouched switch default", "second", true)
        szero = SwitchItem("False switch", "Stored false wins", "zero", true)
        sduplicateFirst = SwitchItem("First duplicate switch", "First duplicate description", "duplicate", true)
        sduplicateLast = SwitchItem("Last duplicate switch", "Last duplicate description", "duplicate", false)
        sempty = SwitchItem("Empty switch name", "Allowed empty name", "", true)
        switches = SwitchGroup("switches", [sfirst, ssecond, szero, sduplicateFirst, sduplicateLast, sempty], "clear", $switches)
        submit = Button("Use boolean groups", @ToAssistant("\(marker)|" + $checks.first + "|" + $checks.second + "|" + $switches.first + "|" + $switches.second, {checks: $checks, switches: $switches}))
        buttons = Buttons([submit])
        root = Stack([checks, switches, buttons])
        """
        launch(fixtureID: fixtureID, language: language, category: category)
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
        try assertObservedDynamicType(category, swiftUICategory: swiftUICategory, isLandscape: false,
                                      name: language.code + "-" + swiftUICategory + "-native-boolean-mounted")

        for (type, nodeID, description) in [
            ("CheckBoxGroup", checkGroupID, "Checkbox first description"),
            ("SwitchGroup", switchGroupID, "Switch first description")
        ] {
            let first = toggle(type, nodeID: nodeID, index: 0)
            XCTAssertTrue(first.waitForExistence(timeout: 30))
            reveal(first, in: "hanlin-agent-home-preview-screen")
            assertValue(first, equals: "1") // Stored null falls through to true.
            XCTAssertTrue(first.label.contains(description) || first.staticTexts[description].exists,
                          "The supplied description must remain available through native accessibility.")
            for (index, expected) in [(1, "1"), (2, "0"), (3, "0"), (4, "0"), (5, "1")] {
                let control = toggle(type, nodeID: nodeID, index: index)
                reveal(control, in: "hanlin-agent-home-preview-screen")
                assertValue(control, equals: expected)
            }
            reveal(first, in: "hanlin-agent-home-preview-screen")
            tap(first)
            assertValue(first, equals: "0")
            let untouched = toggle(type, nodeID: nodeID, index: 1)
            reveal(untouched, in: "hanlin-agent-home-preview-screen")
            assertValue(untouched, equals: "1")
        }

        let submit = app.buttons["Use boolean groups"].firstMatch
        let expected = marker + "|false|true|false|true"
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        assertNoPreviewDraft()
        tap(submit)
        // The real original action evaluates the bound object after native
        // edits. Merely showing a default tick cannot satisfy this assertion.
        assertValue(previewDraft(), equals: expected)
        screenshot(language.code + "-" + category.rawValue + "-native-complete-boolean-action")

        let firstCheck = toggle("CheckBoxGroup", nodeID: checkGroupID, index: 0)
        let secondCheck = toggle("CheckBoxGroup", nodeID: checkGroupID, index: 1)
        reveal(firstCheck, in: "hanlin-agent-home-preview-screen")
        tap(firstCheck)
        reveal(secondCheck, in: "hanlin-agent-home-preview-screen")
        tap(secondCheck)
        assertValue(firstCheck, equals: "1")
        assertValue(secondCheck, equals: "0")
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        tap(submit)
        assertValue(previewDraft(), equals: marker + "|true|false|false|true")
        reveal(firstCheck, in: "hanlin-agent-home-preview-screen")
        tap(firstCheck)
        reveal(secondCheck, in: "hanlin-agent-home-preview-screen")
        tap(secondCheck)
        assertValue(firstCheck, equals: "0")
        assertValue(secondCheck, equals: "1")

        let duplicateFirst = toggle("CheckBoxGroup", nodeID: checkGroupID, index: 3)
        let duplicateLast = toggle("CheckBoxGroup", nodeID: checkGroupID, index: 4)
        reveal(duplicateFirst, in: "hanlin-agent-home-preview-screen")
        tap(duplicateFirst)
        assertValue(duplicateFirst, equals: "1")
        reveal(duplicateLast, in: "hanlin-agent-home-preview-screen")
        assertValue(duplicateLast, equals: "1")
        tap(duplicateLast)
        assertValue(duplicateLast, equals: "0")
        reveal(duplicateFirst, in: "hanlin-agent-home-preview-screen")
        assertValue(duplicateFirst, equals: "0")
        let emptyName = toggle("CheckBoxGroup", nodeID: checkGroupID, index: 5)
        reveal(emptyName, in: "hanlin-agent-home-preview-screen")
        tap(emptyName)
        assertValue(emptyName, equals: "0")
        reveal(submit, in: "hanlin-agent-home-preview-screen")
        tap(submit)
        assertValue(previewDraft(), equals: expected)

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForLandscape())
        reveal(secondCheck, in: "hanlin-agent-home-preview-screen")
        assertValue(secondCheck, equals: "1")
        reveal(emptyName, in: "hanlin-agent-home-preview-screen")
        assertValue(emptyName, equals: "0")
        assertValue(previewDraft(), equals: expected)
        try assertObservedDynamicType(category, swiftUICategory: swiftUICategory, isLandscape: true,
                                      name: language.code + "-" + swiftUICategory + "-native-boolean-landscape")
        screenshot(language.code + "-" + category.rawValue + "-native-boolean-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(waitForPortrait())
        let draft = previewDraft()
        reveal(draft, in: "hanlin-agent-home-preview-screen")
        tap(draft)
        draft.typeText(" טיוטה")
        assertValue(draft, equals: expected + " טיוטה")
        leavePreview(language: language)
        openPreview(language: language)
        reveal(firstCheck, in: "hanlin-agent-home-preview-screen")
        assertValue(firstCheck, equals: "1")
        reveal(duplicateFirst, in: "hanlin-agent-home-preview-screen")
        assertValue(duplicateFirst, equals: "0")
        reveal(duplicateLast, in: "hanlin-agent-home-preview-screen")
        assertValue(duplicateLast, equals: "0")
        reveal(emptyName, in: "hanlin-agent-home-preview-screen")
        assertValue(emptyName, equals: "1")
        assertValue(previewDraft(), equals: expected + " טיוטה")
        try assertObservedDynamicType(category, swiftUICategory: swiftUICategory, isLandscape: false,
                                      name: language.code + "-" + swiftUICategory + "-native-boolean-reopened")
        screenshot(language.code + "-" + category.rawValue + "-native-boolean-reopened-defaults")
        leavePreview(language: language)
        tap(item("hanlin-agent-configuration-done"))
        tap(item("hanlin-agent-edit-cancel"))
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))
    }

    private func toggle(_ type: String, nodeID: String, index: Int) -> XCUIElement {
        app.switches["openui-native-\(type)-\(nodeID)-item-\(index)"].firstMatch
    }

    private func launch(fixtureID: UUID, language: Language, category: UIContentSizeCategory) {
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale,
                               "-UIPreferredContentSizeCategoryName", category.rawValue]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] = "1"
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

    private struct DynamicTypeReadback: Decodable {
        let schema: Int
        let status: String
        let swiftUICategory: String
        let windowCategory: String
        let windowFrame: DynamicTypeWindowFrame
    }

    private struct DynamicTypeWindowFrame: Decodable {
        let x: Double
        let y: Double
        let width: Double
        let height: Double

        var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
        var isValid: Bool {
            [x, y, width, height].allSatisfy(\.isFinite) && width > 0 && height > 0
        }
    }

    private func assertObservedDynamicType(
        _ category: UIContentSizeCategory, swiftUICategory: String,
        isLandscape: Bool, name: String
    ) throws {
        let screen = item("hanlin-agent-home-preview-screen")
        let home = item("hanlin-agent-home")
        let probes = app.descendants(matching: .any).matching(identifier: "hanlin-dynamic-type-runtime")
        var matchedRaw: String?
        var lastRaw: String?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard screen.exists, home.exists, probes.count == 1,
                  let snapshot = try? probes.element(boundBy: 0).snapshot(),
                  let raw = snapshot.value as? String else { return false }
            lastRaw = raw
            guard let runtime = try? JSONDecoder().decode(DynamicTypeReadback.self, from: Data(raw.utf8)),
                  runtime.schema == 1, runtime.status == "ready",
                  runtime.windowCategory == category.rawValue,
                  runtime.swiftUICategory == swiftUICategory,
                  runtime.windowFrame.isValid else { return false }
            let window = runtime.windowFrame.rect
            let preview = screen.frame
            guard [preview.minX, preview.minY, preview.width, preview.height].allSatisfy(\.isFinite),
                  preview.width > 0, preview.height > 0,
                  window.insetBy(dx: -2, dy: -2).contains(preview),
                  isLandscape ? window.width > window.height : window.height > window.width,
                  screen.exists, home.exists else { return false }
            // Keep the actual fresh read, never a requested-category constant
            // or a snapshot captured before the original preview was presented.
            matchedRaw = raw
            return true
        }, object: app)
        let outcome = XCTWaiter.wait(for: [ready], timeout: 15)
        if outcome != .completed {
            if let lastRaw { attachDynamicTypeJSON(lastRaw, name: name + "-last-unmatched-runtime") }
            for index in 0..<min(probes.count, 4) {
                if let snapshot = try? probes.element(boundBy: index).snapshot(),
                   let raw = snapshot.value as? String {
                    attachDynamicTypeJSON(raw, name: name + "-unmatched-probe-\(index)")
                }
            }
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = name + "-missing-or-unmatched-runtime-hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        XCTAssertEqual(outcome, .completed,
                       "The mounted preview requires one actual probe with matching window and SwiftUI categories; launch arguments alone are not evidence.")
        let raw = try XCTUnwrap(matchedRaw,
                               "Missing, ambiguous, unmounted or mismatched Dynamic Type readback must fail.")
        attachDynamicTypeJSON(raw, name: name + "-runtime")
    }

    private func attachDynamicTypeJSON(_ raw: String, name: String) {
        let attachment = XCTAttachment(string: raw)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertNoPreviewDraft() {
        // The original editor mounts this field only after a nonempty draft
        // action. Absence is expected here; the exact field is required below
        // once the real valid action creates its draft.
        let screen = item("hanlin-agent-home-preview-screen")
        let home = item("hanlin-agent-home")
        let draft = item("hanlin-agent-home-preview-draft")
        XCTAssertTrue(screen.exists && home.exists,
                      "The original preview must remain mounted during the no-action observation.")
        XCTAssertFalse(draft.exists, "Boolean edits alone must not create a conversation draft.")
        let unexpected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            draft.exists || !screen.exists || !home.exists
        }, object: app)
        unexpected.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [unexpected], timeout: 1), .completed,
                       "The original preview stays mounted without a draft before the actual submit gesture.")
    }

    private func previewDraft() -> XCUIElement {
        let textView = app.textViews["hanlin-agent-home-preview-draft"].firstMatch
        let textField = app.textFields["hanlin-agent-home-preview-draft"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in textView.exists || textField.exists }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        return textView.exists ? textView : textField
    }

    private func assertRemainsValue(_ field: XCUIElement, equals expected: String, message: String) {
        assertValue(field, equals: expected)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", expected), object: field)
        changed.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 1), .completed, message)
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
