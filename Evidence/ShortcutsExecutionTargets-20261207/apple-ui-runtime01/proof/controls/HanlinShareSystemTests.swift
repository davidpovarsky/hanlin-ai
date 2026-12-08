import AppIntentsTesting
import XCTest

@MainActor
final class HanlinShareSystemTests: XCTestCase {
    private let bundle = "com.itorah.shortcuts.kit.actionslab"

    override func setUpWithError() throws { continueAfterFailure = false }

    func testSystemShareConfirmsInteractiveOutputAndUsesExactResultInNextStep() throws {
        let app = startHost()
        app.buttons["qa.share.open"].tap()
        try selectMiniApps(in: app)
        let choose = app.buttons["Choose value"]
        XCTAssertTrue(choose.waitForExistence(timeout: 25), app.debugDescription)
        let done = app.buttons["hanlin.share.confirm"]
        XCTAssertTrue(done.exists)
        XCTAssertFalse(done.isEnabled, "No output has been acknowledged before the first action.")
        choose.tap()
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10), app.debugDescription)
        choose.tap()
        XCTAssertTrue(app.staticTexts["Count 2"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(done.isEnabled)
        attach(app, "Native MiniApp acknowledged two interactions")
        done.tap()
        let status = app.staticTexts["qa.share.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 20), app.debugDescription)
        let expected = NSPredicate(format: "label BEGINSWITH %@", "COMPLETE count=2 next=20 receipt=succeeded")
        expectation(for: expected, evaluatedWith: status)
        waitForExpectations(timeout: 20)
        attach(app, "System Share completed and next step consumed exact result")
        print("SYSTEM_SHARE_CONFIRM " + status.label)
    }

    func testSystemShareCancelWaitsForExactCancelledReceipt() throws {
        let app = startHost()
        app.buttons["qa.share.open"].tap()
        let sharing = app.staticTexts["qa.share.status"]
        let originalID = String(sharing.label.dropFirst("Sharing ".count))
        XCTAssertNotNil(UUID(uuidString: originalID))
        try selectMiniApps(in: app)
        let choose = app.buttons["Choose value"]
        XCTAssertTrue(choose.waitForExistence(timeout: 25), app.debugDescription)
        choose.tap()
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10))
        app.buttons["hanlin.share.cancel"].tap()
        let observation = app.staticTexts["qa.share.receiptObservation"]
        expectation(for: NSPredicate(format: "label == %@",
            "RECEIPT cancelled beforeActivityCompletion=true id=\(originalID)"),
            evaluatedWith: observation)
        waitForExpectations(timeout: 20)
        XCTAssertEqual(sharing.label, "Sharing " + originalID,
            "The activity chooser is still open; extension cancellation and activity completion are distinct.")
        attach(app, "Original cancelled receipt before system activity dismissal")
        print("SYSTEM_SHARE_CANCEL_RECEIPT_BEFORE_ACTIVITY " + observation.label)
        let dismiss = app.descendants(matching: .any)
            .matching(identifier: "PopoverDismissRegion").firstMatch
        XCTAssertTrue(dismiss.exists, app.debugDescription)
        XCTAssertTrue(dismiss.isHittable, app.debugDescription)
        dismiss.tap()
        expectation(for: NSPredicate(format: "label == %@", "CANCELLED receipt=cancelled"),
                    evaluatedWith: sharing)
        waitForExpectations(timeout: 20)
        attach(app, "System activity cancelled after original receipt")
        print("SYSTEM_SHARE_CANCEL " + sharing.label)
    }

    func testOrdinaryJSONStillUsesOriginalShareInbox() throws {
        let app = startHost()
        app.buttons["qa.share.ordinary"].tap()
        try selectMiniApps(in: app)
        let originalMessage = app.staticTexts[
            "Saved for Hanlin. Open the app to review these items; no action has run yet."]
        XCTAssertTrue(originalMessage.waitForExistence(timeout: 25), app.debugDescription)
        XCTAssertFalse(app.buttons["Choose value"].exists)
        attach(app, "Original ordinary Share route")
        app.buttons["Done"].tap()
        let status = app.staticTexts["qa.share.status"]
        expectation(for: NSPredicate(format: "label == %@", "ORDINARY COMPLETE; no invocation"),
                    evaluatedWith: status)
        waitForExpectations(timeout: 20)
        print("SYSTEM_SHARE_ORDINARY " + status.label)
    }

    func testShortcutsApplicationIsAvailableAndCapturesRealSystemUI() throws {
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launch()
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 20))
        let firstLaunchContinue = shortcuts.buttons["Continue"]
        if firstLaunchContinue.waitForExistence(timeout: 4) { firstLaunchContinue.tap() }
        attach(shortcuts, "Actual Apple Shortcuts application")
        print("ACTUAL_SHORTCUTS_UI\n" + shortcuts.debugDescription)
    }


    func testInspectActualNewShortcutEditorForOriginalMiniAppActions() throws {
        _ = startHost()
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.activate()
        let newShortcut = shortcuts.buttons["main.button.newshortcut"]
        if newShortcut.waitForExistence(timeout: 3), newShortcut.isHittable {
            newShortcut.tap()
        }
        let editor = shortcuts.buttons["Editor"]
        if editor.waitForExistence(timeout: 3), editor.isHittable { editor.tap() }
        let search = shortcuts.searchFields["Search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), shortcuts.debugDescription)
        XCTAssertTrue(search.isHittable, shortcuts.debugDescription)
        search.tap()
        search.typeText("Prepare MiniApp Share")
        let action = shortcuts.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Prepare MiniApp Share")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 15), shortcuts.debugDescription)
        attach(shortcuts, "Actual Shortcut search for original MiniApp action")
        print("ACTUAL_SHORTCUT_EDITOR\n" + shortcuts.debugDescription)
    }

    func testDurableConfirmationWinsOverLateSystemCancellation() throws {
        let app = startHost()
        app.buttons["qa.share.probe.success"].tap()
        let status = app.staticTexts["qa.share.status"]
        let originalID = String(status.label.dropFirst("Sharing ".count))
        XCTAssertNotNil(UUID(uuidString: originalID))
        try selectMiniApps(in: app)
        finishRemainingSystemChooser(in: app)
        expectation(for: NSPredicate(format: "label BEGINSWITH %@",
            "COMPLETE count=1 next=10 receipt=succeeded"), evaluatedWith: status)
        waitForExpectations(timeout: 15)
        attach(app, "Actual system callback preserves the durable success winner")
        print("SYSTEM_TERMINAL_SUCCESS_WINNER " + status.label + " id=" + originalID)
    }

    func testSystemCancellationWinsBeforeNativeConfirmation() throws {
        let app = startHost()
        app.buttons["qa.share.probe.cancel"].tap()
        let status = app.staticTexts["qa.share.status"]
        try selectMiniApps(in: app)
        finishRemainingSystemChooser(in: app)
        expectation(for: NSPredicate(format: "label == %@", "CANCELLED receipt=cancelled"),
            evaluatedWith: status)
        waitForExpectations(timeout: 15)
        attach(app, "Actual system callback and original cancellation agree")
        print("SYSTEM_TERMINAL_CANCEL_WINNER " + status.label)
    }

    func testOriginalTombstonePersistenceFailureDoesNotBecomeCancellationSuccess() throws {
        let app = startHost()
        app.buttons["qa.share.probe.failure"].tap()
        let status = app.staticTexts["qa.share.status"]
        try selectMiniApps(in: app)
        finishRemainingSystemChooser(in: app)
        expectation(for: NSPredicate(format: "label == %@", "PERSISTENCE FAILURE receipt=failed"),
            evaluatedWith: status)
        waitForExpectations(timeout: 15)
        attach(app, "Actual system host receives failure after original failed receipt")
        print("SYSTEM_TERMINAL_PERSISTENCE_FAILURE " + status.label)
    }

    private func finishRemainingSystemChooser(in app: XCUIApplication) {
        let status = app.staticTexts["qa.share.status"]
        if status.label.hasPrefix("Sharing ") {
            let observation = app.staticTexts["qa.share.receiptObservation"]
            let terminal = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label BEGINSWITH %@", "RECEIPT "),
                object: observation)
            let waited = XCTWaiter.wait(for: [terminal], timeout: 20)
            XCTAssertTrue(waited == .completed || !status.label.hasPrefix("Sharing "),
                "Neither the original terminal receipt nor the actual host callback arrived.\n" + app.debugDescription)
        }
        guard status.label.hasPrefix("Sharing ") else { return }
        let dismiss = app.descendants(matching: .any)
            .matching(identifier: "PopoverDismissRegion").firstMatch
        XCTAssertTrue(dismiss.waitForExistence(timeout: 10), app.debugDescription)
        // Wait for the original durable outcome, then perform the distinct
        // system chooser dismissal. No result assertion or production path changes.
        attach(app, "Original terminal receipt before explicit chooser dismissal")
        dismiss.tap()
    }

    func testCurrentOriginalNativeActionKeepsItsAccessibilityIdentityAndResult() throws {
        let app = startHost()
        app.buttons["qa.share.open"].tap()
        try selectMiniApps(in: app)
        let identifier = "hanlin.nativePresentation.action.choose"
        let matches = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 25), app.debugDescription)
        XCTAssertEqual(matches.count, 1, app.debugDescription)
        let choose = matches.firstMatch
        XCTAssertEqual(choose.identifier, identifier)
        XCTAssertEqual(choose.label, "Choose value")
        XCTAssertNotEqual(choose.identifier, "hanlin.nativePresentation.content")
        attach(app, "Original native child action retains its distinct identity")
        choose.tap()
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["hanlin.share.confirm"].tap()
        let status = app.staticTexts["qa.share.status"]
        expectation(for: NSPredicate(format: "label BEGINSWITH %@",
            "COMPLETE count=1 next=10 receipt=succeeded"), evaluatedWith: status)
        waitForExpectations(timeout: 20)
        attach(app, "Accessible original native action returned the exact confirmed value")
        print("SYSTEM_CURRENT_ACCESSIBILITY " + status.label)
    }

    func testInspectOriginalMiniAppActionsInActualShortcutsEditor() throws {
        let host = startHost()
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.activate()
        let newShortcut = shortcuts.buttons["main.button.newshortcut"]
        if newShortcut.waitForExistence(timeout: 3), newShortcut.isHittable {
            newShortcut.tap()
        }
        let editor = shortcuts.buttons["Editor"]
        if editor.waitForExistence(timeout: 3), editor.isHittable { editor.tap() }
        let search = shortcuts.searchFields["Search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), shortcuts.debugDescription)
        for title in ["Get MiniApp Result", "Run MiniApp Snippet", "Prepare MiniApp Share"] {
            search.tap()
            let clear = shortcuts.buttons["Clear text"]
            if clear.exists, clear.isHittable { clear.tap() }
            search.typeText(title)
            let action = shortcuts.cells.matching(NSPredicate(format: "label == %@", title)).firstMatch
            XCTAssertTrue(action.waitForExistence(timeout: 15), shortcuts.debugDescription)
            print("ACTUAL_SHORTCUTS_DISCOVERED " + title)
            attach(shortcuts, "Actual Shortcuts action catalog " + title)
        }
        shortcuts.cells.matching(NSPredicate(format: "label == %@", "Prepare MiniApp Share")).firstMatch.tap()
        attach(shortcuts, "Original Prepare MiniApp Share action in real shortcut editor")
        print("ACTUAL_SHORTCUT_PREPARE_CARD\n" + shortcuts.debugDescription)
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 10))
        XCTAssertNotEqual(host.state, .runningForeground,
            "This is an editor discovery check; invocation foreground behavior remains a later gate.")
    }

    /// Diagnostic driver in the existing nonshipping XCTest target.
    /// Each invocation records the exact observed UI operations; it is not
    /// evidence of workflow execution unless explicit result/state assertions pass.
    func testOperateObservedSignedShortcutRoute() throws {
        let environment = ProcessInfo.processInfo.environment
        let raw = try XCTUnwrap(environment["QA_SIGNED_SHORTCUT_UI_STEPS"])
        let bytes = try XCTUnwrap(raw.data(using: .utf8))
        let steps = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bytes) as? [[String: String]])
        guard !steps.isEmpty && steps.count <= 16 else {
            XCTFail("Expected one to sixteen observed UI operations")
            return
        }
        let permittedApps: Set<String> = [
            "com.apple.mobilesafari", "com.apple.DocumentsApp",
            "com.apple.springboard", "com.apple.ShortcutsUI",
            "com.apple.shortcuts", "com.itorah.shortcuts.kit.actionslab"
        ]
        if environment["QA_SEED_ORIGINAL_CATALOG"] == "1" { _ = startHost() }
        for (index, step) in steps.enumerated() {
            let bundle = try XCTUnwrap(step["bundle"])
            guard permittedApps.contains(bundle) else {
                XCTFail("Unexpected qualification app")
                return
            }
            let app = XCUIApplication(bundleIdentifier: bundle)
            let operation = try XCTUnwrap(step["operation"])
            print("SYSTEM_SHORTCUT_UI_STEP \(index) \(bundle) \(operation)")
            if operation == "activate" {
                app.activate()
                XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
            } else if operation == "assertForeground" {
                XCTAssertEqual(app.state, .runningForeground)
            } else if operation == "assertNotForeground" {
                XCTAssertTrue([XCUIApplication.State.notRunning, .runningBackground,
                               .runningBackgroundSuspended].contains(app.state))
            } else if operation != "inspect" {
                let kind = try XCTUnwrap(step["kind"])
                let query: XCUIElementQuery
                switch kind {
                case "button": query = app.buttons
                case "cell": query = app.cells
                case "textField": query = app.textFields
                case "searchField": query = app.searchFields
                case "textView": query = app.textViews
                case "staticText": query = app.staticTexts
                case "other": query = app.otherElements
                case "link": query = app.links
                case "menuItem": query = app.menuItems
                default:
                    XCTFail("Unsupported observed UI element type: \(kind)")
                    return
                }
                let matches: XCUIElementQuery
                if let identifier = step["identifier"] {
                    matches = query.matching(identifier: identifier)
                } else {
                    let label = try XCTUnwrap(step["label"])
                    matches = query.matching(NSPredicate(format: "label == %@", label))
                }
                let element = matches.firstMatch
                XCTAssertTrue(element.waitForExistence(timeout: 12), app.debugDescription)
                guard matches.count == 1 else {
                    XCTFail("Ambiguous observed selector: \(step)")
                    return
                }
                switch operation {
                case "tap":
                    XCTAssertTrue(element.isHittable, app.debugDescription)
                    element.tap()
                case "type":
                    let value = try XCTUnwrap(step["value"])
                    XCTAssertTrue(["textField", "searchField", "textView"].contains(kind))
                    XCTAssertTrue(element.isHittable, app.debugDescription)
                    element.tap()
                    element.typeText(value)
                case "assertLabel":
                    XCTAssertEqual(element.label, try XCTUnwrap(step["value"]))
                case "assertExists":
                    break
                case "swipeUp":
                    element.swipeUp()
                case "swipeDown":
                    element.swipeDown()
                default:
                    XCTFail("Unsupported observed UI operation: \(operation)")
                    return
                }
            }
            let requestedState = app.state
            print("SYSTEM_SHORTCUT_UI_REQUESTED_APP \(index) bundle=\(bundle) state=\(requestedState.rawValue)")
            let inspectRunningAppleService = operation == "inspect" && bundle == "com.apple.ShortcutsUI"
            if inspectRunningAppleService {
                guard [XCUIApplication.State.runningForeground, .runningBackground,
                       .runningBackgroundSuspended].contains(requestedState) else {
                    XCTFail("The observed Apple Shortcuts UI service must already be running; inspection must not launch it.")
                    return
                }
            }
            if requestedState == .runningForeground || inspectRunningAppleService {
                attach(app, "Signed Shortcut observed UI step \(index): \(operation)")
                print("SYSTEM_SHORTCUT_UI_HIERARCHY \(index)\n" + app.debugDescription)
            }
            let host = XCUIApplication(bundleIdentifier: "com.itorah.shortcuts.kit.actionslab")
            let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
            print("SYSTEM_SHORTCUT_UI_STATES \(index) host=\(host.state.rawValue) shortcuts=\(shortcuts.state.rawValue)")
        }
    }

    private func startHost() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["--share-system-lab", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let status = app.staticTexts["qa.share.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(status.label, "Ready", app.debugDescription)
        return app
    }

    private func selectMiniApps(in app: XCUIApplication) throws {
        let selector = NSPredicate(format: "label == %@", "MiniApps QA")
        let direct = app.descendants(matching: .any).matching(selector).firstMatch
        if direct.waitForExistence(timeout: 3), direct.isHittable {
            attach(app, "System activity sheet")
            direct.tap()
            return
        }
        // Observed iOS 27.2 UI groups multiple Share extensions by app.
        let containingApp = app.cells.matching(NSPredicate(format: "label == %@", "ActionsLab")).firstMatch
        if containingApp.exists {
            attach(app, "System activity containing-app group")
            containingApp.tap()
            let nested = app.descendants(matching: .any).matching(selector).firstMatch
            if nested.waitForExistence(timeout: 4), nested.isHittable { nested.tap() }
            attach(app, "Selected containing-app Share route")
            print("SYSTEM_SHARE_ROUTE\n" + app.debugDescription)
            return
        }
        let more = app.cells.matching(NSPredicate(format: "label == %@ OR label == %@", "More", "More…")).firstMatch
        XCTAssertTrue(more.exists, app.debugDescription)
        more.tap()
        let expanded = app.descendants(matching: .any).matching(selector).firstMatch
        XCTAssertTrue(expanded.waitForExistence(timeout: 10), app.debugDescription)
        attach(app, "System activity chooser")
        expanded.tap()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + " hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }
}
