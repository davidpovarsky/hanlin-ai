import XCTest

/// Rendering-only historical data in the original ChatView and transcript.
/// These cases exercise real file-action rejection for an unbound reference;
/// they do not claim native media execution or successful artifact publication.
@MainActor
final class HanlinNativeToolResultUITests: XCTestCase {
    private let resultTitle = "Historical partial media"
    private let resultBlockID = "historical-partial-media"
    private let fileName = "historical-partial-frame.png"
    private let retainedFileID = "hanlin-retained-file-" + String(repeating: "0", count: 64)

    func testPartialMediaErrorExpandsRetainedOutputAndFailureDetails() throws {
        continueAfterFailure = false
        let app = launchHistoricalMediaApp()
        defer { app.terminate() }
        openOriginalChat(in: app)
        let card = partialErrorCard(in: app)

        let partial = text(containing: "MEDIA_PARTIAL_RESULT", in: card)
        XCTAssertTrue(partial.exists, "The original partial result must remain an error card")
        XCTAssertFalse(card.staticTexts[fileName].exists, "Nested output stays compact until explicitly expanded")
        XCTAssertFalse(card.buttons["Preview"].exists)
        XCTAssertFalse(card.buttons["Share"].exists)
        XCTAssertFalse(app.alerts["File unavailable"].exists, "Displaying a result must not resolve its file")

        let expand = viewAll(in: card, app: app)
        XCTAssertTrue(expand.isHittable, "The partial error must expose the same expansion as other native cards")
        attachScreenshot("partial-native-error-before-expansion", in: app)
        expand.tap()

        let expanded = expandedResult(in: app)
        let expandedPartial = text(containing: "MEDIA_PARTIAL_RESULT", in: expanded)
        reveal(expandedPartial, byScrolling: expanded, in: app)
        XCTAssertTrue(expandedPartial.isHittable, "The expanded result must preserve its partial-result explanation")
        let registrationWarning = text(containing: "MEDIA_REGISTRATION_WARNING", in: expanded)
        reveal(registrationWarning, byScrolling: expanded, in: app)
        XCTAssertTrue(registrationWarning.isHittable, "The original registration failure must be visible")

        let retainedFile = expanded.descendants(matching: .any)[retainedFileID].firstMatch
        reveal(retainedFile, byScrolling: expanded, in: app)
        XCTAssertTrue(expanded.staticTexts[fileName].firstMatch.exists)
        XCTAssertTrue(retainedFile.buttons["Preview file"].exists)
        XCTAssertTrue(retainedFile.buttons["Share or save file"].exists)
        XCTAssertFalse(app.alerts["File unavailable"].exists, "Expansion must not automatically open or share an output")

        let failedFrame = text(containing: "Request index 2: MEDIA_FRAME_FAILURE", in: expanded)
        reveal(failedFrame, byScrolling: expanded, in: app)
        XCTAssertTrue(failedFrame.isHittable, "Expansion must retain the actual failed request index")
        attachScreenshot("partial-native-error-retains-output-and-failures", in: app)
    }

    func testPartialMediaFileActionsPreserveAuthorityFailure() throws {
        continueAfterFailure = false
        let app = launchHistoricalMediaApp()
        defer { app.terminate() }
        openOriginalChat(in: app)
        let card = partialErrorCard(in: app)

        let expand = viewAll(in: card, app: app)
        expand.tap()
        let expanded = expandedResult(in: app)

        let retainedFile = expanded.descendants(matching: .any)[retainedFileID].firstMatch
        for (actionName, actionID) in [("Preview file", "preview"), ("Share or save file", "share")] {
            let action = retainedFile.buttons[actionName].firstMatch
            reveal(action, byScrolling: expanded, in: app)
            XCTAssertTrue(action.isEnabled)
            action.tap()

            let alert = app.alerts["File unavailable"].firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 10),
                          "An unbound historical file must fail through original file access on \(actionName)")
            // Depending on whether a presenting capability exists, the original
            // access path rejects the reference or cannot recover its Host receipt.
            let rejection = alert.staticTexts.matching(NSPredicate(
                format: "label == %@ OR label == %@",
                "This result does not contain a valid retained file reference.",
                "The saved file could not be read. It may have been moved or removed. The original result was kept."
            )).firstMatch
            XCTAssertTrue(rejection.exists, "The existing authority/read error must remain visible")
            attachScreenshot("partial-native-error-\(actionID)-authority-rejected", in: app)
            alert.buttons["OK"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
            XCTAssertTrue(action.isHittable, "No fabricated preview or share sheet may cover the original result")
            XCTAssertTrue(app.navigationBars[resultTitle].exists)
        }
    }

    private func launchHistoricalMediaApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launchEnvironment["HANLIN_NATIVE_MEDIA_RESULT_FIXTURE"] = "1"
        app.launch()
        return app
    }

    private func openOriginalChat(in app: XCUIApplication) {
        let field = app.textFields["hanlin-chat-input"].firstMatch
        let editor = app.textViews.matching(NSPredicate(
            format: "identifier IN %@", ["hanlin-chat-input", "hanlin-composer-surface"]
        )).firstMatch
        if !field.exists && !editor.exists {
            let chat = app.staticTexts["Agent Acceptance Chat"].firstMatch
            XCTAssertTrue(chat.waitForExistence(timeout: 20))
            chat.tap()
        }
        let appeared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            field.exists || editor.exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [appeared], timeout: 20), .completed,
                       "The test must use the original native chat and Composer")
    }

    private func partialErrorCard(in app: XCUIApplication) -> XCUIElement {
        let matches = app.descendants(matching: .any)
            .matching(identifier: "hanlin-native-error-card-" + resultBlockID)
        let card = matches.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertEqual(matches.count, 1, "The assertion must bind the exact historical error card")
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        let transcriptCards = transcript.descendants(matching: .any)
            .matching(identifier: "hanlin-native-error-card-" + resultBlockID)
        XCTAssertEqual(transcriptCards.count, 1, "The standalone result must appear inside the original transcript")
        reveal(card, byScrolling: transcript, in: app)
        XCTAssertTrue(card.staticTexts[resultTitle].exists)
        return card
    }

    private func viewAll(in card: XCUIElement, app: XCUIApplication) -> XCUIElement {
        let button = card.buttons["View all"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Expand only this error card, not another native result")
        let actions = card.scrollViews.containing(.button, identifier: "View all").firstMatch
        XCTAssertTrue(actions.exists)
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        reveal(actions, byScrolling: transcript, in: app)
        // The existing action strip scrolls horizontally on compact layouts.
        // Keep the gesture inside that strip instead of moving the transcript.
        for _ in 0..<3 {
            if button.isHittable { return button }
            actions.swipeLeft()
        }
        XCTAssertTrue(button.isHittable, "This card's expansion control must be reachable")
        return button
    }

    private func expandedResult(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.navigationBars[resultTitle].waitForExistence(timeout: 10))
        let expanded = app.descendants(matching: .any)
            .matching(identifier: "hanlin-native-expanded-result-" + resultBlockID).firstMatch
        XCTAssertTrue(expanded.waitForExistence(timeout: 10))
        return expanded
    }

    private func text(containing value: String, in container: XCUIElement) -> XCUIElement {
        container.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    private func reveal(_ element: XCUIElement, byScrolling surface: XCUIElement, in app: XCUIApplication) {
        for attempt in 0..<8 {
            if element.exists && element.isHittable { return }
            if element.exists && !element.frame.isEmpty {
                // A previous assertion may have scrolled past this element.
                if element.frame.midY < surface.frame.midY {
                    surface.swipeDown()
                } else {
                    surface.swipeUp()
                }
            } else if attempt < 3 {
                surface.swipeUp()
            } else {
                surface.swipeDown()
            }
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "partial-native-error-unreachable-control"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTFail("Original native result content is not reachable: \(element.identifier)")
    }

    private func attachScreenshot(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
