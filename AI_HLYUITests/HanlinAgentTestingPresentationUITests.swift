import Foundation
import UIKit
import XCTest

/// Drives the existing Add/Edit Agent, original app HostPreparation and original
/// acceptance URLProtocol. No replacement Host, Session, store or success fixture.
@MainActor
final class HanlinAgentTestingPresentationUITests: XCTestCase {
    private let app = XCUIApplication()
    private var orientation: UIDeviceOrientation = .unknown

    private enum Language {
        case english, hebrew
        var code: String { self == .english ? "en" : "he" }
        var locale: String { self == .english ? "en_US" : "he_IL" }
        var tests: String { self == .english ? "Agent tests" : "בדיקות סוכנים" }
        var suite: String { self == .english ? "Agent test suite" : "חבילת בדיקות לסוכן" }
        var environment: String { self == .english ? "Test environment" : "סביבת הבדיקה" }
        var fixture: String { self == .english ? "Original acceptance fixture" : "סביבת בדיקות הקבלה המקורית" }
        var reportedFixture: String { self == .english ? "Controlled fixture" : "נתוני בדיקה מבוקרים" }
        var passed: String { self == .english ? "Passed" : "עבר" }
        var save: String { self == .english ? "Save" : "שמירה" }
        var agents: String { self == .english ? "Agent" : "סוכן" }
    }

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        orientation = XCUIDevice.shared.orientation
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "final-original-agent-testing-state"
        attachment.lifetime = .keepAlways
        add(attachment)
        // This is the runner's owned fixture simulator, never a user's live account.
        app.terminate()
        if [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight].contains(orientation) {
            XCUIDevice.shared.orientation = orientation
        }
    }

    func testEnglishDraftRunsThroughOriginalPreparationAndKeepsItsDeclaration() throws {
        try exerciseDraft(language: .english)
    }

    func testHebrewDraftRunsThroughOriginalPreparationAndKeepsItsDeclaration() throws {
        try exerciseDraft(language: .hebrew)
    }

    func testNestedOriginalReportDoesNotCancelRunAndWholeSheetCloseJoinsIt() throws {
        launch(language: .english)
        openModels()
        let name = "Presentation cancellation " + UUID().uuidString
        openAddAgent(name: name)
        openTesting(from: "hanlin-agent-add-form")
        addCase(name: "Completed original case", prompt: "PROMPT_OBSERVE_ACCEPTANCE",
                expected: "OBSERVE_TURN_COMPLETE")
        let previousReportID = runAndOpenSingleReport()
        goBack(from: Language.english.suite)
        addCase(name: "Held original case", prompt: "START_DELAYED_RUN_A")
        reveal(item("hanlin-agent-testing-run"), in: "hanlin-agent-testing-workspace")
        tap(item("hanlin-agent-testing-run"))
        let stop = item("hanlin-agent-testing-stop")
        XCTAssertTrue(stop.waitForExistence(timeout: 30))
        XCTAssertTrue(item("hanlin-agent-testing-progress").exists)

        let previous = item(previousReportID)
        reveal(previous, in: "hanlin-agent-testing-workspace")
        tap(previous)
        XCTAssertTrue(item("hanlin-agent-testing-report-detail").waitForExistence(timeout: 10))
        screenshot("original-report-during-held-original-run")
        goBack(from: Language.english.suite)
        reveal(stop, in: "hanlin-agent-testing-workspace")
        XCTAssertTrue(stop.isEnabled && stop.isHittable,
                      "Nested report navigation must leave the same original held run active.")
        XCTAssertEqual(reportButtons.count, 1,
                       "The held fixture has not returned another completed report.")
        tap(item("hanlin-agent-testing-app-close"))
        XCTAssertTrue(item("hanlin-agent-testing-app-sheet").waitForNonExistence(timeout: 30),
                      "Closing must finish the original operation before dismissing this sheet.")
        XCTAssertTrue(item("hanlin-agent-configuration-form").exists)

        // Reopening is a distinct presentation; a retired task cannot repopulate it.
        reveal(item("hanlin-agent-testing-open"), in: "hanlin-agent-configuration-form")
        tap(item("hanlin-agent-testing-open"))
        XCTAssertTrue(item("hanlin-agent-testing-workspace").waitForExistence(timeout: 15))
        XCTAssertEqual(reportButtons.count, 0)
        XCTAssertFalse(item("hanlin-agent-testing-progress").exists)
        reveal(item("hanlin-agent-testing-run"), in: "hanlin-agent-testing-workspace")
        XCTAssertFalse(item("hanlin-agent-testing-run").isEnabled)
        closeTestingAndCheckDraft(name)
    }

    func testSavedOriginalHistoryIsSelectableAndKeepsConfigurationComparisonHonest() throws {
        launch(language: .english, includesSecondModel: true)
        openModels()
        let name = "Original history test " + UUID().uuidString
        openAddAgent(name: name)
        tap(app.buttons[Language.english.save].firstMatch)
        XCTAssertTrue(item("hanlin-agent-add-form").waitForNonExistence(timeout: 20))
        let identifier = try originalAgentIdentifier(named: name, language: .english)
        openEditAgent(identifier: identifier, language: .english)
        let base = item("hanlin-agent-edit-base-model-picker")
        reveal(base, in: "hanlin-agent-edit-form")
        tap(base)
        tap(app.buttons["GPT-4o Acceptance"].firstMatch)
        tap(app.buttons[Language.english.save].firstMatch)
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForNonExistence(timeout: 20))

        openEditAgent(identifier: identifier, language: .english)
        openTesting(from: "hanlin-agent-edit-form")
        let draft = app.switches["hanlin-agent-testing-variant-draft-r2"].firstMatch
        let saved = app.switches["hanlin-agent-testing-variant-saved-r1"].firstMatch
        reveal(draft, in: "hanlin-agent-testing-workspace")
        XCTAssertTrue(try switchValue(draft))
        reveal(saved, in: "hanlin-agent-testing-workspace")
        XCTAssertFalse(try switchValue(saved), "History requires explicit selection.")
        tap(saved)
        XCTAssertTrue(try switchValue(saved))
        addCase(name: "Same original test across versions", prompt: "PROMPT_OBSERVE_ACCEPTANCE",
                expected: "OBSERVE_TURN_COMPLETE")
        reveal(item("hanlin-agent-testing-run"), in: "hanlin-agent-testing-workspace")
        tap(item("hanlin-agent-testing-run"))
        XCTAssertTrue(reportButtons.firstMatch.waitForExistence(timeout: 60))
        reveal(reportButtons.firstMatch, in: "hanlin-agent-testing-workspace")
        tap(reportButtons.firstMatch)
        XCTAssertTrue(item("hanlin-agent-testing-report-detail").waitForExistence(timeout: 10))
        XCTAssertEqual(resultButtons.count, 2, "Current draft and real saved revision must both produce a row.")
        for result in resultButtons.allElementsBoundByIndex {
            XCTAssertTrue(result.label.contains(Language.english.passed),
                          "Both rows must retain their actual successful fixture result: " + result.label)
        }
        goBack(from: Language.english.suite)

        let compare = item("hanlin-agent-testing-compare")
        reveal(compare, in: "hanlin-agent-testing-workspace")
        tap(compare)
        tap(item("hanlin-agent-testing-before"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "saved-r1")).firstMatch)
        tap(item("hanlin-agent-testing-after"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "draft-r2")).firstMatch)
        XCTAssertTrue(item("hanlin-agent-testing-comparison-result").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Not comparable"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Configuration identity changed."].firstMatch.exists,
                      "Changing the actual base model must remain incomparable under the original comparison.")
        screenshot("original-history-and-configuration-comparison")
    }

    func testUnimportedFixtureDataRemainsAnOriginalBlockedPreparationWithoutSessionEvidence() throws {
        launch(language: .english)
        openModels()
        openAddAgent(name: "Original blocked fixture " + UUID().uuidString)
        openTesting(from: "hanlin-agent-add-form")
        addCase(name: "Unimported input", prompt: "PROMPT_OBSERVE_ACCEPTANCE",
                fixture: #"{"unimportedPath":"/not-an-authorized-file"}"#)
        _ = runAndOpenSingleReport()
        XCTAssertEqual(resultButtons.count, 1)
        let result = resultButtons.firstMatch
        XCTAssertTrue(result.label.contains("Blocked"))
        tap(result)
        let detail = item("hanlin-agent-testing-unprepared-observation")
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        XCTAssertTrue(detail.staticTexts["invalidDefinition"].firstMatch.exists,
                      "Retain the actual app preparation error for unsupported fixture data.")
        XCTAssertFalse(item("hanlin-agent-testing-observation").exists)
        XCTAssertFalse(item("hanlin-agent-testing-response").exists)
        XCTAssertTrue(detail.staticTexts[
            "No run was started for this row. Usage and execution evidence were not reported."
        ].firstMatch.exists)
        screenshot("original-unprepared-fixture-authority-rejection")
    }

    private func exerciseDraft(language: Language) throws {
        launch(language: language)
        openModels()
        let name = "Original testing draft " + UUID().uuidString
        openAddAgent(name: name)
        openTesting(from: "hanlin-agent-add-form")
        XCTAssertTrue(app.navigationBars[language.tests].firstMatch.exists)
        XCTAssertEqual(reportButtons.count, 0)
        XCTAssertFalse(item("hanlin-agent-testing-progress").exists)
        reveal(item("hanlin-agent-testing-run"), in: "hanlin-agent-testing-workspace")
        XCTAssertFalse(item("hanlin-agent-testing-run").isEnabled, "Opening the sheet does not invent a test or run it.")

        tap(item("hanlin-agent-testing-app-environment"))
        let environment = item("hanlin-agent-testing-app-environment-detail")
        XCTAssertTrue(environment.waitForExistence(timeout: 10))
        XCTAssertTrue(environment.staticTexts[language.fixture].firstMatch.exists)
        let build = item("hanlin-agent-testing-app-build")
        let buildText = build.label + " " + (build.value as? String ?? "")
            + " " + build.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
        XCTAssertTrue(buildText.contains("app-build:") && buildText.contains(";version=") && buildText.contains(";build="))
        XCTAssertFalse(buildText.contains("git-sha:"), "An app version is not a fabricated source commit.")
        XCTAssertTrue(item("hanlin-agent-testing-app-runtime").label.contains("simulator=true"))
        goBack(from: language.environment)

        let caseName = "Original case " + UUID().uuidString
        addCase(name: caseName, prompt: "PROMPT_OBSERVE_ACCEPTANCE", expected: "OBSERVE_TURN_COMPLETE")
        _ = runAndOpenSingleReport()
        XCTAssertEqual(resultButtons.count, 1)
        let row = resultButtons.firstMatch
        XCTAssertTrue(row.label.contains(language.passed))
        tap(row)
        let observation = item("hanlin-agent-testing-observation")
        XCTAssertTrue(observation.waitForExistence(timeout: 10))
        XCTAssertFalse(item("hanlin-agent-testing-unprepared-observation").exists)
        XCTAssertTrue(observation.staticTexts[language.reportedFixture].firstMatch.exists)
        let response = item("hanlin-agent-testing-response")
        reveal(response, in: "hanlin-agent-testing-observation")
        let expected = "OBSERVE_TURN_COMPLETE"
        let hasExactResponse = response.label == expected || response.value as? String == expected
            || response.descendants(matching: .any).matching(NSPredicate(
                format: "label == %@ OR value == %@", expected, expected
            )).firstMatch.exists
        XCTAssertTrue(hasExactResponse, "The response must come from the original provider/parser/Session path.")
        screenshot("original-agent-testing-" + language.code + "-response")
        goBack(from: caseName)
        goBack(from: language.suite)
        closeTestingAndCheckDraft(name)
    }

    private func launch(language: Language, includesSecondModel: Bool = false) {
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_AGENT_PRESENTATION_PREVIEW_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = includesSecondModel ? "1" : "0"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
    }

    private func openModels() {
        let settings = app.buttons["hanlin-settings-tab"].firstMatch
        let history = app.buttons["hanlin-history-open"].firstMatch
        let show = app.navigationBars.buttons.matching(NSPredicate(
            format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
        )).firstMatch
        let route = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            [settings, history, show].contains { $0.exists && $0.isEnabled && $0.isHittable }
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [route], timeout: 20), .completed)
        if !(settings.exists && settings.isHittable) {
            tap(history.exists && history.isHittable ? history : show)
        }
        tap(settings)
        XCTAssertTrue(item("hanlin-settings-list").waitForExistence(timeout: 10))
        let models = item("hanlin-models-tab")
        reveal(models, in: "hanlin-settings-list")
        tap(models)
        XCTAssertTrue(item("hanlin-models-list").waitForExistence(timeout: 10))
    }

    private func openAddAgent(name: String) {
        tap(item("hanlin-models-add-menu"))
        tap(item("hanlin-models-add-agent"))
        XCTAssertTrue(item("hanlin-agent-add-form").waitForExistence(timeout: 10))
        let field = app.textFields["hanlin-agent-editor-name"].firstMatch
        reveal(field, in: "hanlin-agent-add-form")
        tap(field)
        field.typeText(name)
        let picker = item("hanlin-agent-base-model-picker")
        reveal(picker, in: "hanlin-agent-add-form")
        tap(picker)
        tap(app.buttons["Agent Acceptance"].firstMatch)
    }

    private func originalAgentIdentifier(named name: String, language: Language) throws -> String {
        let identity = app.segmentedControls["hanlin-models-identity-picker"].firstMatch
        let option = identity.buttons["hanlin-models-identity-agent"].firstMatch
        tap(option.exists ? option : identity.buttons[language.agents].firstMatch)
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-model-row-"))
            .containing(.staticText, identifier: name).firstMatch
        reveal(row, in: "hanlin-models-list")
        let prefix = "hanlin-model-row-"
        XCTAssertTrue(row.identifier.hasPrefix(prefix))
        let suffix = String(row.identifier.dropFirst(prefix.count))
        _ = try XCTUnwrap(UUID(uuidString: suffix), "Read the actual saved original model identity.")
        return suffix
    }

    private func openEditAgent(identifier: String, language: Language) {
        let row = item("hanlin-model-row-" + identifier)
        reveal(row, in: "hanlin-models-list")
        if language == .hebrew { row.swipeLeft() } else { row.swipeRight() }
        tap(item("hanlin-model-edit-" + identifier))
        XCTAssertTrue(item("hanlin-agent-edit-form").waitForExistence(timeout: 10))
    }

    private func openTesting(from form: String) {
        let configuration = item("hanlin-agent-configuration")
        reveal(configuration, in: form)
        tap(configuration)
        XCTAssertTrue(item("hanlin-agent-configuration-form").waitForExistence(timeout: 10),
                      "The PRO02-owned original configuration/Form hook must be integrated.")
        let launch = item("hanlin-agent-testing-open")
        reveal(launch, in: "hanlin-agent-configuration-form")
        tap(launch)
        XCTAssertTrue(item("hanlin-agent-testing-app-sheet").waitForExistence(timeout: 10))
        XCTAssertTrue(item("hanlin-agent-testing-workspace").waitForExistence(timeout: 15),
                      "The actual e7 preparation consumer and optional SDK graph must be present.")
        XCTAssertFalse(item("hanlin-agent-testing-app-error").exists)
    }

    private func addCase(name: String, prompt: String, expected: String? = nil, fixture: String? = nil) {
        reveal(item("hanlin-agent-testing-add-case"), in: "hanlin-agent-testing-workspace")
        tap(item("hanlin-agent-testing-add-case"))
        XCTAssertTrue(item("hanlin-agent-testing-case-editor").waitForExistence(timeout: 10))
        let nameField = app.textFields["hanlin-agent-testing-case-name"].firstMatch
        tap(nameField)
        nameField.typeText(name)
        let input = app.textViews["hanlin-agent-testing-prompt"].firstMatch
        reveal(input, in: "hanlin-agent-testing-case-editor")
        tap(input)
        input.typeText(prompt)
        XCTAssertEqual(input.value as? String, prompt)
        if let expected {
            let toggle = app.switches["hanlin-agent-testing-exact-text-toggle"].firstMatch
            reveal(toggle, in: "hanlin-agent-testing-case-editor")
            tap(toggle)
            let output = app.textViews["hanlin-agent-testing-expected-text"].firstMatch
            reveal(output, in: "hanlin-agent-testing-case-editor")
            tap(output)
            output.typeText(expected)
            XCTAssertEqual(output.value as? String, expected)
        }
        if let fixture {
            let input = app.textViews["hanlin-agent-testing-fixtures"].firstMatch
            reveal(input, in: "hanlin-agent-testing-case-editor")
            replaceSelectedNativeText(in: input, with: fixture)
        }
        tap(item("hanlin-agent-testing-save-case"))
        XCTAssertTrue(item("hanlin-agent-testing-case-editor").waitForNonExistence(timeout: 10))
    }

    @discardableResult
    private func runAndOpenSingleReport() -> String {
        let run = item("hanlin-agent-testing-run")
        reveal(run, in: "hanlin-agent-testing-workspace")
        tap(run)
        XCTAssertTrue(reportButtons.firstMatch.waitForExistence(timeout: 60))
        XCTAssertEqual(reportButtons.count, 1)
        let report = reportButtons.firstMatch
        reveal(report, in: "hanlin-agent-testing-workspace")
        // XCUIElement queries resolve lazily; capture this actual row before navigation.
        let identifier = report.identifier
        XCTAssertTrue(identifier.hasPrefix("hanlin-agent-testing-report-"))
        tap(report)
        XCTAssertTrue(item("hanlin-agent-testing-report-detail").waitForExistence(timeout: 10))
        return identifier
    }

    private func closeTestingAndCheckDraft(_ name: String) {
        tap(item("hanlin-agent-testing-app-close"))
        XCTAssertTrue(item("hanlin-agent-testing-app-sheet").waitForNonExistence(timeout: 30))
        XCTAssertTrue(item("hanlin-agent-configuration-form").exists)
        tap(item("hanlin-agent-configuration-done"))
        let field = app.textFields["hanlin-agent-editor-name"].firstMatch
        reveal(field, in: "hanlin-agent-add-form")
        XCTAssertEqual(field.value as? String, name, "Testing must not save or replace the original agent draft.")
    }

    private var reportButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@",
            "hanlin-agent-testing-report-", "hanlin-agent-testing-report-detail"
        ))
    }

    private var resultButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-agent-testing-result-"))
    }

    private func goBack(from title: String) {
        let bar = app.navigationBars[title].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        let controls = bar.buttons.matching(NSPredicate(format: "NOT identifier IN %@", [
            "hanlin-agent-testing-app-close", "hanlin-agent-testing-app-environment",
            "hanlin-agent-testing-documents"
        ]))
        XCTAssertEqual(controls.count, 1, "Use the actual unambiguous native navigation Back control.")
        tap(controls.firstMatch)
    }

    private func replaceSelectedNativeText(in input: XCUIElement, with replacement: String) {
        tap(input)
        input.press(forDuration: 1.1)
        let selectAll = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Select All", "בחר הכל", "בחר הכול"]
        )).firstMatch
        let menuItem = app.menuItems.matching(NSPredicate(
            format: "label IN %@", ["Select All", "בחר הכל", "בחר הכול"]
        )).firstMatch
        let copy = app.buttons.matching(NSPredicate(format: "label IN %@", ["Copy", "העתק"])).firstMatch
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            [selectAll, menuItem, copy].contains { $0.exists && $0.isHittable }
        }, object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed,
                       "Use the actual native selection menu; a lone word may already be fully selected.")
        if selectAll.exists && selectAll.isHittable { selectAll.tap() }
        else if menuItem.exists && menuItem.isHittable { menuItem.tap() }
        input.typeText(replacement)
        XCTAssertEqual(input.value as? String, replacement,
                       "The exact fixture JSON must be present; partial selection is not accepted.")
    }

    private func switchValue(_ control: XCUIElement) throws -> Bool {
        let value = try XCTUnwrap(control.value as? String)
        if ["1", "on", "true"].contains(value.lowercased()) { return true }
        if ["0", "off", "false"].contains(value.lowercased()) { return false }
        XCTFail("The original version Toggle must expose its actual state.")
        throw NSError(domain: "HanlinAgentTestingUI", code: 1)
    }

    private func item(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func tap(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            target.exists && target.isEnabled && target.isHittable
        }, object: target)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed,
                       "Original control is not reachable: " + target.identifier, file: file, line: line)
        guard target.exists && target.isEnabled && target.isHittable else { return }
        target.tap()
    }

    private func reveal(_ target: XCUIElement, in identifier: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let container = item(identifier)
        XCTAssertTrue(container.waitForExistence(timeout: 10), file: file, line: line)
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
            let position = target.exists ? target.frame : .null
            let above = !position.isNull && !position.isEmpty && position.midY.isFinite
                ? position.midY < visible.midY : attempt >= 7
            let low = (visible.minY + visible.height * 0.25 - frame.minY) / frame.height
            let high = (visible.minY + visible.height * 0.8 - frame.minY) / frame.height
            let start = container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? low : high))
            let end = container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? high : low))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "unreachable-" + target.identifier
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTFail("Original control is not reachable: " + target.identifier, file: file, line: line)
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
