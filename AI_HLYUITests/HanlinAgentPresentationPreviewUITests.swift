import UIKit
import XCTest

/// Exercises the original Add/Edit Agent screens and their canonical preview.
/// The fixture seeds real metadata in the existing isolated store, with no AI provider.
@MainActor
final class HanlinAgentPresentationPreviewUITests: XCTestCase {
    private let app = XCUIApplication()
    private var originalOrientation: UIDeviceOrientation?

    private enum Language: Equatable {
        case english
        case hebrew

        var code: String { self == .english ? "en" : "he" }
        var locale: String { self == .english ? "en_US" : "he_IL" }
        var agentTitle: String { self == .english ? "Agent" : "סוכן" }
        var previewTitle: String {
            self == .english ? "Preview chat" : "תצוגה מקדימה של הצ׳אט"
        }
        var sourceTitle: String {
            self == .english ? "Sample source" : "מקור לדוגמה"
        }
        var collapseActivity: String {
            self == .english ? "Collapse sample activity" : "צמצום הפעילות לדוגמה"
        }
        var expandActivity: String {
            self == .english ? "Expand sample activity" : "הרחבת הפעילות לדוגמה"
        }
    }

    private enum Shell: Equatable {
        case standard
        case research

        var suffix: String { self == .standard ? "standard" : "research" }
        func pickerTitle(in language: Language) -> String {
            switch (self, language) {
            case (.standard, .english): "Standard conversation"
            case (.standard, .hebrew): "שיחה רגילה"
            case (.research, .english): "Research conversation"
            case (.research, .hebrew): "שיחת מחקר"
            }
        }
    }

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        let orientation = XCUIDevice.shared.orientation
        if [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight].contains(orientation) {
            originalOrientation = orientation
        }
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        app.terminate()
        if let originalOrientation { XCUIDevice.shared.orientation = originalOrientation }
    }

    func testAddAgentStandardPreviewInEnglish() throws {
        try exerciseOriginalPreview(shell: .standard, language: .english)
    }

    func testEditAgentResearchPreviewInEnglish() throws {
        try exerciseOriginalPreview(shell: .research, language: .english)
    }

    func testAddAgentStandardPreviewInHebrew() throws {
        try exerciseOriginalPreview(shell: .standard, language: .hebrew)
    }

    func testEditAgentResearchPreviewInHebrew() throws {
        try exerciseOriginalPreview(shell: .research, language: .hebrew)
    }

    private func exerciseOriginalPreview(shell: Shell, language: Language) throws {
        let fixtureID = UUID()
        let marker = "טיוטה Preview 123 " + String(fixtureID.uuidString.prefix(8))
        let artifactPrefix = shell.suffix + "-" + language.code
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = fixtureID.uuidString
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launch()

        openModels()
        if shell == .standard {
            openAddAgent(name: "Preview Draft " + String(fixtureID.uuidString.prefix(8)))
        } else {
            openEditAgent(id: fixtureID, language: language)
        }
        openConfiguration(from: shell == .standard ? "hanlin-agent-add-form" : "hanlin-agent-edit-form")
        let picker = item("hanlin-agent-presentation-picker")
        reveal(picker, in: "hanlin-agent-configuration-form")
        tap(picker)
        tap(app.buttons[shell.pickerTitle(in: language)].firstMatch)
        openPreview(shell: shell, language: language)

        let editor = previewEditor()
        tap(editor)
        editor.typeText(marker)
        assertDraft(marker)
        // The actual Morph onOpen dismisses the keyboard without replacing the draft.
        openControls()
        closeControls()
        assertDraft(marker)

        let activity = item("hanlin-agent-preview-activity")
        let activityDetail = item("hanlin-agent-preview-activity-detail")
        reveal(activity, in: "hanlin-agent-preview-transcript")
        XCTAssertTrue(activityDetail.exists, "Active sample activity starts expanded.")
        XCTAssertEqual(activity.label, language.collapseActivity)
        tap(activity)
        XCTAssertTrue(activityDetail.waitForNonExistence(timeout: 5))
        XCTAssertEqual(activity.label, language.expandActivity)
        tap(activity)
        XCTAssertTrue(activityDetail.waitForExistence(timeout: 5))

        openControls()
        let active = app.switches["hanlin-agent-preview-activity-toggle"].firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        XCTAssertTrue(try switchValue(active), "This is the original active sample control.")
        tap(active)
        assertSwitch(active, equals: false)
        XCTAssertTrue(activityDetail.waitForNonExistence(timeout: 5),
                      "Completing activity must collapse its details automatically.")
        closeControls()
        reveal(activity, in: "hanlin-agent-preview-transcript")
        XCTAssertEqual(activity.label, language.expandActivity)
        assertDraft(marker)
        screenshot(artifactPrefix + "-activity-completed")

        openControls()
        tap(active)
        assertSwitch(active, equals: true)
        XCTAssertTrue(activityDetail.waitForExistence(timeout: 5),
                      "Returning to active activity must expand its details.")
        tap(item("hanlin-agent-preview-appearance"))
        tap(item("hanlin-agent-preview-controls-back"))
        closeControls()
        assertDraft(marker)

        tap(item("hanlin-agent-preview-sources"))
        let sources = item("hanlin-scoped-sources")
        let sourceRow = app.buttons["hanlin-source-hanlin-agent-preview-source"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 10))
        XCTAssertTrue(sourceRow.waitForExistence(timeout: 5))
        XCTAssertTrue(sourceRow.isHittable)
        recordGeometry(artifactPrefix + "-sources-geometry", editor: editor, sources: sources)
        if shell == .research && UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(editor.isHittable,
                          "The qualified regular iPad inspector must keep the original composer usable.")
        }
        screenshot(artifactPrefix + "-sources")
        tap(sourceRow)
        let sourceDetail = item("hanlin-agent-preview-source-detail")
        XCTAssertTrue(sourceDetail.waitForExistence(timeout: 10),
                      "The original source row must open detail, including compact Research inspection.")
        screenshot(artifactPrefix + "-source-detail")
        let sourceBar = app.navigationBars[language.sourceTitle].firstMatch
        XCTAssertTrue(sourceBar.waitForExistence(timeout: 5))
        XCTAssertEqual(sourceBar.buttons.count, 1, "Use the real source-detail Done control.")
        tap(sourceBar.buttons.firstMatch)
        XCTAssertTrue(sourceDetail.waitForNonExistence(timeout: 10))
        // Research keeps its inspector; standard sources may return to the list
        // or dismiss the outer sheet when its selected item changes.
        if sources.exists { tap(item("hanlin-sources-close")) }
        XCTAssertTrue(sources.waitForNonExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-presentation-preview-screen").exists)
        assertDraft(marker)

        tap(editor)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10),
                      "This acceptance requires the real software keyboard.")
        let portrait = app.frame
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width > self.app.frame.height
                && abs(self.app.frame.width - portrait.width) > 40
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 15), .completed)
        assertDraft(marker)
        assertEditorAboveKeyboard(editor, keyboard: keyboard)
        recordGeometry(artifactPrefix + "-landscape-geometry", editor: editor, sources: nil)
        screenshot(artifactPrefix + "-landscape-keyboard")
        XCUIDevice.shared.orientation = .portrait
        let returned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.height > self.app.frame.width
                && abs(self.app.frame.width - portrait.width) < 10
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [returned], timeout: 15), .completed)
        assertDraft(marker)

        tap(item("hanlin-agent-preview-add-message"))
        let localMessage = item("hanlin-agent-preview-local-message")
        reveal(localMessage, in: "hanlin-agent-preview-transcript")
        XCTAssertTrue(localMessage.exists)
        XCTAssertTrue(app.staticTexts[marker].firstMatch.exists,
                      "Only the original preview bubble should show the locally added text.")
        XCTAssertFalse(item("hanlin-agent-preview-add-message").isEnabled,
                       "Adding to preview clears the real composer draft.")
        openControls()
        tap(item("hanlin-agent-preview-reset"))
        closeControls()
        XCTAssertTrue(localMessage.waitForNonExistence(timeout: 5))
        XCTAssertFalse(item("hanlin-agent-preview-add-message").isEnabled)
        reveal(activity, in: "hanlin-agent-preview-transcript")
        XCTAssertTrue(activityDetail.exists)
        XCTAssertEqual(activity.label, language.collapseActivity)
        screenshot(artifactPrefix + "-reset")

        leavePreview(language: language)
        tap(item("hanlin-agent-configuration-done"))
        if shell == .standard {
            let discard = item("hanlin-agent-add-discard-draft")
            reveal(discard, in: "hanlin-agent-add-form")
            tap(discard)
            XCTAssertTrue(item("hanlin-agent-add-form").waitForNonExistence(timeout: 10))
            XCTAssertTrue(item("hanlin-models-list").exists)
        } else {
            tap(item("hanlin-agent-edit-cancel"))
            XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))
            // The preview's Research selection was only an edit draft.
            // Reopen the real row and observe its unchanged default Standard profile.
            openEditAgent(id: fixtureID, language: language)
            openConfiguration(from: "hanlin-agent-edit-form")
            openPreview(shell: .standard, language: language)
            XCTAssertFalse(item("hanlin-agent-preview-local-message").exists)
            leavePreview(language: language)
            tap(item("hanlin-agent-configuration-done"))
            tap(item("hanlin-agent-edit-cancel"))
            XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))
        }
    }

    private func openModels() {
        let settingsList = item("hanlin-settings-list")
        if !settingsList.exists {
            let settings = app.buttons["hanlin-settings-tab"].firstMatch
            let history = app.buttons["hanlin-history-open"].firstMatch
            // Use the original native Show control; ToggleSidebar also matches Hide.
            let showSidebar = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
            )).firstMatch
            let route = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                [settings, history, showSidebar].contains {
                    $0.exists && $0.isEnabled && $0.isHittable
                }
            }, object: app)
            let ready = XCTWaiter.wait(for: [route], timeout: 15)
            XCTAssertEqual(ready, .completed, "The original Settings or sidebar reveal control must be reachable.")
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

    private func openAddAgent(name: String) {
        tap(item("hanlin-models-add-menu"))
        tap(item("hanlin-models-add-agent"))
        let form = item("hanlin-agent-add-form")
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        let nameField = app.textFields["hanlin-agent-editor-name"].firstMatch
        reveal(nameField, in: "hanlin-agent-add-form")
        tap(nameField)
        nameField.typeText(name)
        let basePicker = item("hanlin-agent-base-model-picker")
        reveal(basePicker, in: "hanlin-agent-add-form")
        tap(basePicker)
        tap(app.buttons["Presentation Preview Base"].firstMatch)
    }

    private func openEditAgent(id: UUID, language: Language) {
        let identity = app.segmentedControls["hanlin-models-identity-picker"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 10))
        let identifiedOption = identity.buttons["hanlin-models-identity-agent"].firstMatch
        let agentOption = identifiedOption.exists
            ? identifiedOption : identity.buttons[language.agentTitle].firstMatch
        XCTAssertTrue(agentOption.waitForExistence(timeout: 5))
        XCTAssertEqual(agentOption.label, language.agentTitle)
        tap(agentOption)
        let suffix = id.uuidString.lowercased()
        let row = item("hanlin-model-row-" + suffix)
        reveal(row, in: "hanlin-models-list")
        // The production action is on the logical leading edge in both locales.
        if language == .hebrew { row.swipeLeft() }
        else { row.swipeRight() }
        tap(app.buttons["hanlin-model-edit-" + suffix].firstMatch)
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForExistence(timeout: 10))
    }

    private func openConfiguration(from form: String) {
        let configuration = item("hanlin-agent-configuration")
        reveal(configuration, in: form)
        tap(configuration)
        XCTAssertTrue(item("hanlin-agent-configuration-form").waitForExistence(timeout: 10),
                      "PRO02's original editor hook/form identifier is an explicit integration prerequisite.")
    }

    private func openPreview(shell: Shell, language: Language) {
        let preview = item("hanlin-agent-presentation-preview")
        reveal(preview, in: "hanlin-agent-configuration-form")
        tap(preview)
        XCTAssertTrue(item("hanlin-agent-presentation-preview-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-preview-" + shell.suffix + "-shell").exists)
        XCTAssertFalse(item("hanlin-agent-presentation-preview-unavailable").exists)
        XCTAssertTrue(app.navigationBars[language.previewTitle].firstMatch.exists)
    }

    private func leavePreview(language: Language) {
        let bar = app.navigationBars[language.previewTitle].firstMatch
        let back = bar.buttons.matching(NSPredicate(
            format: "identifier != %@", "hanlin-agent-preview-sources"
        ))
        XCTAssertEqual(back.count, 1, "Use the original unambiguous navigation Back control.")
        tap(back.firstMatch)
        XCTAssertTrue(item("hanlin-agent-presentation-preview-screen").waitForNonExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-configuration-done").exists)
    }

    private func openControls() {
        tap(item("hanlin-composer-general-menu"))
        XCTAssertTrue(item("morphing-action-panel").waitForExistence(timeout: 5))
        XCTAssertTrue(item("hanlin-agent-preview-activity-toggle").exists)
    }

    private func closeControls() {
        let close = item("composer-toolbar-close")
        tap(close)
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !close.exists || !close.isHittable
        }, object: close)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
    }

    private func previewEditor() -> XCUIElement {
        let named = app.textViews["hanlin-agent-preview-input"].firstMatch
        if named.waitForExistence(timeout: 5) { return named }
        let container = item("hanlin-agent-preview-input")
        XCTAssertTrue(container.waitForExistence(timeout: 5))
        let native = container.descendants(matching: .textView).firstMatch
        XCTAssertTrue(native.waitForExistence(timeout: 5), "Use the actual native editor.")
        return native
    }

    private func assertDraft(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let editor = previewEditor()
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed,
                       "Preview controls must preserve the actual editor draft.", file: file, line: line)
    }

    private func switchValue(_ control: XCUIElement) throws -> Bool {
        let value = try XCTUnwrap(control.value as? String)
        switch value.lowercased() {
        case "1", "on", "true": return true
        case "0", "off", "false": return false
        default:
            XCTFail("The actual activity switch must expose its Boolean state: " + value)
            throw NSError(domain: "HanlinPreviewUIAcceptance", code: 1)
        }
    }

    private func assertSwitch(_ control: XCUIElement, equals expected: Bool) {
        let accepted = expected ? ["1", "on", "true"] : ["0", "off", "false"]
        let state = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let value = control.value as? String else { return false }
            return accepted.contains(value.lowercased())
        }, object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 5), .completed)
    }

    private func assertEditorAboveKeyboard(_ editor: XCUIElement, keyboard: XCUIElement) {
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            keyboard.exists && editor.exists && editor.isHittable
                && editor.frame.height > 0
                && editor.frame.maxY <= keyboard.frame.minY + 3
        }, object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 10), .completed,
                       "The original composer must remain above the real keyboard after rotation.")
    }

    private func item(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func tap(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let reachable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            target.exists && target.isHittable
        }, object: target)
        let result = XCTWaiter.wait(for: [reachable], timeout: 10)
        XCTAssertEqual(result, .completed, "Actual control is not reachable: " + target.identifier,
                       file: file, line: line)
        guard result == .completed else { return }
        target.tap()
    }

    private func reveal(_ target: XCUIElement, in identifier: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let container = item(identifier)
        XCTAssertTrue(container.waitForExistence(timeout: 10), "Missing original container: " + identifier,
                      file: file, line: line)
        for attempt in 0..<14 {
            if target.exists && target.isHittable { return }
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
        XCTFail("Original control is not reachable: " + target.identifier, file: file, line: line)
    }

    private func recordGeometry(_ name: String, editor: XCUIElement, sources: XCUIElement?) {
        let sourceFrame = sources.map { String(describing: $0.frame) } ?? "closed"
        let keyboard = app.keyboards.firstMatch
        let keyboardFrame = keyboard.exists ? String(describing: keyboard.frame) : "closed"
        let text = """
        app=\(app.frame)
        preview=\(item("hanlin-agent-presentation-preview-screen").frame)
        editor=\(editor.frame), hittable=\(editor.isHittable)
        sources=\(sourceFrame)
        keyboard=\(keyboardFrame)
        idiom=\(UIDevice.current.userInterfaceIdiom.rawValue)
        orientation=\(XCUIDevice.shared.orientation.rawValue)
        """
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
