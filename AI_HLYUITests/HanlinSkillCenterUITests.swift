import XCTest

@MainActor
final class HanlinSkillCenterUITests: XCTestCase {
    private let app = XCUIApplication()
    private let markdownFixtureID = "ui-md-\(UUID().uuidString.lowercased())"

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_SKILLS_EMBEDDED_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_SKILL_MARKDOWN_FIXTURE_ID"] = markdownFixtureID
        app.launch()
    }

    func testSettingsContainsSkillCenter() throws {
        XCTAssertTrue(settingsSkillLink().isHittable, "Skill Center link must be reachable in Settings")
    }

    func testSkillCenterNavigationAndInteraction() throws {
        openSkillCenter()

        XCTAssertTrue(app.navigationBars["Skill Center"].firstMatch.waitForExistence(timeout: 10))
        let filterPicker = app.segmentedControls["hanlin-skill-center-filter-picker"].firstMatch
        XCTAssertTrue(filterPicker.waitForExistence(timeout: 10))
        for title in ["System", "All"] {
            let segment = filterPicker.buttons[title].firstMatch
            tapElement(segment)
            XCTAssertTrue(segment.isSelected)
        }

        let importButton = app.buttons["hanlin-skill-center-import-button"].firstMatch
        let createButton = app.buttons["hanlin-skill-center-create-button"].firstMatch
        XCTAssertTrue(importButton.exists, "Import button not found in toolbar")
        XCTAssertTrue(createButton.exists, "Create button not found in toolbar")

        let codeRow = app.descendants(matching: .any)["hanlin-skill-center-skill-row-code"].firstMatch
        revealInSkillList(codeRow, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(codeRow.waitForExistence(timeout: 5), "System skill must be present; do not silently skip detail acceptance")
        // This case inspects the enabled state. A prior interrupted cold-launch
        // test may legitimately leave the same installed Skill disabled.
        let toggle = app.switches["hanlin-skill-center-toggle-code"].firstMatch
        revealInSkillList(toggle, identifier: "hanlin-skill-center-list")
        let wasEnabled = try XCTUnwrap(toggleState(toggle))
        if !wasEnabled {
            tapToggle(toggle)
            XCTAssertTrue(waitForToggle(toggle, toBe: true))
        }
        tapElement(codeRow)
        assertUnknownCompatibility(scope: "detail")
        let enableToggle = skillDetailToggle()
        XCTAssertTrue(enableToggle.waitForExistence(timeout: 10), "Enable toggle not found in SkillDetailView")

        // Check the exact localized picker title in the real preferred-tools list.
        // Keep the surrounding rows visible so review can compare colors and artwork.
        let calculator = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Quick Calculator")).firstMatch
        XCTAssertFalse(app.staticTexts["The bundled runtime manifest is invalid."].firstMatch.exists)
        XCTAssertFalse(app.buttons["hanlin-skill-run"].firstMatch.exists)
        let disclosure = app.buttons["Model instructions"].firstMatch
        revealInSkillList(disclosure, identifier: "hanlin-skill-detail-list", fullyVisible: true)
        revealInSkillList(calculator, identifier: "hanlin-skill-detail-list", fullyVisible: true)
        XCTAssertTrue(app.frame.contains(calculator.frame), "Capture the complete preferred tool row.")
        XCTAssertFalse(app.staticTexts["quick_calculate"].firstMatch.exists)
        attachSkillValidationScreenshot("en-code-preferred-tool-artwork")

        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        tapElement(backButton)
        let center = app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch
        XCTAssertTrue(center.waitForExistence(timeout: 10))
        if !wasEnabled {
            revealInSkillList(toggle, identifier: "hanlin-skill-center-list")
            tapToggle(toggle)
            XCTAssertTrue(waitForToggle(toggle, toBe: false), "Restore the original disabled setting.")
        }
        for _ in 0..<8 {
            if filterPicker.exists && filterPicker.isHittable { break }
            center.swipeDown()
        }
        XCTAssertTrue(filterPicker.waitForExistence(timeout: 10))
        XCTAssertTrue(filterPicker.isHittable)
    }

    private func replaceText(in element: XCUIElement, with newText: String) {
        tapElement(element)
        if let existing = element.value as? String, !existing.isEmpty {
            let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 5)
            element.typeText(deleteString)
        }
        element.typeText(newText)
    }

    private func toggleState(_ element: XCUIElement) -> Bool? {
        guard element.exists else { return nil }
        if let value = element.value as? String {
            switch value.lowercased() {
            case "1", "on", "true": return true
            case "0", "off", "false": return false
            default: return nil
            }
        }
        if let value = element.value as? Int, value == 0 || value == 1 { return value == 1 }
        return nil
    }

    private func isToggleOn(_ element: XCUIElement) -> Bool {
        toggleState(element) == true
    }

    private func skillDetailToggle() -> XCUIElement {
        let sw = app.switches["hanlin-skill-detail-enable-toggle"].firstMatch
        if sw.waitForExistence(timeout: 3) { return sw }
        let descendantSwitch = app.descendants(matching: .switch)["hanlin-skill-detail-enable-toggle"].firstMatch
        if descendantSwitch.waitForExistence(timeout: 2) { return descendantSwitch }
        return app.descendants(matching: .any)["hanlin-skill-detail-enable-toggle"].firstMatch
    }

    private func tapToggle(_ element: XCUIElement) {
        guard element.identifier.hasPrefix("hanlin-skill-center-toggle-") else {
            tapElement(element)
            return
        }
        // XCTest on iOS 27 picked (310, 508) for the 61 x 28 switch at
        // (309, 507), outside its rounded track. Tap the actual control center.
        revealInSkillList(element, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(element.isEnabled)
        XCTAssertFalse(element.frame.isEmpty)
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    @discardableResult
    private func waitForToggle(_ element: XCUIElement, toBe targetState: Bool, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate { _, _ in
            self.toggleState(element) == targetState
        }
        let exp = expectation(for: predicate, evaluatedWith: element)
        let result = XCTWaiter.wait(for: [exp], timeout: timeout)
        return result == .completed
    }

    private func assertUnknownCompatibility(scope: String, expectedStatus: String = "Unknown", file: StaticString = #filePath, line: UInt = #line) {
        let status = app.descendants(matching: .any)["hanlin-skill-\(scope)-compatibility-status"].firstMatch
        let listID = scope == "import" ? "hanlin-skill-import-preview-list" : "hanlin-skill-detail-list"
        revealInSkillList(status, identifier: listID, file: file, line: line)
        XCTAssertTrue(status.waitForExistence(timeout: 5), file: file, line: line)
        let unknown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expectedStatus), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [unknown], timeout: 5), .completed, file: file, line: line)
        let lastTested = app.descendants(matching: .any)["hanlin-skill-\(scope)-compatibility-last-tested"].firstMatch
        revealInSkillList(lastTested, identifier: listID, file: file, line: line)
        XCTAssertTrue(lastTested.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(lastTested.value as? String, "Not recorded", file: file, line: line)
    }

    func testCreateEditDisableDeleteCustomSkill() throws {
        openSkillCenter()

        let createButton = app.buttons["hanlin-skill-center-create-button"].firstMatch
        XCTAssertTrue(createButton.waitForExistence(timeout: 10), "Create button not found")
        tapElement(createButton)

        let menuNew = app.buttons["hanlin-skill-center-menu-new-skill"].firstMatch
        XCTAssertTrue(menuNew.waitForExistence(timeout: 5), "New skill menu option not found")
        tapElement(menuNew)

        let idInput = app.textFields["hanlin-skill-editor-id-input"].firstMatch
        XCTAssertTrue(idInput.waitForExistence(timeout: 10), "Skill ID input field not found")
        tapElement(idInput)
        idInput.typeText("test-ui-skill")

        let nameInput = app.textFields["hanlin-skill-editor-name-input"].firstMatch
        XCTAssertTrue(nameInput.waitForExistence(timeout: 5), "Skill Name input field not found")
        tapElement(nameInput)
        nameInput.typeText("Test UI Skill")

        let descInput = app.textFields["hanlin-skill-editor-desc-input"].firstMatch
        XCTAssertTrue(descInput.waitForExistence(timeout: 5), "Skill description input field not found")
        tapElement(descInput)
        descInput.typeText("UI created test skill")

        let bodyInput = app.textViews["hanlin-skill-editor-instructions-input"].firstMatch
        XCTAssertTrue(bodyInput.waitForExistence(timeout: 5), "Instructions input not found")
        tapElement(bodyInput)
        bodyInput.typeText("Instructions for test-ui-skill")

        let saveButton = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Save button not found in editor")
        tapElement(saveButton)

        // 1. Verify row exists in list
        let createdRow = app.descendants(matching: .any)["hanlin-skill-center-skill-row-test-ui-skill"].firstMatch
        revealInSkillList(createdRow, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10), "Created skill row not found in list")

        // 2. Open detail
        tapElement(createdRow)

        // 3. Disable
        assertUnknownCompatibility(scope: "detail", expectedStatus: "PARSE_ONLY")
        let enableToggle = skillDetailToggle()
        XCTAssertTrue(enableToggle.waitForExistence(timeout: 10), "Enable toggle not found in detail view")
        XCTAssertTrue(isToggleOn(enableToggle), "Skill should initially be enabled")
        tapToggle(enableToggle)
        XCTAssertTrue(waitForToggle(enableToggle, toBe: false, timeout: 10), "Skill should be toggled off")
        assertUnknownCompatibility(scope: "detail", expectedStatus: "DISABLED")

        // 4. Leave and reopen to assert disabled persisted
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Back button not found")
        tapElement(backButton)

        revealInSkillList(createdRow, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10), "Created skill row not found after navigating back")
        tapElement(createdRow)

        let reopenedToggle = skillDetailToggle()
        XCTAssertTrue(reopenedToggle.waitForExistence(timeout: 10), "Enable toggle not found on reopen")
        XCTAssertTrue(waitForToggle(reopenedToggle, toBe: false, timeout: 10), "Disabled state should persist across navigation")
        assertUnknownCompatibility(scope: "detail", expectedStatus: "DISABLED")

        // 5. Re-enable
        tapToggle(reopenedToggle)
        XCTAssertTrue(waitForToggle(reopenedToggle, toBe: true, timeout: 10), "Skill should be re-enabled")
        assertUnknownCompatibility(scope: "detail", expectedStatus: "PARSE_ONLY")

        // 6. Edit
        let editButton = app.buttons["hanlin-skill-detail-edit-button"].firstMatch
        revealInSkillList(editButton, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(editButton.waitForExistence(timeout: 5), "Edit button not found in detail view")
        tapElement(editButton)

        let editNameInput = app.textFields["hanlin-skill-editor-name-input"].firstMatch
        XCTAssertTrue(editNameInput.waitForExistence(timeout: 5), "Name input not found in edit mode")
        replaceText(in: editNameInput, with: "Test UI Skill Edited")

        let editInstructionsInput = app.textViews["hanlin-skill-editor-instructions-input"].firstMatch
        XCTAssertTrue(editInstructionsInput.waitForExistence(timeout: 5), "Instructions input not found in edit mode")
        replaceText(in: editInstructionsInput, with: "EDITED_UI_SKILL_INSTRUCTIONS")

        let editSaveButton = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        XCTAssertTrue(editSaveButton.waitForExistence(timeout: 5), "Save button not found in edit mode")
        tapElement(editSaveButton)

        // 7. Leave and reopen, assert edited title and instructions visible/persisted
        let backAfterEdit = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backAfterEdit.waitForExistence(timeout: 5), "Back button not found after edit")
        tapElement(backAfterEdit)

        revealInSkillList(createdRow, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10), "Skill row not found after editing")
        tapElement(createdRow)

        let editedTitle = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Test UI Skill Edited'")).firstMatch
        XCTAssertTrue(editedTitle.waitForExistence(timeout: 10), "Edited title was not visible in detail view")

        let editedInstructions = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'EDITED_UI_SKILL_INSTRUCTIONS'")).firstMatch
        revealInSkillList(editedInstructions, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(editedInstructions.waitForExistence(timeout: 10), "Edited instructions were not visible in detail view")

        // 8. Delete
        let deleteButton = app.buttons["hanlin-skill-detail-delete-button"].firstMatch
        revealInSkillList(deleteButton, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5), "Delete button not found in detail view")
        tapElement(deleteButton)

        let confirmDelete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5), "Delete confirmation button not found")
        tapElement(confirmDelete)

        // 9. Assert row absent
        XCTAssertFalse(createdRow.waitForExistence(timeout: 5), "Skill row should no longer exist after deletion")
    }

    func testOverrideAndResetBuiltInSkill() throws {
        openSkillCenter()

        let codeRow = app.descendants(matching: .any)["hanlin-skill-center-skill-row-code"].firstMatch
        if !codeRow.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(codeRow.waitForExistence(timeout: 10), "Code skill row not found")
        tapElement(codeRow)

        // 1. Clear pre-existing override if fixture contamination exists
        let initialResetButton = app.buttons["hanlin-skill-detail-reset-button"].firstMatch
        if !initialResetButton.waitForExistence(timeout: 2) {
            app.swipeUp()
        }
        if initialResetButton.exists {
            tapElement(initialResetButton)
            let confirm = app.buttons["Reset"].firstMatch
            if confirm.waitForExistence(timeout: 2) { tapElement(confirm) }
            app.swipeDown()
        }

        // 2. Create override
        let overrideButton = app.buttons["hanlin-skill-detail-override-button"].firstMatch
        let editButton = app.buttons["hanlin-skill-detail-edit-button"].firstMatch
        if !overrideButton.waitForExistence(timeout: 2) && !editButton.waitForExistence(timeout: 2) {
            app.swipeUp()
        }
        XCTAssertTrue(overrideButton.waitForExistence(timeout: 5) || editButton.waitForExistence(timeout: 5), "Neither override nor edit button found")
        if overrideButton.exists {
            tapElement(overrideButton)
        } else {
            tapElement(editButton)
        }

        let instructionsField = app.textViews["hanlin-skill-editor-instructions-input"].firstMatch
        XCTAssertTrue(instructionsField.waitForExistence(timeout: 5), "Instructions input not found in editor")
        tapElement(instructionsField)
        instructionsField.typeText("\nUI_OVERRIDE_MARKER")

        let saveButton = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Save button not found in editor")
        tapElement(saveButton)

        // 3. Leave and reopen to assert UI_OVERRIDE_MARKER is actually persisted
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Back button not found")
        tapElement(backButton)

        XCTAssertTrue(codeRow.waitForExistence(timeout: 10), "Code skill row not found after override")
        tapElement(codeRow)

        let markerText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'UI_OVERRIDE_MARKER'")).firstMatch
        revealInSkillList(markerText, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(markerText.waitForExistence(timeout: 10), "UI_OVERRIDE_MARKER was not persisted in instructions")

        let activeResetButton = app.buttons["hanlin-skill-detail-reset-button"].firstMatch
        if !activeResetButton.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        if !activeResetButton.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(activeResetButton.waitForExistence(timeout: 10), "Reset button not found after customizing skill")

        // 4. Reset override
        tapElement(activeResetButton)
        let confirmReset = app.buttons["Reset"].firstMatch
        if confirmReset.waitForExistence(timeout: 2) {
            tapElement(confirmReset)
        }

        // 5. Leave and reopen to assert override is removed
        let backAfterReset = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backAfterReset.waitForExistence(timeout: 5), "Back button not found after reset")
        tapElement(backAfterReset)

        XCTAssertTrue(codeRow.waitForExistence(timeout: 10), "Code skill row not found after reset")
        tapElement(codeRow)

        XCTAssertFalse(markerText.waitForExistence(timeout: 3), "UI_OVERRIDE_MARKER should be gone after reset")

        let baseInstructions = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'execute_local_python_code'")).firstMatch
        revealInSkillList(baseInstructions, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(baseInstructions.waitForExistence(timeout: 10), "Base instructions should be restored after reset")
        XCTAssertFalse(baseInstructions.label.contains("UI_OVERRIDE_MARKER"),
                       "The visible restored instructions must no longer contain the override")

        let restoredOverrideButton = app.buttons["hanlin-skill-detail-override-button"].firstMatch
        if !restoredOverrideButton.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        if !restoredOverrideButton.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(restoredOverrideButton.waitForExistence(timeout: 10), "Override button should be visible again after reset to default")

        let finalBack = app.navigationBars.buttons.firstMatch
        if finalBack.exists && finalBack.isHittable {
            finalBack.tap()
        }
    }

    func testImportSkillZipPreviewInstall() throws {
        openSkillCenter()

        let importButton = app.buttons["hanlin-skill-center-import-button"].firstMatch
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "Import button not found")
        tapElement(importButton)

        let zipTab = app.buttons["hanlin-skill-import-tab-zip"].firstMatch
        XCTAssertTrue(zipTab.waitForExistence(timeout: 5), "ZIP tab not found in import view")
        tapElement(zipTab)

        // Tap deterministic fixture ZIP import button
        let fixtureButton = app.buttons["hanlin-skill-import-fixture-button"].firstMatch
        XCTAssertTrue(fixtureButton.waitForExistence(timeout: 5), "Fixture button not found in import view")
        tapElement(fixtureButton)

        // Verify preview shows title, ID, SHA-256
        let previewTitle = app.descendants(matching: .any)["hanlin-skill-import-preview-title"].firstMatch
        XCTAssertTrue(previewTitle.waitForExistence(timeout: 10), "Preview title not found")
        assertUnknownCompatibility(scope: "import")

        let originSHA = app.descendants(matching: .any)["hanlin-skill-import-sha256"].firstMatch
        revealInSkillList(originSHA, identifier: "hanlin-skill-import-preview-list")
        XCTAssertTrue(originSHA.waitForExistence(timeout: 5), "SHA-256 not found in preview")

        let installButton = app.buttons["hanlin-skill-import-install-button"].firstMatch
        revealInSkillList(installButton, identifier: "hanlin-skill-import-preview-list")
        XCTAssertTrue(installButton.waitForExistence(timeout: 5), "Install button not found in preview")
        XCTAssertTrue(installButton.isEnabled, "Unknown compatibility must not block installing instructions/resources")
        tapElement(installButton)

        // Verify imported skill appears in skill center list
        let importedRow = app.descendants(matching: .any)["hanlin-skill-center-skill-row-ui-import-skill"].firstMatch
        revealInSkillList(importedRow, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(importedRow.waitForExistence(timeout: 10), "Imported skill row not found in catalog")
        tapElement(importedRow)
        assertUnknownCompatibility(scope: "detail", expectedStatus: "PARSE_ONLY")
    }

    func testOriginalOpenClawPolicyAndInstallHintsUseTheRealImportedSource() throws {
        let fixtureID = "ui-exec-" + UUID().uuidString.lowercased()
        app.terminate()
        app.launchEnvironment["HANLIN_SKILL_ZIP_FIXTURE_ID"] = fixtureID
        app.launchEnvironment["HANLIN_SKILL_OPENCLAW_FIXTURE"] = "1"
        app.launch()
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-tab-zip"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-fixture-button"].firstMatch)
        let install = app.buttons["hanlin-skill-import-install-button"].firstMatch
        revealInSkillList(install, identifier: "hanlin-skill-import-preview-list")
        tapElement(install)
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(fixtureID)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); tapElement(row)
        let recheck = app.buttons["hanlin-skill-recheck"].firstMatch
        revealInSkillList(recheck, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(recheck.waitForExistence(timeout: 5)); tapElement(recheck)
        let policy = app.descendants(matching: .any)["hanlin-skill-openclaw-policy"].firstMatch
        let available = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Available'"), object: policy)
        XCTAssertEqual(XCTWaiter.wait(for: [available], timeout: 90), .completed)
        let hint = app.descendants(matching: .any)["hanlin-skill-openclaw-install-hint"].firstMatch
        revealInSkillList(hint, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertTrue((hint.value as? String ?? hint.label).contains("@hanlin-fixture/policy@1.0.0"))
        XCTAssertFalse(app.staticTexts["file:../unsupported"].exists)
        XCTAssertFalse(app.staticTexts["hanlin-skill-execution-receipt"].exists,
                       "Original policy inspection must not execute the imported resource")
        let action = app.buttons["hanlin-skill-action-picker"].firstMatch
        revealInSkillList(action, identifier: "hanlin-skill-detail-list")
        tapElement(action); tapElement(app.buttons["scripts/run.py"].firstMatch)
        // Explicit recheck binds the policy to the selected current engine as well.
        revealInSkillList(recheck, identifier: "hanlin-skill-detail-list"); tapElement(recheck)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == 'Available'"), object: policy)], timeout: 90), .completed)
        let run = app.buttons["hanlin-skill-run"].firstMatch
        revealInSkillList(run, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: recheck)], timeout: 90), .completed)
        XCTAssertFalse(run.isEnabled, "Original user-invocable:false must disable the manual action after inspection ends")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "original-openclaw-policy-and-manual-invocation"; attachment.lifetime = .keepAlways; add(attachment)
    }

    func testImportedSkillExecutionRequiresApprovalAndPersistsAfterColdLaunch() throws {
        let fixtureID = "ui-exec-" + UUID().uuidString.lowercased()
        app.terminate()
        app.launchEnvironment["HANLIN_SKILL_ZIP_FIXTURE_ID"] = fixtureID
        app.launch()
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-tab-zip"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-fixture-button"].firstMatch)
        let install = app.buttons["hanlin-skill-import-install-button"].firstMatch
        revealInSkillList(install, identifier: "hanlin-skill-import-preview-list")
        tapElement(install)
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(fixtureID)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); tapElement(row)
        let action = app.buttons["hanlin-skill-action-picker"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10)); tapElement(action)
        tapElement(app.buttons["scripts/run.py"].firstMatch)
        let run = app.buttons["hanlin-skill-run"].firstMatch
        revealInSkillList(run, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(run.waitForExistence(timeout: 5)); tapElement(run)
        try dismissUnapprovedSkillConfirmation()
        XCTAssertFalse(app.staticTexts["hanlin-skill-execution-output"].exists)
        XCTAssertFalse(app.staticTexts["hanlin-skill-execution-receipt"].exists,
                       "Dismissing approval must not create an execution receipt")
        tapElement(run)
        let allow = app.buttons["Allow once"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 5)); tapElement(allow)
        let status = app.descendants(matching: .any)["hanlin-skill-detail-compatibility-status"].firstMatch
        let passed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'EXECUTION_PASS'"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [passed], timeout: 90), .completed)
        let output = app.staticTexts["hanlin-skill-execution-output"].firstMatch
        XCTAssertTrue(output.label.contains("test script"))
        let receipt = app.staticTexts["hanlin-skill-execution-receipt"].firstMatch
        XCTAssertTrue(receipt.exists)
        let receiptID = String(receipt.label.suffix(8))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "skill-real-python-execution"; attachment.lifetime = .keepAlways; add(attachment)
        app.terminate(); app.launch()
        openSkillCenter()
        XCTAssertTrue(row.waitForExistence(timeout: 10)); tapElement(row)
        tapElement(action); tapElement(app.buttons["scripts/run.py"].firstMatch)
        XCTAssertTrue(receipt.waitForExistence(timeout: 10))
        XCTAssertTrue(receipt.label.hasSuffix(receiptID), "Cold launch must load the original execution receipt")
        XCTAssertTrue(output.waitForExistence(timeout: 5)); XCTAssertTrue(output.label.contains("test script"))
    }

    func testCancelActuallyRunningImportedNodeSkillRetainsPartialOutput() throws {
        let fixtureID = "ui-exec-" + UUID().uuidString.lowercased()
        app.terminate(); app.launchEnvironment["HANLIN_SKILL_ZIP_FIXTURE_ID"] = fixtureID; app.launch()
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-tab-zip"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-fixture-button"].firstMatch)
        let install = app.buttons["hanlin-skill-import-install-button"].firstMatch
        revealInSkillList(install, identifier: "hanlin-skill-import-preview-list")
        tapElement(install)
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(fixtureID)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); tapElement(row)
        let action = app.buttons["hanlin-skill-action-picker"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10)); tapElement(action)
        tapElement(app.buttons["scripts/slow.mjs"].firstMatch)
        let run = app.buttons["hanlin-skill-run"].firstMatch
        revealInSkillList(run, identifier: "hanlin-skill-detail-list")
        tapElement(run)
        let allow = app.buttons["Allow once"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 5)); tapElement(allow)
        let output = app.staticTexts["hanlin-skill-execution-output"].firstMatch
        let started = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "STARTED_" + fixtureID), object: output)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 90), .completed)
        let cancel = app.buttons["hanlin-skill-cancel-execution"].firstMatch
        XCTAssertTrue(cancel.isEnabled); tapElement(cancel)
        let receipt = app.staticTexts["hanlin-skill-execution-receipt"].firstMatch
        let cancelled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'CANCELLED'"), object: receipt)
        XCTAssertEqual(XCTWaiter.wait(for: [cancelled], timeout: 15), .completed)
        let status = app.descendants(matching: .any)["hanlin-skill-detail-compatibility-status"].firstMatch
        let currentStatus = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'CANCELLED'"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [currentStatus], timeout: 10), .completed)
        XCTAssertFalse(receipt.label.contains("Historical"), "The just-cancelled original job must match current source and engine facts")
        XCTAssertTrue(output.label.contains("STARTED_" + fixtureID))
        XCTAssertFalse(output.label.contains("UNEXPECTED_LATE"))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "skill-cancel-real-node-job-partial-output"; attachment.lifetime = .keepAlways; add(attachment)
    }

    func testImportInstructionOnlyMarkdownShowsParseOnlyWithoutExecution() throws {
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        let install = stageMarkdownFixture()
        tapElement(install)
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(markdownFixtureID)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        tapElement(row)
        assertUnknownCompatibility(scope: "detail", expectedStatus: "PARSE_ONLY")
        let toggle = skillDetailToggle()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(isToggleOn(toggle))
        tapElement(app.buttons["hanlin-skill-detail-delete-button"].firstMatch)
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        tapElement(confirm)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "Delete only this test's unique imported skill")
    }

    func testCancelPreviewThenRetryDoesNotInstallOrLoseUnknownState() throws {
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        _ = stageMarkdownFixture()
        let cancel = app.buttons["hanlin-skill-import-cancel-button"].firstMatch
        tapElement(cancel)
        _ = stageMarkdownFixture()
        tapElement(cancel)
        tapElement(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        let search = skillSearchField
        if !search.isHittable { app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch.swipeDown() }
        tapElement(search)
        search.typeText(markdownFixtureID)
        XCTAssertTrue(app.staticTexts["No skills found"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(markdownFixtureID)"].exists,
                       "Preview/cancel/retry must not install the unique fixture")
    }

    // The mounted chat sidebar also exposes a search field behind Settings.
    private var skillSearchField: XCUIElement {
        app.searchFields.matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR placeholderValue CONTAINS[c] %@ OR label CONTAINS %@ OR placeholderValue CONTAINS %@",
            "Search skills", "Search skills", "חיפוש מיומנויות", "חיפוש מיומנויות"
        )).firstMatch
    }

    private func stageMarkdownFixture() -> XCUIElement {
        let fixture = app.buttons["hanlin-skill-import-markdown-fixture-button"].firstMatch
        XCTAssertTrue(fixture.waitForExistence(timeout: 5))
        tapElement(fixture)
        let title = app.descendants(matching: .any)["hanlin-skill-import-preview-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, markdownFixtureID)
        assertUnknownCompatibility(scope: "import")
        XCTAssertTrue(app.staticTexts["hanlin-skill-import-preview-resources-empty"].waitForExistence(timeout: 5))
        let install = app.buttons["hanlin-skill-import-install-button"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        XCTAssertTrue(install.isEnabled, "Instruction-only skills must remain installable without runtime proof")
        return install
    }

    func testInstallSkillFromURL() throws {
        openSkillCenter()

        let importButton = app.buttons["hanlin-skill-center-import-button"].firstMatch
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "Import button not found")
        tapElement(importButton)

        let urlTab = app.buttons["hanlin-skill-import-tab-url"].firstMatch
        XCTAssertTrue(urlTab.waitForExistence(timeout: 5), "URL tab not found in import view")
        tapElement(urlTab)

        let urlInput = app.textFields["hanlin-skill-import-url-input"].firstMatch
        XCTAssertTrue(urlInput.waitForExistence(timeout: 5), "URL text field not found")
        tapElement(urlInput)
        urlInput.typeText("https://skills.acceptance/ui-url-skill.zip")

        let downloadButton = app.buttons["hanlin-skill-import-url-button"].firstMatch
        XCTAssertTrue(downloadButton.waitForExistence(timeout: 5), "Download & Inspect button not found")
        tapElement(downloadButton)

        // Verify preview
        let previewTitle = app.descendants(matching: .any)["hanlin-skill-import-preview-title"].firstMatch
        XCTAssertTrue(previewTitle.waitForExistence(timeout: 15), "Preview title not found after URL download")

        let originURL = app.descendants(matching: .any)["hanlin-skill-import-origin-url"].firstMatch
        XCTAssertTrue(originURL.waitForExistence(timeout: 5), "Origin URL not found in preview")

        let installButton = app.buttons["hanlin-skill-import-install-button"].firstMatch
        XCTAssertTrue(installButton.waitForExistence(timeout: 5), "Install button not found")
        tapElement(installButton)

        // Verify imported skill appears in list
        let urlSkillRow = app.descendants(matching: .any)["hanlin-skill-center-skill-row-ui-url-skill"].firstMatch
        if !urlSkillRow.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(urlSkillRow.waitForExistence(timeout: 10), "URL-installed skill row not found in catalog")
    }

    func testInstalledSkillAppearsInNextChatRun() throws {
        openSkillCenter()

        let createButton = app.buttons["hanlin-skill-center-create-button"].firstMatch
        XCTAssertTrue(createButton.waitForExistence(timeout: 5), "Create button not found")
        tapElement(createButton)

        let menuNew = app.buttons["hanlin-skill-center-menu-new-skill"].firstMatch
        if menuNew.waitForExistence(timeout: 3) { tapElement(menuNew) }

        let idInput = app.textFields["hanlin-skill-editor-id-input"].firstMatch
        XCTAssertTrue(idInput.waitForExistence(timeout: 5), "ID input not found")
        tapElement(idInput)
        idInput.typeText("ui-next-turn-skill")

        let nameInput = app.textFields["hanlin-skill-editor-name-input"].firstMatch
        XCTAssertTrue(nameInput.waitForExistence(timeout: 5), "Name input not found")
        tapElement(nameInput)
        nameInput.typeText("UI Next Turn Skill")

        let instructionsField = app.textViews["hanlin-skill-editor-instructions-input"].firstMatch
        XCTAssertTrue(instructionsField.waitForExistence(timeout: 5), "Instructions input not found")
        tapElement(instructionsField)
        instructionsField.typeText("NEXT_TURN_SKILL_MARKER")

        let saveButton = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Save button not found")
        tapElement(saveButton)

        // Leave the real Settings sheet and return to the seeded conversation.
        let input = openChat()
        XCTAssertTrue(input.waitForExistence(timeout: 20), "Chat input did not appear")
        tapElement(input)
        input.typeText("Execute ui-next-turn-skill and show its marker.")

        let send = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5), "Chat send button not found")
        tapElement(send)

        // Verify final answer contains NEXT_TURN_SKILL_MARKER and does NOT contain failure marker
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'NEXT_TURN_SKILL_MARKER'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 45), "Final answer did not contain NEXT_TURN_SKILL_MARKER")

        let failureAnswer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'NEXT_TURN_SKILL_LOAD_FAILED'")).firstMatch
        XCTAssertFalse(failureAnswer.exists, "NEXT_TURN_SKILL_LOAD_FAILED should not appear")
    }

    func testSkillResourceAddImportEditDelete() throws {
        openSkillCenter()

        // Create a custom skill to manage resources
        let createButton = app.buttons["hanlin-skill-center-create-button"].firstMatch
        XCTAssertTrue(createButton.waitForExistence(timeout: 5), "Create button not found")
        tapElement(createButton)

        let menuNew = app.buttons["hanlin-skill-center-menu-new-skill"].firstMatch
        if menuNew.waitForExistence(timeout: 3) { tapElement(menuNew) }

        let idInput = app.textFields["hanlin-skill-editor-id-input"].firstMatch
        XCTAssertTrue(idInput.waitForExistence(timeout: 5), "ID input not found")
        tapElement(idInput)
        idInput.typeText("res-crud-skill")

        let nameInput = app.textFields["hanlin-skill-editor-name-input"].firstMatch
        XCTAssertTrue(nameInput.waitForExistence(timeout: 5), "Name input not found")
        tapElement(nameInput)
        nameInput.typeText("Resource CRUD Skill")

        let descInput = app.textFields["hanlin-skill-editor-desc-input"].firstMatch
        if descInput.waitForExistence(timeout: 3) {
            tapElement(descInput)
            descInput.typeText("Resource CRUD Skill Description")
        }

        let saveButton = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Save button not found")
        tapElement(saveButton)

        // Open detail
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-res-crud-skill"].firstMatch
        if !row.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Skill row not found")
        tapElement(row)

        // 1. Add text resource
        let addResButton = app.buttons["hanlin-skill-detail-add-resource-button"].firstMatch
        revealInSkillList(addResButton, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(addResButton.waitForExistence(timeout: 10), "Add Resource button not found")
        tapElement(addResButton)

        let resPathInput = app.textFields["hanlin-skill-resource-path-input"].firstMatch
        XCTAssertTrue(resPathInput.waitForExistence(timeout: 5), "Resource path input not found")
        tapElement(resPathInput)
        resPathInput.typeText("references/doc.md")

        let resContentInput = app.textViews["hanlin-skill-resource-content-input"].firstMatch
        XCTAssertTrue(resContentInput.waitForExistence(timeout: 5), "Resource content input not found")
        tapElement(resContentInput)
        resContentInput.typeText("Initial Document Content")

        let saveResButton = app.buttons["hanlin-skill-resource-save-button"].firstMatch
        XCTAssertTrue(saveResButton.waitForExistence(timeout: 5), "Save resource button not found")
        tapElement(saveResButton)

        // 2. Import fixture resource
        let importFixtureBtn = app.buttons["hanlin-skill-detail-import-fixture-resource-button"].firstMatch
        revealInSkillList(importFixtureBtn, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(importFixtureBtn.waitForExistence(timeout: 5), "Import fixture resource button not found")
        tapElement(importFixtureBtn)

        // 3. Edit text resource
        let editResBtn = app.buttons["hanlin-skill-detail-edit-resource-references/doc.md"].firstMatch
        revealInSkillList(editResBtn, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(editResBtn.waitForExistence(timeout: 5), "Edit resource button not found")
        tapElement(editResBtn)
        let editContent = app.textViews["hanlin-skill-resource-edit-content-input"].firstMatch
        XCTAssertTrue(editContent.waitForExistence(timeout: 5), "Edit resource content input not found")
        tapElement(editContent)
        editContent.typeText("\nUpdated Extra Line")
        let saveEditBtn = app.buttons["hanlin-skill-detail-save-edit-resource-button"].firstMatch
        XCTAssertTrue(saveEditBtn.waitForExistence(timeout: 5), "Save edit resource button not found")
        tapElement(saveEditBtn)

        // 4. Delete resource
        let deleteResBtn = app.buttons["hanlin-skill-detail-delete-resource-references/doc.md"].firstMatch
        revealInSkillList(deleteResBtn, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(deleteResBtn.waitForExistence(timeout: 5), "Delete resource button not found")
        tapElement(deleteResBtn)
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Delete resource confirm button not found")
        tapElement(confirm)
        XCTAssertFalse(deleteResBtn.waitForExistence(timeout: 5), "Resource should be deleted")

        // Clean up skill
        let deleteSkill = app.buttons["hanlin-skill-detail-delete-button"].firstMatch
        revealInSkillList(deleteSkill, identifier: "hanlin-skill-detail-list")
        XCTAssertTrue(deleteSkill.waitForExistence(timeout: 5), "Delete skill button not found")
        tapElement(deleteSkill)
        let confirmDelete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5), "Delete skill confirm button not found")
        tapElement(confirmDelete)
    }

    func testDisabledBuiltInSkillRemainsVisibleAfterColdRelaunch() throws {
        openSkillCenter()
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-code"].firstMatch
        revealInSkillList(row, identifier: "hanlin-skill-center-list")
        let toggle = app.switches["hanlin-skill-center-toggle-code"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let initialState = try XCTUnwrap(toggleState(toggle), "The original built-in switch must expose its state.")
        defer {
            if app.descendants(matching: .any)["hanlin-skill-detail-list"].firstMatch.exists {
                let back = app.navigationBars.buttons.firstMatch
                if back.exists && back.isHittable { back.tap() }
            }
            if toggle.exists, let current = toggleState(toggle), current != initialState {
                tapToggle(toggle)
                XCTAssertTrue(waitForToggle(toggle, toBe: initialState), "Restore the original Skill setting.")
            }
        }

        if initialState {
            tapToggle(toggle)
            XCTAssertTrue(waitForToggle(toggle, toBe: false))
        }
        XCTAssertTrue(row.exists, "Disabling a Skill must not remove its installed metadata row.")
        let actions = app.buttons["hanlin-skill-center-compatibility-actions-code"].firstMatch
        XCTAssertTrue(actions.exists)
        XCTAssertFalse(actions.isEnabled, "Discovery must not grant readiness or execution.")

        app.terminate()
        app.launch()
        openSkillCenter()
        revealInSkillList(row, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(row.exists, "A disabled built-in Skill must remain discoverable after cold launch.")
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForToggle(toggle, toBe: false), "Discovery must not enable the Skill.")
        XCTAssertFalse(actions.isEnabled)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "disabled-built-in-skill-after-cold-launch"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        tapElement(row)
        let detailTitle = app.staticTexts["hanlin-skill-detail-title"].firstMatch
        XCTAssertTrue(detailTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(detailTitle.label, "Code and runtime tools",
                       "Disabled built-ins must retain their localized display title.")
        let detailToggle = skillDetailToggle()
        XCTAssertTrue(waitForToggle(detailToggle, toBe: false),
                      "Opening details must not enable the Skill.")
        let status = app.descendants(matching: .any)["hanlin-skill-detail-compatibility-status"].firstMatch
        revealInSkillList(status, identifier: "hanlin-skill-detail-list")
        XCTAssertEqual(status.value as? String, "DISABLED",
                       "Inspection must not confer readiness or start an engine.")

        let disclosure = app.buttons["Model instructions"].firstMatch
        revealInSkillList(disclosure, identifier: "hanlin-skill-detail-list", fullyVisible: true)
        XCTAssertFalse(app.staticTexts["hanlin-skill-detail-instructions"].firstMatch.exists)
        tapElement(disclosure)
        let description = app.staticTexts["hanlin-skill-detail-description"].firstMatch
        revealInSkillList(description, identifier: "hanlin-skill-detail-list")
        XCTAssertEqual(description.label,
                       "Execute Python scripts, calculations, JavaScript/TypeScript, terminal shell commands, inspect runtime capabilities, manage Python/Node packages, and render interactive web views.")
        let instructions = app.staticTexts["hanlin-skill-detail-instructions"].firstMatch
        revealInSkillList(instructions, identifier: "hanlin-skill-detail-list")
        XCTAssertEqual(instructions.label, """
            Code, scripting, and runtime workflow:
            - Call `get_runtime_capabilities` to inspect Python, Node, TypeScript, JSC, Shell, and MCP runtime states.
            - Call `execute_local_python_code` for data analysis, math, file processing, and computations. Local Python starts automatically when needed.
            - Call `quick_calculate` for simple single-expression math.
            - Call `execute_javascript_code` or `execute_typescript_code` for JS/TS scripts.
            - Call `execute_shell_command` for terminal commands when permitted.
            - Call `manage_runtime_packages` to list, preview, install, probe, or uninstall Python and Node packages. Python supports standard requirements with extras/markers, compatible source backends and local sources.
            - Third-party Python packages, including `requests`, are not preinstalled. Check installed packages before importing; use Python's standard-library `urllib.request` for HTTP when sufficient. On ModuleNotFoundError, verify the distribution name and use the package manager's preview/install/probe workflow. Do not repeat the same failing import or rerun earlier side effects blindly.
            - Long Node/Python/TypeScript executions have durable job IDs and full output files. Call `get_runtime_job` to read status/output or explicitly cancel; never replay side effects merely because a client disconnected.
            - Call `execute_skill_resource` to run bundled skill scripts.
            - Call `create_web_view` to render HTML/JavaScript previews.
            """, "The disclosure must preserve the complete built-in instructions.")
        XCTAssertTrue(instructions.label.hasPrefix("Code, scripting, and runtime workflow:"),
                      "Disabled built-ins must retain the original inline instruction body.")
        XCTAssertTrue(instructions.label.contains("Call `execute_skill_resource` to run bundled skill scripts."),
                      "The displayed content must include the actual instruction text, not a title/summary fallback.")
        XCTAssertFalse(app.buttons["hanlin-skill-cancel-execution"].firstMatch.exists,
                       "Inspecting metadata must not start an execution.")
        let detailScreenshot = XCTAttachment(screenshot: app.screenshot())
        detailScreenshot.name = "disabled-built-in-skill-details-instructions"
        detailScreenshot.lifetime = .keepAlways
        add(detailScreenshot)

        tapElement(app.navigationBars.buttons.firstMatch)
        revealInSkillList(row, identifier: "hanlin-skill-center-list")
        XCTAssertTrue(waitForToggle(toggle, toBe: false),
                      "Returning from inspection must preserve the disabled setting.")
        XCTAssertFalse(actions.isEnabled)

        tapToggle(toggle)
        XCTAssertTrue(waitForToggle(toggle, toBe: true), "The discovered original row must support explicit re-enable.")
        XCTAssertTrue(row.exists)
    }

    func testSkillCenterRowShowsParseOnlyAndTracksDisabledState() throws {
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        tapElement(stageMarkdownFixture())
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(markdownFixtureID)"].firstMatch
        revealInSkillList(row, identifier: "hanlin-skill-center-list")
        let parsed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'PARSE_ONLY'"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [parsed], timeout: 15), .completed,
                       "Installing instructions must show parsing, not a verified execution")
        let toggle = app.switches["hanlin-skill-center-toggle-\(markdownFixtureID)"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(isToggleOn(toggle))
        tapToggle(toggle)
        XCTAssertTrue(waitForToggle(toggle, toBe: false))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == 'UNKNOWN'"), object: row)], timeout: 10), .completed)
        let actions = app.buttons["hanlin-skill-center-compatibility-actions-\(markdownFixtureID)"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        XCTAssertFalse(actions.isEnabled, "Disabled skills must not start a compatibility recheck")
        tapToggle(toggle)
        XCTAssertTrue(waitForToggle(toggle, toBe: true))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == 'PARSE_ONLY'"), object: row)], timeout: 15), .completed)
        XCTAssertFalse((row.value as? String ?? "").contains("VERIFIED"))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "skill-center-row-parse-only-enabled-state"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        tapElement(row)
        assertUnknownCompatibility(scope: "detail", expectedStatus: "PARSE_ONLY")
        XCTAssertFalse(app.staticTexts["hanlin-skill-execution-receipt"].exists,
                       "Passive catalog inspection must not create an execution receipt")
        let delete = app.buttons["hanlin-skill-detail-delete-button"].firstMatch
        revealInSkillList(delete, identifier: "hanlin-skill-detail-list")
        tapElement(delete)
        tapElement(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testSkillCenterRecheckShowsReadinessAndOpensOriginalPackageManager() throws {
        let fixtureID = "ui-exec-" + UUID().uuidString.lowercased()
        app.terminate()
        app.launchEnvironment["HANLIN_SKILL_ZIP_FIXTURE_ID"] = fixtureID
        app.launchEnvironment["HANLIN_SKILL_OPENCLAW_FIXTURE"] = "1"
        app.launch()
        openSkillCenter()
        tapElement(app.buttons["hanlin-skill-center-import-button"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-tab-zip"].firstMatch)
        tapElement(app.buttons["hanlin-skill-import-fixture-button"].firstMatch)
        let install = app.buttons["hanlin-skill-import-install-button"].firstMatch
        revealInSkillList(install, identifier: "hanlin-skill-import-preview-list")
        tapElement(install)

        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-\(fixtureID)"].firstMatch
        revealInSkillList(row, identifier: "hanlin-skill-center-list")
        let actions = app.buttons["hanlin-skill-center-compatibility-actions-\(fixtureID)"].firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: actions)], timeout: 15), .completed)
        tapElement(actions)
        tapElement(app.buttons["scripts/run.py"].firstMatch)
        let recheck = app.buttons["hanlin-skill-center-recheck-\(fixtureID)-scripts/run.py"].firstMatch
        XCTAssertTrue(recheck.waitForExistence(timeout: 5))
        tapElement(recheck)

        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS 'LIKELY'"), object: row)], timeout: 90), .completed,
            "Explicit recheck must display the original Python action plan")
        XCTAssertTrue((row.value as? String ?? "").contains("UNKNOWN"),
                      "The unexamined Node action must retain its independent unknown status")
        XCTAssertFalse((row.value as? String ?? "").contains("VERIFIED"),
                       "Recheck and package suggestions are not an imported script execution test")
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        tapElement(actions)
        let suggestion = app.buttons["hanlin-skill-center-install-suggestion-\(fixtureID)-node-0"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 10))
        tapElement(suggestion)

        let target = app.descendants(matching: .any)["hanlin-skill-remediation-target"].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        XCTAssertEqual(target.value as? String, "@hanlin-fixture/policy@1.0.0")
        XCTAssertTrue(app.textFields["hanlin-npm-package-name-field"].waitForExistence(timeout: 10),
                      "Remediation must open the original Node package manager")
        XCTAssertFalse(app.buttons["hanlin-npm-install-button"].isEnabled,
                       "Opening a suggestion must not start or authorize package installation")
        let managerScreenshot = XCTAttachment(screenshot: app.screenshot())
        managerScreenshot.name = "skill-center-original-package-manager-suggestion"
        managerScreenshot.lifetime = .keepAlways
        add(managerScreenshot)
        tapElement(app.navigationBars.buttons["Close"].firstMatch)

        XCTAssertTrue(row.waitForExistence(timeout: 10))
        tapElement(row)
        XCTAssertFalse(app.staticTexts["hanlin-skill-execution-receipt"].exists,
                       "Compatibility inspection and manager navigation must not execute imported code")
    }

    /// The native List materializes rows only when visible. Scroll the front
    /// list explicitly: an import sheet also exposes the catalog behind it.
    private func revealInSkillList(_ target: XCUIElement, identifier: String, fullyVisible: Bool = false,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let list = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10), "Missing original Skill list: \(identifier)", file: file, line: line)
        guard list.exists else { return }
        for attempt in 0..<14 {
            if target.exists && target.isHittable {
                // A disclosure with only its bottom-screen sliver visible was
                // reported hittable at y=871 on an 874-point screen. Scroll
                // compact rows fully into the list before tapping or capturing.
                if !fullyVisible || visibleBounds(of: list).contains(target.frame) { return }
            }
            guard scrollToward(target, in: list, searchUp: attempt >= 7) else { break }
        }
        let capture = XCTAttachment(string: app.debugDescription)
        let name = target.exists ? target.identifier : "missing element in " + identifier
        capture.name = "skill-control-unreachable-" + name
        capture.lifetime = .keepAlways
        add(capture)
        XCTFail("Original Skill control is not reachable: \(name)", file: file, line: line)
    }

    private func dismissUnapprovedSkillConfirmation() throws {
        let allow = app.buttons["Allow once"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "Run must present real approval before dismissal")
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists && cancel.isHittable {
            cancel.tap()
        } else {
            let popover = app.popovers.containing(.button, identifier: "Allow once").firstMatch
            XCTAssertTrue(popover.waitForExistence(timeout: 5), "Expected the native iPad approval popover")
            let bounds = app.frame
            let forbidden = popover.frame.insetBy(dx: -16, dy: -16)
            let offsets = [CGVector(dx: 0.05, dy: 0.95), CGVector(dx: 0.95, dy: 0.95),
                           CGVector(dx: 0.05, dy: 0.05), CGVector(dx: 0.95, dy: 0.05)]
            let offset = try XCTUnwrap(offsets.first {
                let point = CGPoint(x: bounds.minX + bounds.width * $0.dx,
                                    y: bounds.minY + bounds.height * $0.dy)
                return bounds.contains(point) && !forbidden.contains(point)
            }, "No safe dismissal point outside the actual approval popover")
            // The recorded navigation-bar center was inside Allow once.
            // Use measured popup geometry, never an underlying control's center.
            app.coordinate(withNormalizedOffset: offset).tap()
        }
        XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
    }

    // MARK: - Original localized validation recovery

    func testEnglishInvalidSkillFormRecoversAndPersists() throws {
        verifyInvalidSkillFormRecoversAndPersists(language: "en", locale: "en_US")
    }

    func testHebrewInvalidSkillFormRecoversAndPersists() throws {
        verifyInvalidSkillFormRecoversAndPersists(language: "he", locale: "he_IL")
    }

    private func verifyInvalidSkillFormRecoversAndPersists(language: String, locale: String) {
        let isHebrew = language == "he"
        let token = UUID().uuidString.lowercased()
        let skillID = "ui-validation-\(language)-\(token)"
        let title = isHebrew ? "Skill לבדיקת טופס \(token)" : "Validation Skill \(token)"
        let summary = isHebrew ? "תיאור שנשמר בטופס המקורי" : "Description saved in the original form"
        let instructions = isHebrew
            ? "הוראות שנשמרו בטופס המקורי\nשורה שנייה \(token)"
            : "Instructions saved in the original form\nSecond line \(token)"
        let createTitle = isHebrew ? "יצירת Skill" : "Create Skill"
        let editTitle = isHebrew ? "עריכת Skill" : "Edit Skill"
        let saveLabel = isHebrew ? "שמירה" : "Save"
        let cancelLabel = isHebrew ? "ביטול" : "Cancel"

        let identity = XCTAttachment(string: "Task-owned Skill ID: \(skillID)\nLanguage: \(language)")
        identity.name = "skill-validation-owned-record"
        identity.lifetime = .keepAlways
        add(identity)

        // Use the real app language and original simulator acceptance route.
        // Release reseeds its ordinary fixture storage; PRO03 runs this on a fresh
        // disposable simulator. This case does not claim Phase2/cold-store isolation.
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let navigation = HanlinSidebarAcceptanceNavigation(app: app)
        _ = navigation.openSettings()
        let centerLink = app.descendants(matching: .any)["hanlin-skill-center-link"].firstMatch
        revealInSkillList(centerLink, identifier: "hanlin-settings-list")
        tapElement(centerLink)
        let center = app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch
        XCTAssertTrue(center.waitForExistence(timeout: 10))

        tapElement(app.buttons["hanlin-skill-center-create-button"].firstMatch)
        tapElement(app.buttons["hanlin-skill-center-menu-new-skill"].firstMatch)

        let formID = "hanlin-skill-editor-form"
        let form = app.descendants(matching: .any)[formID].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars[createTitle].waitForExistence(timeout: 5),
                      "The actual editor title must use the launched language.")
        let save = app.buttons["hanlin-skill-editor-save-button"].firstMatch
        let cancel = app.buttons["hanlin-skill-editor-cancel-button"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertEqual(save.label, saveLabel)
        XCTAssertEqual(cancel.label, cancelLabel)
        XCTAssertFalse(save.isEnabled, "The original empty form must reject Save.")

        assertSkillValidationMessage("hanlin-skill-editor-id-error",
                                     equals: isHebrew ? "נדרש מזהה." : "Identifier is required.")
        assertSkillValidationMessage("hanlin-skill-editor-name-error",
                                     equals: isHebrew ? "נדרשת כותרת." : "Title is required.")

        let idInput = app.textFields["hanlin-skill-editor-id-input"].firstMatch
        revealInSkillList(idInput, identifier: formID)
        tapElement(idInput)
        idInput.typeText(skillID + "!")
        XCTAssertEqual(idInput.value as? String, skillID + "!")
        assertSkillValidationMessage("hanlin-skill-editor-id-error", equals: isHebrew
            ? "מזהה ה־Skill אינו תקין: יש להשתמש באותיות לטיניות קטנות, בספרות, במקפים ובקווים תחתונים."
            : "Invalid Skill ID: use lowercase letters, numbers, hyphens, and underscores.")
        XCTAssertFalse(save.isEnabled, "An invalid ID must keep the original Save action disabled.")
        attachSkillValidationScreenshot("\(language)-invalid-original-skill-form")

        // Correct the actual final character without replacing the form's state.
        idInput.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(idInput.value as? String, skillID)
        XCTAssertTrue(app.staticTexts["hanlin-skill-editor-id-error"].firstMatch
            .waitForNonExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "A valid ID must still require the original title.")

        let nameInput = app.textFields["hanlin-skill-editor-name-input"].firstMatch
        revealInSkillList(nameInput, identifier: formID)
        tapElement(nameInput)
        nameInput.typeText(title)
        XCTAssertEqual(nameInput.value as? String, title)
        XCTAssertTrue(app.staticTexts["hanlin-skill-editor-name-error"].firstMatch
            .waitForNonExistence(timeout: 5))
        let valid = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [valid], timeout: 5), .completed,
                       "Correcting ID and title must enable Save; description and instructions stay optional.")

        let descInput = app.descendants(matching: .any)["hanlin-skill-editor-desc-input"].firstMatch
        revealInSkillList(descInput, identifier: formID)
        tapElement(descInput)
        descInput.typeText(summary)
        XCTAssertEqual(descInput.value as? String, summary)
        let bodyInput = app.textViews["hanlin-skill-editor-instructions-input"].firstMatch
        revealInSkillList(bodyInput, identifier: formID)
        tapElement(bodyInput)
        bodyInput.typeText(instructions)
        XCTAssertEqual(bodyInput.value as? String, instructions)
        XCTAssertTrue(save.isEnabled)
        attachSkillValidationScreenshot("\(language)-valid-original-skill-form")
        tapElement(save)
        XCTAssertTrue(form.waitForNonExistence(timeout: 10), "The original save must finish and dismiss.")
        XCTAssertTrue(center.waitForExistence(timeout: 10))

        // Filter the original catalog by the exact newly saved ID. No fixture or
        // direct store mutation supplies the row or the values reopened below.
        let search = skillSearchField
        if !search.isHittable { center.swipeDown() }
        tapElement(search)
        search.typeText(skillID)
        XCTAssertEqual(search.value as? String, skillID)
        let row = app.descendants(matching: .any)["hanlin-skill-center-skill-row-" + skillID].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        tapElement(row)
        let detail = app.descendants(matching: .any)["hanlin-skill-detail-list"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
        let edit = app.buttons["hanlin-skill-detail-edit-button"].firstMatch
        revealInSkillList(edit, identifier: "hanlin-skill-detail-list")
        tapElement(edit)

        XCTAssertTrue(form.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars[editTitle].waitForExistence(timeout: 5))
        let storedID = app.staticTexts["hanlin-skill-editor-id-value"].firstMatch
        revealInSkillList(storedID, identifier: formID)
        XCTAssertEqual(storedID.label, skillID)
        revealInSkillList(nameInput, identifier: formID)
        XCTAssertEqual(nameInput.value as? String, title)
        revealInSkillList(descInput, identifier: formID)
        XCTAssertEqual(descInput.value as? String, summary)
        revealInSkillList(bodyInput, identifier: formID)
        XCTAssertEqual(bodyInput.value as? String, instructions)
        XCTAssertEqual(save.label, saveLabel)
        XCTAssertEqual(cancel.label, cancelLabel)
        XCTAssertTrue(save.isEnabled)
        attachSkillValidationScreenshot("\(language)-reopened-original-skill-values")
        tapElement(cancel)
        XCTAssertTrue(form.waitForNonExistence(timeout: 10))

        // Cleanup is restricted to this test's UUID-named record through the
        // original detail/confirmation actions. No built-in or other custom Skill changes.
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
        let delete = app.buttons["hanlin-skill-detail-delete-button"].firstMatch
        revealInSkillList(delete, identifier: "hanlin-skill-detail-list")
        tapElement(delete)
        let confirmDelete = app.buttons[isHebrew ? "מחיקה" : "Delete"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5))
        tapElement(confirmDelete)
        XCTAssertTrue(center.waitForExistence(timeout: 10))
        XCTAssertEqual(search.value as? String, skillID, "The exact owned-record filter must remain active.")
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[isHebrew ? "לא נמצאו מיומנויות" : "No skills found"].firstMatch.waitForExistence(timeout: 5),
                      "The original catalog must confirm the owned record was removed.")
    }

    private func assertSkillValidationMessage(_ identifier: String, equals expected: String,
                                              file: StaticString = #filePath, line: UInt = #line) {
        let error = app.staticTexts[identifier].firstMatch
        revealInSkillList(error, identifier: "hanlin-skill-editor-form", file: file, line: line)
        XCTAssertEqual(error.label, expected, file: file, line: line)
        XCTAssertTrue(error.isHittable, "The localized validation must be visible in the actual form.",
                      file: file, line: line)
    }

    private func attachSkillValidationScreenshot(_ name: String) {
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

    // MARK: - Navigation Helpers

    private func settingsSkillLink() -> XCUIElement {
        HanlinSidebarAcceptanceNavigation(app: app).openSettings()
        let link = app.descendants(matching: .any)["hanlin-skill-center-link"].firstMatch
        revealInSkillList(link, identifier: "hanlin-settings-list")
        return link
    }

    private func openSkillCenter() {
        tapElement(settingsSkillLink())
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch
            .waitForExistence(timeout: 10))
    }

    private func openChat() -> XCUIElement {
        let navigation = HanlinSidebarAcceptanceNavigation(app: app)
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        let center = app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch
        XCTAssertTrue(center.waitForExistence(timeout: 10))
        tapElement(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        navigation.dismissSettings()
        return navigation.openSeededConversation()
    }

    private func tapElement(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for attempt in 0..<6 {
            // A for/where loop still performs all six AX queries after the
            // element becomes reachable. Tap once and stop.
            if element.exists && element.isHittable {
                element.tap()
                return
            }
            let containers = ["hanlin-skill-editor-form", "hanlin-skill-detail-list", "hanlin-skill-center-list", "hanlin-skill-import-preview-list", "hanlin-settings-list"]
            guard let list = containers.map({ app.descendants(matching: .any)[$0].firstMatch })
                .first(where: { $0.exists && !$0.frame.isEmpty }),
                scrollToward(element, in: list, searchUp: attempt >= 3) else { break }
        }
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            element.exists && element.isHittable
        }, object: element)
        let result = XCTWaiter.wait(for: [hittable], timeout: 5)
        XCTAssertEqual(result, .completed, "Expected an accessible, hittable element", file: file, line: line)
        guard result == .completed else { return }
        element.tap()
    }

    /// UIKit's list frame includes content behind the navigation/search bars.
    /// Scroll in the actually visible region, including when a row has crossed
    /// above that region but remains in the list's accessibility snapshot.
    private func visibleBounds(of list: XCUIElement) -> CGRect {
        let frame = list.frame
        guard frame.width.isFinite, frame.height.isFinite, !frame.isEmpty else { return .null }
        var visible = frame.intersection(app.frame)
        guard !visible.isNull, !visible.isEmpty else { return .null }
        for bar in app.navigationBars.allElementsBoundByIndex {
            let barFrame = bar.frame
            if barFrame.intersects(visible), barFrame.minY < visible.midY {
                let top = min(visible.maxY, max(visible.minY, barFrame.maxY))
                visible = CGRect(x: visible.minX, y: top, width: visible.width, height: visible.maxY - top)
            }
        }
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, keyboard.frame.intersects(visible) {
            visible.size.height = max(0, min(visible.maxY, keyboard.frame.minY) - visible.minY)
        }
        return visible
    }

    private func scrollToward(_ target: XCUIElement, in list: XCUIElement, searchUp: Bool) -> Bool {
        let frame = list.frame
        let visible = visibleBounds(of: list)
        guard !visible.isNull, !visible.isEmpty else { return false }
        let targetFrame = target.exists ? target.frame : .null
        let hasFrame = !targetFrame.isNull && !targetFrame.isEmpty
            && targetFrame.minY.isFinite && targetFrame.maxY.isFinite
        let above = hasFrame ? targetFrame.midY < visible.midY : searchUp
        let low = (visible.minY + visible.height * 0.25 - frame.minY) / frame.height
        let high = (visible.minY + visible.height * 0.8 - frame.minY) / frame.height
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? low : high))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? high : low))
        start.press(forDuration: 0.1, thenDragTo: end)
        return true
    }
}
