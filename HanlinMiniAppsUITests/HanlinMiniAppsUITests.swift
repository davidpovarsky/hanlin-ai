import XCTest

@MainActor
final class HanlinMiniAppsUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    override func tearDownWithError() throws {
        if testRun?.hasSucceeded == false {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.lifetime = .keepAlways
            add(screenshot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "MiniApps accessibility tree"
            tree.lifetime = .keepAlways
            add(tree)
        }
        app.terminate()
    }

    func testStandaloneCatalogOpensRealCompiledApp() throws {
        app.launch()
        try openParity()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Mini App ID, hanlin.demo.swift-parity"].exists,
                      "The real Swift view must expose its canonical identity through LabeledContent.")
        XCTAssertTrue(app.buttons["Save"].exists)
        XCTAssertTrue(app.buttons["Reload"].exists)
    }

    func testPrivateStateSurvivesStandaloneProcessRelaunch() throws {
        app.launch()
        try openParity()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        let value = "MiniApps-" + String(UUID().uuidString.prefix(8))
        name.tap()
        let oldValue = name.value as? String ?? ""
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldValue.count) + value)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Saved in canonical private container"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        try openParity()
        let restored = app.textFields["Name"]
        XCTAssertTrue(restored.waitForExistence(timeout: 15))
        XCTAssertTrue(NSPredicate(format: "value == %@", value).evaluate(with: restored)
                      || XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                        predicate: NSPredicate(format: "value == %@", value), object: restored
                      )], timeout: 15) == .completed)
    }

    func testPackageImportUsesExistingPreviewScreen() throws {
        app.launch()
        let add = app.buttons["hanlin-apps-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        let cancel = app.hanlinPackagePickerCancel()
        XCTAssertTrue(cancel.waitForExistence(timeout: 15), "Plus must present the system Files picker immediately.")
        XCTAssertFalse(app.buttons["hanlin-import-script-package"].exists)
        XCTAssertFalse(app.buttons["hanlin-file-importer"].exists)
        XCTAssertFalse(app.staticTexts["Bundled Swift Apps"].exists)
        let picker = XCTAttachment(screenshot: app.screenshot())
        picker.name = "Direct system package picker"
        picker.lifetime = .keepAlways
        self.add(picker)
        cancel.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        XCTAssertTrue(add.isHittable)
        XCTAssertFalse(app.buttons["hanlin-package-install"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
    }

    func testHebrewDirectPackagePickerCancelReturnsToCatalog() {
        app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        let add = app.buttons["hanlin-apps-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        XCTAssertLessThan(add.frame.midX, app.frame.midX,
                          "The catalog's trailing import action must follow Hebrew RTL layout.")
        add.tap()
        let cancel = app.hanlinPackagePickerCancel()
        XCTAssertTrue(cancel.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["hanlin-import-script-package"].exists)
        XCTAssertFalse(app.buttons["hanlin-file-importer"].exists)
        let picker = XCTAttachment(screenshot: app.screenshot())
        picker.name = "Hebrew direct system package picker"
        picker.lifetime = .keepAlways
        self.add(picker)
        cancel.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        XCTAssertTrue(add.isHittable)
        XCTAssertFalse(app.buttons["hanlin-package-install"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
    }

    func testInstalledScriptUIAppearsAndRunsAfterRestart() throws {
        executionTimeAllowance = 240
        app.launch()
        let manage = app.buttons["hanlin-apps-add"]
        XCTAssertTrue(manage.waitForExistence(timeout: 30))
        manage.tap()
        app.hanlinSelectPackageArchive("HanlinScriptUIValid")
        let install = app.buttons["hanlin-package-install"]
        XCTAssertTrue(install.waitForExistence(timeout: 30))
        XCTAssertTrue(install.isEnabled)
        install.tap()
        let installed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: install)
        XCTAssertEqual(XCTWaiter.wait(for: [installed], timeout: 60), .completed)
        app.hanlinFinishPackageImport()
        let scriptCard = app.buttons["hanlin-package-card-Hanlin ScriptUI Valid"].firstMatch
        revealCard(scriptCard)
        scriptCard.press(forDuration: 1)
        let info = app.buttons["hanlin-package-information-menu-item"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        info.tap()
        let detailsDone = app.buttons["hanlin-package-details-done"].firstMatch
        XCTAssertTrue(detailsDone.waitForExistence(timeout: 10))
        detailsDone.tap()
        try openScriptUI()
        let increment = app.buttons["Increment"]
        XCTAssertTrue(increment.waitForExistence(timeout: 30))
        increment.tap()
        XCTAssertTrue(app.staticTexts["Count 1"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        try openScriptUI()
        XCTAssertTrue(app.staticTexts["Count 0"].waitForExistence(timeout: 30))
    }

    func testWidgetOnlyImportOpensOriginalPackageInformation() {
        executionTimeAllowance = 240
        app.launch()
        let add = app.buttons["hanlin-apps-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        app.hanlinSelectPackageArchive("Hanlin-Expo-Widget-Components")
        let install = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 120),
                      "The original widget package must reach the validating preview.")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Widget Components Pilot")).firstMatch.exists)
        XCTAssertTrue(install.isEnabled)
        install.tap()
        let installed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: install)
        XCTAssertEqual(XCTWaiter.wait(for: [installed], timeout: 60), .completed)
        app.hanlinFinishPackageImport()
        let card = app.buttons["hanlin-package-card-Widget Components Pilot"].firstMatch
        revealWidgetCardAboveSearch(card)
        card.tap()
        XCTAssertTrue(app.buttons["hanlin-package-details-done"].waitForExistence(timeout: 15))
        let instanceName = app.textFields["hanlin-widget-instance-name"].firstMatch
        for _ in 0..<4 {
            if instanceName.exists && instanceName.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(instanceName.exists && instanceName.isHittable,
                      "A widget-only package opens its original configuration and information.")
        XCTAssertFalse(app.buttons["hanlin-script-app-close"].exists)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "Widget-only package information"
        detail.lifetime = .keepAlways
        self.add(detail)
        app.buttons["hanlin-package-details-done"].tap()
        revealWidgetCardAboveSearch(card)
        card.press(forDuration: 1)
        XCTAssertTrue(app.buttons["hanlin-package-information-menu-item"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["hanlin-configure-widget-menu-item"].exists)
        XCTAssertFalse(app.buttons["Open"].exists,
                       "A widget-only package must not advertise an application launch.")
    }

    func testOriginalCardMenuHideRestoreAndSearch() {
        app.launch()
        let card = app.buttons["hanlin-package-card-Swift Parity"].firstMatch
        revealCard(card)
        let actions = app.buttons["hanlin-app-actions-hanlin.demo.swift-parity"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        actions.tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Hide App"].exists)
        XCTAssertFalse(app.buttons["Delete App"].exists, "Built-in apps cannot be uninstalled.")
        app.buttons["App Information"].tap()
        XCTAssertTrue(app.navigationBars["App Information"].waitForExistence(timeout: 10))
        app.buttons["hanlin-app-edit-icon"].tap()
        XCTAssertTrue(app.navigationBars["Edit Icon"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["hanlin-icon-search"].waitForExistence(timeout: 10))
        app.navigationBars["Edit Icon"].buttons["Cancel"].tap()
        app.navigationBars["App Information"].buttons["Done"].tap()

        let edit = app.buttons["hanlin-apps-edit"]
        edit.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["hanlin-apps-select-all"].waitForExistence(timeout: 10))
        card.tap()
        XCTAssertTrue(app.staticTexts["hanlin-apps-selected-count"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["hanlin-apps-selected-count"].label, "Selected: 1")
        XCTAssertFalse(app.buttons["hanlin-apps-delete-selected"].isEnabled)
        card.tap()
        XCTAssertEqual(app.staticTexts["hanlin-apps-selected-count"].label, "Selected: 0")
        app.buttons["hanlin-apps-select-all"].tap()
        XCTAssertNotEqual(app.staticTexts["hanlin-apps-selected-count"].label, "Selected: 0")
        app.buttons["hanlin-apps-select-all"].tap()
        XCTAssertEqual(app.staticTexts["hanlin-apps-selected-count"].label, "Selected: 0")
        edit.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10))

        app.buttons["hanlin-apps-more"].tap()
        XCTAssertFalse(app.buttons["hanlin-hidden-apps"].exists)
        app.terminate(); app.launch()
        revealCard(card)

        let search = app.searchFields["Search Apps"].firstMatch
        if !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        search.typeText("Swift Parity")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
    }

    // Exercise the actual shipping editor and the durable preference store,
    // never a fixture write or a separate preview implementation.
    func testVisualIconPickerCancelCommitAndColdRelaunch() {
        executionTimeAllowance = 240
        app.launch()
        func openEditor() {
            let card = app.buttons["hanlin-package-card-Swift Parity"].firstMatch
            revealCard(card)
            let actions = app.buttons["hanlin-app-actions-hanlin.demo.swift-parity"].firstMatch
            XCTAssertTrue(actions.waitForExistence(timeout: 15))
            actions.tap()
            app.buttons["App Information"].tap()
            let edit = app.buttons["hanlin-app-edit-icon"]
            XCTAssertTrue(edit.waitForExistence(timeout: 15))
            edit.tap()
            XCTAssertTrue(app.buttons["hanlin-icon-done"].waitForExistence(timeout: 15))
        }
        func reveal(_ element: XCUIElement) {
            for _ in 0..<8 {
                if element.exists && element.isHittable { return }
                app.swipeUp()
            }
            XCTAssertTrue(element.exists && element.isHittable)
        }
        func findSymbol(_ name: String) -> XCUIElement {
            let search = app.textFields["hanlin-icon-search"]
            reveal(search)
            search.tap()
            let previous = search.value as? String ?? ""
            if previous != search.placeholderValue {
                search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
            }
            search.typeText(name)
            let result = app.buttons["hanlin-icon-symbol-" + name]
            XCTAssertTrue(result.waitForExistence(timeout: 15))
            reveal(result)
            return result
        }
        func closeInformation() {
            XCTAssertTrue(app.navigationBars["App Information"].waitForExistence(timeout: 15))
            app.navigationBars["App Information"].buttons["Done"].tap()
        }
        func record(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        openEditor()
        let original = findSymbol("star.fill")
        let wasSelected = original.isSelected
        // Choose a distinct valid glyph so Cancel cannot accidentally pass
        // merely because the existing stored icon already matched the choice.
        let changedName = wasSelected ? "heart.fill" : "star.fill"
        let changed = wasSelected ? findSymbol(changedName) : original
        XCTAssertFalse(changed.isSelected)
        changed.tap()
        XCTAssertTrue(changed.isSelected)
        record("Icon draft before cancel")
        app.buttons["hanlin-icon-cancel"].tap()
        closeInformation()

        openEditor()
        let afterCancel = findSymbol(changedName)
        XCTAssertFalse(afterCancel.isSelected, "Cancel must not persist the draft glyph.")
        afterCancel.tap()
        XCTAssertTrue(afterCancel.isSelected)
        // Scroll up to the original color palette without changing the draft.
        let red = app.buttons["hanlin-icon-color-ff3b30"]
        for _ in 0..<8 {
            if red.exists && red.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(red.exists && red.isHittable)
        red.tap()
        XCTAssertTrue(red.isSelected)
        record("Icon draft with selected color")
        app.buttons["hanlin-icon-done"].tap()
        closeInformation()

        app.terminate()
        app.launch()
        openEditor()
        let persistedRed = app.buttons["hanlin-icon-color-ff3b30"]
        reveal(persistedRed)
        XCTAssertTrue(persistedRed.isSelected, "Confirmed color must survive a process relaunch.")
        XCTAssertTrue(findSymbol(changedName).isSelected, "Confirmed glyph must survive a process relaunch.")
        record("Cold-reopened confirmed icon")

        // Restore this acceptance fixture through the shipping reset action.
        let reset = app.buttons["hanlin-icon-reset"]
        reveal(reset)
        reset.tap()
        app.buttons["hanlin-icon-done"].tap()
        closeInformation()
    }

    func testStudioComponentReferencePreservesDraftWithoutSubmitting() throws {
        try runStudioComponentReferenceAcceptance(hebrew: false)
    }

    func testHebrewStudioComponentReferencePreservesDraftWithoutSubmitting() throws {
        try runStudioComponentReferenceAcceptance(hebrew: true)
    }

    private func runStudioComponentReferenceAcceptance(hebrew: Bool) throws {
        executionTimeAllowance = 300
        if hebrew {
            app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        }
        let marker = "STUDIO_REFERENCE_" + UUID().uuidString + " שָׁלוֹם e\u{301} 😀"
        let prompt = app.descendants(matching: .any)["miniapps-creation-prompt"].firstMatch
        let referenceName = app.staticTexts["miniapps-creation-reference-name"].firstMatch
        let remove = app.buttons["miniapps-creation-reference-remove"].firstMatch
        let proceed = app.buttons["miniapps-creation-continue"].firstMatch

        func reveal(_ element: XCUIElement) {
            for towardStart in [true, false] {
                for _ in 0..<10 {
                    if element.exists && element.isHittable { return }
                    if towardStart { app.swipeDown() } else { app.swipeUp() }
                }
            }
            XCTAssertTrue(element.exists && element.isHittable)
        }
        func openCreation() {
            let studio = app.buttons["miniapps-open-studio"].firstMatch
            XCTAssertTrue(studio.waitForExistence(timeout: 30))
            studio.tap()
            let create = app.buttons["miniapps-studio-create-ai"].firstMatch
            XCTAssertTrue(create.waitForExistence(timeout: 15))
            create.tap()
            XCTAssertTrue(app.descendants(matching: .any)["miniapps-studio-creation"]
                .firstMatch.waitForExistence(timeout: 15))
        }
        func assertOwnDraft() throws {
            XCTAssertTrue(prompt.waitForExistence(timeout: 15))
            let value = try XCTUnwrap(prompt.value as? String)
            XCTAssertTrue(value.utf8.elementsEqual(marker.utf8),
                          "The actual scene draft must retain every original Unicode code point.")
            XCTAssertFalse(app.descendants(matching: .any)["miniapps-creation-status"].exists)
            XCTAssertFalse(app.staticTexts["miniapps-creation-saved-prompt"].exists,
                           "Selecting a design reference must not submit an authoring request.")
            XCTAssertEqual(app.state, .runningForeground)
        }
        func restartAfterStateSave() {
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
                || app.wait(for: .runningBackgroundSuspended, timeout: 5))
            app.terminate()
            app.launch()
            openCreation()
        }

        app.launch()
        openCreation()
        let new = app.buttons["miniapps-creation-new"].firstMatch
        if new.exists { new.tap() }
        XCTAssertTrue(prompt.waitForExistence(timeout: 15))
        let previous = prompt.value as? String ?? ""
        guard (previous.isEmpty || previous == prompt.placeholderValue),
              !referenceName.exists,
              !app.descendants(matching: .any)["miniapps-creation-reference-error"].exists else {
            throw XCTSkip("An existing unsent Studio draft/reference is present. Preserve it and use the dedicated acceptance simulator.")
        }
        prompt.tap()
        prompt.typeText(marker)

        let creationNavigation = app.navigationBars[
            hebrew ? "יצירה באמצעות בינה מלאכותית" : "Create with AI"]
        let back = creationNavigation.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        let catalog = app.buttons["miniapps-studio-component-catalogue"].firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 15))
        catalog.tap()
        let search = app.textFields["hanlin-catalog-search"].firstMatch
        if !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Button\n")
        let component = app.buttons["hanlin-catalog-component-openui.original-Button"].firstMatch
        XCTAssertTrue(component.waitForExistence(timeout: 30),
                      "Select the actual Button from the original bundled OpenUI catalog.")
        reveal(component)
        component.tap()
        let details = app.buttons[hebrew ? "פרטי הרכיב" : "Component details"].firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 15),
                      "Open the original component details disclosure before using its bundled metadata.")
        reveal(details)
        details.tap()
        let use = app.buttons["hanlin-catalog-use-component"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 30),
                      "The action is available only after this component's original metadata is loaded.")
        reveal(use)
        use.tap()
        XCTAssertTrue(app.descendants(matching: .any)["miniapps-studio-creation"]
            .firstMatch.waitForExistence(timeout: 15))
        try assertOwnDraft()
        reveal(referenceName)
        XCTAssertEqual(referenceName.label, "Button")
        let catalogIdentity = app.descendants(matching: .any)["miniapps-creation-reference-catalog"].firstMatch
        XCTAssertTrue(catalogIdentity.exists)
        XCTAssertTrue((catalogIdentity.label + " " + (catalogIdentity.value as? String ?? ""))
            .contains("openui.original@1"))
        reveal(remove)
        if hebrew { XCTAssertEqual(remove.label, "הסרת הייחוס") }
        reveal(proceed)
        XCTAssertTrue(proceed.isEnabled)
        let selected = XCTAttachment(screenshot: app.screenshot())
        selected.name = hebrew ? "Hebrew original component design reference draft" : "Original component design reference draft"
        selected.lifetime = .keepAlways
        add(selected)

        let done = app.buttons["miniapps-creation-reference-done"].firstMatch
        XCTAssertTrue(done.exists && done.isHittable)
        done.tap()
        restartAfterStateSave()
        try assertOwnDraft()
        reveal(referenceName)
        XCTAssertEqual(referenceName.label, "Button",
                       "Reopening must retain the same component reference alongside the unsent goal.")
        reveal(remove)
        remove.tap()
        XCTAssertFalse(referenceName.exists)
        try assertOwnDraft()
        restartAfterStateSave()
        try assertOwnDraft()
        XCTAssertFalse(referenceName.exists)
        XCTAssertFalse(remove.exists,
                       "Explicit removal must persist without restoring the old gallery selection.")

        // Only this test's exact unsent text is cleared. No request, project,
        // package, source file or another scene's draft is removed.
        reveal(prompt)
        XCTAssertTrue(try XCTUnwrap(prompt.value as? String).utf8.elementsEqual(marker.utf8))
        prompt.tap()
        prompt.press(forDuration: 1.2)
        let selectAllPredicate = NSPredicate(format: "label IN %@", ["Select All", "בחר הכל", "בחר הכול", "בחירת הכול"])
        let menuItem = app.menuItems.matching(selectAllPredicate).firstMatch
        let menuButton = app.buttons.matching(selectAllPredicate).firstMatch
        XCTAssertTrue(menuItem.waitForExistence(timeout: 5) || menuButton.waitForExistence(timeout: 5))
        (menuItem.exists ? menuItem : menuButton).tap()
        prompt.typeText(XCUIKeyboardKey.delete.rawValue)
        let cleared = prompt.value as? String ?? ""
        XCTAssertTrue(cleared.isEmpty || cleared == prompt.placeholderValue)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
                || app.wait(for: .runningBackgroundSuspended, timeout: 5))
    }

    func testStudioCreatesWithOriginalAIInstallsAndPreservesEditedSource() throws {
        guard ProcessInfo.processInfo.environment["HANLIN_STUDIO_LIVE_CREATION_ACCEPTANCE"] == "1" else {
            throw XCTSkip("Requires the matching original Hanlin AI app and its configured real model/provider on the acceptance simulator.")
        }
        executionTimeAllowance = 900
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let title = "StudioCreate-" + String(nonce.prefix(12))
        let editMarker = "STUDIO_EDIT_" + nonce
        let hanlin = XCUIApplication(bundleIdentifier: "com.itorah.chavrusachat")

        func openCreation() {
            let studio = app.buttons["miniapps-open-studio"].firstMatch
            XCTAssertTrue(studio.waitForExistence(timeout: 30))
            studio.tap()
            let create = app.buttons["miniapps-studio-create-ai"].firstMatch
            XCTAssertTrue(create.waitForExistence(timeout: 15))
            create.tap()
            XCTAssertTrue(app.descendants(matching: .any)["miniapps-studio-creation"]
                .firstMatch.waitForExistence(timeout: 15))
        }

        func reveal(_ element: XCUIElement) {
            for towardStart in [true, false] {
                for _ in 0..<12 {
                    if element.exists && element.isHittable { return }
                    if towardStart { app.swipeDown() } else { app.swipeUp() }
                }
            }
            XCTAssertTrue(element.exists && element.isHittable)
        }

        func requestIdentity() throws -> String {
            let information = app.buttons["Request information"].firstMatch
            reveal(information)
            information.tap()
            let identity = app.descendants(matching: .any)["miniapps-creation-request-id"].firstMatch
            XCTAssertTrue(identity.waitForExistence(timeout: 10))
            let pattern = try NSRegularExpression(pattern: "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
            let label = identity.label + " " + (identity.value as? String ?? "")
            let matches = pattern.matches(in: label, range: NSRange(label.startIndex..., in: label))
            let values = Set(matches.map { (label as NSString).substring(with: $0.range) })
            XCTAssertEqual(values.count, 1, "The real request must expose one canonical durable identity.")
            let value = try XCTUnwrap(values.first)
            XCTAssertNotNil(UUID(uuidString: value))
            information.tap()
            return value
        }

        func selectRequest(_ id: String) throws {
            if app.buttons["miniapps-creation-new"].firstMatch.exists,
               try requestIdentity() == id { return }
            let saved = app.buttons["miniapps-creation-request-" + id].firstMatch
            reveal(saved)
            saved.tap()
            XCTAssertEqual(try requestIdentity(), id)
        }

        app.launch()
        openCreation()
        let new = app.buttons["miniapps-creation-new"].firstMatch
        if new.exists { new.tap() }
        let prompt = app.descendants(matching: .any)["miniapps-creation-prompt"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 15))
        let previous = prompt.value as? String ?? ""
        guard (previous.isEmpty || previous == prompt.placeholderValue),
              !app.staticTexts["miniapps-creation-reference-name"].exists,
              !app.descendants(matching: .any)["miniapps-creation-reference-error"].exists else {
            throw XCTSkip("An existing unsent Studio draft/reference is present. Preserve it and run this live acceptance on the dedicated simulator.")
        }
        app.buttons["miniapps-creation-engine"].tap()
        let expo = app.buttons["Expo"].firstMatch
        XCTAssertTrue(expo.waitForExistence(timeout: 10))
        expo.tap()
        prompt.tap()
        prompt.typeText("""
        Create a small Expo MiniApp with package ID dev.hanlin.studioqa.r\(nonce) and exact display name \(title). Put all runnable UI in the retained editable App.tsx entry. It must display the exact title \(title), a native accessible Increment button, and one accessible text element labeled Count: 0 initially. Each tap increments the counter, and its value persists when the app is closed and reopened. Use only the original supported SDK APIs and private package storage. No network, camera, notifications, or other device capabilities are needed. Validate, build and install the real package through the original MiniApp tools, retain its original source, and query the real installation result.
        """)
        let proceed = app.buttons["miniapps-creation-continue"].firstMatch
        reveal(proceed)
        XCTAssertTrue(proceed.isEnabled)
        proceed.tap()
        XCTAssertTrue(hanlin.wait(for: .runningForeground, timeout: 30),
                      "The original create request must open the real Hanlin AI receiving app.")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 600),
                      "The real authoring tools must return the compiled package to MiniApps; opening AI alone is not success.")
        let status = app.descendants(matching: .any)["miniapps-creation-status"].firstMatch
        reveal(status)
        let edit = app.buttons["miniapps-creation-edit-source"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 120),
                      "Only an actual installed receipt with a nonempty package identity may expose source editing.")
        let identity = try requestIdentity()
        let installed = XCTAttachment(screenshot: app.screenshot())
        installed.name = "Real AI creation installed through the original import receipt"
        installed.lifetime = .keepAlways
        add(installed)

        let catalog = app.buttons["miniapps-creation-open-catalog"].firstMatch
        reveal(catalog)
        catalog.tap()
        let card = app.buttons["hanlin-package-card-" + title].firstMatch
        revealCard(card)
        card.tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Count: 0"].waitForExistence(timeout: 15))
        let increment = app.buttons["Increment"].firstMatch
        XCTAssertTrue(increment.exists && increment.isHittable)
        increment.tap()
        XCTAssertTrue(app.staticTexts["Count: 1"].waitForExistence(timeout: 15))
        let close = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        close.tap()
        revealCard(card)
        card.tap()
        XCTAssertTrue(app.staticTexts["Count: 1"].waitForExistence(timeout: 30),
                      "The generated app must use the original persistent package storage.")
        app.buttons["hanlin-script-app-close"].tap()

        openCreation()
        try selectRequest(identity)
        XCTAssertEqual(try requestIdentity(), identity)
        reveal(edit)
        edit.tap()
        let editor = app.textViews["miniapps-studio-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 60),
                      "Edit source must open the actual digest-verified retained authoring project.")
        let original = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(original.contains(title), "The original App.tsx must contain this generated MiniApp's exact title.")
        let edited = original + "\n// " + editMarker + "\n"
        editor.tap()
        editor.press(forDuration: 1.2)
        let menuItem = app.menuItems["Select All"].firstMatch
        let menuButton = app.buttons["Select All"].firstMatch
        XCTAssertTrue(menuItem.waitForExistence(timeout: 5) || menuButton.waitForExistence(timeout: 5),
                      "The original native text selection menu must expose Select All.")
        (menuItem.exists ? menuItem : menuButton).tap()
        editor.typeText(edited)
        let exactEdit = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", edited), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [exactEdit], timeout: 20), .completed)
        app.buttons["miniapps-studio-editor-options"].tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertFalse(app.alerts["Editor"].exists)
        let source = XCTAttachment(screenshot: app.screenshot())
        source.name = "Real generated source edited in original Studio"
        source.lifetime = .keepAlways
        add(source)

        app.terminate()
        app.launch()
        openCreation()
        try selectRequest(identity)
        XCTAssertEqual(try requestIdentity(), identity,
                       "Relaunch must recover the same durable request, without enqueueing a new one.")
        let reopenedEdit = app.buttons["miniapps-creation-edit-source"].firstMatch
        reveal(reopenedEdit)
        reopenedEdit.tap()
        let restored = app.textViews["miniapps-studio-editor"].firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 60))
        XCTAssertEqual(restored.value as? String, edited,
                       "Opening retained source again must preserve the independent user's edits rather than recopy the archive.")
        app.buttons["miniapps-studio-editor-options"].tap()
        let export = app.buttons["miniapps-studio-export-package"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        XCTAssertTrue(export.isEnabled)
        export.tap()
        let cancelExport = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancelExport.waitForExistence(timeout: 120),
                      "Export must build this retained edited project through the original compiler and open the native Files exporter.")
        let exporting = XCTAttachment(screenshot: app.screenshot())
        exporting.name = "Original compiled Studio package in native Files export"
        exporting.lifetime = .keepAlways
        add(exporting)
        cancelExport.tap()
        XCTAssertTrue(restored.waitForExistence(timeout: 15))
        XCTAssertEqual(restored.value as? String, edited,
                       "Cancelling package export must preserve the original edited source.")
        XCTAssertFalse(app.alerts["Editor"].exists, "Cancelling Files export must not be shown as a compilation error.")

        let result = XCTAttachment(string: "request_id=\(identity)\npackage_name=\(title)\nsource_edit_marker=\(editMarker)\n")
        result.name = "Original Studio live creation and source persistence identities"
        result.lifetime = .keepAlways
        add(result)
    }


    func testStudioVisualExpoPropertyPersistsAndBuildsOriginalRuntime() throws {
        try runStudioVisualPropertyAcceptance(engine: "expo")
    }

    func testStudioVisualNativeScriptPropertyPersistsAndBuildsOriginalRuntime() throws {
        try runStudioVisualPropertyAcceptance(engine: "nativescript")
    }

    func testStudioNativeValueAlternativesPersistThroughOriginalBuildAndRuntime() throws {
        executionTimeAllowance = 900
        let nonce = String(UUID().uuidString.prefix(10))
        let folderName = "NativeValuesQA-" + nonce
        let title = "StudioNativeValues-" + nonce
        let example = "nativescript-hello-world"
        let runtimeIdentity = "w4-native-layout-" + nonce
        let statusIdentity = "w4-native-layout-status-" + nonce

        func only(_ elements: [XCUIElement]) throws -> XCUIElement {
            XCTAssertEqual(elements.count, 1, "The active native control must be uniquely identified.")
            guard elements.count == 1 else { throw NSError(domain: "StudioNativeValueAcceptance", code: 4) }
            return elements[0]
        }

        func pointAtAssignment(_ editor: XCUIElement, source: String, property: String) throws {
            let needle = "layout." + property + " = "
            XCTAssertEqual(source.components(separatedBy: needle).count, 2)
            let range = (source as NSString).range(of: needle)
            guard range.location != NSNotFound else {
                XCTFail("The actual authored project must contain exactly one original property assignment.")
                throw NSError(domain: "StudioNativeValueAcceptance", code: 1)
            }
            replaceStudioSource(editor, with: source)
            let caret = String.Index(utf16Offset: range.location + "layout.".utf16.count + 1, in: source)
            editor.typeText(String(repeating: XCUIKeyboardKey.leftArrow.rawValue, count: source[caret...].count))
            XCTAssertTrue((editor.value as? String)?.utf8.elementsEqual(source.utf8) == true,
                          "Only the real native caret moves; the authored source must remain byte-identical.")
        }

        func openNativeProperty(_ propertyName: String) throws {
            app.buttons["miniapps-studio-editor-options"].tap()
            let show = app.buttons["miniapps-studio-show-properties"].firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 10))
            show.tap()
            let options = app.buttons["miniapps-visual-structured-values"].firstMatch
            XCTAssertTrue(options.waitForExistence(timeout: 120))
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: options)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 120), .completed)
            options.tap()
            let properties = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "miniapps-native-property-"))
            XCTAssertTrue(properties.firstMatch.waitForExistence(timeout: 120),
                          "The real Node service and original NativeScript declaration must reach the Swift DTO consumer.")
            XCTAssertEqual(properties.count, 1)
            let property = try only(properties.allElementsBoundByIndex)
            XCTAssertTrue(property.label.contains(propertyName))
            property.tap()
            XCTAssertTrue(app.descendants(matching: .any)["miniapps-native-value-editor"].firstMatch.waitForExistence(timeout: 15))
            let apply = app.buttons["miniapps-native-apply"].firstMatch
            XCTAssertTrue(apply.waitForExistence(timeout: 15))
            XCTAssertFalse(apply.isEnabled, "Opening a property must not silently create an edit.")
        }

        func chooseFreshAlternative(_ type: String) throws {
            let alternatives = app.buttons["miniapps-native-alternative"].firstMatch
            XCTAssertTrue(alternatives.waitForExistence(timeout: 15))
            alternatives.tap()
            let branch = app.buttons.matching(NSPredicate(format: "label == %@", type))
            XCTAssertTrue(branch.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(branch.count, 1, "Use the original declared alternative, with no synthesized type or unit conversion.")
            try only(branch.allElementsBoundByIndex).tap()
            let setValues = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "miniapps-structured-set-"))
            XCTAssertTrue(setValues.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(setValues.count, 2, "Both required fields must start unset when changing original units.")
            XCTAssertFalse(app.buttons["miniapps-native-apply"].isEnabled)
        }

        func enterExplicitRecord(unit: String, number: String) throws {
            let setValues = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "miniapps-structured-set-"))
            for remaining in [2, 1] {
                XCTAssertEqual(setValues.count, remaining)
                let set = try XCTUnwrap(setValues.allElementsBoundByIndex.first)
                studioReveal(set)
                set.tap()
            }
            XCTAssertEqual(setValues.count, 0)
            let allowed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Allowed value"))
            XCTAssertTrue(allowed.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(allowed.count, 1)
            try only(allowed.allElementsBoundByIndex).tap()
            let unitChoice = app.buttons.matching(NSPredicate(format: "label == %@", unit))
            XCTAssertTrue(unitChoice.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(unitChoice.count, 1)
            try only(unitChoice.allElementsBoundByIndex).tap()
            let valuePredicate = NSPredicate(format: "identifier BEGINSWITH %@", "miniapps-structured-value-")
            let singleLine = app.textFields.matching(valuePredicate)
            let multiline = app.textViews.matching(valuePredicate)
            XCTAssertTrue(singleLine.firstMatch.waitForExistence(timeout: 5) || multiline.firstMatch.waitForExistence(timeout: 5))
            let fields = singleLine.allElementsBoundByIndex + multiline.allElementsBoundByIndex
            XCTAssertEqual(fields.count, 1)
            let field = try only(fields)
            XCTAssertTrue(field.value as? String == "" || field.value as? String == "Value",
                          "The previous numeric value must not be carried into a different unit.")
            XCTAssertFalse(app.buttons["miniapps-native-apply"].isEnabled)
            studioReveal(field)
            replaceStudioField(field, with: number)
            XCTAssertEqual(field.value as? String, number)
            XCTAssertTrue(app.buttons["miniapps-native-apply"].isEnabled)
        }

        func closeNativeInspection(_ property: String, cancelDraft: Bool) {
            if cancelDraft {
                let cancel = app.navigationBars[property].buttons["Cancel"].firstMatch
                XCTAssertTrue(cancel.waitForExistence(timeout: 10))
                cancel.tap()
                XCTAssertTrue(app.descendants(matching: .any)["miniapps-native-value-editor"].firstMatch.waitForNonExistence(timeout: 15))
                let done = app.navigationBars["Data and options"].buttons["Done"].firstMatch
                XCTAssertTrue(done.waitForExistence(timeout: 10))
                done.tap()
            }
            XCTAssertTrue(app.descendants(matching: .any)["miniapps-studio-native-values"].firstMatch.waitForNonExistence(timeout: 30))
            let done = app.buttons["miniapps-visual-done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 15))
            done.tap()
        }

        func assertOnlyValueChanged(before: String, after: String, property: String,
                                    opening: String, unit: String, value: Double) throws {
            let assignment = "layout." + property + " = "
            let original = assignment + opening + ";"
            XCTAssertEqual(before.components(separatedBy: original).count, 2)
            let originalRange = (before as NSString).range(of: original)
            guard originalRange.location != NSNotFound else {
                XCTFail("The precise original assignment is missing.")
                throw NSError(domain: "StudioNativeValueAcceptance", code: 2)
            }
            let start = originalRange.location + assignment.utf16.count
            let prefix = (before as NSString).substring(to: start)
            let suffix = (before as NSString).substring(from: start + opening.utf16.count)
            XCTAssertTrue(after.hasPrefix(prefix))
            XCTAssertTrue(after.hasSuffix(suffix))
            guard after.hasPrefix(prefix), after.hasSuffix(suffix),
                  after.utf16.count >= prefix.utf16.count + suffix.utf16.count else {
                throw NSError(domain: "StudioNativeValueAcceptance", code: 3)
            }
            let replacement = (after as NSString).substring(with: NSRange(
                location: prefix.utf16.count,
                length: after.utf16.count - prefix.utf16.count - suffix.utf16.count))
            // Accept only the original printer's whitespace variation. The
            // entire surrounding file and the two explicit scalar values stay exact.
            let json = replacement.replacingOccurrences(
                of: #"(?<=[{,])\s*(unit|value)\s*:"#,
                with: #""$1":"#, options: .regularExpression)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
            XCTAssertEqual(Set(object.keys), Set(["unit", "value"]))
            let keys = try NSRegularExpression(pattern: #""(?:unit|value)"\s*:"#)
            XCTAssertEqual(keys.numberOfMatches(in: json, range: NSRange(location: 0, length: json.utf16.count)), 2)
            XCTAssertEqual(object["unit"] as? String, unit)
            XCTAssertEqual(try XCTUnwrap(object["value"] as? NSNumber).doubleValue, value)
            XCTAssertTrue(after.utf8.elementsEqual((prefix + replacement + suffix).utf8))
        }

        app.launch()
        openStudioLibrary()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["New folder"].tap()
        let folderPrompt = app.alerts["New folder"].firstMatch
        XCTAssertTrue(folderPrompt.waitForExistence(timeout: 10))
        replaceStudioField(folderPrompt.textFields.firstMatch, with: folderName)
        folderPrompt.buttons["Save"].tap()
        let folder = app.buttons[folderName].firstMatch
        studioReveal(folder)
        folder.tap()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["miniapps-studio-open-gallery"].tap()
        let originalExample = app.buttons["miniapps-gallery-" + example].firstMatch
        XCTAssertTrue(originalExample.waitForExistence(timeout: 120))
        studioReveal(originalExample)
        originalExample.tap()
        let copied = app.alerts["Project copied"].firstMatch
        XCTAssertTrue(copied.waitForExistence(timeout: 30))
        copied.buttons["Open library"].tap()
        let projects = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", example + "-"))
        XCTAssertTrue(projects.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(projects.count, 1)
        let project = try only(projects.allElementsBoundByIndex)
        let projectName = project.label
        project.tap()
        let editor = selectStudioFile("index.ts")
        let originalSource = try XCTUnwrap(editor.value as? String)
        XCTAssertEqual(originalSource.components(separatedBy: "  return page;").count, 2)
        XCTAssertFalse(originalSource.contains("const layout ="))
        // Author a real project through the existing native editor. The
        // original SDK example, callback and installed source remain in use.
        let authored = """
          // שלום 😀 é — original WIDTH-PX and HEIGHT-PERCENT consumer cases.
          const layout = new StackLayout();
          layout.width = {unit: "dip", value: 24};
          layout.height = 0.5;
          layout.backgroundColor = '#315ACB';
          layout.automationText = '\(runtimeIdentity)';
          layout.accessible = true;
          layout.accessibilityLabel = 'Native typed geometry';
          const nativeValueStatus = new Label();
          nativeValueStatus.automationText = '\(statusIdentity)';
          nativeValueStatus.textWrap = true;
          nativeValueStatus.text = 'Awaiting original native layout';
          content.addChild(nativeValueStatus);
          content.addChild(layout);
          const observeNativeLayout = () => {
            nativeValueStatus.text = JSON.stringify({
              width: layout.width,
              height: layout.height,
              measuredWidth: layout.getMeasuredWidth(),
              measuredHeight: layout.getMeasuredHeight()
            });
          };
          layout.on('layoutChanged', observeNativeLayout);
          button.on(Button.tapEvent, observeNativeLayout);
        """
        let seededSource = originalSource.replacingOccurrences(of: "  return page;", with: authored + "\n  return page;")
        try pointAtAssignment(editor, source: seededSource, property: "width")
        try openNativeProperty("width")
        try chooseFreshAlternative("LengthPxUnit")
        closeNativeInspection("width", cancelDraft: true)
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        XCTAssertTrue((editor.value as? String)?.utf8.elementsEqual(seededSource.utf8) == true,
                      "Canceling the fresh unit draft must not save any source edit.")

        var changedSource = seededSource
        for (property, type, unit, number, opening, numericValue) in [
            ("width", "LengthPxUnit", "px", "48", "{unit: \"dip\", value: 24}", 48.0),
            ("height", "LengthPercentUnit", "%", "0.25", "0.5", 0.25)
        ] {
            let before = changedSource
            try pointAtAssignment(editor, source: before, property: property)
            try openNativeProperty(property)
            try chooseFreshAlternative(type)
            try enterExplicitRecord(unit: unit, number: number)
            app.buttons["miniapps-native-apply"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["miniapps-native-value-editor"].firstMatch.waitForNonExistence(timeout: 120),
                          "The actual Swift DTO and Darwin workspace transaction must authenticate and save the original compiler proposal.")
            closeNativeInspection(property, cancelDraft: false)
            XCTAssertTrue(editor.waitForExistence(timeout: 15))
            changedSource = try XCTUnwrap(editor.value as? String)
            try assertOnlyValueChanged(before: before, after: changedSource, property: property,
                                       opening: opening, unit: unit, value: numericValue)
            XCTAssertFalse(app.alerts["Editor"].exists)
        }

        let manifestEditor = selectStudioFile("script.json")
        let oldManifest = try XCTUnwrap(manifestEditor.value as? String)
        var package = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(oldManifest.utf8)) as? [String: Any])
        XCTAssertEqual(package["hanlinRuntime"] as? String, "hanlin-nativescript")
        package["name"] = title
        let manifestData = try JSONSerialization.data(withJSONObject: package, options: [.prettyPrinted, .sortedKeys])
        replaceStudioSource(manifestEditor, with: String(decoding: manifestData, as: UTF8.self))
        app.buttons["miniapps-studio-editor-options"].tap()
        app.buttons["Save"].tap()
        app.buttons["miniapps-studio-build-install"].tap()
        let install = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 180))
        XCTAssertTrue(install.isEnabled)
        install.tap()
        XCTAssertTrue(install.waitForNonExistence(timeout: 90))
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
        let importDone = app.buttons["hanlin-package-import-done"].firstMatch
        XCTAssertTrue(importDone.waitForExistence(timeout: 30))
        importDone.tap()

        app.terminate()
        app.launch()
        let card = app.buttons["hanlin-package-card-" + title].firstMatch
        revealCard(card)
        card.tap()
        let action = app.buttons["Say hello"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 45))
        action.tap()
        XCTAssertTrue(app.staticTexts["Button taps: 1"].waitForExistence(timeout: 20))
        let probe = app.descendants(matching: .any)[runtimeIdentity].firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(probe.frame.width, 0)
        XCTAssertGreaterThan(probe.frame.height, 0)
        let status = app.staticTexts[statusIdentity].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        let actual = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(status.label.utf8)) as? [String: Any])
        let actualWidth = try XCTUnwrap(actual["width"] as? [String: Any])
        let actualHeight = try XCTUnwrap(actual["height"] as? [String: Any])
        XCTAssertEqual(actualWidth["unit"] as? String, "px")
        XCTAssertEqual(try XCTUnwrap(actualWidth["value"] as? NSNumber).doubleValue, 48)
        XCTAssertEqual(actualHeight["unit"] as? String, "%")
        XCTAssertEqual(try XCTUnwrap(actualHeight["value"] as? NSNumber).doubleValue, 0.25)
        XCTAssertEqual(try XCTUnwrap(actual["measuredWidth"] as? NSNumber).doubleValue, 48,
                       "The original NativeScript runtime must measure the explicit pixel width.")
        XCTAssertGreaterThan(try XCTUnwrap(actual["measuredHeight"] as? NSNumber).doubleValue, 0)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Original NativeScript typed units after cold launch"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let observation = XCTAttachment(string: status.label)
        observation.name = "Actual original NativeScript layout properties and measured dimensions"
        observation.lifetime = .keepAlways
        add(observation)
        let close = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        close.tap()
        openStudioLibrary()
        studioReveal(folder)
        folder.tap()
        let reopened = app.buttons[projectName].firstMatch
        XCTAssertTrue(reopened.waitForExistence(timeout: 20))
        reopened.tap()
        let restored = selectStudioFile("index.ts")
        XCTAssertTrue((restored.value as? String)?.utf8.elementsEqual(changedSource.utf8) == true,
                      "Both exact original compiler edits must survive build/install and the real process relaunch.")
        let evidence = XCTAttachment(string: "project=\(projectName)\nfolder=\(folderName)\npackage=\(title)\n" + changedSource)
        evidence.name = "Original Studio native value consumer identities and persisted source"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    private func runStudioVisualPropertyAcceptance(engine: String) throws {
        executionTimeAllowance = 900
        let nonce = String(UUID().uuidString.prefix(10))
        let folderName = "VisualQA-" + nonce
        let example = engine + "-hello-world"
        let sourceFile = engine == "expo" ? "App.tsx" : "index.ts"
        let propertyName = engine == "expo" ? "label" : "text"
        let originalValue = engine == "expo" ? "Say hello" : "Hello from NativeScript!"
        let marker = "שלום " + nonce
        let title = "StudioVisual-" + engine + "-" + nonce

        func pointAtOriginalLiteral(_ editor: XCUIElement, source: String) throws {
            let range = (source as NSString).range(of: originalValue)
            XCTAssertNotEqual(range.location, NSNotFound)
            guard range.location != NSNotFound else { throw NSError(domain: "StudioVisualAcceptance", code: 1) }
            replaceStudioSource(editor, with: source)
            let caret = String.Index(utf16Offset: range.location + 1, in: source)
            // Actual native keyboard navigation moves over characters. The
            // product converts that real UITextView caret to UTF-16 for TS.
            let moves = source[caret...].count
            editor.typeText(String(repeating: XCUIKeyboardKey.leftArrow.rawValue, count: moves))
            XCTAssertTrue((editor.value as? String)?.utf8.elementsEqual(source.utf8) == true,
                          "Moving the native caret must not modify the original example.")
        }

        func openProperty() -> XCUIElement {
            app.buttons["miniapps-studio-editor-options"].tap()
            let show = app.buttons["miniapps-studio-show-properties"].firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 10))
            show.tap()
            let property = app.buttons["miniapps-visual-property-" + propertyName].firstMatch
            XCTAssertTrue(property.waitForExistence(timeout: 120),
                          "The actual installed SDK declaration and original TypeScript service must expose this existing literal.")
            if engine == "expo" {
                XCTAssertFalse(app.buttons["miniapps-visual-property-onPress"].exists,
                               "The existing dynamic callback must not become an editable literal.")
            }
            property.tap()
            let sourceInformation = app.buttons["Source information"].firstMatch
            XCTAssertTrue(sourceInformation.waitForExistence(timeout: 10))
            sourceInformation.tap()
            let package = engine == "expo" ? "@expo/ui@" : "@nativescript/core@"
            XCTAssertTrue(app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", package, package))
                .firstMatch.waitForExistence(timeout: 15),
                "Property provenance must come from the actual original SDK package.")
            let field = app.textFields["miniapps-visual-value"].firstMatch
            let multiline = app.textViews["miniapps-visual-value"].firstMatch
            XCTAssertTrue(field.exists || multiline.exists)
            let value = field.exists ? field : multiline
            studioReveal(value)
            return value
        }

        app.launch()
        openStudioLibrary()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["New folder"].tap()
        let folderPrompt = app.alerts["New folder"].firstMatch
        XCTAssertTrue(folderPrompt.waitForExistence(timeout: 10))
        replaceStudioField(folderPrompt.textFields.firstMatch, with: folderName)
        folderPrompt.buttons["Save"].tap()
        let folder = app.buttons[folderName].firstMatch
        studioReveal(folder)
        folder.tap()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["miniapps-studio-open-gallery"].tap()
        let originalExample = app.buttons["miniapps-gallery-" + example].firstMatch
        XCTAssertTrue(originalExample.waitForExistence(timeout: 120))
        studioReveal(originalExample)
        originalExample.tap()
        let copied = app.alerts["Project copied"].firstMatch
        XCTAssertTrue(copied.waitForExistence(timeout: 30))
        copied.buttons["Open library"].tap()
        let projects = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", example + "-"))
        XCTAssertTrue(projects.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(projects.count, 1, "Only this newly copied SDK project belongs in the fresh nonce folder.")
        let projectName = projects.firstMatch.label
        projects.firstMatch.tap()
        let editor = selectStudioFile(sourceFile)
        let originalSource = try XCTUnwrap(editor.value as? String)
        try pointAtOriginalLiteral(editor, source: originalSource)

        let discarded = openProperty()
        replaceStudioField(discarded, with: "Unapplied-" + nonce)
        let back = app.navigationBars[propertyName].buttons["Properties"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        app.buttons["miniapps-visual-done"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        XCTAssertTrue((editor.value as? String)?.utf8.elementsEqual(originalSource.utf8) == true,
                      "Leaving a property draft without Apply must not change the source.")
        try pointAtOriginalLiteral(editor, source: originalSource)
        let field = openProperty()
        XCTAssertEqual(field.value as? String, originalValue)
        replaceStudioField(field, with: marker)
        let apply = app.buttons["miniapps-visual-apply"].firstMatch
        studioReveal(apply)
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        let propertyEditor = app.descendants(matching: .any)["miniapps-studio-property-editor"].firstMatch
        let applied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: propertyEditor)
        XCTAssertEqual(XCTWaiter.wait(for: [applied], timeout: 120), .completed,
                       "The original compiler must propose, authenticate and save the edit successfully.")
        XCTAssertFalse(app.descendants(matching: .any)["miniapps-visual-error"].exists)
        app.buttons["miniapps-visual-done"].tap()
        let changedSource = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(changedSource.contains(marker))
        XCTAssertFalse(changedSource.contains(originalValue))
        XCTAssertEqual(changedSource.components(separatedBy: marker).count, 2)
        XCTAssertFalse(app.alerts["Editor"].exists)

        // Rename only this copied package through the existing source editor.
        // Other installed packages, examples, permissions and user data remain untouched.
        let manifestEditor = selectStudioFile("script.json")
        let oldManifest = try XCTUnwrap(manifestEditor.value as? String)
        var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(oldManifest.utf8)) as? [String: Any])
        XCTAssertEqual(manifest["hanlinRuntime"] as? String, "hanlin-" + engine)
        manifest["name"] = title
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        replaceStudioSource(manifestEditor, with: String(decoding: manifestData, as: UTF8.self))
        app.buttons["miniapps-studio-editor-options"].tap()
        app.buttons["Save"].tap()
        app.buttons["miniapps-studio-build-install"].tap()
        let install = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 180),
                      "Preview must be the real original compiler/package-import path.")
        XCTAssertTrue(install.isEnabled)
        install.tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: install)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 90), .completed)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
        let done = app.buttons["hanlin-package-import-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30))
        done.tap()

        app.terminate()
        app.launch()
        let card = app.buttons["hanlin-package-card-" + title].firstMatch
        revealCard(card)
        card.tap()
        let action = app.buttons[engine == "expo" ? marker : "Say hello"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 45))
        if engine == "nativescript" {
            XCTAssertTrue(app.staticTexts[marker].waitForExistence(timeout: 15))
        }
        action.tap()
        XCTAssertTrue(app.staticTexts["Button taps: 1"].waitForExistence(timeout: 20),
                      "The real original runtime callback must remain functional after the property edit.")
        let runtime = XCTAttachment(screenshot: app.screenshot())
        runtime.name = "Original " + engine + " runtime after visual property edit"
        runtime.lifetime = .keepAlways
        add(runtime)
        let close = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        close.tap()
        openStudioLibrary()
        studioReveal(folder)
        folder.tap()
        let reopenedProject = app.buttons[projectName].firstMatch
        XCTAssertTrue(reopenedProject.waitForExistence(timeout: 20))
        reopenedProject.tap()
        let restored = selectStudioFile(sourceFile)
        XCTAssertTrue((restored.value as? String)?.utf8.elementsEqual(changedSource.utf8) == true,
                      "The same independent source edit must survive original build/install and process relaunch.")
        let identity = XCTAttachment(string: "engine=\(engine)\nproject_folder=\(folderName)\nproject=\(projectName)\npackage=\(title)\nvalue=\(marker)\n")
        identity.name = "Original Studio visual property acceptance identities"
        identity.lifetime = .keepAlways
        add(identity)
    }


    private func studioReveal(_ element: XCUIElement) {
        for towardStart in [true, false] {
            for _ in 0..<12 {
                if element.exists && element.isHittable { return }
                if towardStart { app.swipeDown() } else { app.swipeUp() }
            }
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    private func openStudioLibrary() {
        let studio = app.buttons["miniapps-open-studio"].firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 30))
        studio.tap()
        let files = app.buttons["miniapps-studio-creation-files"].firstMatch
        if files.exists { files.tap() }
        else { app.buttons["Creation files"].firstMatch.tap() }
        let local = app.buttons["miniapps-studio-local-projects"].firstMatch
        XCTAssertTrue(local.waitForExistence(timeout: 15))
        local.tap()
        XCTAssertTrue(app.buttons["miniapps-studio-add"].waitForExistence(timeout: 30))
    }

    private func replaceStudioSource(_ editor: XCUIElement, with source: String) {
        XCTAssertTrue(editor.waitForExistence(timeout: 30))
        editor.tap()
        editor.press(forDuration: 1.1)
        let item = app.menuItems["Select All"].firstMatch
        let button = app.buttons["Select All"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5) || button.waitForExistence(timeout: 5),
                      "Use the actual native editor selection menu; no source file is injected.")
        (item.exists ? item : button).tap()
        editor.typeText(source)
        let exact = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", source), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [exact], timeout: 20), .completed)
        XCTAssertTrue((editor.value as? String)?.utf8.elementsEqual(source.utf8) == true)
    }

    private func replaceStudioField(_ field: XCUIElement, with value: String) {
        XCTAssertTrue(field.exists && field.isHittable)
        let previous = field.value as? String ?? ""
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + value)
        let exact = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [exact], timeout: 15), .completed)
    }

    private func selectStudioFile(_ path: String) -> XCUIElement {
        let files = app.buttons["miniapps-studio-files"].firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 30))
        files.tap()
        let item = app.buttons[path].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.tap()
        let editor = app.textViews["miniapps-studio-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        return editor
    }


    func testStudioFormQuizValidatesAnswersAndRestoresSavedWork() throws {
        let title = try installStudioDemo("expo-form-quiz", engine: "expo")
        let prefix = "demo.formQuiz."
        expectStudioDemoText(prefix + "status", "עדיין אין עבודה שמורה. אפשר להתחיל.")
        selectStudioDemoSegment(prefix + "language", option: "English")
        tapStudioDemo(prefix + "submit")
        expectStudioDemoText(prefix + "status",
                             "Enter a valid name and answer every question. The name is limited to 80 characters.")
        XCTAssertFalse(app.descendants(matching: .any)[prefix + "result"].exists)

        let learner = "לומד־" + String(UUID().uuidString.prefix(8))
        let name = app.textFields[prefix + "name"].firstMatch
        studioReveal(name)
        replaceStudioField(name, with: learner)
        selectStudioDemoOption(prefix + "answer.focus", option: "The main idea")
        selectStudioDemoOption(prefix + "answer.check", option: "Explain in your own words")
        selectStudioDemoOption(prefix + "answer.save", option: "Save and wait for confirmation")
        tapStudioDemo(prefix + "submit")
        expectStudioDemoText(prefix + "result", learner + " — Correct answers: 3 / 3")
        selectStudioDemoOption(prefix + "answer.focus", option: "Only the letter count")
        XCTAssertTrue(app.descendants(matching: .any)[prefix + "result"].firstMatch.waitForNonExistence(timeout: 15),
                      "Changing an answer must invalidate the old submitted result.")
        tapStudioDemo(prefix + "submit")
        expectStudioDemoText(prefix + "result", learner + " — Correct answers: 2 / 3")
        selectStudioDemoOption(prefix + "answer.focus", option: "The main idea")
        tapStudioDemo(prefix + "submit")
        expectStudioDemoText(prefix + "result", learner + " — Correct answers: 3 / 3")
        captureStudioDemo("Form quiz actual English answer callbacks")
        selectStudioDemoSegment(prefix + "language", option: "עברית")
        let result = learner + " — תשובות נכונות: 3 / 3"
        expectStudioDemoText(prefix + "result", result)
        cancelStudioDemoReset(prefix)
        expectStudioDemoText(prefix + "result", result)
        saveAndRelaunchStudioDemo(title, prefix: prefix,
                                 saved: "נשמר בהצלחה.", loaded: "העבודה השמורה נטענה.")
        expectStudioDemoText(prefix + "result", result)
        studioReveal(name)
        XCTAssertTrue((name.value as? String)?.utf8.elementsEqual(learner.utf8) == true)
        captureStudioDemo("Form quiz Hebrew saved state after original process relaunch")
    }

    func testStudioReadingDemoRestoresPositionMarksBookmarkAndTextSize() throws {
        let title = try installStudioDemo("expo-reading-study", engine: "expo")
        let prefix = "demo.readingStudy."
        expectStudioDemoText(prefix + "status", "עדיין אין עבודה שמורה. אפשר להתחיל.")
        expectStudioDemoText(prefix + "position", "פסקה 1 / 5")
        tapStudioDemo(prefix + "next")
        expectStudioDemoText(prefix + "position", "פסקה 2 / 5")
        expectStudioDemoText(prefix + "readCount", "פסקאות שסומנו כנקראו: 0 / 5")
        selectStudioDemoSegment(prefix + "language", option: "English")
        tapStudioDemo(prefix + "toggleRead")
        expectStudioDemoText(prefix + "readCount", "Paragraphs marked as read: 1 / 5")
        tapStudioDemo(prefix + "toggleRead")
        expectStudioDemoText(prefix + "readCount", "Paragraphs marked as read: 0 / 5")
        tapStudioDemo(prefix + "toggleRead")
        tapStudioDemo(prefix + "toggleBookmark")
        expectStudioDemoText(prefix + "bookmarkPosition", "Bookmark at paragraph 2")
        incrementStudioDemoStepper(prefix + "fontSize", count: 1)
        expectStudioDemoText(prefix + "fontSize", "Text size: 22")
        for position in 3...5 {
            tapStudioDemo(prefix + "next")
            expectStudioDemoText(prefix + "position", "Paragraph \(position) / 5")
        }
        let next = app.buttons[prefix + "next"].firstMatch
        studioReveal(next)
        XCTAssertFalse(next.isEnabled, "The last paragraph must not advance beyond the original content.")
        expectStudioDemoText(prefix + "readCount", "Paragraphs marked as read: 1 / 5")
        tapStudioDemo(prefix + "returnBookmark")
        expectStudioDemoText(prefix + "position", "Paragraph 2 / 5")
        cancelStudioDemoReset(prefix)
        expectStudioDemoText(prefix + "bookmarkPosition", "Bookmark at paragraph 2")
        captureStudioDemo("Reading actual English bookmark and mark controls")
        selectStudioDemoSegment(prefix + "language", option: "עברית")
        saveAndRelaunchStudioDemo(title, prefix: prefix,
                                 saved: "נשמר בהצלחה.", loaded: "העבודה השמורה נטענה.")
        expectStudioDemoText(prefix + "position", "פסקה 2 / 5")
        expectStudioDemoText(prefix + "readCount", "פסקאות שסומנו כנקראו: 1 / 5")
        expectStudioDemoText(prefix + "bookmarkPosition", "הסימנייה נמצאת בפסקה 2")
        expectStudioDemoText(prefix + "fontSize", "גודל הטקסט: 22")
        captureStudioDemo("Reading Hebrew position and saved state after original process relaunch")
    }

    func testStudioDashboardUsesEnteredChartValuesAndRestoresSavedWork() throws {
        let title = try installStudioDemo("expo-study-dashboard", engine: "expo")
        let prefix = "demo.studyDashboard."
        expectStudioDemoText(prefix + "status", "עדיין אין עבודה שמורה. אפשר להתחיל.")
        selectStudioDemoSegment(prefix + "language", option: "English")
        expectStudioDemoText(prefix + "total", "Total minutes: 0")
        incrementStudioDemoStepper(prefix + "minutes", count: 6)
        expectStudioDemoText(prefix + "minutes", "Study minutes: 30")
        selectStudioDemoOption(prefix + "day", option: "Tue")
        incrementStudioDemoStepper(prefix + "minutes", count: 3)
        expectStudioDemoText(prefix + "minutes", "Study minutes: 15")
        selectStudioDemoOption(prefix + "day", option: "Sat")
        incrementStudioDemoStepper(prefix + "minutes", count: 12)
        expectStudioDemoText(prefix + "minutes", "Study minutes: 60")
        expectStudioDemoText(prefix + "total", "Total minutes: 105")
        expectStudioDemoText(prefix + "goalDays", "Days reaching the goal: 2 / 7")
        for (day, value) in [(0, "Sun: 30"), (1, "Mon: 0"), (2, "Tue: 15"),
                             (3, "Wed: 0"), (4, "Thu: 0"), (5, "Fri: 0"), (6, "Sat: 60")] {
            expectStudioDemoText(prefix + "value.\(day)", value)
        }
        selectStudioDemoSegment(prefix + "chartType", option: "Line")
        let chart = app.descendants(matching: .any)[prefix + "chart"].firstMatch
        studioReveal(chart)
        XCTAssertGreaterThan(chart.frame.width, 0)
        XCTAssertGreaterThan(chart.frame.height, 0)
        captureStudioDemo("Original native chart with entered 105-minute English data")
        cancelStudioDemoReset(prefix)
        expectStudioDemoText(prefix + "total", "Total minutes: 105")
        selectStudioDemoSegment(prefix + "language", option: "עברית")
        expectStudioDemoText(prefix + "total", "סך דקות: 105")
        selectStudioDemoSegment(prefix + "language", option: "English")
        saveAndRelaunchStudioDemo(title, prefix: prefix,
                                 saved: "Saved successfully.", loaded: "Saved work loaded.")
        expectStudioDemoText(prefix + "total", "Total minutes: 105")
        expectStudioDemoText(prefix + "goalDays", "Days reaching the goal: 2 / 7")
        expectStudioDemoText(prefix + "minutes", "Study minutes: 60")
        expectStudioDemoText(prefix + "goal", "Daily goal in minutes: 30")
        for (day, value) in [(0, "Sun: 30"), (1, "Mon: 0"), (2, "Tue: 15"),
                             (3, "Wed: 0"), (4, "Thu: 0"), (5, "Fri: 0"), (6, "Sat: 60")] {
            expectStudioDemoText(prefix + "value.\(day)", value)
        }
        let line = app.descendants(matching: .any)[prefix + "chartType"].firstMatch.buttons["Line"].firstMatch
        studioReveal(line)
        XCTAssertTrue(line.isSelected, "The selected original chart style must survive the actual storage round trip.")
        captureStudioDemo("Dashboard restored from original package storage")
    }

    func testStudioLightsGameSolvesUndoesAndRestoresTheActualBoard() throws {
        let title = try installStudioDemo("expo-lights-game", engine: "expo")
        let prefix = "demo.lightsGame."
        expectStudioDemoText(prefix + "status", "עדיין אין עבודה שמורה. אפשר להתחיל.")
        selectStudioDemoSegment(prefix + "language", option: "English")
        expectStudioDemoText(prefix + "moves", "Moves: 0")
        for index in [0, 4, 8] { tapStudioDemo(prefix + "cell.\(index)") }
        expectStudioDemoText(prefix + "moves", "Moves: 3")
        expectStudioDemoText(prefix + "remaining", "Lights remaining: 0")
        expectStudioDemoText(prefix + "solved", "All lights are off — you solved the puzzle!")
        for index in 0..<9 {
            let cell = app.buttons[prefix + "cell.\(index)"].firstMatch
            studioReveal(cell)
            XCTAssertFalse(cell.isEnabled, "A solved original puzzle must reject additional moves.")
        }
        tapStudioDemo(prefix + "undo")
        XCTAssertTrue(app.descendants(matching: .any)[prefix + "solved"].firstMatch.waitForNonExistence(timeout: 15))
        expectStudioDemoText(prefix + "moves", "Moves: 2")
        tapStudioDemo(prefix + "cell.8")
        expectStudioDemoText(prefix + "solved", "All lights are off — you solved the puzzle!")
        selectStudioDemoOption(prefix + "puzzle", option: "Edges")
        tapStudioDemo(prefix + "cancelPuzzle")
        expectStudioDemoText(prefix + "moves", "Moves: 3")
        expectStudioDemoText(prefix + "solved", "All lights are off — you solved the puzzle!")
        selectStudioDemoOption(prefix + "puzzle", option: "Edges")
        tapStudioDemo(prefix + "confirmPuzzle")
        expectStudioDemoText(prefix + "moves", "Moves: 0")
        XCTAssertFalse(app.descendants(matching: .any)[prefix + "solved"].exists)
        tapStudioDemo(prefix + "cell.1")
        expectStudioDemoText(prefix + "moves", "Moves: 1")
        let board = (0..<9).map { index -> String in
            let cell = app.buttons[prefix + "cell.\(index)"].firstMatch
            studioReveal(cell)
            XCTAssertTrue(cell.isEnabled)
            return cell.label
        }
        cancelStudioDemoReset(prefix)
        expectStudioDemoText(prefix + "moves", "Moves: 1")
        captureStudioDemo("Lights actual win undo and selected-puzzle callbacks")
        selectStudioDemoSegment(prefix + "language", option: "עברית")
        expectStudioDemoText(prefix + "moves", "מהלכים: 1")
        selectStudioDemoSegment(prefix + "language", option: "English")
        saveAndRelaunchStudioDemo(title, prefix: prefix,
                                 saved: "Saved successfully.", loaded: "Saved work loaded.")
        expectStudioDemoText(prefix + "moves", "Moves: 1")
        for index in 0..<9 {
            let cell = app.buttons[prefix + "cell.\(index)"].firstMatch
            studioReveal(cell)
            XCTAssertTrue(cell.label.utf8.elementsEqual(board[index].utf8))
            XCTAssertTrue(cell.isEnabled)
        }
        for index in [3, 5, 7] { tapStudioDemo(prefix + "cell.\(index)") }
        expectStudioDemoText(prefix + "moves", "Moves: 4")
        expectStudioDemoText(prefix + "remaining", "Lights remaining: 0")
        expectStudioDemoText(prefix + "solved", "All lights are off — you solved the puzzle!")
        captureStudioDemo("Lights restored exact partial board and real completion")
    }

    func testStudioNativeImageEditorTransformsUndoesAndRestoresSavedState() throws {
        let title = try installStudioDemo("nativescript-image-drawing", engine: "nativescript")
        let prefix = "demo.imageEditor."
        expectStudioDemoText(prefix + "status", "מוכן לעריכה. שמירה תיצור מצב לשימוש הבא.")
        let image = app.descendants(matching: .any)["miniapps-drawing-image"].firstMatch
        studioReveal(image)
        XCTAssertGreaterThan(image.frame.width, 0)
        XCTAssertGreaterThan(image.frame.height, 0)
        tapStudioDemo(prefix + "language")
        expectStudioDemoText(prefix + "transform", "Rotation / scale / position: \u{2066}0° · 100% · (0, 0)\u{2069}")
        for angle in [45, 90, 180] {
            tapStudioDemo("miniapps-drawing-rotate")
            expectStudioDemoText(prefix + "transform",
                                 "Rotation / scale / position: \u{2066}\(angle)° · 100% · (0, 0)\u{2069}")
            studioReveal(image)
            captureStudioDemo("Original native image rotation \(angle)")
        }
        tapStudioDemo(prefix + "zoomIn")
        tapStudioDemo(prefix + "right")
        tapStudioDemo(prefix + "up")
        expectStudioDemoText(prefix + "transform", "Rotation / scale / position: \u{2066}180° · 125% · (8, -8)\u{2069}")
        tapStudioDemo(prefix + "undo")
        let edited = "Rotation / scale / position: \u{2066}180° · 125% · (8, 0)\u{2069}"
        expectStudioDemoText(prefix + "transform", edited)
        tapStudioDemo(prefix + "compare")
        expectStudioDemoText(prefix + "viewMode", "Before editing")
        expectStudioDemoText(prefix + "transform", edited)
        studioReveal(image)
        captureStudioDemo("Original native image before comparison")
        tapStudioDemo(prefix + "compare")
        expectStudioDemoText(prefix + "viewMode", "After editing")
        studioReveal(image)
        captureStudioDemo("Original native image after comparison")
        cancelStudioDemoReset(prefix)
        expectStudioDemoText(prefix + "transform", edited)
        tapStudioDemo(prefix + "language")
        let hebrew = "סיבוב / קנה מידה / מיקום: \u{2066}180° · 125% · (8, 0)\u{2069}"
        expectStudioDemoText(prefix + "transform", hebrew)
        saveAndRelaunchStudioDemo(title, prefix: prefix,
                                 saved: "המצב נשמר.", loaded: "המצב השמור נטען.")
        expectStudioDemoText(prefix + "transform", hebrew)
        expectStudioDemoText(prefix + "viewMode", "אחרי העריכה")
        let undo = app.buttons[prefix + "undo"].firstMatch
        studioReveal(undo)
        XCTAssertFalse(undo.isEnabled, "Undo is intentionally transient; it must not replay another Page's history.")
        let save = app.buttons[prefix + "save"].firstMatch
        studioReveal(save)
        XCTAssertFalse(save.isEnabled, "The reopened original state must equal the actual acknowledged save.")
        captureStudioDemo("Native image Hebrew saved transform after original process relaunch")
        // PNG byte/pixel verification belongs to the original scoped-file gate.
        // This UI case does not treat an exported-file status label as that proof.
    }

    private func installStudioDemo(_ example: String, engine: String) throws -> String {
        executionTimeAllowance = 900
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let folderName = "W4Demo-" + nonce
        let title = example + "-QA-" + String(nonce.prefix(12))
        let packageID = "dev.hanlin.studioqa.r" + nonce
        app.launch()
        openStudioLibrary()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["New folder"].tap()
        let folderPrompt = app.alerts["New folder"].firstMatch
        XCTAssertTrue(folderPrompt.waitForExistence(timeout: 10))
        replaceStudioField(folderPrompt.textFields.firstMatch, with: folderName)
        folderPrompt.buttons["Save"].tap()
        let folder = app.buttons[folderName].firstMatch
        studioReveal(folder)
        folder.tap()
        app.buttons["miniapps-studio-add"].tap()
        app.buttons["miniapps-studio-open-gallery"].tap()
        let originalExample = app.buttons["miniapps-gallery-" + example].firstMatch
        XCTAssertTrue(originalExample.waitForExistence(timeout: 120),
                      "The admitted original SDK must contain this exact W4 project; no replacement fixture or silent skip is allowed.")
        studioReveal(originalExample)
        originalExample.tap()
        let copied = app.alerts["Project copied"].firstMatch
        XCTAssertTrue(copied.waitForExistence(timeout: 30))
        copied.buttons["Open library"].tap()
        let projects = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", example + "-"))
        XCTAssertTrue(projects.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(projects.count, 1, "This nonce folder must contain only the original independent project copy.")
        let projectName = projects.firstMatch.label
        projects.firstMatch.tap()
        let editor = selectStudioFile("script.json")
        let original = try XCTUnwrap(editor.value as? String)
        let originalManifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(original.utf8)) as? [String: Any])
        XCTAssertEqual(originalManifest["hanlinRuntime"] as? String, "hanlin-" + engine)
        XCTAssertEqual(originalManifest["capabilities"] as? [String], ["files"])
        var manifest = originalManifest
        manifest["name"] = title
        manifest["hanlinAppID"] = packageID
        let names = try XCTUnwrap(originalManifest["localizedNames"] as? [String: String])
        XCTAssertFalse(names.isEmpty)
        manifest["localizedNames"] = names.mapValues { _ in title }
        // Keep every other authoring/capability field, including the actual entry,
        // while ensuring this acceptance cannot upgrade an existing demo package.
        var unchangedOriginal = originalManifest
        var unchangedCandidate = manifest
        for key in ["name", "hanlinAppID", "localizedNames"] {
            unchangedOriginal.removeValue(forKey: key)
            unchangedCandidate.removeValue(forKey: key)
        }
        XCTAssertEqual(try JSONSerialization.data(withJSONObject: unchangedCandidate, options: [.sortedKeys]),
                       try JSONSerialization.data(withJSONObject: unchangedOriginal, options: [.sortedKeys]))
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        let changed = String(decoding: manifestData, as: UTF8.self)
        replaceStudioSource(editor, with: changed)
        app.buttons["miniapps-studio-editor-options"].tap()
        app.buttons["Save"].tap()
        XCTAssertFalse(app.alerts["Editor"].exists)
        app.buttons["miniapps-studio-build-install"].tap()
        let install = app.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 240),
                      "The original compiler, source validator and package inspection must produce the actual install preview.")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-diagnostics-sheet"].exists)
        studioReveal(install)
        XCTAssertTrue(install.isEnabled)
        install.tap()
        XCTAssertTrue(install.waitForNonExistence(timeout: 90),
                      "Installation must finish through the original package store; opening preview is not installation.")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-import-error-message"].exists)
        let done = app.buttons["hanlin-package-import-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30))
        done.tap()
        let identity = XCTAttachment(string: "example=\(example)\nengine=\(engine)\nproject_folder=\(folderName)\nproject=\(projectName)\npackage_name=\(title)\nhanlinAppID=\(packageID)\n")
        identity.name = "Original Studio W4 independent project and installation identities"
        identity.lifetime = .keepAlways
        add(identity)
        app.terminate()
        app.launch()
        openStudioDemo(title)
        return title
    }

    private func openStudioDemo(_ title: String) {
        XCTAssertTrue(app.buttons["hanlin-apps-add"].firstMatch.waitForExistence(timeout: 30))
        let search = app.searchFields["Search Apps"].firstMatch
        studioReveal(search)
        replaceStudioField(search, with: title)
        let cards = app.buttons.matching(identifier: "hanlin-package-card-" + title)
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30))
        XCTAssertEqual(cards.count, 1, "Only this nonce package may satisfy the actual installed catalogue lookup.")
        studioReveal(card)
        card.tap()
        XCTAssertTrue(app.buttons["hanlin-script-app-close"].firstMatch.waitForExistence(timeout: 45))
    }

    private func tapStudioDemo(_ identifier: String) {
        let button = app.buttons[identifier].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 45))
        studioReveal(button)
        XCTAssertTrue(button.isEnabled, "The actual native action must be admitted before tapping \(identifier).")
        button.tap()
    }

    private func expectStudioDemoText(_ identifier: String, _ text: String) {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 45))
        studioReveal(element)
        let exact = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@ OR value == %@", text, text), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [exact], timeout: 30), .completed,
                       "The original native control \(identifier) did not show its actual expected result: \(text).")
        let value = element.value as? String ?? ""
        XCTAssertTrue(element.label.utf8.elementsEqual(text.utf8) || value.utf8.elementsEqual(text.utf8),
                      "Visible Unicode results must match exact code units, not only canonical String equality.")
    }

    private func selectStudioDemoOption(_ identifier: String, option: String) {
        let picker = app.descendants(matching: .any)[identifier].firstMatch
        studioReveal(picker)
        XCTAssertTrue(picker.isEnabled)
        picker.tap()
        let choice = app.buttons[option].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 15), "The original native picker must expose \(option).")
        studioReveal(choice)
        choice.tap()
    }

    private func selectStudioDemoSegment(_ identifier: String, option: String) {
        let picker = app.descendants(matching: .any)[identifier].firstMatch
        studioReveal(picker)
        let choice = picker.buttons[option].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 15))
        XCTAssertTrue(choice.isEnabled && choice.isHittable)
        choice.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: choice)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 15), .completed)
    }

    private func incrementStudioDemoStepper(_ identifier: String, count: Int) {
        let stepper = app.descendants(matching: .any)[identifier].firstMatch
        studioReveal(stepper)
        let increment = stepper.buttons["Increment"].firstMatch
        XCTAssertTrue(increment.waitForExistence(timeout: 15),
                      "Use the actual native Stepper action; no coordinate or direct state injection substitutes for it.")
        for _ in 0..<count {
            XCTAssertTrue(increment.isEnabled && increment.isHittable)
            increment.tap()
        }
    }

    private func cancelStudioDemoReset(_ prefix: String) {
        tapStudioDemo(prefix + "reset")
        let confirm = app.buttons[prefix + "confirmReset"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        tapStudioDemo(prefix + "cancelReset")
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 15),
                      "Cancelling must dismiss only the reset confirmation, preserving the original work.")
    }

    private func saveAndRelaunchStudioDemo(_ title: String, prefix: String, saved: String, loaded: String) {
        tapStudioDemo(prefix + "save")
        expectStudioDemoText(prefix + "status", saved)
        XCTAssertFalse(app.descendants(matching: .any)[prefix + "diagnostic"].exists)
        captureStudioDemo("Original package write acknowledged: " + title)
        let close = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        close.tap()
        XCTAssertTrue(app.buttons["hanlin-apps-add"].firstMatch.waitForExistence(timeout: 30))
        app.terminate()
        app.launch()
        openStudioDemo(title)
        expectStudioDemoText(prefix + "status", loaded)
        XCTAssertFalse(app.descendants(matching: .any)[prefix + "diagnostic"].exists)
    }

    private func captureStudioDemo(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let accessibility = XCTAttachment(string: app.debugDescription)
        accessibility.name = name + " — original accessibility tree"
        accessibility.lifetime = .keepAlways
        add(accessibility)
    }

    func testStudioGalleryFiltersOriginalSDKExamplesAndCancelsSourceImport() {
        executionTimeAllowance = 240
        app.launch()
        let studio = app.buttons["miniapps-open-studio"].firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 30))
        studio.tap()
        let files = app.buttons["miniapps-studio-creation-files"].firstMatch
        if files.exists { files.tap() }
        else { app.buttons["Creation files"].firstMatch.tap() }
        let local = app.buttons["miniapps-studio-local-projects"].firstMatch
        XCTAssertTrue(local.waitForExistence(timeout: 15))
        local.tap()
        let create = app.buttons["miniapps-studio-add"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 30))
        create.tap()
        app.buttons["miniapps-studio-open-gallery"].tap()

        let expo = app.buttons["miniapps-gallery-expo-hello-world"].firstMatch
        let native = app.buttons["miniapps-gallery-nativescript-hello-world"].firstMatch
        XCTAssertTrue(expo.waitForExistence(timeout: 120),
                      "The gallery must load the original bundled SDK's examples.")
        let search = app.searchFields["Search examples"].firstMatch
        if !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertTrue(search.isHittable)
        search.tap()
        search.typeText("nativescript-hello-world\n")
        XCTAssertTrue(native.waitForExistence(timeout: 15))
        XCTAssertFalse(expo.exists, "Search must filter the real SDK examples by their canonical identifier.")

        let engine = app.buttons["miniapps-gallery-engine"].firstMatch
        XCTAssertTrue(engine.waitForExistence(timeout: 10))
        XCTAssertTrue(engine.isHittable)
        engine.tap()
        let expoEngine = app.buttons["expo"].firstMatch
        XCTAssertTrue(expoEngine.waitForExistence(timeout: 10))
        expoEngine.tap()
        XCTAssertTrue(app.descendants(matching: .any)["miniapps-gallery-empty"]
            .firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(native.exists, "Engine and search filters must both apply.")
        XCTAssertFalse(expo.exists)
        let filtered = XCTAttachment(screenshot: app.screenshot())
        filtered.name = "Original Studio SDK examples filtered by engine and ID"
        filtered.lifetime = .keepAlways
        add(filtered)

        engine.tap()
        let all = app.buttons["All engines"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        XCTAssertTrue(native.waitForExistence(timeout: 15))
        search.tap()
        XCTAssertEqual(search.value as? String, "nativescript-hello-world")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue,
                               count: "nativescript-hello-world".count) + "\n")
        XCTAssertTrue(expo.waitForExistence(timeout: 15),
                      "Removing a filter must restore the same original example.")

        app.buttons["miniapps-gallery-done"].tap()
        XCTAssertTrue(create.waitForExistence(timeout: 15))
        create.tap()
        app.buttons["miniapps-studio-import-source-folder"].tap()
        let cancel = app.hanlinPackagePickerCancel()
        XCTAssertTrue(cancel.waitForExistence(timeout: 15),
                      "Source import must use the original system folder picker.")
        cancel.tap()
        XCTAssertTrue(create.waitForExistence(timeout: 15))
        XCTAssertTrue(create.isHittable)
        XCTAssertFalse(app.alerts["Project unavailable"].exists,
                       "Canceling the system picker must leave the original project library usable.")
    }

    func testHebrewStudioOpensOriginalInteractiveComponentCatalogue() {
        app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        let studio = app.buttons["miniapps-open-studio"].firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 30))
        XCTAssertEqual(studio.label, "סטודיו לפיתוח")
        studio.tap()
        XCTAssertTrue(app.staticTexts["פרויקטים"].waitForExistence(timeout: 15))
        let entry = app.buttons["miniapps-studio-component-catalogue"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 15))
        XCTAssertEqual(entry.label, "קטלוג הממשק")
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-component-catalogue"]
            .firstMatch.waitForExistence(timeout: 15))
        let toggle = app.switches["מופעל"].firstMatch
        for _ in 0..<6 {
            if toggle.exists && toggle.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(toggle.exists && toggle.isHittable,
                      "Studio must expose the original shared catalogue's real native controls.")
        let original = toggle.value as? String
        XCTAssertTrue(original == "0" || original == "1")
        toggle.tap()
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", original ?? ""), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed)
        let interactive = XCTAttachment(screenshot: app.screenshot())
        interactive.name = "Hebrew Studio original interactive component catalogue"
        interactive.lifetime = .keepAlways
        add(interactive)
        toggle.tap()
        let restored = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", original ?? ""), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 10), .completed)
    }

    func testSharedItemsRemovalRequiresConfirmationAndSurvivesRelaunch() {
        executionTimeAllowance = 300
        let nonce = UUID().uuidString
        let markerText = "SHARE_DRAFT_" + nonce
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = nonce
        app.launchEnvironment["HANLIN_SHARE_DRAFT_ACCEPTANCE_ID"] = nonce
        let marker = app.staticTexts[markerText].firstMatch
        let link = app.staticTexts["https://example.org/hanlin-share?case=" + nonce].firstMatch
        let inbox = app.descendants(matching: .any)["hanlin-share-inbox"].firstMatch

        func openInbox() {
            let more = app.buttons["hanlin-apps-more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 30))
            more.tap()
            let shared = app.buttons["hanlin-share-inbox-link"].firstMatch
            XCTAssertTrue(shared.waitForExistence(timeout: 10))
            shared.tap()
            XCTAssertTrue(inbox.waitForExistence(timeout: 30),
                          "The inbox identifier is exposed only after the original initial scan completes.")
            XCTAssertFalse(app.buttons["hanlin-file-importer"].exists)
        }
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            self.add(screenshot)
        }
        func visiblePosition() -> String {
            (inbox.buttons.allElementsBoundByIndex + inbox.staticTexts.allElementsBoundByIndex)
                .filter(\.isHittable)
                .map { "\($0.identifier):\($0.label):\($0.frame)" }.joined(separator: "|")
        }
        func inventory() -> (batches: Set<String>, legacy: Set<String>) {
            var batches = Set<String>()
            var legacy = Set<String>()
            var reachedEnd = false
            for _ in 0..<24 {
                batches.formUnion(inbox.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH %@", "hanlin-share-options-"))
                    .allElementsBoundByIndex.map(\.identifier))
                legacy.formUnion(inbox.descendants(matching: .any).matching(NSPredicate(
                    format: "identifier BEGINSWITH %@", "hanlin-share-legacy-"))
                    .allElementsBoundByIndex.map(\.identifier))
                let before = visiblePosition()
                inbox.swipeUp()
                if visiblePosition() == before { reachedEnd = true; break }
            }
            XCTAssertTrue(reachedEnd, "A complete bounded UI inventory is required before changing this existing inbox.")
            for _ in 0..<24 {
                let before = visiblePosition()
                inbox.swipeDown()
                if visiblePosition() == before { break }
            }
            return (batches, legacy)
        }

        app.launch()
        openInbox()
        XCTAssertTrue(marker.waitForExistence(timeout: 30),
                      "The guarded fixture must commit through the original Share store.")
        XCTAssertTrue(link.exists)
        XCTAssertTrue(app.staticTexts["shared-note.txt"].firstMatch.exists)
        let ownMenu = inbox.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
            "hanlin-share-options-", markerText))
        XCTAssertEqual(ownMenu.count, 1, "Only the batch whose native accessibility value contains this nonce may be removed.")
        let batchMenuID = ownMenu.firstMatch.identifier
        let before = inventory()
        let unrelated = before.batches.subtracting([batchMenuID])
        XCTAssertTrue(before.batches.contains(batchMenuID))
        capture("Shared Items original input and retained existing inbox")

        func assertUnrelatedItemsPreserved(_ current: (batches: Set<String>, legacy: Set<String>)) {
            XCTAssertTrue(unrelated.isSubset(of: current.batches),
                          "Removing the newly seeded batch must preserve every pre-existing batch.")
            XCTAssertTrue(before.legacy.isSubset(of: current.legacy),
                          "Historical shared items must remain present.")
        }
        func requestRemoval() {
            let menu = app.buttons[batchMenuID].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 10))
            XCTAssertTrue(menu.isHittable)
            menu.tap()
            let remove = app.buttons["Remove from Shared Items"].firstMatch
            XCTAssertTrue(remove.waitForExistence(timeout: 10))
            remove.tap()
            XCTAssertTrue(app.staticTexts["Remove from Shared Items?"]
                .firstMatch.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["Original files and completed action results are kept."].exists)
        }

        requestRemoval()
        capture("Shared Items explicit removal confirmation")
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.waitForExistence(timeout: 3) && cancel.isHittable {
            cancel.tap()
        } else {
            // iPad uses the original confirmation popover's outside-tap cancel.
            XCTAssertTrue(app.popovers.firstMatch.exists)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        }
        XCTAssertTrue(app.staticTexts["Remove from Shared Items?"].firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(marker.exists)
        XCTAssertTrue(link.exists)
        XCTAssertTrue(app.staticTexts["shared-note.txt"].firstMatch.exists)
        let cancelled = inventory()
        XCTAssertTrue(cancelled.batches.contains(batchMenuID))
        assertUnrelatedItemsPreserved(cancelled)
        capture("Shared Items cancelled removal preserves inputs and history")

        requestRemoval()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(marker.waitForNonExistence(timeout: 20))
        XCTAssertFalse(link.exists)
        XCTAssertFalse(app.buttons[batchMenuID].exists)
        XCTAssertFalse(app.alerts["Couldn’t remove shared item"].exists)
        assertUnrelatedItemsPreserved(inventory())
        capture("Shared Items removes only the selected batch")

        // Same nonce and original App Group: the persisted seed receipt must
        // prevent recreating this batch. Existing or legacy items may remain.
        app.terminate()
        app.launch()
        openInbox()
        let reopened = inventory()
        XCTAssertFalse(reopened.batches.contains(batchMenuID))
        XCTAssertFalse(marker.exists)
        XCTAssertFalse(link.exists)
        assertUnrelatedItemsPreserved(reopened)
        capture("Shared Items selective removal survives process relaunch")
    }

    func testOriginalPhotoStudyActionOpensCapture() {
        app.launch()
        let capture = app.buttons["hanlin-apps-torah-capture"].firstMatch
        XCTAssertTrue(capture.waitForExistence(timeout: 30))
        capture.tap()
        XCTAssertTrue(app.navigationBars["צילום ולימוד ספר"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["בחר תמונה"].exists)
        XCTAssertTrue(app.buttons["צלם"].exists)
        XCTAssertFalse(app.buttons["זהה מקור"].isEnabled)
    }

    private func revealCard(_ card: XCUIElement) {
        XCTAssertTrue(app.buttons["hanlin-apps-add"].firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<5 {
            if card.exists && card.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertTrue(card.isHittable)
    }

    private func revealWidgetCardAboveSearch(_ card: XCUIElement) {
        revealCard(card)
        let catalog = app.scrollViews["hanlin-apps-catalog"].firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 15) && catalog.isHittable)

        func unobscuredCatalogFrame() -> CGRect? {
            let bounds = catalog.frame.intersection(app.frame)
            let navigation = app.navigationBars.firstMatch
            let top = navigation.exists ? max(bounds.minY, navigation.frame.maxY) : bounds.minY
            var bottom = bounds.maxY
            let search = app.searchFields["Search Apps"].firstMatch
            if search.exists {
                let searchFrame = search.frame
                guard !searchFrame.isEmpty,
                      [searchFrame.minX, searchFrame.minY, searchFrame.width, searchFrame.height]
                        .allSatisfy({ $0.isFinite }) else { return nil }
                if searchFrame.intersects(bounds) {
                    // The native search field describes its text, while its containing
                    // glass extends above it. Measure that actual toolbar container,
                    // even when the visible search field is not currently hittable.
                    let chromeFrames = app.toolbars.otherElements
                        .containing(.searchField, identifier: "Search Apps")
                        .allElementsBoundByIndex.filter { $0.exists }
                        .map(\.frame).filter {
                            $0.contains(searchFrame) && $0.minY > bounds.midY
                                && $0.maxY <= bounds.maxY
                        }
                    guard let chromeTop = chromeFrames.map(\.minY).min() else { return nil }
                    bottom = min(bottom, chromeTop)
                }
            }
            guard bottom > top else { return nil }
            return CGRect(x: bounds.minX, y: top, width: bounds.width, height: bottom - top)
        }

        var previousFrame: CGRect?
        for _ in 0..<4 {
            guard card.exists, let clear = unobscuredCatalogFrame() else { break }
            let frame = card.frame
            if card.isHittable && clear.contains(frame) { return }
            guard frame != previousFrame else { break }
            previousFrame = frame
            if frame.maxY > clear.maxY {
                catalog.swipeUp()
            } else if frame.minY < clear.minY {
                catalog.swipeDown()
            } else {
                break
            }
        }
        let clear = unobscuredCatalogFrame()
        XCTAssertTrue(card.exists && card.isHittable && clear?.contains(card.frame) == true,
                      "The original widget package card must be fully clear of native navigation and search chrome.")
    }

    private func openScriptUI() throws {
        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-package-card-' AND label CONTAINS %@", "Hanlin ScriptUI Valid"
        )).firstMatch
        revealCard(row)
        row.tap()
    }

    private func openParity() throws {
        let row = app.descendants(matching: .any)["hanlin-package-card-Swift Parity"].firstMatch
        revealCard(row)
        row.tap()
    }
}


private struct RuntimeImageOriginResponse: Decodable {
    let schema: Int
    let attempt: String
    let source: String
    let checkpoint: String
    let requestID: String
    let pid: Int
    let status: String
    let sampleSHA256: String
    let receiptSHA256: String
}

/// The original runtime packages and runtime assertions, now exercised through the
/// actual shipping companion's catalog/import/launch UI. No AI-only test surface,
/// substitute engine, preinstalled package, manufactured grant or response is used.
@MainActor
final class MiniAppsProductionRuntimeUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")
    private let parityPackageName = "HanlinScript Parity"
    private let probeAPackageName = "Expo SwiftUI Probe A"
    private var parityChallengeNonce = ""
    private var capturedRuntimeImageOrigins: Set<String> = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        parityChallengeNonce = "companion-" + UUID().uuidString.lowercased()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_PARITY_CHALLENGE"] = parityChallengeNonce
        app.launch()
    }

    override func tearDownWithError() throws {
        // XCTest's synchronous teardown is nonisolated even on this MainActor
        // suite. Keep diagnostics inline, as in the compiled paired-product suite,
        // instead of sending the entire XCTestCase to an actor-isolated helper.
        if testRun?.hasSucceeded == false {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "companion-runtime-failure"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "companion-runtime-failure-accessibility"
            tree.lifetime = .keepAlways
            add(tree)
        }
        app.terminate()
    }

    func testStandaloneNativeScriptUsesRealRuntimesAndSurvivesRelaunch() throws {
        let challengeNonce = parityChallengeNonce

        openApps()
        importAndInstall(archive: "hanlin-script-parity")

        launchInstalledPackage(named: parityPackageName)

        // 1. Verify App Title
        // Only the original NativeScript root can satisfy this identifier.
        // The catalog card with the same label is not execution evidence.
        let titlePredicate = NSPredicate(format: "identifier == %@", "hanlin-script-parity-title")
        let titleCandidate = app.descendants(matching: .any).matching(titlePredicate).firstMatch
        XCTAssertTrue(titleCandidate.waitForExistence(timeout: 30), "HanlinScript Parity title did not render")
        capture(name: "Parity-App-Launched")

        // 2. Verify Deterministic Runtimes Outputs with Nonce Verification
        // JS: [VERIFIED JSC] nonce=...
        let jsPredicate = NSPredicate(format: "label CONTAINS '[VERIFIED JSC]' AND label CONTAINS %@ AND NOT (label CONTAINS 'Err' OR label CONTAINS 'Error')", challengeNonce)
        let jsLabel = app.descendants(matching: .any).matching(jsPredicate).firstMatch
        XCTAssertTrue(jsLabel.waitForExistence(timeout: 25), "JavaScript execution did not return verified JSC output with nonce \(challengeNonce)")

        // Node: [VERIFIED Node <version>] nonce=...
        let nodePredicate = NSPredicate(format: "label CONTAINS '[VERIFIED Node' AND label CONTAINS %@ AND NOT (label CONTAINS 'Err' OR label CONTAINS 'Error')", challengeNonce)
        let nodeLabel = app.descendants(matching: .any).matching(nodePredicate).firstMatch
        // First use prepares the original embedded Host before executing Node.
        // Preserve the actual nonce/result contract within the existing 420s case allowance.
        XCTAssertTrue(nodeLabel.waitForExistence(timeout: 180), "Node execution did not return verified Node runtime output with nonce \(challengeNonce)")

        // Python: [VERIFIED CPython <version>] nonce=...
        let pyPredicate = NSPredicate(format: "label CONTAINS '[VERIFIED CPython' AND label CONTAINS %@ AND NOT (label CONTAINS 'Err' OR label CONTAINS 'Error')", challengeNonce)
        let pyLabel = app.descendants(matching: .any).matching(pyPredicate).firstMatch
        XCTAssertTrue(pyLabel.waitForExistence(timeout: 25), "Python execution did not return verified CPython runtime output with nonce \(challengeNonce)")

        // HTTPS: [VERIFIED 200]
        let netPredicate = NSPredicate(format: "label CONTAINS '[VERIFIED 200]' AND label CONTAINS %@", challengeNonce)
        let netLabel = app.descendants(matching: .any).matching(netPredicate).firstMatch
        XCTAssertTrue(netLabel.waitForExistence(timeout: 25), "HTTPS network fetch did not return verified status 200")

        // Inter-App Share: [VERIFIED] echoNonce=...
        let interAppPredicate = NSPredicate(format: "label CONTAINS '[VERIFIED]' AND label CONTAINS %@ AND NOT (label CONTAINS 'Err' OR label CONTAINS 'Error' OR label CONTAINS 'denied' OR label CONTAINS 'unavailable' OR label CONTAINS 'Pending')", challengeNonce)
        let interAppLabel = app.descendants(matching: .any).matching(interAppPredicate).firstMatch
        XCTAssertTrue(interAppLabel.waitForExistence(timeout: 25), "Inter-App communication did not complete successfully with echoNonce \(challengeNonce)")
        capture(name: "Parity-Runtimes-Verified")

        // 3. Storage Persistence Check
        let storagePredicate = NSPredicate(format: "(label CONTAINS 'Saved in canonical' OR label CONTAINS 'Reloaded persisted') AND NOT (label CONTAINS 'Error' OR label CONTAINS 'Err' OR label CONTAINS 'failed')")
        let storageLabel = app.descendants(matching: .any).matching(storagePredicate).firstMatch
        XCTAssertTrue(storageLabel.waitForExistence(timeout: 20), "Canonical private storage was not verified")

        // 4. Close App
        closeNativeScriptApp()

        // 5. App Close and Reopen / Persistence across Restart
        app.terminate()
        app.launch()
        openApps()

        let parityPredicate = NSPredicate(format: "label CONTAINS %@ OR identifier CONTAINS %@", parityPackageName, parityPackageName)
        let parityCard = app.descendants(matching: .any).matching(parityPredicate).firstMatch
        var parityFound = parityCard.waitForExistence(timeout: 10)
        if !parityFound {
            app.swipeUp()
            parityFound = parityCard.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(parityFound, "Package \(parityPackageName) was not visible after app restart")

        launchInstalledPackage(named: parityPackageName)
        let relaunchedTitle = app.descendants(matching: .any).matching(titlePredicate).firstMatch
        XCTAssertTrue(relaunchedTitle.waitForExistence(timeout: 30), "HanlinScript Parity failed to relaunch after app restart")
        capture(name: "Parity-Relaunched-Successfully")
        closeNativeScriptApp()
    }

    func testStandaloneExpoRendersNativeControlsAndRunsReactEvents() throws {
        openApps()
        importAndInstall(archive: "ExpoSwiftUIProbeA")

        launchInstalledPackage(named: probeAPackageName)

        // 1. Verify Apple SwiftUI SplitView Navigation & Sidebar rendered via Expo UI
        let sidebarTitlePredicate = NSPredicate(format: "label CONTAINS 'ספרי תורה' OR identifier == 'torah-sidebar' OR label CONTAINS 'Genesis' OR label CONTAINS 'Expo Dynamic A'")
        let sidebarTitle = app.descendants(matching: .any).matching(sidebarTitlePredicate).firstMatch
        XCTAssertTrue(sidebarTitle.waitForExistence(timeout: 30), "Expo SwiftUI NavigationSplitView sidebar did not render")

        // 2. Verify Torah books list items rendered as native SwiftUI buttons/rows
        let genesisPredicate = NSPredicate(format: "label CONTAINS 'בראשית' OR label CONTAINS 'Genesis'")
        var genesisButton = app.buttons.matching(genesisPredicate).firstMatch
        if !genesisButton.exists {
            genesisButton = app.descendants(matching: .any).matching(genesisPredicate).firstMatch
        }
        XCTAssertTrue(genesisButton.waitForExistence(timeout: 15), "Genesis item in sidebar did not render")

        // 3. Verify Detail Column initial content & Variant A tag
        let variantAPredicate = NSPredicate(format: "label CONTAINS 'Expo Dynamic A' OR label CONTAINS 'Variant A'")
        let variantALabel = app.descendants(matching: .any).matching(variantAPredicate).firstMatch
        XCTAssertTrue(variantALabel.waitForExistence(timeout: 15), "Dynamic Variant A indicator did not render")
        let hostFiles = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'HOST_FILES_PASS:131073'")
        ).firstMatch
        XCTAssertTrue(hostFiles.waitForExistence(timeout: 45),
                      "The standalone production JS facade must preserve empty/all-byte/131073-byte files and missing-file status.")


        let genesisTextPredicate = NSPredicate(format: "label CONTAINS 'בראשית ברא' OR label CONTAINS 'בְּרֵאשִׁ֖ית' OR label CONTAINS 'Genesis'")
        let genesisText = app.descendants(matching: .any).matching(genesisTextPredicate).firstMatch
        XCTAssertTrue(genesisText.waitForExistence(timeout: 15), "Torah source text did not render in detail column")

        // 4. Verify native Expo UI Toolbar with SF Symbol button and test React state mutation
        let toolbarButtonPredicate = NSPredicate(format: "identifier == 'ToolbarProbeButton' OR label == 'Toolbar Probe' OR label CONTAINS 'Toolbar Probe'")
        let toolbarButton = app.descendants(matching: .any).matching(toolbarButtonPredicate).firstMatch
        XCTAssertTrue(toolbarButton.waitForExistence(timeout: 15), "Native Toolbar button 'Toolbar Probe' did not render")
        XCTAssertTrue(toolbarButton.isHittable, "Native Toolbar button 'Toolbar Probe' is not hittable")

        let initialToolbarCountPredicate = NSPredicate(format: "label CONTAINS 'Toolbar action count: 0'")
        let initialToolbarCount = app.descendants(matching: .any).matching(initialToolbarCountPredicate).firstMatch
        XCTAssertTrue(initialToolbarCount.waitForExistence(timeout: 10), "Initial 'Toolbar action count: 0' marker was missing")

        toolbarButton.tap()

        let updatedToolbarCountPredicate = NSPredicate(format: "label CONTAINS 'Toolbar action count: 1'")
        let updatedToolbarCount = app.descendants(matching: .any).matching(updatedToolbarCountPredicate).firstMatch
        if !updatedToolbarCount.waitForExistence(timeout: 2) {
            toolbarButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(updatedToolbarCount.waitForExistence(timeout: 10), "Toolbar action count failed to increment to 1 after tap")

        // 5. Test interactive state change: switch book to Exodus ('שמות')
        let exodusPredicate = NSPredicate(format: "label CONTAINS 'שמות' OR label CONTAINS 'Exodus'")
        let exodusButton = app.buttons.matching(exodusPredicate).firstMatch
        if exodusButton.exists && exodusButton.isHittable {
            exodusButton.tap()

            let exodusTextPredicate = NSPredicate(format: "label CONTAINS 'ואלה שמות' OR label CONTAINS 'וְאֵ֗לֶּה שְׁמוֹת֙' OR label CONTAINS 'Exodus'")
            let exodusText = app.staticTexts.matching(exodusTextPredicate).firstMatch
            _ = exodusText.waitForExistence(timeout: 5)
        }

        // 6. Test native BottomSheet presentation and Toggle state mutation (required, non-optional)
        let settingsPredicate = NSPredicate(format: "label CONTAINS 'הגדרות' OR label CONTAINS 'Settings'")
        var settingsButton = app.buttons.matching(settingsPredicate).firstMatch
        if !settingsButton.exists {
            settingsButton = app.descendants(matching: .any).matching(settingsPredicate).firstMatch
        }
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "Settings button did not exist")
        XCTAssertTrue(settingsButton.isHittable, "Settings button was not hittable")
        settingsButton.tap()

        let sheetTitlePredicate = NSPredicate(format: "label CONTAINS 'הגדרות קריאה' OR label CONTAINS 'הגדרות' OR label CONTAINS 'Settings'")
        let sheetTitle = app.descendants(matching: .any).matching(sheetTitlePredicate).firstMatch
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 10), "Expo UI native BottomSheet failed to present")

        let initialNikkudPredicate = NSPredicate(format: "identifier == 'NikkudStateMarker' OR label CONTAINS 'Nikkud: ON'")
        let initialNikkud = app.descendants(matching: .any).matching(initialNikkudPredicate).firstMatch
        XCTAssertTrue(initialNikkud.waitForExistence(timeout: 10), "Initial 'Nikkud: ON' marker did not render in BottomSheet")

        let togglePredicate = NSPredicate(format: "identifier == 'NikkudToggle' OR label CONTAINS 'הצג ניקוד וטעמים' OR label CONTAINS 'ניקוד' OR identifier == 'Toggle'")
        var toggle = app.switches.matching(togglePredicate).firstMatch
        if !toggle.exists {
            toggle = app.descendants(matching: .any).matching(togglePredicate).firstMatch
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "Nikkud toggle was missing in BottomSheet")
        XCTAssertTrue(toggle.isHittable, "Nikkud toggle was not hittable")

        let updatedNikkudPredicate = NSPredicate(format: "label CONTAINS 'Nikkud: OFF'")
        let updatedNikkud = app.descendants(matching: .any).matching(updatedNikkudPredicate).firstMatch

        // In SwiftUI, a full-width Toggle row places the switch knob at the trailing edge (in LTR, dx ≈ 0.9)
        // or leading edge (in RTL, dx ≈ 0.1). Standard center-tap (0.5, 0.5) hits the empty spacer between
        // label and switch knob. Tap trailing knob first, then leading knob, then default tap.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        if !updatedNikkud.waitForExistence(timeout: 2) {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        }
        if !updatedNikkud.waitForExistence(timeout: 2) {
            toggle.tap()
        }

        XCTAssertTrue(updatedNikkud.waitForExistence(timeout: 10), "Nikkud state marker failed to switch to 'Nikkud: OFF'")

        let closeSheetPredicate = NSPredicate(format: "identifier == 'CloseSettingsSheetButton' OR label CONTAINS 'סגור הגדרות' OR label == 'סגור'")
        var closeSheetButton = app.buttons.matching(closeSheetPredicate).firstMatch
        if !closeSheetButton.exists {
            closeSheetButton = app.descendants(matching: .any).matching(closeSheetPredicate).firstMatch
        }
        XCTAssertTrue(closeSheetButton.waitForExistence(timeout: 5), "Close sheet button was missing")
        XCTAssertTrue(closeSheetButton.isHittable, "Close sheet button was not hittable")
        closeSheetButton.tap()

        // 7. Close MiniApp and verify clean host return
        closeExpoApp()

        // 8. Verify clean relaunch without session leakage
        launchInstalledPackage(named: probeAPackageName)
        XCTAssertTrue(sidebarTitle.waitForExistence(timeout: 30), "Expo SwiftUI MiniApp failed to relaunch cleanly")
        closeExpoApp()
    }

    func testStandaloneExpoWidgetsUsesOriginalTimelinesAndLiveActivities() throws {
        for variant in ["A", "B"] {
            openApps()
            importAndInstall(archive: "ExpoWidgetsProbe" + variant)
            launchInstalledPackage(named: "Original Expo Widgets Probe " + variant)
            let status = app.descendants(matching: .any).matching(identifier: "expo-widgets-status").firstMatch
            XCTAssertTrue(status.waitForExistence(timeout: 30), "The original Expo Widgets probe did not render")
            let expected = "EXPO_WIDGETS_PASS:" + variant + ":" + (variant == "A" ? "23" : "31")
            XCTAssertTrue(waitUntil(timeout: 30) {
                status.label == expected || status.label.hasPrefix("EXPO_WIDGETS_ERROR:")
            }, "Original widget methods did not complete: \(status.label)")
            XCTAssertEqual(status.label, expected, "Original widget API failed: \(status.label)")
            let start = app.buttons["expo-widgets-start-activity"].firstMatch
            XCTAssertTrue(start.waitForExistence(timeout: 10))
            if !start.isHittable { app.swipeUp() }
            XCTAssertTrue(start.isHittable)
            start.tap()
            let activity = app.descendants(matching: .any).matching(identifier: "expo-widgets-activity-status").firstMatch
            XCTAssertTrue(waitUntil(timeout: 30) {
                activity.label.hasPrefix("EXPO_WIDGETS_ACTIVITY_PASS:") ||
                    activity.label.hasPrefix("EXPO_WIDGETS_ACTIVITY_ERROR:")
            }, "Original ActivityKit methods did not complete: \(activity.label)")
            XCTAssertTrue(activity.label.hasPrefix("EXPO_WIDGETS_ACTIVITY_PASS:"),
                "Original create/start/query/update/token/end failed: \(activity.label)")
            XCTAssertFalse(activity.label.dropFirst("EXPO_WIDGETS_ACTIVITY_PASS:".count).isEmpty,
                "The actual system activity identifier must be returned")
            capture(name: "original-expo-widgets-" + variant)
            closeExpoApp()
        }
        // Both packages deliberately use the same public widget names. The
        // first package checks its existing timeline before writing on relaunch.
        launchInstalledPackage(named: "Original Expo Widgets Probe A")
        let retained = app.descendants(matching: .any).matching(identifier: "expo-widgets-status").firstMatch
        XCTAssertTrue(retained.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntil(timeout: 30) {
            retained.label == "EXPO_WIDGETS_PASS:A:23" || retained.label.hasPrefix("EXPO_WIDGETS_ERROR:")
        })
        XCTAssertEqual(retained.label, "EXPO_WIDGETS_PASS:A:23", "The second installation changed the first package's original timeline")
        capture(name: "original-expo-widgets-relaunch-a")
        closeExpoApp()
    }

    func testStandaloneExpoNativeAPIUsesActualUIKitAndWorklets() throws {
        openApps()
        importAndInstall(archive: "ExpoNativeAPIProbeA")

        launchInstalledPackage(named: "Hanlin Expo Native API Probe A")

        // 1. Verify Host & NavigationStack rendered
        let titlePredicate = NSPredicate(format: "label CONTAINS 'Hanlin Expo + NativeScript Hybrid'")
        let titleText = app.descendants(matching: .any).matching(titlePredicate).firstMatch
        XCTAssertTrue(titleText.waitForExistence(timeout: 30), "Hybrid title did not render")

        // 2. Verify Worklets runtime executed runOnUI to query UIDevice.currentDevice.systemVersion
        let systemVersionPredicate = NSPredicate(format: "label CONTAINS 'iOS System Version:' AND NOT label CONTAINS 'Loading...' AND NOT label CONTAINS 'Error' AND NOT label CONTAINS 'failed'")
        let systemVersionText = app.descendants(matching: .any).matching(systemVersionPredicate).firstMatch
        XCTAssertTrue(systemVersionText.waitForExistence(timeout: 20), "UIDevice systemVersion was not retrieved via runOnUI Worklet")

        // 3. Verify Fabric Component (NativeScriptUIViewComponentView) hosting UILabel inside RNHostView
        let nativeLabelPredicate = NSPredicate(format: "label CONTAINS 'Native UIKit Label: Probe Variant A (Hebrew RTL Ready)'")
        let nativeLabel = app.descendants(matching: .any).matching(nativeLabelPredicate).firstMatch
        XCTAssertTrue(nativeLabel.waitForExistence(timeout: 15), "Native UIKit UILabel Fabric host did not render Variant A text")

        // 4. Verify native UISwitch with two-way target-action
        let switchStatusPredicate = NSPredicate(format: "label CONTAINS 'Native Switch Status: DISABLED (OFF)'")
        let switchStatus = app.descendants(matching: .any).matching(switchStatusPredicate).firstMatch
        XCTAssertTrue(switchStatus.waitForExistence(timeout: 10), "Initial switch status marker was missing")

        let uiSwitch = app.switches.firstMatch
        XCTAssertTrue(uiSwitch.waitForExistence(timeout: 10), "Native UISwitch did not render")
        if !uiSwitch.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(uiSwitch.isHittable, "Native UISwitch was not hittable")
        uiSwitch.tap()

        let updatedSwitchStatusPredicate = NSPredicate(format: "label CONTAINS 'Native Switch Status: ENABLED (ON)'")
        let updatedSwitchStatus = app.descendants(matching: .any).matching(updatedSwitchStatusPredicate).firstMatch
        XCTAssertTrue(updatedSwitchStatus.waitForExistence(timeout: 10), "Native UISwitch ValueChanged action failed to update state")

        // 5. Test native UIViewController mounting via defineUIViewController
        let mountVCButton = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mount Native UIViewController'")).firstMatch
        XCTAssertTrue(mountVCButton.waitForExistence(timeout: 10), "Mount UIViewController button was missing")
        if !mountVCButton.isHittable {
            app.swipeUp()
        }
        mountVCButton.tap()

        let controllerLabelPredicate = NSPredicate(format: "label CONTAINS 'Hosted Native UIViewController'")
        let controllerLabel = app.descendants(matching: .any).matching(controllerLabelPredicate).firstMatch
        XCTAssertTrue(controllerLabel.waitForExistence(timeout: 15), "Native UIViewController view did not mount in RNHostView")

        // Toggle off
        let hideVCButton = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Hide Native Controller'")).firstMatch
        XCTAssertTrue(hideVCButton.waitForExistence(timeout: 5), "Hide Native Controller button was missing")
        if !hideVCButton.isHittable {
            app.swipeUp()
        }
        hideVCButton.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !controllerLabel.exists }, "Native UIViewController did not unmount")

        // 6. Clean host return
        closeExpoApp()
    }

    // These cases use the existing production archive/importer and actual public
    // Hanlin manual adapters. Exact native callbacks and visible state changes are required.
    func testStandaloneExpoManualInputLayoutAndDataAdapters() throws {
        openManualAdapterProbe()

        tapAdapterButton("Input adapters")
        expectAdapterText("FOCUS_EVENTS:0")
        tapAdapterButton("Focus manual editor")
        let editor = app.textViews["manual-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10),
                      "Focused must make its native editor receive keyboard focus")
        editor.typeText("alpha")
        expectAdapterText("EDITOR_VALUE:alpha")
        let other = app.textFields["manual-other-field"].firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        other.tap()
        expectAdapterText("FOCUS_VALUE:false")
        expectAdapterText("FOCUS_EVENTS:1")
        tapAdapterButton("Reset editor from React")
        XCTAssertTrue(waitUntil(timeout: 10) { editor.value as? String == "Reset from React" },
                      "TextEditor must apply the controlled value to the actual native text view")
        capture(name: "Manual TextEditor and Focused native results")
        tapAdapterButton("Adapter menu")

        tapAdapterButton("Search adapter")
        expectAdapterText("MANUAL_SEARCH_CONTENT")
        tapAdapterButton("MANUAL_SEARCH_ACTIONS:0")
        XCTAssertTrue(app.buttons["MANUAL_SEARCH_ACTIONS:1"].firstMatch.waitForExistence(timeout: 10))
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("hanlin")
        expectAdapterText("MANUAL_QUERY:hanlin")
        expectAdapterText("MANUAL_SUBMITS:0")
        let submit = app.keyboards.buttons.matching(
            NSPredicate(format: "label == 'Search' OR label == 'search' OR label == 'Go'")).firstMatch
        if submit.waitForExistence(timeout: 2) && submit.isHittable {
            submit.tap()
        } else {
            field.typeText("\n")
        }
        expectAdapterText("MANUAL_SUBMITS:1")
        expectAdapterText("MANUAL_SUBMITTED:hanlin")
        capture(name: "Manual Searchable complete native submit")
        tapAdapterButton("Adapter menu")

        tapAdapterButton("Layout adapters")
        let v1 = app.buttons["V1"].firstMatch
        let v2 = app.buttons["V2"].firstMatch
        let v3 = app.buttons["V3"].firstMatch
        let h1 = app.buttons["H1"].firstMatch
        let h2 = app.buttons["H2"].firstMatch
        let h3 = app.buttons["H3"].firstMatch
        for element in [v1, v2, v3, h1, h2, h3] {
            XCTAssertTrue(element.waitForExistence(timeout: 10))
        }
        XCTAssertEqual(v1.frame.midY, v2.frame.midY, accuracy: 3, "VGrid must place the first two cells in one row")
        XCTAssertGreaterThan(v3.frame.minY, v1.frame.minY + 20)
        XCTAssertEqual(h1.frame.midX, h2.frame.midX, accuracy: 3, "HGrid must place the first two cells in one column")
        XCTAssertGreaterThan(h3.frame.minX, h1.frame.minX + 30)
        tapAdapterButton("V3")
        expectAdapterText("LAYOUT_ACTION:V3")
        tapAdapterButton("H3")
        expectAdapterText("LAYOUT_ACTION:H3")
        let compact = app.buttons["FIT_COMPACT"].firstMatch
        let wide = app.buttons["FIT_WIDE"].firstMatch
        XCTAssertTrue(compact.waitForExistence(timeout: 10))
        XCTAssertFalse(wide.exists, "A 300-point candidate must not fit a 160-point proposal")
        tapAdapterButton("FIT_COMPACT")
        expectAdapterText("LAYOUT_ACTION:compact")
        tapAdapterButton("Expand fit proposal")
        XCTAssertTrue(wide.waitForExistence(timeout: 10))
        XCTAssertFalse(compact.exists, "ViewThatFits must switch to its first fitting candidate")
        tapAdapterButton("FIT_WIDE")
        expectAdapterText("LAYOUT_ACTION:wide")
        let inset = app.buttons["INSET_ACTIONS:0"].firstMatch
        XCTAssertTrue(inset.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(inset.frame.midY, h3.frame.maxY, "Bottom inset slot must be below its content")
        tapAdapterButton("INSET_ACTIONS:0")
        XCTAssertTrue(app.buttons["INSET_ACTIONS:1"].firstMatch.waitForExistence(timeout: 10))
        tapAdapterButton("Move inset to top")
        XCTAssertTrue(waitUntil(timeout: 10) {
            app.buttons["INSET_ACTIONS:1"].firstMatch.frame.maxY < v1.frame.minY
        }, "Changing the SafeAreaInset edge must move the actual native slot above its content")
        capture(name: "Manual grids adaptive fit and safe area slots")
        tapAdapterButton("Adapter menu")

        tapAdapterButton("Table adapter")
        expectAdapterText("TABLE_SELECTION_EVENTS:0")
        let kiwi = sdkOnlyText("Kiwi")
        XCTAssertTrue(kiwi.waitForExistence(timeout: 10))
        kiwi.tap()
        expectAdapterText("TABLE_SELECTION:kiwi")
        expectAdapterText("TABLE_SELECTION_EVENTS:1")
        tapAdapterButton("Clear table selection")
        expectAdapterText("TABLE_SELECTION:none")
        kiwi.tap()
        expectAdapterText("TABLE_SELECTION_EVENTS:2")
        tapAdapterButton("Update table values")
        expectAdapterText("Kiwi updated")
        expectAdapterText("9")
        capture(name: "Manual Table native selection and changed rows")
        tapAdapterButton("Adapter menu")

        tapAdapterButton("Image adapter")
        expectAdapterText("IMAGE_EMPTY_SLOT")
        expectAdapterText("IMAGE_PHASE:empty")
        tapAdapterButton("Load exact PNG")
        expectAdapterText("IMAGE_PHASE:success")
        expectAdapterText("IMAGE_SUCCESS_EVENTS:1")
        capture(name: "Manual AsyncImage decoded exact PNG")
        tapAdapterButton("Load real missing image")
        expectAdapterText("IMAGE_FAILURE_SLOT")
        expectAdapterText("IMAGE_PHASE:failure")
        expectAdapterText("IMAGE_FAILURE_EVENTS:1")
        capture(name: "Manual AsyncImage real HTTP failure slot")
        tapAdapterButton("Adapter menu")
        tapAdapterButton("Close manual adapters")
        closeExpoApp()
    }

    func testStandaloneExpoManualPresentationAdaptersAndDismissalEvents() throws {
        openManualAdapterProbe()
        for kind in ["Sheet", "FullScreenCover", "Popover"] {
            tapAdapterButton(kind + " adapter")
            expectAdapterText(kind + "_CHANGES:0")
            expectAdapterText(kind + "_DISMISSALS:0")
            tapAdapterButton("Open " + kind)
            let content = sdkOnlyText(kind + " native content")
            XCTAssertTrue(content.waitForExistence(timeout: 10), kind + " must render its actual presented slot")
            capture(name: "Manual " + kind + " native presentation")
            tapAdapterButton("Close " + kind + " from React")
            XCTAssertTrue(waitUntil(timeout: 10) { !content.exists })
            expectAdapterText(kind + "_DISMISSALS:1")
            expectAdapterText(kind + "_CHANGES:0")

            tapAdapterButton("Open " + kind)
            XCTAssertTrue(content.waitForExistence(timeout: 10))
            if kind == "Sheet" {
                content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.96)))
            } else if kind == "Popover" {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.90)).tap()
            } else {
                tapAdapterButton("Close " + kind + " from React")
            }
            XCTAssertTrue(waitUntil(timeout: 10) { !content.exists }, kind + " must really dismiss")
            expectAdapterText(kind + "_DISMISSALS:2")
            expectAdapterText(kind + (kind == "FullScreenCover" ? "_CHANGES:0" : "_CHANGES:1"))
            capture(name: "Manual " + kind + " exact dismissal callbacks")
            tapAdapterButton("Adapter menu")
        }

        tapAdapterButton("Inspector adapter")
        expectAdapterText("INSPECTOR_CHANGES:0")
        tapAdapterButton("Open Inspector")
        let inspector = sdkOnlyText("Inspector native content")
        XCTAssertTrue(inspector.waitForExistence(timeout: 10))
        tapAdapterButton("Inspector native action")
        capture(name: "Manual Inspector actual native slot")
        tapAdapterButton("Close Inspector from React")
        XCTAssertTrue(waitUntil(timeout: 10) { !inspector.exists })
        expectAdapterText("INSPECTOR_ACTIONS:1")
        expectAdapterText("INSPECTOR_CHANGES:0")
        tapAdapterButton("Open Inspector")
        XCTAssertTrue(inspector.waitForExistence(timeout: 10))
        tapAdapterButton("Close Inspector from React")
        XCTAssertTrue(waitUntil(timeout: 10) { !inspector.exists })
        expectAdapterText("INSPECTOR_CHANGES:0")
        tapAdapterButton("Adapter menu")
        tapAdapterButton("Close manual adapters")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedGroupBoxSlotsAndInstalledMetadata() throws {
        openAdditionalExpoProbe("Open Generated Views Probe")
        tapAdapterButton("Generated GroupBox slots")
        expectAdapterText("Generated group label 0")
        expectAdapterText("Generated group content 0")
        expectAdapterText("Generated ordinary child group")
        expectAdapterText("Generated ordinary child content 0")
        expectAdapterText("Generated explicit empty group")
        XCTAssertFalse(sdkOnlyText("GENERATED_GROUP_IGNORED_CHILD").exists,
                       "Explicit named content must take precedence over JSX children.")
        XCTAssertFalse(sdkOnlyText("GENERATED_GROUP_NULL_CHILD").exists,
                       "Explicit null content must suppress the JSX child fallback.")
        tapAdapterButton("Change generated group slots")
        expectAdapterText("Generated group label 1")
        expectAdapterText("Generated group content 1")
        expectAdapterText("Generated ordinary child content 1")
        XCTAssertFalse(sdkOnlyText("GENERATED_GROUP_IGNORED_CHILD").exists)
        XCTAssertFalse(sdkOnlyText("GENERATED_GROUP_NULL_CHILD").exists)
        capture(name: "generated-group-box-native-slots")
        tapAdapterButton("Generated view menu")

        tapAdapterButton("Installed bridge metadata")
        expectAdapterText("METADATA_READS:0")
        expectAdapterText("METADATA_STATUS:NOT_READ")
        tapAdapterButton("Read native bridge metadata")
        expectAdapterText("METADATA_READS:1")
        expectAdapterText("METADATA_STATUS:MATCH")
        let expectedRuntime = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'METADATA_EXPECTED_RUNTIME:'")
        ).firstMatch
        XCTAssertTrue(expectedRuntime.waitForExistence(timeout: 10))
        let runtime = String(expectedRuntime.label.dropFirst("METADATA_EXPECTED_RUNTIME:".count))
        XCTAssertFalse(runtime.isEmpty)
        expectAdapterText("METADATA_RUNTIME:" + runtime)
        tapAdapterButton("Read native bridge metadata")
        expectAdapterText("METADATA_READS:2")
        expectAdapterText("METADATA_STATUS:MATCH")
        capture(name: "generated-installed-native-bridge-metadata")
        tapAdapterButton("Generated view menu")
        tapAdapterButton("Close generated views")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedEditButtonEditsOriginalList() throws {
        openAdditionalExpoProbe("Open Generated Views Probe")
        tapAdapterButton("Generated EditButton list")
        expectAdapterText("EDIT_DELETE_EVENTS:0")
        expectAdapterText("EDIT_ROWS:alpha,beta")
        let edit = app.buttons["generated-edit-button"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        XCTAssertEqual(edit.label, "Edit")
        XCTAssertTrue(edit.isHittable)
        edit.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { edit.label == "Done" },
                      "The generated SwiftUI EditButton must change the actual native edit mode.")

        // Native edit mode combines the removal action and row text in one label.
        let row = app.cells.containing(NSPredicate(
            format: "label == %@ OR label ENDSWITH %@", "Generated Alpha", ", Generated Alpha")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let remove = row.images["minus.circle.fill"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10),
                      "The original List.ForEach onDelete must expose its native removal control.")
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        let event = sdkOnlyText("EDIT_DELETE_EVENTS:1")
        // UIKit places the trailing delete confirmation beside the swiped cell.
        let list = app.collectionViews.containing(
            .staticText, identifier: "Original editable list").firstMatch
        let confirm = list.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { event.exists || (confirm.exists && confirm.isHittable) })
        if !event.exists { confirm.tap() }
        expectAdapterText("EDIT_DELETE_EVENTS:1")
        expectAdapterText("EDIT_ROWS:beta")
        XCTAssertFalse(row.exists, "The deleted Alpha row must leave the native list.")
        edit.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { edit.label == "Edit" })
        XCTAssertFalse(sdkOnlyText("Generated Alpha").exists)
        XCTAssertTrue(sdkOnlyText("Generated Beta").exists)
        capture(name: "generated-edit-button-original-delete-event")
        tapAdapterButton("Generated view menu")
        tapAdapterButton("Close generated views")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedEmptyViewReportsNativeLayout() throws {
        openAdditionalExpoProbe("Open Generated Views Probe")
        tapAdapterButton("Generated EmptyView measurement")
        expectAdapterText("EMPTY_NATIVE_SIZE:120.0x44.0")
        XCTAssertTrue(sdkOnlyText("Visible measurement control").exists)
        let initialEvents = try generatedEventCount("EMPTY_LAYOUT_EVENTS:")
        XCTAssertGreaterThan(initialEvents, 0)
        tapAdapterButton("Replace measured content with EmptyView")
        expectAdapterText("EMPTY_NATIVE_SIZE:0.0x0.0")
        XCTAssertFalse(sdkOnlyText("Visible measurement control").exists)
        let emptyEvents = try generatedEventCount("EMPTY_LAYOUT_EVENTS:")
        XCTAssertGreaterThan(emptyEvents, initialEvents,
                             "EmptyView size must come from a fresh original Host native layout event.")
        capture(name: "generated-empty-view-zero-native-size")
        tapAdapterButton("Restore measured content")
        expectAdapterText("EMPTY_NATIVE_SIZE:120.0x44.0")
        XCTAssertTrue(sdkOnlyText("Visible measurement control").exists)
        XCTAssertGreaterThan(try generatedEventCount("EMPTY_LAYOUT_EVENTS:"), emptyEvents)
        capture(name: "generated-empty-view-restored-native-size")
        tapAdapterButton("Generated view menu")
        tapAdapterButton("Close generated views")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedModifierAccessibilityAndGeometry() throws {
        openAdditionalExpoProbe("Open Generated Modifiers Probe")
        tapAdapterButton("Modifiers: Accessibility")
        expectAdapterText("MODIFIER_NATIVE_CONTEXT:Accessibility:appeared")
        let allowance = app.descendants(matching: .any)["generated-accessibility-value"].firstMatch
        XCTAssertTrue(allowance.waitForExistence(timeout: 10))
        XCTAssertEqual(allowance.value as? String, "Allowance 7")
        tapAdapterButton("Increase modifier allowance")
        XCTAssertTrue(waitUntil(timeout: 10) { allowance.value as? String == "Allowance 8" },
                      "The generated accessibility value must update the actual native accessibility element.")
        tapAdapterButton("Generated accessibility action")
        expectAdapterText("MODIFIER_ACCESSIBILITY_ACTIONS:1")
        capture(name: "generated-modifier-native-accessibility-value")
        tapAdapterButton("Generated modifier menu")

        tapAdapterButton("Modifiers: Geometry")
        expectAdapterText("MODIFIER_NATIVE_CONTEXT:Geometry:appeared")
        let positioned = app.descendants(matching: .any)["generated-position-text"].firstMatch
        let tracked = app.descendants(matching: .any)["generated-tracking-text"].firstMatch
        XCTAssertTrue(positioned.waitForExistence(timeout: 10))
        XCTAssertTrue(tracked.waitForExistence(timeout: 10))
        let initialX = positioned.frame.midX
        let initialWidth = tracked.frame.width
        XCTAssertGreaterThan(initialWidth, 0)
        tapAdapterButton("Change modifier geometry")
        expectAdapterText("MODIFIER_GEOMETRY_STATE:changed")
        XCTAssertTrue(waitUntil(timeout: 10) {
            abs(positioned.frame.midX - initialX - 120) < 2 && tracked.frame.width > initialWidth + 1
        }, "The generated position and tracking modifiers must change native geometry, not only React labels.")
        XCTAssertEqual(positioned.frame.midX - initialX, 120, accuracy: 2)
        XCTAssertGreaterThan(tracked.frame.width, initialWidth + 1)
        capture(name: "generated-modifier-native-position-and-tracking")
        tapAdapterButton("Generated modifier menu")
        tapAdapterButton("Exit Generated Modifiers Probe")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedModifierHitTestingAndSubmitScope() throws {
        openAdditionalExpoProbe("Open Generated Modifiers Probe")
        tapAdapterButton("Modifiers: Input")
        expectAdapterText("MODIFIER_NATIVE_CONTEXT:Input:appeared")
        let affinityEditor = app.textViews["generated-modifier-affinity-editor"].firstMatch
        XCTAssertTrue(affinityEditor.waitForExistence(timeout: 10),
                      "The selection-affinity modifier must mount its actual native TextEditor context.")
        XCTAssertTrue(affinityEditor.isHittable)
        XCTAssertEqual(affinityEditor.value as? String, "Affinity example: hello مرحبا")
        expectAdapterText("MODIFIER_HIT_COUNTS:front=0;back=0")
        let back = app.buttons["Generated back target"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(back.frame.width, 0)
        let nativeTarget = back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        nativeTarget.tap()
        expectAdapterText("MODIFIER_HIT_COUNTS:front=0;back=1")
        tapAdapterButton("Enable generated front target")
        XCTAssertTrue(app.buttons["Generated front target enabled"].firstMatch.waitForExistence(timeout: 10))
        nativeTarget.tap()
        expectAdapterText("MODIFIER_HIT_COUNTS:front=1;back=1")
        capture(name: "generated-modifier-native-hit-testing")

        let field = app.textFields["generated-modifier-input"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(field.isHittable)
        field.tap()
        field.typeText("native input\n")
        expectAdapterText("MODIFIER_INPUT:native input")
        XCTAssertFalse(waitUntil(timeout: 2) { self.sdkOnlyText("MODIFIER_SUBMITS:1").exists },
                       "Blocking submitScope must prevent the real ancestor onSubmit callback.")
        expectAdapterText("MODIFIER_SUBMITS:0")
        tapAdapterButton("Allow generated submit")
        XCTAssertTrue(app.buttons["Generated submit allowed"].firstMatch.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("\n")
        expectAdapterText("MODIFIER_SUBMITS:1")
        capture(name: "generated-modifier-native-submit-scope")
        tapAdapterButton("Generated modifier menu")
        tapAdapterButton("Exit Generated Modifiers Probe")
        closeExpoApp()
    }

    func testStandaloneExpoGeneratedModifierNativeContainerContexts() throws {
        openAdditionalExpoProbe("Open Generated Modifiers Probe")
        tapAdapterButton("Modifiers: Containers")
        expectAdapterText("MODIFIER_NATIVE_CONTEXT:Containers:appeared")
        let header = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Generated item header'")
        ).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        tapAdapterButton("Toggle generated headers")
        XCTAssertTrue(waitUntil(timeout: 10) { !header.exists },
                      "tableColumnHeaders must hide the native header.")
        tapAdapterButton("Toggle generated headers")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        let selectable = sdkOnlyText("Generated selectable row")
        XCTAssertTrue(selectable.waitForExistence(timeout: 10))
        selectable.tap()
        XCTAssertFalse(waitUntil(timeout: 2) { self.sdkOnlyText("MODIFIER_LIST_SELECTION:invoice").exists })
        expectAdapterText("MODIFIER_LIST_SELECTION:none")
        tapAdapterButton("Allow generated selection")
        XCTAssertTrue(app.buttons["Generated selection allowed"].firstMatch.waitForExistence(timeout: 10))
        selectable.tap()
        expectAdapterText("MODIFIER_LIST_SELECTION:invoice")
        let swipeRow = sdkOnlyText("Generated swipe row")
        XCTAssertTrue(swipeRow.waitForExistence(timeout: 10))
        swipeRow.swipeLeft()
        tapAdapterButton("Record generated swipe")
        expectAdapterText("MODIFIER_SWIPE_ACTIONS:1")
        capture(name: "generated-modifier-native-table-list-and-swipe")

        tapAdapterButton("Generated search context")
        let query = app.searchFields.firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 10))
        query.tap()
        let suggestion = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Generated suggestion Isaiah'")
        ).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 10))
        XCTAssertTrue(suggestion.isHittable)
        suggestion.tap()
        expectAdapterText("MODIFIER_SEARCH_QUERY:Isaiah")
        query.tap()
        query.typeText("\n")
        expectAdapterText("MODIFIER_SEARCH_SUBMITTED:Isaiah")
        capture(name: "generated-modifier-native-search-completion")
        tapAdapterButton("Generated modifier menu")

        tapAdapterButton("Modifiers: Containers")
        tapAdapterButton("Generated navigation context")
        tapAdapterButton("Open generated detail")
        expectAdapterText("GENERATED_MODIFIER_DETAIL")
        let navigationBar = app.navigationBars["Generated detail"].firstMatch
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 10))
        XCTAssertFalse(navigationBar.buttons.firstMatch.exists,
                       "The generated back-button modifier must hide the actual native navigation control.")
        tapAdapterButton("Show generated native back")
        let nativeBack = navigationBar.buttons.firstMatch
        XCTAssertTrue(nativeBack.waitForExistence(timeout: 10))
        XCTAssertTrue(nativeBack.isHittable)
        nativeBack.tap()
        expectAdapterText("MODIFIER_NAVIGATION_PATH:")
        XCTAssertFalse(sdkOnlyText("GENERATED_MODIFIER_DETAIL").exists)
        capture(name: "generated-modifier-native-navigation-back")
        tapAdapterButton("Generated modifier menu")

        tapAdapterButton("Modifiers: Containers")
        tapAdapterButton("Generated inspector context")
        tapAdapterButton("Open generated inspector")
        expectAdapterText("GENERATED_MODIFIER_INSPECTOR")
        capture(name: "generated-modifier-original-inspector-context")
        tapAdapterButton("Close generated inspector")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.sdkOnlyText("GENERATED_MODIFIER_INSPECTOR").exists })
        expectAdapterText("MODIFIER_INSPECTOR_PRESENTED:false")
        tapAdapterButton("Generated modifier menu")

        tapAdapterButton("Modifiers: Host Context")
        expectAdapterText("MODIFIER_NATIVE_CONTEXT:Host Context:appeared")
        expectAdapterText("No document scene or file presenter is created by this probe.")
        capture(name: "generated-modifier-host-context-boundary")
        tapAdapterButton("Generated modifier menu")
        tapAdapterButton("Exit Generated Modifiers Probe")
        closeExpoApp()
    }

    func testStandaloneExpoHostServicesUseRealStorageRuntimeAndWidgetPublication() throws {
        openAdditionalExpoProbe("Open Host Services Probe")
        tapAdapterButton("Run Host Services Files")
        expectAdapterText("HOST_SERVICES_FILES_PASS")
        tapAdapterButton("Run Host Services Runtime")
        expectAdapterText("HOST_SERVICES_RUNTIME_PASS")
        tapAdapterButton("Run All Host Runtimes")
        let allRuntimeStatus = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@",
            "HOST_SERVICES_ALL_RUNTIMES_PASS", "HOST_SERVICES_FAILED:all-runtimes:"
        )).firstMatch
        // This additional five-backend check retains the original JSC assertion
        // above and the original whole-case allowance. Cold Host preparation is
        // followed by actual original Node, TS, Python, JSC and Shell execution.
        XCTAssertTrue(allRuntimeStatus.waitForExistence(timeout: 120))
        XCTAssertEqual(allRuntimeStatus.label, "HOST_SERVICES_ALL_RUNTIMES_PASS")
        let receiptPrefix = "HOST_SERVICES_ALL_RUNTIMES_RECEIPTS:"
        let receiptText = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", receiptPrefix)).firstMatch
        XCTAssertTrue(receiptText.waitForExistence(timeout: 10))
        let receiptData = Data(receiptText.label.dropFirst(receiptPrefix.count).utf8)
        let evidence = try XCTUnwrap(try JSONSerialization.jsonObject(with: receiptData) as? [String: Any])
        let nonce = try XCTUnwrap(evidence["nonce"] as? String)
        XCTAssertFalse(nonce.isEmpty)
        let rows = try XCTUnwrap(evidence["results"] as? [[String: Any]])
        let kinds = ["node", "typeScript", "localPython", "javaScriptCore", "shell"]
        XCTAssertEqual(rows.count, kinds.count)
        var executionIDs = Set<String>()
        for (expectedKind, row) in zip(kinds, rows) {
            let kind = try XCTUnwrap(row["kind"] as? String)
            XCTAssertEqual(kind, expectedKind)
            let result = try XCTUnwrap(row["result"] as? [String: Any])
            let executionID = try XCTUnwrap(result["executionID"] as? String)
            XCTAssertNotNil(UUID(uuidString: executionID))
            XCTAssertTrue(executionIDs.insert(executionID).inserted)
            XCTAssertEqual(result["exitCode"] as? Int, 0)
            XCTAssertEqual(result["didTimeOut"] as? Bool, false)
            XCTAssertEqual(result["wasCancelled"] as? Bool, false)
            XCTAssertEqual(result["outputWasTruncated"] as? Bool, false)
            let duration = try XCTUnwrap(result["durationMilliseconds"] as? Double)
            XCTAssertTrue(duration.isFinite && duration >= 0)
            let stdout = try XCTUnwrap(result["stdout"] as? String)
            XCTAssertEqual(stdout.trimmingCharacters(in: .whitespacesAndNewlines),
                           nonce + ":" + kind + ":42")
        }
        let runtimeAttachment = XCTAttachment(data: receiptData, uniformTypeIdentifier: "public.json")
        runtimeAttachment.name = "expo-original-five-runtime-receipts"
        runtimeAttachment.lifetime = .keepAlways
        add(runtimeAttachment)
        tapAdapterButton("Read Host Live Activity Status")
        let activityStatus = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH 'HOST_SERVICES_ACTIVITY_READS_PASS:enabled='"
        )).firstMatch
        XCTAssertTrue(activityStatus.waitForExistence(timeout: 15),
                      "The original ActivityKit status/list result must be read; this does not assert an activity was started.")
        tapAdapterButton("Publish Prepared Expo Widget")
        expectAdapterText("HOST_SERVICES_WIDGET_STATE_PASS")
        capture(name: "host-services-actual-storage-runtime-and-prepared-widget-state")
        // The typed receipt proves committed state/catalog/reload only. Rendering
        // by WidgetKit and the installed action request/ack have separate cases.
        tapAdapterButton("Close Host Services Probe")
        closeExpoApp()
    }

    private func generatedEventCount(_ prefix: String) throws -> Int {
        let value = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", prefix)
        ).firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        return try XCTUnwrap(Int(value.label.dropFirst(prefix.count)))
    }

    private func openAdditionalExpoProbe(_ label: String) {
        openApps()
        importAndInstall(archive: "ExpoSwiftUIProbeA")
        launchInstalledPackage(named: probeAPackageName)
        let open = app.buttons[label].firstMatch
        if !open.waitForExistence(timeout: 5) || !open.isHittable {
            let sidebar = app.buttons.matching(NSPredicate(format:
                "label == 'Show Sidebar' OR identifier == 'ToggleSidebar' OR label CONTAINS[c] 'Sidebar'")).firstMatch
            if sidebar.exists && sidebar.isHittable {
                sidebar.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
                    .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)))
            }
        }
        tapAdapterButton(label)
    }

    private func openManualAdapterProbe() {
        openApps()
        importAndInstall(archive: "ExpoSwiftUIProbeA")
        launchInstalledPackage(named: probeAPackageName)
        let open = app.buttons["Open Manual Adapter Probe"].firstMatch
        if !open.waitForExistence(timeout: 5) || !open.isHittable {
            let sidebar = app.buttons.matching(NSPredicate(format:
                "label == 'Show Sidebar' OR identifier == 'ToggleSidebar' OR label CONTAINS[c] 'Sidebar'")).firstMatch
            if sidebar.exists && sidebar.isHittable {
                sidebar.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
                    .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)))
            }
        }
        tapAdapterButton("Open Manual Adapter Probe")
        XCTAssertTrue(app.buttons["Input adapters"].firstMatch.waitForExistence(timeout: 10))
    }

    private func expectAdapterText(_ value: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(sdkOnlyText(value).waitForExistence(timeout: 15),
                      "Missing exact native adapter result: " + value, file: file, line: line)
    }

    private func tapAdapterButton(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), "Missing adapter button: " + label, file: file, line: line)
        XCTAssertTrue(button.isHittable, "Native adapter button is not hittable: " + label, file: file, line: line)
        button.tap()
    }

    // These two independent source projects were authored by a fresh agent using
    // only the exported original SDK and public documentation. The runner builds
    // their unchanged sources with this app's actual SDK before the real importer
    // installs them. Portable compilation alone is not this native acceptance.
    func testStandaloneSDKOnlyExpoPackageImportsRendersAndHandlesEvents() throws {
        openApps()
        importAndInstall(archive: "SDKOnlyDepartureBudget")
        launchInstalledPackage(named: "Departure Budget")

        let initial = sdkOnlyText("55 minutes reserved before the target")
        XCTAssertTrue(initial.waitForExistence(timeout: 30), "SDK-authored Expo root did not render")
        let nativeContent = app.descendants(matching: .any)["hanlin-native-app-content"].firstMatch
        XCTAssertTrue(nativeContent.waitForExistence(timeout: 10), "Original native content must own its frame.")
        XCTAssertEqual(app.buttons.matching(identifier: "hanlin-script-app-close").count, 1)
        XCTAssertTrue(app.buttons["hanlin-script-app-close"].isHittable)
        XCTAssertGreaterThan(nativeContent.frame.height, app.frame.height * 0.8,
                             "Native content must not be reduced by duplicate host navigation bands.")
        capture(name: "Native Expo presentation without host navigation")
        revealSDKOnlyElement(initial, scrollTowardEnd: false)
        let city = app.buttons["City"].firstMatch
        revealSDKOnlyElement(city, scrollTowardEnd: true)
        city.tap()
        let cityBudget = sdkOnlyText("70 minutes reserved before the target")
        revealSDKOnlyElement(cityBudget, scrollTowardEnd: false)
        XCTAssertTrue(cityBudget.exists, "Native City button did not update the React calculation")
        capture(name: "SDK-only Expo native City result")

        let local = app.buttons["Local"].firstMatch
        revealSDKOnlyElement(local, scrollTowardEnd: true)
        local.tap()
        let localBudget = sdkOnlyText("35 minutes reserved before the target")
        revealSDKOnlyElement(localBudget, scrollTowardEnd: false)
        XCTAssertTrue(localBudget.exists, "Native Local button did not update the React calculation")
        capture(name: "SDK-only Expo native Local result")
        closeExpoApp()

        app.terminate()
        app.launch()
        openApps()
        launchInstalledPackage(named: "Departure Budget")
        XCTAssertTrue(initial.waitForExistence(timeout: 30), "Installed SDK-authored Expo package did not relaunch")
        capture(name: "SDK-only Expo installed package relaunch")
        closeExpoApp()
    }

    func testStandaloneSDKOnlyNativeScriptPackageImportsRendersAndHandlesEvents() throws {
        openApps()
        importAndInstall(archive: "SDKOnlyTableShare")
        launchInstalledPackage(named: "Table Share")
        XCTAssertTrue(sdkOnlyText("Table Share").waitForExistence(timeout: 30),
                      "SDK-authored NativeScript Core page did not render")
        let total = sdkOnlyText("$106.26 total")
        revealSDKOnlyElement(total, scrollTowardEnd: true)
        XCTAssertTrue(total.exists)
        let initialShares = sdkOnlyText("3 people pay $35.42 each.")
        revealSDKOnlyElement(initialShares, scrollTowardEnd: true)
        XCTAssertTrue(initialShares.exists)

        let more = app.buttons["+"].firstMatch
        revealSDKOnlyElement(more, scrollTowardEnd: false)
        more.tap()
        let fourShares = sdkOnlyText("2 pay $26.57; 2 pay $26.56.")
        revealSDKOnlyElement(fourShares, scrollTowardEnd: true)
        XCTAssertTrue(fourShares.exists, "Original NativeScript tap event did not recalculate cents")
        let rounding = app.switches.firstMatch
        revealSDKOnlyElement(rounding, scrollTowardEnd: false)
        XCTAssertTrue(rounding.isEnabled)
        rounding.tap()
        let rounded = sdkOnlyText("4 people pay $27.00 each.")
        revealSDKOnlyElement(rounded, scrollTowardEnd: true)
        XCTAssertTrue(rounded.exists, "Original NativeScript checkedChange event did not recalculate contributions")
        let extra = sdkOnlyText("Whole-dollar rounding collects $1.74 extra. Decide together where that goes.")
        revealSDKOnlyElement(extra, scrollTowardEnd: true)
        XCTAssertTrue(extra.exists)
        capture(name: "SDK-only NativeScript native rounded result")

        let reset = app.buttons["Reset to example bill"].firstMatch
        revealSDKOnlyElement(reset, scrollTowardEnd: true)
        reset.tap()
        revealSDKOnlyElement(initialShares, scrollTowardEnd: false)
        XCTAssertTrue(initialShares.exists, "NativeScript reset did not restore the actual model")
        capture(name: "SDK-only NativeScript native reset result")
        closeNativeScriptApp()
    }

    private func sdkOnlyText(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    private func revealSDKOnlyElement(_ element: XCUIElement, scrollTowardEnd: Bool,
                                      file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            if scrollTowardEnd { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(element.waitForExistence(timeout: 10), "SDK-authored native content was missing", file: file, line: line)
        XCTAssertTrue(element.isHittable, "SDK-authored native content was not reachable by scrolling", file: file, line: line)
    }

    func testStandaloneModularSearchLoadsActualSefariaText() throws {
        openApps()
        importAndInstall(archive: "ModularTextSearch")
        launchInstalledPackage(named: "חיפוש טקסטים מודולרי — Expo")

        // The canonical package starts in Hebrew independently of the host locale.
        let english = app.buttons["English"].firstMatch
        XCTAssertTrue(english.waitForExistence(timeout: 30), "The canonical search package did not render")
        english.tap()
        XCTAssertTrue(app.buttons["Search now"].firstMatch.waitForExistence(timeout: 10))

        // Submit through the shipped native Searchable, using the real Sefaria engine.
        for _ in 0..<3 {
            if app.searchFields.allElementsBoundByIndex.contains(where: { $0.isHittable }) { break }
            app.swipeDown()
        }
        let searchField = try XCTUnwrap(
            app.searchFields.allElementsBoundByIndex.first(where: { $0.isHittable }),
            "The package's native search field must be available")
        searchField.tap()
        searchField.typeText("In the beginning God created\n")
        XCTAssertTrue(app.staticTexts["Native search submitted."].firstMatch.waitForExistence(timeout: 15),
            "The native submit event did not reach the package")
        let resultSummary = app.staticTexts.matching(NSPredicate(
            format: "label ==[c] %@", "Results summary")).firstMatch
        XCTAssertTrue(resultSummary.waitForExistence(timeout: 60),
            "The actual Sefaria request must return a result summary")

        // Result references and ranking belong to the live service. Select a real
        // result row by its shipped reference + snippet label, not a fixed edition.
        let resultRows = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND NOT (identifier BEGINSWITH %@)", "\n", "hanlin-"))
        for _ in 0..<5 {
            if resultRows.allElementsBoundByIndex.contains(where: { $0.isHittable }) { break }
            app.swipeUp()
        }
        let result = try XCTUnwrap(
            resultRows.allElementsBoundByIndex.first(where: { $0.isHittable }),
            "The live search must produce a navigable reference and snippet")
        let selectedReference = String(result.label.split(separator: "\n").first ?? "")
        XCTAssertFalse(selectedReference.isEmpty)
        capture(name: "modular-search-live-sefaria-results")
        result.tap()

        let sourceLink = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@", "Open in Sefaria")).firstMatch
        XCTAssertTrue(sourceLink.waitForExistence(timeout: 15),
            "Opening the result must show its real source detail")
        // The original native list can expose interactive rows without an AX
        // hit point on the collection itself. Require the actual detail's
        // version control and verify its real expansion transition below.
        let sourceVersionPrefix = "modular-source-version-"
        let loadedVersionPrefix = "modular-loaded-version-"
        let sourceVersionPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@", sourceVersionPrefix)
        func nativeDetailList() -> XCUIElement? {
            let lists = app.collectionViews.allElementsBoundByIndex + app.tables.allElementsBoundByIndex
            return lists.first {
                $0.descendants(matching: .any).matching(NSPredicate(
                    format: "label == %@", "Open in Sefaria")).firstMatch.exists
            }
        }
        let detailReady = waitUntil(timeout: 15) {
            nativeDetailList()?.descendants(matching: .any).matching(sourceVersionPredicate)
                .allElementsBoundByIndex.contains(where: { $0.isHittable }) == true
        }
        capture(name: "modular-search-native-detail")
        XCTAssertTrue(detailReady, "Native detail must expose an interactive original version control")
        let detailList = try XCTUnwrap(nativeDetailList(),
            "The result must render its native list containing the actual source link")
        // Native SwiftUI propagates an identifier on the whole disclosure to
        // its content rows. The fixture marks only the original label Text, so
        // the actual load button and returned body keep their own identifiers.
        func disclosureHeader(labelIdentifier: String) -> XCUIElement {
            let direct = detailList.buttons.matching(NSPredicate(
                format: "identifier == %@", labelIdentifier)).firstMatch
            if direct.exists { return direct }
            return detailList.buttons.containing(.any, identifier: labelIdentifier).firstMatch
        }
        let versionLabels = detailList.descendants(matching: .any).matching(sourceVersionPredicate)
        for _ in 0..<5 {
            if versionLabels.allElementsBoundByIndex.contains(where: { $0.isHittable }) { break }
            detailList.swipeUp()
        }
        let sourceVersionLabel = try XCTUnwrap(
            versionLabels.allElementsBoundByIndex.first(where: { $0.isHittable }),
            "The result must expose an original version disclosure label")
        let sourceVersion = disclosureHeader(labelIdentifier: sourceVersionLabel.identifier)
        XCTAssertTrue(sourceVersion.isHittable)
        let entryID = String(sourceVersionLabel.identifier.dropFirst(sourceVersionPrefix.count))
        XCTAssertFalse(entryID.isEmpty)
        let loadText = detailList.buttons.matching(NSPredicate(
            format: "identifier == %@", "modular-full-text-load-" + entryID)).firstMatch

        func expandDisclosure(_ header: XCUIElement, content: XCUIElement, name: String) {
            // Use the original native disclosure's actual state, then require
            // the matching content transition. A missing locator cannot stand
            // in for a collapsed group.
            let expanded = header.images["expanded"].firstMatch
            let collapsed = header.images["collapsed"].firstMatch
            let initiallyExpanded = expanded.exists
            XCTAssertNotEqual(initiallyExpanded, collapsed.exists,
                "\(name) must expose exactly one native disclosure state")
            XCTAssertEqual(content.exists, initiallyExpanded,
                "\(name) must expose its own content in the native expanded state")
            header.tap()
            XCTAssertTrue(waitUntil(timeout: 10) {
                expanded.exists != initiallyExpanded &&
                collapsed.exists == initiallyExpanded &&
                content.exists != initiallyExpanded
            }, "\(name) must respond to the original disclosure control")
            if initiallyExpanded { header.tap() }
            XCTAssertTrue(waitUntil(timeout: 15) {
                expanded.exists && !collapsed.exists && content.exists
            }, "\(name) must expose its own content after expansion")
        }
        expandDisclosure(sourceVersion, content: loadText, name: "Source version")
        if !loadText.isHittable { detailList.swipeUp() }
        XCTAssertTrue(loadText.isHittable)
        let loadedVersions = detailList.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", loadedVersionPrefix + entryID + ":"))
        let versionsBeforeLoad = Set(loadedVersions.allElementsBoundByIndex.map { $0.identifier })
        loadText.tap()

        // These identifiers are emitted only by versions returned from the
        // live /api/v3/texts response, scoped to source entry plus version ID.
        func returnedVersion() -> XCUIElement? {
            loadedVersions.allElementsBoundByIndex.first {
                !versionsBeforeLoad.contains($0.identifier)
            }
        }
        let noVersions = detailList.staticTexts["No text versions were returned for this source."].firstMatch
        XCTAssertTrue(waitUntil(timeout: 60) { returnedVersion() != nil || noVersions.exists },
            "The actual full-text request did not render any returned version")
        XCTAssertFalse(noVersions.exists, "The live source returned no full-text versions")
        for _ in 0..<4 {
            if returnedVersion()?.isHittable == true { break }
            detailList.swipeUp()
        }
        let textVersionLabel = try XCTUnwrap(returnedVersion(), "A returned full-text version is required")
        let textVersion = disclosureHeader(labelIdentifier: textVersionLabel.identifier)
        XCTAssertTrue(textVersion.isHittable)
        let returnedVersionID = String(textVersionLabel.identifier.dropFirst(loadedVersionPrefix.count))
        XCTAssertFalse(returnedVersionID.isEmpty)
        let textBody = detailList.staticTexts.matching(NSPredicate(
            format: "identifier == %@", "modular-full-text-body-" + returnedVersionID)).firstMatch
        expandDisclosure(textVersion, content: textBody, name: "Returned text version")

        let language = detailList.staticTexts.matching(NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@", "Language", "Language,")).firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 15),
            "The returned version must expose its original language metadata")
        let noText = "No text is available for this version."
        XCTAssertFalse(detailList.staticTexts[noText].firstMatch.exists)

        // A complete Hebrew verse can be shorter than 40 grapheme clusters.
        // Its source-scoped API body, native disclosure and real word content
        // establish a rendered response without an English-length assumption.
        func visibleFullText() -> XCUIElement? {
            guard textBody.exists && textBody.isHittable else { return nil }
            let label = textBody.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard label.split(whereSeparator: { $0.isWhitespace }).count >= 6 &&
                label != noText && !label.hasPrefix("Language,") && !label.hasPrefix("License,") else {
                return nil
            }
            return textBody
        }
        for _ in 0..<5 {
            if visibleFullText() != nil { break }
            detailList.swipeUp()
        }
        let fullText = try XCTUnwrap(visibleFullText(),
            "Expanding the API response must render a nonempty full text, not only the search snippet or metadata")
        XCTAssertFalse(fullText.label.isEmpty)
        let evidence = XCTAttachment(string: "Reference: \(selectedReference)\nFull text: \(fullText.label)")
        evidence.name = "modular-search-actual-sefaria-text"
        evidence.lifetime = .keepAlways
        add(evidence)
        capture(name: "modular-search-live-sefaria-full-text")
        let back = app.navigationBars.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10),
                      "The native detail must expose its navigation back control.")
        XCTAssertTrue(back.isHittable)
        back.tap()
        let rootClose = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(waitUntil(timeout: 10) { rootClose.exists && rootClose.isHittable },
                      "Returning from the native detail must reveal the original miniapp close control.")
        closeExpoApp()
    }

    private func openApps() {
        let manage = app.buttons["hanlin-apps-add"].firstMatch
        XCTAssertTrue(manage.waitForExistence(timeout: 30),
                      "The independent MiniApps catalog must be ready")
    }

    private func importAndInstall(archive: String) {
        openApps()
        app.buttons["hanlin-apps-add"].tap()
        app.hanlinSelectPackageArchive(archive)
        let install = app.buttons["hanlin-package-install"].firstMatch
        let importError = app.staticTexts["hanlin-import-error-message"].firstMatch
        let diagnostics = app.descendants(matching: .any)["hanlin-import-diagnostics-sheet"].firstMatch
        // The original strict compiler took 64.537s in the measured SDK9 import.
        // Wait for the real import outcome within the existing 420s case budget.
        // A compiler/import error ends this wait immediately instead of hiding it.
        XCTAssertTrue(waitUntil(timeout: 240) {
            install.exists || importError.exists || diagnostics.exists
        }, "Original package validation must finish with an install preview or diagnostics")
        XCTAssertFalse(importError.exists,
                       "The original importer failed: \(importError.exists ? importError.label : "")")
        XCTAssertFalse(diagnostics.exists, "The valid original package produced import diagnostics")
        XCTAssertTrue(install.exists, "The original compiler must produce an installable preview")
        XCTAssertFalse(app.buttons["hanlin-approve-all-capabilities"].exists,
                       "Current original framework imports must not add an application capability approval step")
        if !install.isHittable { app.swipeDown() }
        XCTAssertTrue(waitUntil(timeout: 15) { install.isEnabled && install.isHittable })
        install.tap()
        XCTAssertTrue(waitUntil(timeout: 60) { !install.exists || importError.exists },
                      "The existing installer must complete in the companion's own namespace")
        XCTAssertFalse(importError.exists, "The original installer failed: \(importError.exists ? importError.label : "")")
        XCTAssertFalse(install.exists, "Successful installation must consume the original preview")
        app.hanlinFinishPackageImport()
        openApps()
        capture(name: "companion-import-" + archive)
    }

    private func launchInstalledPackage(named name: String) {
        let card = app.buttons["hanlin-package-card-\(name)"].firstMatch
        for _ in 0..<5 {
            if card.exists && card.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(card.waitForExistence(timeout: 30))
        XCTAssertTrue(card.isHittable)
        card.tap()
    }

    private func closeNativeScriptApp() { closeRuntimeApplication() }
    private func closeExpoApp() {
        observeRuntimeImageOriginIfRequested(checkpoint: "expo")
        closeRuntimeApplication()
    }

    private func closeRuntimeApplication() {
        let close = app.buttons["hanlin-script-app-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.buttons["hanlin-apps-add"].firstMatch.waitForExistence(timeout: 15),
                      "Closing the real runtime must return to the Apps catalog")
    }

    private func waitUntil(timeout: TimeInterval, condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    private func capture(name: String) {
        if name == "Parity-Runtimes-Verified" {
            observeRuntimeImageOriginIfRequested(checkpoint: "nativescript")
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }

    /// Only the additive production_runtimes_with_origin controller sets this
    /// exact attempt identity. Ordinary tests do not create an exchange or wait.
    /// The observer can read the live process and reply here; product storage,
    /// runtime APIs, and the original engine/window assertions stay untouched.
    private func observeRuntimeImageOriginIfRequested(checkpoint: String) {
        guard let attempt = ProcessInfo.processInfo.environment["HANLIN_RUNTIME_IMAGE_ORIGIN_ATTEMPT"] else { return }
        guard !capturedRuntimeImageOrigins.contains(checkpoint) else { return }
        do {
            let canonicalAttempt = try XCTUnwrap(UUID(uuidString: attempt))
            XCTAssertEqual(canonicalAttempt.uuidString.lowercased(), attempt)
            let source = try XCTUnwrap(ProcessInfo.processInfo.environment["HANLIN_RUNTIME_IMAGE_ORIGIN_SOURCE"])
            XCTAssertNotNil(source.range(of: "^[0-9a-f]{40}$", options: .regularExpression))
            XCTAssertTrue(["nativescript", "expo"].contains(checkpoint))
            let method = checkpoint == "nativescript"
                ? "testStandaloneNativeScriptUsesRealRuntimesAndSurvivesRelaunch"
                : "testStandaloneExpoRendersNativeControlsAndRunsReactEvents"
            XCTAssertTrue(name.contains(method), "Only the selected original runtime case can publish this checkpoint.")

            // The observer independently verifies this public AX PID against
            // the owned simulator's installed bundle and actual OS process.
            let header = String(app.debugDescription.split(separator: "\n", maxSplits: 1).first ?? "")
            let pattern = try NSRegularExpression(pattern: "^Attributes: Application, .*?, pid: ([0-9]+),")
            let match = try XCTUnwrap(pattern.firstMatch(
                in: header, range: NSRange(header.startIndex..<header.endIndex, in: header)))
            let range = try XCTUnwrap(Range(match.range(at: 1), in: header))
            let pid = try XCTUnwrap(Int(header[range]))
            XCTAssertGreaterThan(pid, 1)
            let documents = try XCTUnwrap(FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask).first)
            let directory = documents.appendingPathComponent("HanlinRuntimeImageOrigin", isDirectory: true)
                .appendingPathComponent(attempt, isDirectory: true)
                .appendingPathComponent(checkpoint, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let requestURL = directory.appendingPathComponent("request.json")
            let responseURL = directory.appendingPathComponent("response.json")
            XCTAssertFalse(FileManager.default.fileExists(atPath: requestURL.path), "This checkpoint must be fresh.")
            XCTAssertFalse(FileManager.default.fileExists(atPath: responseURL.path), "An earlier observation cannot qualify.")
            let requestID = UUID().uuidString.lowercased()
            let request: [String: Any] = [
                "schema": 1, "attempt": attempt, "source": source,
                "checkpoint": checkpoint, "requestID": requestID,
                "pid": pid, "runnerPID": Int(ProcessInfo.processInfo.processIdentifier),
                "bundleID": "com.itorah.hanlinminiapps", "caseName": name,
                "at": Date().timeIntervalSince1970, "accessibilityHeader": header
            ]
            let requestBytes = try JSONSerialization.data(withJSONObject: request, options: [.sortedKeys])
            try requestBytes.write(to: requestURL, options: .atomic)
            XCTAssertTrue(waitUntil(timeout: 30) {
                FileManager.default.fileExists(atPath: responseURL.path)
            }, "The real process observation must finish within this checkpoint's bounded wait.")
            let responseBytes = try Data(contentsOf: responseURL)
            let response = try JSONDecoder().decode(RuntimeImageOriginResponse.self, from: responseBytes)
            XCTAssertEqual(response.schema, 1)
            XCTAssertEqual(response.attempt, attempt)
            XCTAssertEqual(response.source, source)
            XCTAssertEqual(response.checkpoint, checkpoint)
            XCTAssertEqual(response.requestID, requestID)
            XCTAssertEqual(response.pid, pid)
            XCTAssertEqual(response.status, "OBSERVED_BOUND_LOADED_IMAGES")
            XCTAssertNotNil(response.sampleSHA256.range(of: "^[0-9a-f]{64}$", options: .regularExpression))
            XCTAssertNotNil(response.receiptSHA256.range(of: "^[0-9a-f]{64}$", options: .regularExpression))
            let evidence = XCTAttachment(data: responseBytes, uniformTypeIdentifier: "public.json")
            evidence.name = "runtime-image-origin-" + checkpoint
            evidence.lifetime = .keepAlways
            add(evidence)
            capturedRuntimeImageOrigins.insert(checkpoint)
        } catch {
            XCTFail("Actual runtime image-origin observation failed: \(error)")
        }
    }
}


/// Extra, separately selected OS-ingress check. The original paired selectors
/// remain unchanged. The external controller may only submit real simulator
/// pushes and read the product's durable receipts; it never writes that queue.
/// Handshake files belong to this UI-test runner, outside either product store.
extension MiniAppsProductionRuntimeUITests {
    func testOriginalNotificationAuthorizationAndOSDeliveryToBothEngines() throws {
        executionTimeAllowance = 600
        let runID = UUID().uuidString.lowercased()
        let challenge = "notification-os-" + UUID().uuidString.lowercased()
        let documents = try XCTUnwrap(FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask).first)
        let exchange = documents.appendingPathComponent("HanlinNotificationOSProbe", isDirectory: true)
        let runDirectory = exchange.appendingPathComponent(runID, isDirectory: true)
        try FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
        try writeNotificationProbeJSON([
            "version": 1, "runID": runID, "challenge": challenge
        ], to: exchange.appendingPathComponent("active.json"))

        // The unchanged original widget fixture exposes the original system
        // access UI. Grant only the notification permission through Apple's UI.
        importAndInstall(archive: "Hanlin-ScriptWidget-Actions")
        // Widget-only catalog items open their original package configuration.
        launchInstalledPackage(named: "ScriptWidget Actions")
        let services = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-widget-services-")).firstMatch
        revealNotificationControl(services)
        services.tap()
        let systemAccess = app.buttons["Contacts, Home, Files, Notifications and Alarms"].firstMatch
        revealNotificationControl(systemAccess)
        systemAccess.tap()
        let authorize = app.buttons["Authorize Notifications"].firstMatch
        revealNotificationControl(authorize)
        capture(name: "notification-original-authorization-control")
        authorize.tap()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permissionAlert = springboard.alerts.firstMatch
        if permissionAlert.waitForExistence(timeout: 10) {
            XCTAssertTrue(permissionAlert.staticTexts.matching(NSPredicate(
                format: "label CONTAINS[c] %@", "notification")).firstMatch.exists,
                "Only the actual notification authorization alert may be accepted")
            let permissionImage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            permissionImage.name = "notification-original-system-permission"
            permissionImage.lifetime = .keepAlways
            add(permissionImage)
            let allow = permissionAlert.buttons["Allow"].firstMatch
            XCTAssertTrue(allow.exists && allow.isHittable)
            allow.tap()
        }
        let authorizationMessage = app.staticTexts["system-access-message"].firstMatch
        revealNotificationControl(authorizationMessage, maximumSwipes: 14)
        XCTAssertTrue(waitUntil(timeout: 15) {
            authorizationMessage.label == "Notifications authorized."
        }, "The original UNUserNotificationCenter request must actually grant notification authorization")
        capture(name: "notification-original-authorization-result")
        app.terminate()
        app.launch()

        openAdditionalExpoProbe("Open Host Services Probe")
        XCTAssertTrue(app.buttons["Run Host Services Files"].firstMatch.waitForExistence(timeout: 20))
        try exchangeNotificationProbe(
            runtime: "expo", packageName: probeAPackageName,
            runID: runID, challenge: challenge, directory: runDirectory)
        capture(name: "notification-os-expo-terminal-receipts")
        closeExpoApp()

        importAndInstall(archive: "hanlin-script-parity")
        launchInstalledPackage(named: parityPackageName)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-script-parity-title"]
            .firstMatch.waitForExistence(timeout: 30))
        try exchangeNotificationProbe(
            runtime: "nativescript", packageName: parityPackageName,
            runID: runID, challenge: challenge, directory: runDirectory)
        capture(name: "notification-os-nativescript-terminal-receipts")
        closeNativeScriptApp()
        try writeNotificationProbeJSON([
            "version": 1, "runID": runID, "challenge": challenge, "status": "EXECUTED_PASS"
        ], to: runDirectory.appendingPathComponent("ui-finished.json"))
    }

    private func revealNotificationControl(_ element: XCUIElement, maximumSwipes: Int = 10) {
        for _ in 0..<maximumSwipes {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        XCTAssertTrue(element.isHittable, "The original control must be visible in its native form")
    }

    private func writeNotificationProbeJSON(_ value: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private func exchangeNotificationProbe(
        runtime: String, packageName: String, runID: String, challenge: String, directory: URL
    ) throws {
        let requestURL = directory.appendingPathComponent(runtime + ".request.json")
        let completionURL = directory.appendingPathComponent(runtime + ".complete.json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: requestURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: completionURL.path))
        try writeNotificationProbeJSON([
            "version": 1, "runID": runID, "challenge": challenge,
            "runtime": runtime, "packageName": packageName
        ], to: requestURL)
        XCTAssertTrue(waitUntil(timeout: 120) {
            FileManager.default.fileExists(atPath: completionURL.path)
        }, "The external simulator-push controller must return actual product receipts")
        let data = try Data(contentsOf: completionURL)
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "notification-os-" + runtime + "-actual-receipts"
        attachment.lifetime = .keepAlways
        add(attachment)
        let completion = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(completion["version"] as? Int, 1)
        XCTAssertEqual(completion["runID"] as? String, runID)
        XCTAssertEqual(completion["challenge"] as? String, challenge)
        XCTAssertEqual(completion["runtime"] as? String, runtime)
        XCTAssertEqual(completion["transport"] as? String, "simctl_push")
        XCTAssertEqual(completion["status"] as? String, "EXECUTED_PASS",
                       completion["reason"] as? String ?? "No verified OS receipt result")
        let observations = try XCTUnwrap(completion["observations"] as? [[String: Any]])
        let expectedKinds = runtime == "expo" ? ["success", "duplicate", "failure"] : ["success", "duplicate"]
        XCTAssertEqual(observations.compactMap { $0["kind"] as? String }, expectedKinds)
        for observation in observations {
            let record = try XCTUnwrap(observation["record"] as? [String: Any])
            let receipt = try XCTUnwrap(record["receipt"] as? [String: Any])
            let invocationID = try XCTUnwrap(receipt["invocationID"] as? String)
            XCTAssertNotNil(UUID(uuidString: invocationID))
            XCTAssertEqual(record["id"] as? String, invocationID)
            XCTAssertEqual(receipt["attempt"] as? Int, 1)
            XCTAssertFalse(receipt["cancellationRequested"] as? Bool ?? true)
            XCTAssertEqual(observation["pushExitCode"] as? Int, 0)
            if observation["kind"] as? String == "failure" {
                XCTAssertEqual(receipt["status"] as? String, "failed")
                XCTAssertEqual(receipt["failure"] as? String, "actionFailed")
                XCTAssertNil(receipt["value"])
            } else {
                XCTAssertEqual(receipt["status"] as? String, "succeeded")
                XCTAssertNil(receipt["failure"])
                XCTAssertNotNil(receipt["value"])
            }
        }
        let first = try XCTUnwrap(observations.first?["record"] as? NSDictionary)
        let duplicate = try XCTUnwrap(observations.dropFirst().first?["record"] as? NSDictionary)
        XCTAssertEqual(first, duplicate, "A second successful simctl submission must retain the identical completed record")
    }
}
