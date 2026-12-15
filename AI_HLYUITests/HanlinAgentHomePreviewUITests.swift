import UIKit
import XCTest

/// Uses the original metadata-only agent fixture, editor, Home and native OpenUI.
/// No transport/provider fixture is enabled and no production agent edit is saved.
/// The editor's existing catalog preparation is outside the Home preview boundary;
/// SDK mounted tests separately verify the renderer's actual effect/callback counts.
@MainActor
final class HanlinAgentHomePreviewUITests: XCTestCase {
    private let app = XCUIApplication()
    private var originalOrientation: UIDeviceOrientation?

    private enum Language: Equatable {
        case english, hebrew

        var code: String { self == .english ? "en" : "he" }
        var locale: String { self == .english ? "en_US" : "he_IL" }
        var agentTitle: String { self == .english ? "Agent" : "סוכן" }
        var previewTitle: String {
            self == .english ? "Preview home" : "תצוגה מקדימה של דף הבית"
        }
        var interactivePage: String {
            self == .english ? "Interactive page" : "דף אינטראקטיבי"
        }
        var miniApp: String { self == .english ? "MiniApp" : "מיני־אפליקציה" }
        var workflows: String { self == .english ? "Workflows" : "תהליכי עבודה" }
        var conditionalGreeting: String {
            self == .english ? "Conditional greeting" : "ברכה לפי תנאי"
        }
        var editWorkflow: String {
            self == .english ? "Edit workflow" : "עריכת תהליך"
        }
        var previewNotice: String {
            self == .english
                ? "External actions are unavailable in preview."
                : "פעולות חיצוניות אינן זמינות בתצוגה המקדימה."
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

    func testOriginalHomePreviewKeepsLocalFormsAndBlocksExternalActionsInEnglish() throws {
        try exerciseOriginalHome(language: .english)
    }

    func testOriginalHomePreviewKeepsLocalFormsAndBlocksExternalActionsInHebrew() throws {
        try exerciseOriginalHome(language: .hebrew)
    }

    private func exerciseOriginalHome(language: Language) throws {
        let fixtureID = UUID()
        let marker = "HOME_PREVIEW_LOCAL_ONLY_" + String(fixtureID.uuidString.prefix(8))
        let retainedDraft = marker + " טיוטה local"
        let source = """
        $previewValue = "3"
        field = Input("homePreviewValue", "Preview value", "text", null, $previewValue)
        draft = Button("Use preview draft", @ToAssistant("\(marker)"))
        external = Button("Open preview source", @OpenUrl("https://example.com/hanlin-home-preview"))
        root = Stack([TextContent("Value: " + $previewValue), field, Buttons([draft, external]), TextContent("[Preview source](https://example.com/hanlin-home-preview)")])
        """
        launch(fixtureID: fixtureID, language: language)
        openModels()
        openEditAgent(id: fixtureID, language: language)
        openConfiguration()

        // Create a real existing workflow example in this editor's unsaved draft.
        // Never navigate to its run screen or execute a step.
        addLocalWorkflow(language: language)
        selectHomeKind(language.interactivePage)
        let sourceEditor = app.textViews["hanlin-agent-home-source"].firstMatch
        reveal(sourceEditor, in: "hanlin-agent-configuration-form")
        tap(sourceEditor)
        XCTAssertEqual(sourceEditor.value as? String, "")
        sourceEditor.typeText(source)
        assertValue(sourceEditor, equals: source)
        openPreview(language: language)

        let field = app.textFields["openui-native-Input-homePreviewValue"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 30),
                      "The original bundled native OpenUI renderer must mount the supplied program.")
        reveal(field, in: "hanlin-agent-home-preview-screen")
        XCTAssertTrue(field.isEnabled, "Local preview must retain real form editing.")
        assertValue(field, equals: "3")
        tap(field)
        field.typeText(XCUIKeyboardKey.delete.rawValue + "7")
        assertValue(field, equals: "7")
        XCTAssertTrue(app.staticTexts["Value: 7"].firstMatch.waitForExistence(timeout: 10),
                      "The original evaluator must publish the changed local form state.")

        let continuation = app.buttons["Use preview draft"].firstMatch
        reveal(continuation, in: "hanlin-agent-home-preview-screen")
        XCTAssertTrue(continuation.isEnabled)
        tap(continuation)
        let draft = previewDraft()
        reveal(draft, in: "hanlin-agent-home-preview-screen")
        assertValue(draft, equals: marker)
        tap(draft)
        draft.typeText(" טיוטה local")
        assertValue(draft, equals: retainedDraft)

        // A second real input delta must not submit or replace the local draft.
        reveal(field, in: "hanlin-agent-home-preview-screen")
        tap(field)
        field.typeText(XCUIKeyboardKey.delete.rawValue + "8")
        assertValue(field, equals: "8")
        XCTAssertTrue(app.staticTexts["Value: 8"].firstMatch.waitForExistence(timeout: 10))
        assertValue(draft, equals: retainedDraft)

        let external = app.buttons["Open preview source"].firstMatch
        reveal(external, in: "hanlin-agent-home-preview-screen", requiresHit: false)
        XCTAssertFalse(external.isEnabled,
                       "The original @OpenUrl control must be visibly disabled in preview.")
        let linkLabel = app.staticTexts["Preview source"].firstMatch
        reveal(linkLabel, in: "hanlin-agent-home-preview-screen", requiresHit: false)
        XCTAssertTrue(linkLabel.exists, "Keep the original Markdown link's visible label.")
        XCTAssertFalse(app.links["Preview source"].firstMatch.exists,
                       "Preview Markdown must expose readable text without an actionable URL link.")
        assertWorkflowDisabled()
        XCTAssertEqual(app.state, .runningForeground)
        screenshot(language.code + "-home-openui-local-draft-disabled-actions")

        // Re-entering preview rebuilds its ephemeral form store, while the editor
        // retains its own unsaved preview draft. Neither is a conversation message.
        leavePreview(language: language)
        openPreview(language: language)
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        assertValue(field, equals: "3")
        assertValue(previewDraft(), equals: retainedDraft)
        assertWorkflowDisabled()
        screenshot(language.code + "-home-reopened-local-state")
        leavePreview(language: language)

        selectHomeKind(language.miniApp)
        openPreview(language: language)
        let launch = item("hanlin-agent-home-launch")
        reveal(launch, in: "hanlin-agent-home-preview-screen", requiresHit: false)
        XCTAssertFalse(launch.isEnabled,
                       "Preview must disable the original MiniApp launch even before an app is selected.")
        XCTAssertFalse(field.exists)
        assertWorkflowDisabled()
        assertValue(previewDraft(), equals: retainedDraft)
        screenshot(language.code + "-home-miniapp-workflow-disabled")
        leavePreview(language: language)

        tap(item("hanlin-agent-configuration-done"))
        tap(item("hanlin-agent-edit-cancel"))
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))

        // Read the original saved row again: cancelling must leave its default
        // Home, empty workflow library, and preview-only draft unchanged on disk.
        openEditAgent(id: fixtureID, language: language)
        openConfiguration()
        openPreview(language: language)
        XCTAssertFalse(field.exists)
        XCTAssertFalse(item("hanlin-agent-home-launch").exists)
        XCTAssertFalse(item("hanlin-agent-home-workflows").exists)
        XCTAssertFalse(item("hanlin-agent-home-preview-draft").exists)
        screenshot(language.code + "-home-cancel-restores-original-profile")
        leavePreview(language: language)
        tap(item("hanlin-agent-configuration-done"))
        tap(item("hanlin-agent-edit-cancel"))
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 10))
    }

    private func launch(fixtureID: UUID, language: Language) {
        // This metadata-only fixture requires DEBUG or HANLIN_TESTING in the
        // original simulator app. A Release build that ignores it is not proof.
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = fixtureID.uuidString
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launch()
    }

    private func addLocalWorkflow(language: Language) {
        let library = item("hanlin-agent-workflow-library")
        reveal(library, in: "hanlin-agent-configuration-form")
        tap(library)
        XCTAssertTrue(app.navigationBars[language.workflows].waitForExistence(timeout: 10))
        let create = item("hanlin-workflow-create")
        for _ in 0..<6 {
            if create.exists && create.isHittable { break }
            app.swipeUp()
        }
        tap(create)
        tap(app.buttons[language.conditionalGreeting].firstMatch)
        XCTAssertTrue(app.navigationBars[language.editWorkflow].waitForExistence(timeout: 10))
        tap(item("hanlin-workflow-apply"))
        XCTAssertTrue(item("hanlin-workflow-apply").waitForNonExistence(timeout: 10))
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-workflow-edit-"
        )).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains(language.conditionalGreeting))
        let identifier = String(row.identifier.dropFirst("hanlin-workflow-edit-".count))
        XCTAssertNotNil(UUID(uuidString: identifier), "Use an actual local workflow definition.")
        tap(app.navigationBars[language.workflows].buttons.firstMatch)
        XCTAssertTrue(item("hanlin-agent-configuration-done").waitForExistence(timeout: 10))
    }

    private func selectHomeKind(_ title: String) {
        let picker = item("hanlin-agent-home-kind")
        reveal(picker, in: "hanlin-agent-configuration-form")
        tap(picker)
        tap(app.buttons[title].firstMatch)
    }

    private func openPreview(language: Language) {
        let preview = item("hanlin-agent-home-preview-open")
        reveal(preview, in: "hanlin-agent-configuration-form")
        tap(preview)
        XCTAssertTrue(item("hanlin-agent-home-preview-screen").waitForExistence(timeout: 10),
                      "The actual PRO02-owned editor mode/AX hook is required.")
        XCTAssertTrue(item("hanlin-agent-home").waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars[language.previewTitle].exists)
        let notice = item("hanlin-agent-home-preview-notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertEqual(notice.label, language.previewNotice)
    }

    private func leavePreview(language: Language) {
        let bar = app.navigationBars[language.previewTitle].firstMatch
        let back = bar.buttons.matching(NSPredicate(
            format: "identifier != %@", "hanlin-agent-configuration-done"
        ))
        XCTAssertEqual(back.count, 1, "Use the original preview's navigation Back control.")
        tap(back.firstMatch)
        XCTAssertTrue(item("hanlin-agent-home-preview-screen").waitForNonExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-configuration-done").exists)
    }

    private func previewDraft() -> XCUIElement {
        let textView = app.textViews["hanlin-agent-home-preview-draft"].firstMatch
        let textField = app.textFields["hanlin-agent-home-preview-draft"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            textView.exists || textField.exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed,
                       "Use the original editor's actual native local-draft field.")
        return textView.exists ? textView : textField
    }

    private func assertWorkflowDisabled() {
        let workflow = item("hanlin-agent-home-workflows")
        reveal(workflow, in: "hanlin-agent-home-preview-screen", requiresHit: false)
        XCTAssertFalse(workflow.isEnabled)
        XCTAssertFalse(item("hanlin-workflow-run-start").exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-workflow-run-definition-"
        )).firstMatch.exists)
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
        let row = item("hanlin-model-row-" + suffix)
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
