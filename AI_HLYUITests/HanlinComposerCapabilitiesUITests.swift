import XCTest

/// Exercises the original shipping composer on iPhone and iPad. The optional
/// Catalog & Map descriptor is UI metadata only; these tests never claim a
/// remote model response or tool execution from that descriptor.
@MainActor
final class HanlinComposerCapabilitiesUITests: XCTestCase {
    private var app: XCUIApplication!
    private let calculatorReference = "4:tool13:native.system15:quick_calculate"
    private let fixtureReference = "4:tool20:hanlin.ui.acceptance14:library-region"

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws {
        if let app, app.state == .runningForeground {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name + "-composer"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            if (testRun?.totalFailureCount ?? 0) > 0 {
                let hierarchy = XCTAttachment(string: app.debugDescription)
                hierarchy.name = name + "-hierarchy"
                hierarchy.lifetime = .keepAlways
                add(hierarchy)
            }
            app.terminate()
        }
        app = nil
    }

    func testMiniAppSelectionAttachesWithoutLaunchingAndEnablesAttachmentOnlySend() throws {
        let input = launch()
        clear(input)
        let activityCount = toolActivities.count
        openBubble()
        tapInBubble(app.buttons["tool-miniApps"].firstMatch)
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-capability-attach-' AND identifier CONTAINS 'miniApp' AND identifier CONTAINS 'nativeapp.sefaria'"
        )).firstMatch
        revealInBubble(row)
        let reference = String(row.identifier.dropFirst("hanlin-capability-attach-".count))
        row.tap()
        let automatic = app.buttons["hanlin-capability-action-automatic-" + reference].firstMatch
        XCTAssertTrue(automatic.waitForExistence(timeout: 5))
        automatic.tap()

        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["hanlin-capability-input-limit"].firstMatch.exists)
        XCTAssertTrue(element("morphing-action-panel").exists)
        XCTAssertFalse(app.navigationBars["Sefaria"].exists,
                       "Choosing the assistant entrypoint must not open the foreground Sefaria app")
        tapInBubble(app.buttons["hanlin-capability-configuration-done"].firstMatch)
        closeBubble()
        let chip = editChip(reference: reference)
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(input.exists && input.isHittable,
                      "The original chat editor must remain the active surface")
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Attaching a MiniApp must not start an assistant tool invocation")
        let send = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertTrue(send.isEnabled, "A valid explicit attachment is an outgoing request even without text")
        removeAttachments()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5),
                      "Removing the last attachment must restore the empty composer")
    }

    func testChildActionSearchFindsItsOriginalMiniAppAndKeepsSelectedAction() throws {
        try assertChildActionSearch(language: "en", locale: "en_US",
                                    actionTitle: "Search Texts", confirmationTitle: "Use these settings")
    }

    func testHebrewChildActionSearchFindsItsOriginalMiniAppAndKeepsSelectedAction() throws {
        try assertChildActionSearch(language: "he", locale: "he_IL",
                                    actionTitle: "חיפוש טקסטים", confirmationTitle: "שימוש בהגדרות האלה")
    }

    private func assertChildActionSearch(language: String, locale: String,
                                        actionTitle: String, confirmationTitle: String) throws {
        let input = launch(language: language, locale: locale)
        clear(input)
        let draft = "Sefaria action draft שלום 🌍 " + UUID().uuidString
        input.typeText(draft)
        expectValue(draft, in: input)
        let activityCount = toolActivities.count
        let reference = "7:miniApp17:nativeapp.sefaria14:assistantTools"

        openBubble()
        tapInBubble(app.buttons["hanlin-composer-open-capabilities"].firstMatch)
        let search = app.textFields["hanlin-capability-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("sefaria_search")
        // The original parent has assistantTools as its capability ID. This
        // child-only query must retain that parent, not select a standalone tool.
        let parent = app.buttons["hanlin-capability-attach-" + reference].firstMatch
        XCTAssertTrue(parent.waitForExistence(timeout: 5),
                      "Searching an original child action must expose its MiniApp parent")
        tapInBubble(parent)
        let action = app.buttons["hanlin-capability-action-" + reference + "-sefaria_search"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        XCTAssertEqual(action.label, actionTitle)
        action.tap()

        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        XCTAssertEqual(configurationDone.label, confirmationTitle)
        let limit = app.textFields["hanlin-capability-input-limit"].firstMatch
        revealInBubble(limit)
        expectValue("5", in: limit)
        XCTAssertFalse(app.navigationBars["Sefaria"].exists,
                       "Selecting the assistant action must keep the real chat composer open")
        XCTAssertFalse(app.navigationBars["ספריא"].exists)
        tapInBubble(configurationDone)
        closeBubble()
        expectValue(draft, in: input)
        let chip = editChip(reference: reference)
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.label.contains(actionTitle), chip.label)
        XCTAssertTrue(input.exists && input.isHittable)
        let selectedIdentifier = chip.identifier
        let editPrefix = "hanlin-capability-edit-"
        let editSuffix = "-" + reference
        let attachmentID = try XCTUnwrap(UUID(uuidString: String(
            selectedIdentifier.dropFirst(editPrefix.count).dropLast(editSuffix.count))))
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Selecting a child action must not add assistant tool activity")

        chip.tap()
        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        XCTAssertEqual(configurationDone.label, confirmationTitle)
        revealInBubble(limit)
        expectValue("5", in: limit)
        tapInBubble(configurationDone)
        closeBubble()
        expectValue(draft, in: input)
        XCTAssertEqual(chip.identifier, selectedIdentifier,
                       "Editing must retain the same provider-scoped attachment")
        XCTAssertTrue(chip.label.contains(actionTitle), chip.label)
        let remove = app.buttons["hanlin-capability-remove-" + attachmentID.uuidString].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        let removeButtons = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-capability-remove-'"))
        XCTAssertEqual(removeButtons.count, 1,
                       "The child action must remain one attachment to its original parent")
        assertComposerDirection(language: language, input: input)
        let accessibility = XCTAttachment(string: app.debugDescription)
        accessibility.name = "production-sefaria-child-action-" + language + "-accessibility"
        accessibility.lifetime = .keepAlways
        add(accessibility)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "production-sefaria-child-action-retained-" + language
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        XCTAssertFalse(editChip(reference: reference).exists)
        expectValue(draft, in: input)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Reopening and removing the selected action must not execute it")
    }

    func testMentionChildActionSearchPreservesDraftAndCaret() throws {
        try assertChildActionSuggestionPreservesDraftAndCaret(trigger: "@", evidenceName: "mention",
            language: "en", locale: "en_US", actionTitle: "Search Texts",
            confirmationTitle: "Use these settings")
    }

    func testHebrewMentionChildActionSearchPreservesDraftAndCaret() throws {
        try assertChildActionSuggestionPreservesDraftAndCaret(trigger: "@", evidenceName: "mention",
            language: "he", locale: "he_IL", actionTitle: "חיפוש טקסטים",
            confirmationTitle: "שימוש בהגדרות האלה")
    }

    func testSlashChildActionSearchPreservesDraftAndCaret() throws {
        try assertChildActionSuggestionPreservesDraftAndCaret(trigger: "/", evidenceName: "slash",
            language: "en", locale: "en_US", actionTitle: "Search Texts",
            confirmationTitle: "Use these settings")
    }

    func testHebrewSlashChildActionSearchPreservesDraftAndCaret() throws {
        try assertChildActionSuggestionPreservesDraftAndCaret(trigger: "/", evidenceName: "slash",
            language: "he", locale: "he_IL", actionTitle: "חיפוש טקסטים",
            confirmationTitle: "שימוש בהגדרות האלה")
    }

    private func assertChildActionSuggestionPreservesDraftAndCaret(trigger: String,
                                                                   evidenceName: String,
                                                                   language: String, locale: String,
                                                                   actionTitle: String,
                                                                   confirmationTitle: String) throws {
        let input = launch(language: language, locale: locale)
        clear(input)
        let prefix = "Prefix שלום 🌍 "
        let suffix = " suffix"
        let reference = "7:miniApp17:nativeapp.sefaria14:assistantTools"
        let activityCount = toolActivities.count
        input.typeText(prefix + trigger + "sefaria_search" + suffix)
        for _ in suffix { input.typeKey(XCUIKeyboardKey.leftArrow.rawValue, modifierFlags: []) }
        let suggestion = app.buttons["hanlin-capability-suggestion-" + reference].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5),
                      "A child-action query at the actual caret must expose its original MiniApp parent")
        XCTAssertTrue(suggestion.isHittable)
        suggestion.tap()
        expectValue(prefix + suffix, in: input)
        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        XCTAssertEqual(configurationDone.label, confirmationTitle)

        // Suggestions retain the parent's original automatic-action semantics.
        // Select the real child explicitly in the existing native configuration.
        let actionPicker = app.buttons["hanlin-capability-action"].firstMatch
        tapInBubble(actionPicker)
        let action = app.buttons[actionTitle].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        XCTAssertEqual(action.label, actionTitle)
        action.tap()
        let limit = app.textFields["hanlin-capability-input-limit"].firstMatch
        revealInBubble(limit)
        expectValue("5", in: limit)
        XCTAssertFalse(app.navigationBars["Sefaria"].exists,
                       "Selecting a child action must not open the foreground MiniApp")
        XCTAssertFalse(app.navigationBars["ספריא"].exists)
        tapInBubble(configurationDone)
        closeBubble()
        expectValue(prefix + suffix, in: input)
        let chip = editChip(reference: reference)
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.label.contains(actionTitle), chip.label)
        let selectedIdentifier = chip.identifier
        let editPrefix = "hanlin-capability-edit-"
        let editSuffix = "-" + reference
        let attachmentID = try XCTUnwrap(UUID(uuidString: String(
            selectedIdentifier.dropFirst(editPrefix.count).dropLast(editSuffix.count))))

        // Do not tap the editor: the original caret must return after the
        // configuration closes, including the emoji's UTF-16 offset.
        input.typeText("כאן")
        expectValue(prefix + "כאן" + suffix, in: input)
        XCTAssertEqual(chip.identifier, selectedIdentifier,
                       "Continuing the draft must keep the same provider-scoped attachment")
        XCTAssertTrue(chip.label.contains(actionTitle), chip.label)
        let remove = app.buttons["hanlin-capability-remove-" + attachmentID.uuidString].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        let removeButtons = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-capability-remove-'"))
        XCTAssertEqual(removeButtons.count, 1)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Query selection and configuration must not add assistant tool activity")
        assertComposerDirection(language: language, input: input)
        let accessibility = XCTAttachment(string: app.debugDescription)
        accessibility.name = "production-sefaria-" + evidenceName + "-" + language + "-accessibility"
        accessibility.lifetime = .keepAlways
        add(accessibility)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "production-sefaria-" + evidenceName + "-child-action-retained-" + language
        screenshot.lifetime = .keepAlways
        add(screenshot)
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        XCTAssertFalse(editChip(reference: reference).exists)
        expectValue(prefix + "כאן" + suffix, in: input)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Removing the attachment must not execute the action or send the draft")
    }

    /// Observe the mounted controls, not the requested launch arguments: the
    /// action-center launcher must follow the actual leading edge in each locale.
    private func assertComposerDirection(language: String, input: XCUIElement) {
        if let cohort = ProcessInfo.processInfo.environment["HANLIN_SIM_ACCEPTANCE_LOCALE"] {
            XCTAssertEqual(cohort, language, "The selected case must match its actual locale cohort")
        }
        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        let launcherExists = launcher.waitForExistence(timeout: 5)
        if !launcherExists {
            attachComposerControlState("placement-launcher-missing", launcher: launcher, input: input)
        }
        XCTAssertTrue(launcherExists)
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard launcher.exists, input.exists, launcher.isHittable, input.isHittable else { return false }
            let launcherFrame = launcher.frame
            let inputFrame = input.frame
            guard [launcherFrame.minX, launcherFrame.minY, launcherFrame.width, launcherFrame.height,
                   inputFrame.minX, inputFrame.minY, inputFrame.width, inputFrame.height].allSatisfy(\.isFinite),
                  launcherFrame.width > 0, launcherFrame.height > 0,
                  inputFrame.width > 0, inputFrame.height > 0 else { return false }
            return language == "he"
                ? launcherFrame.midX > inputFrame.midX
                : launcherFrame.midX < inputFrame.midX
        }, object: launcher)
        let result = XCTWaiter.wait(for: [settled], timeout: 10)
        if result != .completed {
            attachComposerControlState("placement-unsettled", launcher: launcher, input: input)
        }
        XCTAssertEqual(result, .completed,
                       "The launcher and editor must both be reachable and follow the \(language) layout direction")
    }

    private func attachComposerControlState(_ stage: String, launcher: XCUIElement, input: XCUIElement? = nil) {
        func state(_ role: String, _ control: XCUIElement) -> String {
            guard control.exists else { return "\(role) exists=false" }
            return "\(role) exists=true enabled=\(control.isEnabled) hittable=\(control.isHittable) frame=\(control.frame)"
        }

        let window = app.windows.firstMatch
        let windowFrame = window.exists ? String(describing: window.frame) : "unavailable"
        var lines = ["stage=\(stage)", "window=\(windowFrame)", state("launcher", launcher)]
        if let input {
            lines.append(state("editor", input))
        }
        let details = XCTAttachment(string: lines.joined(separator: "\n"))
        details.name = "composer-controls-\(stage)"
        details.lifetime = .keepAlways
        add(details)
    }

    func testMentionAndSlashPreserveHebrewTextAtTheRealCaretAndInsertTheSameIdentity() throws {
        let input = launch(language: "he", locale: "he_IL")
        clear(input)
        let prefix = "Prefix שלום 🌍 "
        let suffix = " suffix"
        input.typeText(prefix + "@quick_calculate" + suffix)
        for _ in suffix { input.typeKey(XCUIKeyboardKey.leftArrow.rawValue, modifierFlags: []) }
        let suggestion = app.buttons["hanlin-capability-suggestion-" + calculatorReference].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5),
                      "@ suggestions must follow the actual caret before an existing suffix")
        XCTAssertTrue(suggestion.label.contains("מחשבון מהיר"), suggestion.label)
        suggestion.tap()
        expectValue(prefix + suffix, in: input)
        XCTAssertTrue(editChip(reference: calculatorReference).waitForExistence(timeout: 5))
        let calculator = editChip(reference: calculatorReference)
        XCTAssertTrue(calculator.label.contains("מחשבון מהיר"), calculator.label)
        // Do not tap the editor: UIKit must have retained focus and the requested
        // insertion point after replacing the selected token.
        input.typeText("כאן")
        expectValue(prefix + "כאן" + suffix, in: input)
        removeAttachments()

        clear(input)
        input.typeText("/quick_calculate")
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        suggestion.tap()
        XCTAssertTrue(editChip(reference: calculatorReference).waitForExistence(timeout: 5),
                      "/ and @ must attach the same provider-scoped identity")
        input.typeText("שלם")
        expectValue("שלם", in: input)
        XCTAssertFalse((input.value as? String ?? "").contains("/quick_calculate"))
        removeAttachments()
    }

    func testManifestCatalogAndMapPanelsKeepUserConfigurationAcrossEditing() throws {
        let input = launch(configurationFixture: true)
        clear(input)
        let activityCount = toolActivities.count
        openBubble()
        tapInBubble(app.buttons["hanlin-composer-open-capabilities"].firstMatch)
        let search = app.textFields["hanlin-capability-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Composer Catalog & Map")
        let row = app.buttons["hanlin-capability-attach-" + fixtureReference].firstMatch
        tapInBubble(row)

        let tanakh = app.switches["hanlin-capability-option-collections-tanakh"].firstMatch
        let talmud = app.switches["hanlin-capability-option-collections-talmud"].firstMatch
        tapInBubble(talmud)
        tapInBubble(tanakh)
        XCTAssertEqual(talmud.value as? String, "1")
        XCTAssertEqual(tanakh.value as? String, "0")

        selectPanel("Region")
        let map = element("hanlin-capability-location-map")
        revealInBubble(map)
        XCTAssertTrue(map.isHittable)
        map.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.32)).tap()
        let latitude = app.textFields["hanlin-capability-input-location.latitude"].firstMatch
        revealInBubble(latitude)
        XCTAssertTrue(latitude.waitForExistence(timeout: 5))
        let pinMoved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let value = latitude.value as? String, let number = Double(value) else { return false }
            return number >= -90 && number <= 90 && abs(number - 31.78) > 0.00001
        }, object: latitude)
        XCTAssertEqual(XCTWaiter.wait(for: [pinMoved], timeout: 5), .completed,
                       "Tapping the real MapKit surface must update the structured coordinate")
        let selectedLatitude = try XCTUnwrap(latitude.value as? String)
        let radius = app.textFields["hanlin-capability-input-location.radiusMeters"].firstMatch
        revealInBubble(radius)
        XCTAssertEqual(radius.value as? String, "1000")
        // This trailing-aligned field can put its caret before the first
        // digit when tapped in the empty center. Select the actual number
        // with UIKit's word gesture and replace the selection in one edit.
        radius.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).doubleTap()
        radius.typeText("1500")
        expectValue("1500", in: radius)
        XCTAssertTrue(configurationDone.isHittable, "Confirmation must remain visible while editing the last field")
        let mapScreenshot = XCTAttachment(screenshot: app.screenshot())
        mapScreenshot.name = "manifest-map-configured"
        mapScreenshot.lifetime = .keepAlways
        add(mapScreenshot)

        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(launcher.isHittable, "The composer toolbar must remain reachable while editing the radius")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let keys = keyboard.frame
            XCTAssertFalse(keys.intersects(launcher.frame), "Keyboard \(keys) covers launcher \(launcher.frame)")
            XCTAssertFalse(keys.intersects(radius.frame), "Keyboard \(keys) covers radius \(radius.frame)")
        }

        tapInBubble(app.buttons["hanlin-capability-configuration-done"].firstMatch)
        closeBubble()
        let chip = editChip(reference: fixtureReference)
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.label.contains("Talmud"))
        chip.tap()
        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        selectPanel("Catalog")
        revealInBubble(talmud)
        XCTAssertEqual(talmud.value as? String, "1")
        XCTAssertEqual(tanakh.value as? String, "0")
        selectPanel("Region")
        revealInBubble(radius)
        expectValue("1500", in: radius)
        expectValue(selectedLatitude, in: latitude)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Editing catalog and map configuration must not execute a tool")
        tapInBubble(app.buttons["hanlin-capability-configuration-done"].firstMatch)
        closeBubble()
        removeAttachments()
        XCTAssertFalse(editChip(reference: fixtureReference).exists)
    }


    func testEnglishLegacyNearbyMapConfigurationPreservesDraft() throws {
        try assertLegacyNearbyMapConfiguration(language: "en", locale: "en_US",
                                               areaTitle: "Nearby search area")
    }

    func testHebrewLegacyNearbyMapConfigurationPreservesDraft() throws {
        try assertLegacyNearbyMapConfiguration(language: "he", locale: "he_IL",
                                               areaTitle: "אזור חיפוש בסביבה")
    }

    /// The real legacy catalog entry supplies these labels and the required
    /// location field. Do not enable the synthetic Catalog & Map descriptor.
    private func assertLegacyNearbyMapConfiguration(language: String, locale: String,
                                                    areaTitle: String) throws {
        let input = launch(language: language, locale: locale)
        clear(input)
        let draft = "Nearby map draft שלום 🌍 " + UUID().uuidString
        input.typeText(draft)
        expectValue(draft, in: input)
        let activityCount = toolActivities.count
        let reference = "4:tool13:hanlin-legacy23:search_nearby_locations"

        openBubble()
        tapInBubble(app.buttons["hanlin-composer-open-capabilities"].firstMatch)
        let search = app.textFields["hanlin-capability-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("search_nearby_locations")
        let row = app.buttons["hanlin-capability-attach-" + reference].firstMatch
        tapInBubble(row)
        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        XCTAssertFalse(configurationDone.isEnabled,
                       "The original required location must block confirmation before selection")

        let map = element("hanlin-capability-location-map")
        revealInBubble(map)
        XCTAssertEqual(map.label, areaTitle, "The original MapKit surface must use the actual locale")
        XCTAssertTrue(app.staticTexts[areaTitle].firstMatch.exists,
                      "The production location field must show its localized title")
        map.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.44)).tap()

        let latitude = app.textFields["hanlin-capability-input-location.latitude"].firstMatch
        let longitude = app.textFields["hanlin-capability-input-location.longitude"].firstMatch
        let radius = app.textFields["hanlin-capability-input-location.radiusMeters"].firstMatch
        revealInBubble(latitude)
        let coordinateSelected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let latitudeText = latitude.value as? String,
                  let longitudeText = longitude.value as? String,
                  let latitudeValue = Double(latitudeText),
                  let longitudeValue = Double(longitudeText) else { return false }
            return latitudeValue.isFinite && longitudeValue.isFinite
                && (-90...90).contains(latitudeValue) && (-180...180).contains(longitudeValue)
        }, object: latitude)
        XCTAssertEqual(XCTWaiter.wait(for: [coordinateSelected], timeout: 5), .completed,
                       "A real MapKit selection must populate both native coordinate fields")
        let selectedLatitude = try XCTUnwrap(latitude.value as? String)
        let selectedLongitude = try XCTUnwrap(longitude.value as? String)
        revealInBubble(radius)
        expectValue("1000", in: radius)
        radius.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).doubleTap()
        radius.typeText("1500")
        expectValue("1500", in: radius)
        XCTAssertTrue(configurationDone.isEnabled && configurationDone.isHittable,
                      "The original confirmation must be reachable with valid coordinates")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "production-nearby-map-" + language
        screenshot.lifetime = .keepAlways
        add(screenshot)

        tapInBubble(configurationDone)
        closeBubble()
        expectValue(draft, in: input)
        let chip = editChip(reference: reference)
        XCTAssertTrue(chip.waitForExistence(timeout: 5),
                      "The selected production tool must retain its provider-scoped identity")
        let editPrefix = "hanlin-capability-edit-"
        let editSuffix = "-" + reference
        XCTAssertTrue(chip.identifier.hasPrefix(editPrefix) && chip.identifier.hasSuffix(editSuffix))
        let attachmentID = try XCTUnwrap(UUID(uuidString: String(
            chip.identifier.dropFirst(editPrefix.count).dropLast(editSuffix.count))))
        tapAttachmentTargetEdge(chip, vertical: true)
        XCTAssertTrue(configurationDone.waitForExistence(timeout: 5))
        revealInBubble(map)
        XCTAssertEqual(map.label, areaTitle)
        revealInBubble(latitude)
        expectValue(selectedLatitude, in: latitude)
        revealInBubble(longitude)
        expectValue(selectedLongitude, in: longitude)
        revealInBubble(radius)
        expectValue("1500", in: radius)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Selecting, editing and reopening the form must not execute the tool")
        tapInBubble(configurationDone)
        closeBubble()
        expectValue(draft, in: input)
        let remove = app.buttons["hanlin-capability-remove-" + attachmentID.uuidString].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        let removeButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hanlin-capability-remove-'"))
        XCTAssertEqual(removeButtons.count, 1, "The production form must retain its one original attachment")
        tapAttachmentTargetEdge(remove, vertical: false)
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        XCTAssertEqual(removeButtons.count, 0, "The selected capability chips must be removable")
        XCTAssertFalse(editChip(reference: reference).exists)
        expectValue(draft, in: input)
        XCTAssertEqual(toolActivities.count, activityCount,
                       "Removing the attachment must not execute the tool or send the draft")
    }

    /// Tap inside the actual native target beyond its former minimum label
    /// rectangle. This verifies real editing/removal, not only AX dimensions.
    private func tapAttachmentTargetEdge(_ control: XCUIElement, vertical: Bool) {
        XCTAssertTrue(control.isHittable)
        let frame = control.frame
        XCTAssertTrue([frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite))
        XCTAssertGreaterThanOrEqual(frame.width, 44)
        XCTAssertGreaterThanOrEqual(frame.height, 44)
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists)
        let viewport = window.frame
        XCTAssertTrue(viewport.contains(frame), "Attachment target \(frame) outside window \(viewport)")
        let point = vertical
            ? CGPoint(x: frame.midX, y: frame.minY + 1)
            : CGPoint(x: frame.maxX - 1, y: frame.midY)
        XCTAssertTrue(frame.contains(point) && viewport.contains(point))
        let previousMinimum = CGRect(x: vertical ? frame.minX : frame.midX - 16,
                                     y: frame.midY - 20,
                                     width: vertical ? frame.width : 32, height: 40)
        XCTAssertFalse(previousMinimum.contains(point),
                       "The test must tap beyond the former 40pt edit / 32pt remove label minimum")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertFalse(keyboard.frame.contains(point), "Keyboard covers attachment edge point \(point)")
        }
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - viewport.minX, dy: point.y - viewport.minY)).tap()
    }

    // SwiftUI merges the configuration stack into its parent's AX container.
    // Its real child controls retain distinct identifiers in the captured tree.
    private var configurationDone: XCUIElement {
        app.buttons["hanlin-capability-configuration-done"].firstMatch
    }

    private var toolActivities: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hanlin-agent-activity-'"))
    }

    private func launch(language: String = "en", locale: String = "en_US",
                        configurationFixture: Bool = false) -> XCUIElement {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        if configurationFixture {
            app.launchEnvironment["HANLIN_COMPOSER_CAPABILITY_UI_FIXTURES"] = "1"
        }
        app.launch()
        let input = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        if !input.waitForExistence(timeout: 5) {
            let chat = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS 'Agent Acceptance Chat' OR identifier CONTAINS 'Agent Acceptance Chat'"
            )).firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 15))
            chat.tap()
        }
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        removeAttachments()
        return input
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func editChip(reference: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hanlin-capability-edit-' AND identifier ENDSWITH %@", reference)).firstMatch
    }

    private func removeAttachments() {
        let buttons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hanlin-capability-remove-'"))
        for _ in 0..<10 {
            guard buttons.count > 0 else { return }
            let first = buttons.firstMatch
            XCTAssertTrue(first.isHittable)
            first.tap()
        }
        XCTAssertEqual(buttons.count, 0, "The selected capability chips must be removable")
    }

    private func openBubble() {
        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        let launcherExists = plus.waitForExistence(timeout: 5)
        if !launcherExists {
            attachComposerControlState("open-launcher-missing", launcher: plus)
        }
        XCTAssertTrue(launcherExists)
        plus.tap()
        XCTAssertTrue(element("morphing-action-panel").waitForExistence(timeout: 5))
    }

    private func closeBubble() {
        let plus = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(plus.isHittable)
        plus.tap()
        XCTAssertTrue(element("morphing-action-panel").waitForNonExistence(timeout: 5))
    }

    private func selectPanel(_ title: String) {
        let picker = app.buttons["hanlin-capability-panel"].firstMatch
        tapInBubble(picker)
        let option = app.buttons[title].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
    }

    private func tapInBubble(_ control: XCUIElement) {
        revealInBubble(control)
        XCTAssertTrue(control.isHittable, "Unreachable composer control: \(control.identifier)")
        control.tap()
    }

    private func revealInBubble(_ control: XCUIElement) {
        let viewport = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout: 5))
        for _ in 0..<10 {
            if control.isHittable { return }
            if control.exists && control.frame.midY < viewport.frame.midY {
                viewport.swipeDown()
            } else {
                viewport.swipeUp()
            }
        }
        XCTFail("Composer control did not become reachable: \(control.identifier)")
    }

    private func clear(_ input: XCUIElement) {
        input.tap()
        input.typeKey("a", modifierFlags: .command)
        input.typeText(XCUIKeyboardKey.delete.rawValue)
    }

    private func expectValue(_ value: String, in input: XCUIElement) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: input)
        // One accessibility snapshot on a busy iPad can take the full five
        // seconds. Wait for exact equality and report invisible spacing on failure.
        let result = XCTWaiter.wait(for: [expected], timeout: 15)
        let actual = input.value as? String
        XCTAssertEqual(result, .completed, "Expected UTF-16 \(Array(value.utf16)), observed \(Array((actual ?? "").utf16))")
        XCTAssertEqual(actual, value)
    }
}
