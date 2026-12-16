import XCTest

/// Uses the original Models screen, system folder picker and production adapter.
/// Licensed/invalid exports are staged by the admitted native job, never by an
/// application launch override or a synthetic catalog row in this suite.
@MainActor
final class HanlinCoreAIModelImportUITests: XCTestCase {
    private let app = XCUIApplication()
    private let documents = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { app.terminate() }

    func testOriginalImportEntryAndFolderCancellationEnglish() throws {
        launch()
        openModels()
        tap("hanlin-models-add-menu")
        XCTAssertTrue(app.buttons["hanlin-models-add-local-model"].exists,
                      "The original GGUF/local-model entry must remain available")
        tap("hanlin-models-import-coreai")
        assertImportForm()
        let start = app.buttons["hanlin-coreai-import-start"].firstMatch
        XCTAssertFalse(start.isEnabled)
        let choose = app.buttons["hanlin-coreai-import-choose-folder"].firstMatch
        XCTAssertTrue(choose.isEnabled, "This selector requires the integrated CoreAI-capable native build")
        choose.tap()
        try systemControl(labels: ["Cancel"]).tap()
        XCTAssertTrue(choose.waitForExistence(timeout: 10) && choose.isHittable)
        XCTAssertFalse(start.isEnabled, "Cancelling folder selection must not select or import a model")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-selected-folder"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-success"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-error"].exists)
        attach("coreai-folder-picker-cancelled-en")
        tap("hanlin-coreai-import-done")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-models-list"].waitForExistence(timeout: 10))
    }

    func testOriginalImportHebrewLabelsAndExplicitStart() throws {
        launch(language: "he", locale: "he_IL")
        openModels()
        openImport()
        XCTAssertTrue(app.navigationBars["ייבוא מודל Core AI"].exists)
        let name = app.textFields["hanlin-coreai-import-name"].firstMatch
        XCTAssertTrue(name.exists)
        name.tap()
        name.typeText("מודל מקומי לבדיקה")
        XCTAssertEqual(name.value as? String, "מודל מקומי לבדיקה")
        let start = app.buttons["hanlin-coreai-import-start"].firstMatch
        XCTAssertEqual(start.label, "ייבוא מודל")
        XCTAssertFalse(start.isEnabled, "Typing a name alone must not start an import")
        XCTAssertEqual(app.buttons["hanlin-coreai-import-choose-folder"].label, "בחירת תיקיית מודל")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-success"].exists)
        attach("coreai-explicit-import-he")
        tap("hanlin-coreai-import-done")
    }

    func testOnlineModelFormLocalizesAndRejectsEmptyNameInEnglish() throws {
        try checkOnlineModelForm(language: "en", locale: "en_US",
                                 title: "Add Online Model", section: "Basic Information",
                                 save: "Save", error: "Enter the system name.", confirm: "Confirm")
    }

    func testOnlineModelFormLocalizesAndRejectsEmptyNameInHebrew() throws {
        try checkOnlineModelForm(language: "he", locale: "he_IL",
                                 title: "הוספת מודל מקוון", section: "מידע בסיסי",
                                 save: "שמירה", error: "יש להזין את שם המערכת.", confirm: "אישור")
    }

    private func checkOnlineModelForm(language: String, locale: String, title: String,
                                      section: String, save: String, error: String,
                                      confirm: String) throws {
        launch(language: language, locale: locale)
        openModels()
        tap("hanlin-models-add-menu")
        tap("hanlin-models-add-online-model")
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[section].exists)
        attach("hanlin-sdk-online-model-form-" + language)
        let saveButton = app.buttons[save].firstMatch
        XCTAssertTrue(saveButton.isHittable)
        saveButton.tap()
        let validation = app.alerts.firstMatch
        XCTAssertTrue(validation.waitForExistence(timeout: 5))
        XCTAssertTrue(validation.staticTexts[error].exists)
        let confirmButton = validation.buttons[confirm]
        XCTAssertTrue(confirmButton.isHittable)
        confirmButton.tap()
        XCTAssertTrue(app.navigationBars[title].exists)
    }

    func testInvalidExportShowsOriginalFailureWithoutPublishingModel() throws {
        let folder = try requiredFolderComponents("HANLIN_COREAI_UI_INVALID_FOLDER_COMPONENTS")
        launch()
        openModels()
        openImport()
        let name = "Invalid CoreAI " + UUID().uuidString
        try selectFolder(folder, displayName: name)
        tap("hanlin-coreai-import-start")
        let error = app.descendants(matching: .any)["hanlin-coreai-import-error"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 30))
        XCTAssertTrue(error.label.contains("The Core AI language model bundle is incomplete:"),
                      "The original incomplete-export error must reach the UI")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-success"].exists)
        XCTAssertTrue(app.buttons["hanlin-coreai-import-start"].isEnabled,
                      "A failed import must allow an explicit retry")
        attach("coreai-invalid-export-error")
        tap("hanlin-coreai-import-done")
        searchModels(name)
        XCTAssertEqual(modelRows(named: name).count, 0, "An invalid export must not publish a catalog row")
    }

    func testLicensedFolderImportPersistsAndIsSelectableInOriginalChatAndAgentPickers() throws {
        let folder = try requiredFolderComponents("HANLIN_COREAI_UI_LICENSED_FOLDER_COMPONENTS")
        launch()
        openModels()
        openImport()
        let modelName = "CoreAI UI " + UUID().uuidString
        try selectFolder(folder, displayName: modelName)
        tap("hanlin-coreai-import-start")
        let success = app.descendants(matching: .any)["hanlin-coreai-import-success"].firstMatch
        XCTAssertTrue(success.waitForExistence(timeout: 180),
                      "Only the actual adapter's completed licensed-model import may satisfy this assertion")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-error"].exists)
        let result = app.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "hanlin-coreai-imported-model-", modelName)).firstMatch
        XCTAssertTrue(result.exists)
        let modelID = String(result.identifier.dropFirst("hanlin-coreai-imported-model-".count))
        XCTAssertNotNil(UUID(uuidString: modelID))
        attach("coreai-licensed-model-committed")
        tap("hanlin-coreai-import-done")
        assertCatalogModel(id: modelID, name: modelName)

        // The same original persistent acceptance store is reopened. No model
        // fixture or import shortcut is supplied to the app on relaunch.
        app.terminate()
        app.launch()
        openModels()
        assertCatalogModel(id: modelID, name: modelName)
        attach("coreai-import-survives-models-reopen")

        // A real AddAgent selection and save supplies the Edit Agent route too.
        clearModelSearch()
        tap("hanlin-models-add-menu")
        tap("hanlin-models-add-agent")
        let addForm = app.descendants(matching: .any)["hanlin-agent-add-form"].firstMatch
        XCTAssertTrue(addForm.waitForExistence(timeout: 10))
        let agentName = "CoreAI Agent " + UUID().uuidString
        let nameField = app.textFields["hanlin-agent-editor-name"].firstMatch
        reveal(nameField, in: addForm)
        nameField.tap()
        nameField.typeText(agentName)
        let basePicker = app.descendants(matching: .any)["hanlin-agent-base-model-picker"].firstMatch
        reveal(basePicker, in: addForm)
        basePicker.tap()
        try visibleAppControl(label: modelName).tap()
        let save = app.navigationBars.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled)
        save.tap()
        XCTAssertTrue(addForm.waitForNonExistence(timeout: 20),
                      "The original agent editor must actually persist the selected imported base")
        selectAgentIdentity()
        searchModels(agentName)
        let agentRows = modelRows(named: agentName)
        XCTAssertEqual(agentRows.count, 1)
        let agentRow = agentRows.firstMatch
        let agentID = String(agentRow.identifier.dropFirst("hanlin-model-row-".count))
        XCTAssertNotNil(UUID(uuidString: agentID))
        reveal(agentRow, in: app.descendants(matching: .any)["hanlin-models-list"].firstMatch)
        agentRow.swipeRight()
        tap("hanlin-model-edit-" + agentID)
        let editForm = app.descendants(matching: .any)["hanlin-agent-edit-form"].firstMatch
        XCTAssertTrue(editForm.waitForExistence(timeout: 10))
        let editBase = app.descendants(matching: .any)["hanlin-agent-edit-base-model-picker"].firstMatch
        reveal(editBase, in: editForm)
        editBase.tap()
        XCTAssertTrue(try visibleAppControl(label: modelName).isHittable,
                      "The same imported row must remain in the original Edit Agent base-model choices")
        try visibleAppControl(label: modelName).tap()
        tap("hanlin-agent-edit-cancel")

        // Return through actual presentation controls; preserve original picker
        // index/UUID admission and selection behavior.
        tap("hanlin-models-done")
        tap("hanlin-profile-done")
        openOriginalChat()
        tap("hanlin-composer-model-picker")
        tap("hanlin-model-picker-all-models-button")
        let picker = app.descendants(matching: .any)["hanlin-model-picker-popover"].firstMatch
        let option = picker.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-model-picker-option-", modelName)).firstMatch
        let search = picker.searchFields["hanlin-model-picker-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10) && search.isHittable)
        search.tap()
        search.typeText(modelName)
        reveal(option, in: picker)
        XCTAssertTrue(option.isEnabled)
        option.tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 10))
        let selected = app.buttons["hanlin-composer-model-picker"].firstMatch
        let selectedName = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "label CONTAINS %@", modelName), object: selected)
        XCTAssertEqual(XCTWaiter.wait(for: [selectedName], timeout: 10), .completed,
                       "Assert the real selected model label, not an assumed array index")
        attach("coreai-original-chat-and-agent-selection")
    }

    private func launch(language: String = "en", locale: String = "en_US") {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 20))
    }

    private func openModels() {
        if !app.buttons["hanlin-settings-tab"].isHittable { openSidebar() }
        tap("hanlin-settings-tab")
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        let models = app.descendants(matching: .any)["hanlin-models-tab"].firstMatch
        reveal(models, in: settings)
        models.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-models-list"].waitForExistence(timeout: 10))
    }

    private func openImport() {
        tap("hanlin-models-add-menu")
        tap("hanlin-models-import-coreai")
        assertImportForm()
    }

    private func assertImportForm() {
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-coreai-import-form"].waitForExistence(timeout: 10))
    }

    private func openSidebar() {
        if app.buttons["hanlin-vision-tab"].isHittable { return }
        let compact = app.buttons["hanlin-history-open"].firstMatch
        if compact.exists && compact.isHittable { compact.tap() }
        else {
            let show = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"])).firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 10) && show.isHittable)
            show.tap()
        }
        XCTAssertTrue(app.buttons["hanlin-vision-tab"].waitForExistence(timeout: 10))
    }

    private func openOriginalChat() {
        let recent = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", "Agent Acceptance Chat")).firstMatch
        if recent.exists && recent.isHittable { recent.tap() }
        else {
            openSidebar()
            tap("hanlin-chat-row-Agent Acceptance Chat")
        }
        let close = app.buttons["hanlin-history-done"].firstMatch
        if close.exists && close.isHittable { close.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-chat-transcript"].waitForExistence(timeout: 15))
    }

    private func requiredFolderComponents(_ key: String) throws -> [String] {
        let raw = try XCTUnwrap(ProcessInfo.processInfo.environment[key],
                               "The admitted native job must stage the real export and supply \(key)")
        let values = try JSONDecoder().decode([String].self, from: Data(raw.utf8))
        XCTAssertFalse(values.isEmpty)
        XCTAssertTrue(values.allSatisfy { !$0.isEmpty && !$0.contains("/") })
        return values
    }

    private func selectFolder(_ components: [String], displayName: String) throws {
        let choose = app.buttons["hanlin-coreai-import-choose-folder"].firstMatch
        XCTAssertTrue(choose.isEnabled, "Requires the actual CoreAI-capable integrated native build")
        choose.tap()
        // Only public Files UI is used. Input is visible folder labels, never a
        // host path injected into the app or an importer test override.
        for surface in [app, documents] {
            let browse = surface.buttons["Browse"].firstMatch
            if browse.exists && browse.isHittable { browse.tap(); break }
        }
        for component in components {
            try systemControl(labels: [component], prefersFolder: true).tap()
        }
        try systemControl(labels: ["Open", "Done"]).tap()
        let form = app.descendants(matching: .any)["hanlin-coreai-import-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 10) && form.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-coreai-import-selected-folder"].exists)
        let name = app.textFields["hanlin-coreai-import-name"].firstMatch
        name.tap()
        let previous = name.value as? String ?? ""
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        name.typeText(displayName)
        form.swipeUp()
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-coreai-import-success"].exists,
                       "Selecting a folder must not import it before explicit confirmation")
    }

    private func systemControl(labels: [String], prefersFolder: Bool = false) throws -> XCUIElement {
        func find() -> XCUIElement? {
            for surface in [app, documents] {
                for label in labels {
                    if prefersFolder {
                        for cell in surface.cells.containing(.staticText, identifier: label).allElementsBoundByIndex
                            where cell.isHittable { return cell }
                    }
                    for button in surface.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
                        where button.isHittable { return button }
                    if prefersFolder {
                        for text in surface.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
                            where text.isHittable { return text }
                    }
                }
            }
            return nil
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in find() != nil }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed,
                       "Expected original system folder-picker control: \(labels)")
        return try XCTUnwrap(find())
    }

    private func visibleAppControl(label: String) throws -> XCUIElement {
        let predicate = NSPredicate(format: "label == %@", label)
        func find() -> XCUIElement? {
            let candidates = app.buttons.matching(predicate).allElementsBoundByIndex
                + app.staticTexts.matching(predicate).allElementsBoundByIndex
            return candidates.first(where: \.isHittable)
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in find() != nil }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        return try XCTUnwrap(find(), "The original model choice must be visible: \(label)")
    }

    private func modelRows(named name: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "hanlin-model-row-"))
            .containing(.staticText, identifier: name)
    }

    private func searchModels(_ text: String) {
        if !app.searchFields.allElementsBoundByIndex.contains(where: \.isHittable) {
            app.descendants(matching: .any)["hanlin-models-list"].firstMatch.swipeDown()
        }
        guard let search = app.searchFields.allElementsBoundByIndex.first(where: \.isHittable) else {
            XCTFail("The foreground Models search field must be reachable")
            return
        }
        search.tap()
        if let value = search.value as? String, !value.isEmpty, value != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        search.typeText(text)
        search.typeText("\n")
    }

    private func clearModelSearch() {
        if let search = app.searchFields.allElementsBoundByIndex.first(where: \.isHittable) {
            search.tap()
            if let value = search.value as? String, !value.isEmpty, value != search.placeholderValue {
                search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
            }
            search.typeText("\n")
        }
    }

    private func assertCatalogModel(id: String, name: String) {
        searchModels(name)
        let row = app.descendants(matching: .any)["hanlin-model-row-" + id].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.staticTexts[name].exists)
        let enabled = row.switches.firstMatch
        XCTAssertTrue(enabled.exists)
        XCTAssertTrue((enabled.value as? String) == "1" || (enabled.value as? Int) == 1,
                      "Opening Models must not hide a local CoreAI model for missing credentials")
    }

    private func selectAgentIdentity() {
        let picker = app.segmentedControls["hanlin-models-identity-picker"].firstMatch
        let choice = picker.buttons["hanlin-models-identity-agent"].firstMatch
        if choice.exists { choice.tap() }
        else {
            XCTAssertTrue(picker.buttons["Agent"].exists)
            picker.buttons["Agent"].tap()
        }
    }

    private func tap(_ identifier: String) {
        let element = app.buttons[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10) && element.isHittable, identifier)
        element.tap()
    }

    private func reveal(_ element: XCUIElement, in surface: XCUIElement) {
        for attempt in 0..<10 {
            if element.exists && element.isHittable { return }
            if element.exists && !element.frame.isEmpty {
                if element.frame.midY < surface.frame.midY { surface.swipeDown() }
                else { surface.swipeUp() }
            } else if attempt < 6 { surface.swipeUp() }
            else { surface.swipeDown() }
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "coreai-original-control-unreachable"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTFail("Original UI control is unreachable: \(element.identifier)")
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
