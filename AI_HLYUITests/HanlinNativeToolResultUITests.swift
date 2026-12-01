import XCTest

/// Rendering-only historical data in the original ChatView and transcript.
/// These cases exercise real file-action rejection for an unbound reference;
/// they do not claim native media execution or successful artifact publication.
@MainActor
final class HanlinNativeToolResultUITests: XCTestCase {
    private let resultTitle = "Historical partial media"
    private let fileName = "historical-partial-frame.png"
    private let retainedFileID = "hanlin-retained-file-" + String(repeating: "0", count: 64)

    func testPartialMediaErrorExpandsRetainedOutputAndFailureDetails() throws {
        continueAfterFailure = false
        let app = launchHistoricalMediaApp()
        defer { app.terminate() }
        openOriginalChat(in: app)

        let partial = text(containing: "MEDIA_PARTIAL_RESULT", in: app)
        XCTAssertTrue(partial.waitForExistence(timeout: 15), "The original partial result must remain an error card")
        XCTAssertFalse(app.staticTexts[fileName].exists, "Nested output stays compact until explicitly expanded")
        XCTAssertFalse(app.buttons["Preview"].exists)
        XCTAssertFalse(app.buttons["Share"].exists)
        XCTAssertFalse(app.alerts["File unavailable"].exists, "Displaying a result must not resolve its file")

        let expand = app.buttons["View all"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 15))
        reveal(expand, in: app)
        XCTAssertTrue(expand.isHittable, "The partial error must expose the same expansion as other native cards")
        attachScreenshot("partial-native-error-before-expansion", in: app)
        expand.tap()

        XCTAssertTrue(app.navigationBars[resultTitle].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "MEDIA_PARTIAL_RESULT"
        )).allElementsBoundByIndex.contains(where: { $0.isHittable }),
                      "The expanded result must preserve its partial-result explanation")
        let registrationWarning = text(containing: "MEDIA_REGISTRATION_WARNING", in: app)
        reveal(registrationWarning, in: app)
        XCTAssertTrue(registrationWarning.isHittable, "The original registration failure must be visible")

        let retainedFile = app.descendants(matching: .any)[retainedFileID].firstMatch
        reveal(retainedFile, in: app)
        XCTAssertTrue(app.staticTexts[fileName].firstMatch.exists)
        XCTAssertTrue(retainedFile.buttons["Preview file"].exists)
        XCTAssertTrue(retainedFile.buttons["Share or save file"].exists)
        XCTAssertFalse(app.alerts["File unavailable"].exists, "Expansion must not automatically open or share an output")

        let failedFrame = text(containing: "Request index 2: MEDIA_FRAME_FAILURE", in: app)
        reveal(failedFrame, in: app)
        XCTAssertTrue(failedFrame.isHittable, "Expansion must retain the actual failed request index")
        attachScreenshot("partial-native-error-retains-output-and-failures", in: app)
    }

    func testPartialMediaFileActionsPreserveAuthorityFailure() throws {
        continueAfterFailure = false
        let app = launchHistoricalMediaApp()
        defer { app.terminate() }
        openOriginalChat(in: app)

        let expand = app.buttons["View all"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 15))
        reveal(expand, in: app)
        expand.tap()
        XCTAssertTrue(app.navigationBars[resultTitle].waitForExistence(timeout: 10))

        let retainedFile = app.descendants(matching: .any)[retainedFileID].firstMatch
        for (actionName, actionID) in [("Preview file", "preview"), ("Share or save file", "share")] {
            let action = retainedFile.buttons[actionName].firstMatch
            reveal(action, in: app)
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
        let editor = app.textViews["hanlin-chat-input"].firstMatch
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

    private func text(containing value: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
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
