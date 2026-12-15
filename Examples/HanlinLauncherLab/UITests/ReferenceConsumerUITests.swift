import XCTest

@MainActor
final class ReferenceConsumerUITests: XCTestCase {
    func testNativeApprovalAndSources() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        // SwiftUI's inline-controls accessibility group propagates its ID to
        // the native menu, Run button and settings. Identify the actual menu
        // by its current fixture label, not the non-unique group ID.
        func picker(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label == %@", ["motion-fixture-picker", "motion-inline-controls"], label)).firstMatch
        }
        let initial = picker("עברית · תשובה קצרה")
        XCTAssertTrue(initial.waitForExistence(timeout: 15), app.debugDescription)
        initial.tap()
        app.buttons["Activity · Tool approval"].tap()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@", ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 8))
        run.tap()
        let allow = app.buttons["hanlin-tool-consent-allow-once"]
        XCTAssertTrue(allow.waitForExistence(timeout: 15), app.debugDescription)
        allow.tap()
        let sources = app.buttons["hanlin-all-sources"].firstMatch
        let approvalPicker = picker("Activity · Tool approval")
        XCTAssertTrue(approvalPicker.waitForExistence(timeout: 8), app.debugDescription)
        approvalPicker.tap()
        app.buttons["Activity · Web search & sources"].tap()
        run.tap()
        XCTAssertTrue(sources.waitForExistence(timeout: 20), app.debugDescription)
        sources.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-source-lab-source-a"].firstMatch.waitForExistence(timeout: 8))
    }

    func testOrbUsesCanonicalActivityRootAndRetires() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabOrbActivityFixture"]
        app.launch()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@",
            ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 15))
        run.tap()
        let initial = app.descendants(matching: .any)["hanlin-model-request-status"].firstMatch
        XCTAssertTrue(initial.waitForExistence(timeout: 6), app.debugDescription)
        // Native DisclosureGroup owns the accessibility identifier of its
        // descendants. The real AX tree exposes the Canvas as a 72pt square
        // and the elapsed clock as a StaticText in the canonical root.
        let clockPredicate = NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}")
        let clocks = app.staticTexts.matching(clockPredicate)
        XCTAssertTrue(clocks.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(clocks.count, 1)
        func assertSingleOrb(in root: XCUIElement) {
            XCTAssertTrue(root.exists, app.debugDescription)
            let canvas = root.descendants(matching: .other).allElementsBoundByIndex.filter {
                abs($0.frame.width - 72) < 1 && abs($0.frame.height - 72) < 1
            }
            XCTAssertEqual(canvas.count, 1, app.debugDescription)
            XCTAssertEqual(root.staticTexts.matching(clockPredicate).count, 1)
            XCTAssertEqual(clocks.count, 1)
        }
        // Root stays the original canonical DisclosureGroup once tools arrive.
        let root = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(root.staticTexts["Searching the web"].waitForExistence(timeout: 5), app.debugDescription)
        assertSingleOrb(in: root)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = "Canonical Orb during search"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        let reading = root.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Reading")).firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 16), app.debugDescription)
        assertSingleOrb(in: root)
        let next = XCTAttachment(screenshot: app.screenshot())
        next.name = "Canonical Orb during source reading"
        next.lifetime = .keepAlways
        add(next)
        let stop = app.buttons["motion-stop"]
        XCTAssertTrue(stop.exists)
        stop.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: clocks.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 6), .completed)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch.exists)
    }

    private func runPresentationFixture(_ argument: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [argument]
        app.launch()
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@",
            ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 15), app.debugDescription)
        run.tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"),
            object: app.staticTexts["motion-status"])
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 25), .completed, app.debugDescription)
        return app
    }

    func testQuoteAcrossMarkdownPartsReopensTheNativeSelectionSheet() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabOpenUIFixture=openUIStudy")
        let select = app.buttons["hanlin-action-select"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 10), app.debugDescription)
        let transcript = app.scrollViews["lab-transcript-scroll"].firstMatch
        for _ in 0..<4 where !select.isHittable { transcript.swipeUp() }
        XCTAssertTrue(select.isHittable, app.debugDescription)
        select.tap()

        let done = app.buttons["hanlin-text-selection-done"]
        let selectAll = app.buttons["hanlin-text-selection-select-all"]
        let quote = app.buttons["hanlin-text-selection-quote"]
        XCTAssertTrue(selectAll.waitForExistence(timeout: 8), app.debugDescription)
        selectAll.tap()
        func waitForQuote() {
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: quote)
            XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 8), .completed, app.debugDescription)
        }
        waitForQuote()
        let copy = app.buttons["hanlin-text-selection-copy"]
        XCTAssertTrue(copy.isHittable, app.debugDescription)
        copy.tap()
        let copied = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let feedback = copy.value as? String else { return false }
            return !feedback.isEmpty
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [copied], timeout: 3), .completed, app.debugDescription)
        if !quote.isEnabled { selectAll.tap() }
        waitForQuote()
        quote.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 8), app.debugDescription)

        let source = app.buttons["hanlin-quote-source"].firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 8) && source.isHittable, app.debugDescription)
        XCTAssertTrue(source.label.contains("Study guide") && source.label.contains("בחן את עצמך"), source.label)
        source.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 8), "The quote must reopen the joined document")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 8))
        XCTAssertTrue(source.isHittable)
        source.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 8), "The same quote must reopen again")
    }

    func testToolFreePublicReasoningHistory() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabReasoningOnlyFixture")
        let header = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(header.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Worked for")).firstMatch.exists,
            app.debugDescription)
        XCTAssertTrue(header.isEnabled)
        header.tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "The local demonstration compares the requested options")).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-agent-activity-lab-")).count, 0)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Tool-free public reasoning history"
        image.lifetime = .keepAlways; add(image)
        header.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: text)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 6), .completed)
    }

    func testDurationOnlyHistoryDoesNotInventDetails() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabTimingOnlyFixture")
        let header = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(header.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Worked for")).firstMatch.exists,
            app.debugDescription)
        XCTAssertFalse(header.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-reasoning-expanded-text"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}")).firstMatch.exists)
    }

    func testLongToolDetailsExpandInOuterTranscript() {
        continueAfterFailure = false
        let app = runPresentationFixture("-LabLongToolDetailsFixture")
        let root = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 6), app.debugDescription)
        root.tap()
        let tool = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
            "hanlin-agent-activity-lab-", "-terminal")).firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 6), app.debugDescription)
        let button = tool.buttons.firstMatch
        XCTAssertTrue(button.exists, app.debugDescription)
        button.tap()
        let output = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "End of local sample output.")).firstMatch
        XCTAssertTrue(output.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertGreaterThan(output.frame.height, 480, "Full text must use its natural height, not the former 280pt viewport")
        // Measuring only the text's AX frame is insufficient. The old nested
        // hosting scope clipped a tall text frame inside a short ancestor.
        // Wait for the outer disclosure to report and lay out its full height.
        let activity = app.descendants(matching: .any)["hanlin-agent-activity-toggle"].firstMatch
        XCTAssertTrue(activity.exists)
        let deadline = Date().addingTimeInterval(6)
        while activity.frame.maxY < output.frame.maxY - 2 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        XCTAssertGreaterThanOrEqual(activity.frame.maxY + 2, output.frame.maxY,
            "The outer activity layout must contain the complete expanded tool result")
        // The text is a direct child in the disclosure tree, not a nested scroll.
        XCTAssertEqual(tool.scrollViews.count, 0, app.debugDescription)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Long tool result natural height"
        image.lifetime = .keepAlways; add(image)
        // Growing the content may scroll the chat toward its bottom. Return
        // to the tool header through the outer transcript before collapsing.
        let transcript = app.scrollViews.allElementsBoundByIndex.max {
            $0.frame.height < $1.frame.height
        }
        for _ in 0..<5 where !button.isHittable {
            transcript?.swipeDown()
        }
        XCTAssertTrue(button.isHittable, app.debugDescription)
        button.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: output)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 8), .completed)
    }


    func testCompletedPhotoAndCodeRowRemainsStableOnScrollReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabScrollStabilityFixture"]
        app.launch()
        let named = app.scrollViews["lab-transcript-scroll"].firstMatch
        let transcript = named.waitForExistence(timeout: 10) ? named :
            app.scrollViews.allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }!
        let carousel = app.descendants(matching: .any)["motion-photo-carousel"].firstMatch
        // The fixture is inserted after launch; the initial scroll anchor may
        // resolve at either end. Establish the top before searching forward.
        func visible(_ element: XCUIElement) -> Bool {
            guard element.exists else { return false }
            let intersection = element.frame.intersection(transcript.frame)
            return !intersection.isNull && intersection.height > 100
        }
        func move(towardBottom: Bool) {
            let start = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardBottom ? 0.72 : 0.28))
            let end = transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardBottom ? 0.28 : 0.72))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        for _ in 0..<9 { transcript.swipeDown(velocity: .fast) }
        func seekCarousel(towardBottom: Bool) {
            for _ in 0..<22 {
                if visible(carousel) { return }
                move(towardBottom: towardBottom)
            }
            XCTAssertTrue(visible(carousel), app.debugDescription)
        }
        seekCarousel(towardBottom: true)
        let height = carousel.frame.height
        XCTAssertGreaterThan(height, 200)
        let initial = XCTAttachment(screenshot: app.screenshot())
        initial.name = "Completed rich row on first scroll"; initial.lifetime = .keepAlways; add(initial)
        for _ in 0..<9 { transcript.swipeUp(velocity: .fast) }
        XCTAssertFalse(visible(carousel), "Rich row must leave the viewport")
        seekCarousel(towardBottom: false)
        XCTAssertEqual(carousel.frame.height, height, accuracy: 1)
        let returned = XCTAttachment(screenshot: app.screenshot())
        returned.name = "Completed rich row on return"; returned.lifetime = .keepAlways; add(returned)
    }

    func testAssistantHasNoSyntheticHeaderAndKeepsOriginalPreviewAndModelPicker() {
        continueAfterFailure = false
        for leftToRight in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabModelControlFixture"]
            if leftToRight { app.launchArguments.append("-LabSentLTR") }
            app.launch()
            defer { app.terminate() }

            let modelPicker = app.buttons["lab-model-picker-button"].firstMatch
            XCTAssertTrue(modelPicker.waitForExistence(timeout: 12), app.debugDescription)
            let bubble = app.descendants(matching: .any)["hanlin-assistant-bubble"].firstMatch
            XCTAssertTrue(bubble.waitForExistence(timeout: 8), app.debugDescription)
            XCTAssertFalse(bubble.staticTexts["Hanlin"].exists, app.debugDescription)
            XCTAssertFalse(bubble.descendants(matching: .any)["hanlin-assistant-agent-icon"].exists,
                "The original Lab catalog contains models, not agent identities.")
            let answer = bubble.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", "שלום! איך אפשר לעזור?")).firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 8), app.debugDescription)
            answer.press(forDuration: 1.2)
            let preview = app.descendants(matching: .any)["hanlin-message-preview"].firstMatch
            XCTAssertTrue(preview.waitForExistence(timeout: 8), app.debugDescription)
            let copy = app.buttons["hanlin-message-menu-copy"].firstMatch
            XCTAssertTrue(copy.waitForExistence(timeout: 5), app.debugDescription)
            copy.tap()
            XCTAssertTrue(preview.waitForNonExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(modelPicker.exists)
            XCTAssertTrue(answer.exists)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = leftToRight ? "Assistant without header LTR" : "Assistant without header RTL"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }

}

@MainActor
final class SelectedComponentsUITests: XCTestCase {
    private func element(_ app: XCUIApplication,_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func capture(_ name: String,_ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
    /// Run on an iPhone simulator and on iPad (compact window separately).
    /// The same physical send target must stay in the input before and after
    /// opening the tall parameter page, with keyboard and without keyboard.
    func testComposerSendContainedWithTallParametersRTLAndLTR() {
        continueAfterFailure = false
        for ltr in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabModelControlFixture", "-LabThinkingOverlayFixture"]
            if ltr { app.launchArguments.append("-LabSentLTR") }
            app.launch()
            let body = element(app, "hanlin-organizer-input-body")
            let send = app.buttons["lab-send"]
            let model = app.buttons["lab-model-picker-button"]
            let thinking = app.buttons["lab-thinking-shortcut"]
            XCTAssertTrue(send.waitForExistence(timeout: 15))
            func contained() {
                let editor = app.textViews["hanlin-chat-input"]
                XCTAssertTrue(body.exists && send.exists && editor.exists)
                let e = editor.frame
                XCTAssertGreaterThanOrEqual(e.minX, body.frame.minX - 1)
                XCTAssertLessThanOrEqual(e.maxX, body.frame.maxX + 1)
                XCTAssertGreaterThanOrEqual(e.minY, body.frame.minY - 1)
                XCTAssertLessThanOrEqual(e.maxY, body.frame.maxY + 1)
                let b = body.frame, s = send.frame
                XCTAssertGreaterThanOrEqual(s.minX, b.minX - 1)
                XCTAssertLessThanOrEqual(s.maxX, b.maxX + 1)
                XCTAssertGreaterThanOrEqual(s.minY, b.minY - 1)
                XCTAssertLessThanOrEqual(s.maxY, b.maxY + 1)
                XCTAssertTrue(model.exists && thinking.exists)
                XCTAssertFalse(s.intersects(model.frame))
                XCTAssertFalse(s.intersects(thinking.frame))
                if ltr { XCTAssertGreaterThan(s.midX, b.midX) }
                else { XCTAssertLessThan(s.midX, b.midX) }
            }
            contained()
            let plus = app.buttons["hanlin-composer-general-menu"]
            plus.tap()
            let parameters = app.buttons["lab-tile-parameters"]
            XCTAssertTrue(parameters.waitForExistence(timeout: 10))
            if !parameters.isHittable { app.scrollViews["hanlin-composer-page-scroll"].swipeUp() }
            parameters.tap()
            XCTAssertTrue(element(app, "lab-temperature").waitForExistence(timeout: 10))
            contained()
            capture(ltr ? "compact-parameters-ltr" : "compact-parameters-rtl", app)
            app.buttons["composer-toolbar-close"].tap()
            let editor = app.textViews["hanlin-chat-input"]
            XCTAssertTrue(editor.waitForExistence(timeout: 8))
            editor.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
            contained()
            capture(ltr ? "compact-keyboard-ltr" : "compact-keyboard-rtl", app)
            let draft = editor.value as? String
            XCTAssertTrue(plus.isHittable)
            XCTAssertFalse(plus.frame.intersects(editor.frame))
            plus.tap()
            XCTAssertTrue(parameters.waitForExistence(timeout: 10))
            XCTAssertEqual(editor.value as? String, draft)
            capture(ltr ? "launcher-after-keyboard-ltr" : "launcher-after-keyboard-rtl", app)
            app.terminate()
        }
    }


    /// UIKit may hide background accessibility elements while the native popover
    /// owns focus. Capture the open surface, then verify the same live page,
    /// values and draft after dismissal (do not reopen the drawer in the test).
    func testModelPopoverPreservesExpandedParametersAndDraft() {
        continueAfterFailure = false
        for ltr in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-LabModelControlFixture", "-LabThinkingOverlayFixture"]
            if ltr { app.launchArguments.append("-LabSentLTR") }
            app.launch()
            let source = app.buttons["lab-model-picker-button"]
            XCTAssertTrue(source.waitForExistence(timeout: 15))
            let editor = app.textViews["hanlin-chat-input"]
            let draft = editor.value as? String
            XCTAssertNotNil(draft)
            app.buttons["hanlin-composer-general-menu"].tap()
            let parameters = app.buttons["lab-tile-parameters"]
            XCTAssertTrue(parameters.waitForExistence(timeout: 10))
            if !parameters.isHittable { app.scrollViews["hanlin-composer-page-scroll"].swipeUp() }
            parameters.tap()
            let temperature = element(app, "lab-temperature")
            let back = app.buttons["lab-composer-back"]
            XCTAssertTrue(temperature.waitForExistence(timeout: 10))
            XCTAssertTrue(back.exists)
            let value = temperature.value as? String
            let popover = element(app, "hanlin-model-picker-popover")
            func assertPreserved() {
                XCTAssertTrue(back.waitForExistence(timeout: 8))
                XCTAssertTrue(temperature.exists, "Model picker must not close or replace the parameters page")
                XCTAssertEqual(temperature.value as? String, value)
                XCTAssertEqual(editor.value as? String, draft)
            }
            capture("model-parameters-before-" + (ltr ? "ltr" : "rtl"), app)
            source.tap()
            XCTAssertTrue(popover.waitForExistence(timeout: 8))
            capture("model-parameters-open-" + (ltr ? "ltr" : "rtl"), app)
            let all = app.buttons["hanlin-model-picker-all-models-button"]
            XCTAssertTrue(all.waitForExistence(timeout: 8))
            all.tap()
            XCTAssertTrue(element(app, "hanlin-model-picker-search").waitForExistence(timeout: 8))
            let backToModels = app.buttons["hanlin-model-picker-back-button"]
            XCTAssertTrue(backToModels.waitForExistence(timeout: 8))
            backToModels.tap()
            // Use the native dismissal region where exposed. The same
            // backdrop coordinate is already used by the original picker test.
            let dismissRegion = app.otherElements["PopoverDismissRegion"].firstMatch
            if dismissRegion.exists && dismissRegion.isHittable { dismissRegion.tap() }
            else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.35)).tap() }
            XCTAssertTrue(popover.waitForNonExistence(timeout: 8))
            assertPreserved()
            source.tap()
            let standard = app.buttons["hanlin-model-picker-option-1"]
            XCTAssertTrue(standard.waitForExistence(timeout: 8))
            standard.tap()
            XCTAssertTrue(popover.waitForNonExistence(timeout: 8))
            XCTAssertEqual(source.value as? String, "Hanlin Standard")
            assertPreserved()
            capture("model-parameters-preserved-" + (ltr ? "ltr" : "rtl"), app)
            app.terminate()
        }
    }

    func testModelPopoverPreservesAttachedDrawer() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture", "-LabDrawerFixture"]
        app.launch()
        let drawer = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 15))
        let chip = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-capability-edit-")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        let identity = chip.identifier
        let value = drawer.value as? String
        let frame = drawer.frame
        let source = app.buttons["lab-model-picker-button"]
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        source.tap()
        let popover = element(app, "hanlin-model-picker-popover")
        XCTAssertTrue(popover.waitForExistence(timeout: 8))
        capture("model-over-attached-drawer", app)
        let standard = app.buttons["hanlin-model-picker-option-1"]
        XCTAssertTrue(standard.waitForExistence(timeout: 8))
        standard.tap()
        XCTAssertTrue(popover.waitForNonExistence(timeout: 8))
        XCTAssertTrue(drawer.waitForExistence(timeout: 8))
        XCTAssertEqual(drawer.value as? String, value)
        XCTAssertEqual(drawer.frame, frame)
        XCTAssertTrue(app.buttons[identity].exists)
        capture("model-attachment-drawer-preserved", app)
    }

    func testThinkingAndInferenceControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture","-LabThinkingOverlayFixture"]
        app.launch()
        let model = app.buttons["lab-model-picker-button"]
        XCTAssertTrue(model.waitForExistence(timeout: 15),app.debugDescription)
        let editor = app.textViews["hanlin-chat-input"]
        XCTAssertTrue(editor.exists)
        XCTAssertGreaterThanOrEqual(model.frame.midY, editor.frame.maxY,
                                    "Original model capsule must be below the editor")
        let shortcut = app.buttons["lab-thinking-shortcut"]
        XCTAssertTrue(shortcut.exists && shortcut.isHittable)
        XCTAssertGreaterThanOrEqual(shortcut.frame.midY, editor.frame.maxY)
        // The model and thinking icon must be adjacent, not separated
        // by the flexible composer spacer.
        let gap = max(0,max(model.frame.minX-shortcut.frame.maxX,shortcut.frame.minX-model.frame.maxX))
        XCTAssertLessThanOrEqual(gap,16)
        let editorBefore = editor.frame
        let modelBefore = model.frame
        capture("46-adjacent-bottom-controls",app)
        shortcut.tap()
        let panel = element(app,"lab-thinking-overlay")
        XCTAssertTrue(panel.waitForExistence(timeout:8),app.debugDescription)
        XCTAssertEqual(panel.value as? String,"backdrop-ready","Actual UIKit backdrop must be captured, not a material substitute")
        let picker = element(app,"hanlin-general-thinking-length-picker")
        XCTAssertTrue(picker.waitForExistence(timeout:8),app.debugDescription)
        XCTAssertGreaterThan(picker.frame.width,picker.frame.height*4)
        XCTAssertLessThanOrEqual(picker.frame.height,44,"Original 36pt rail, no oversized variant")
        XCTAssertLessThan(panel.frame.maxY,shortcut.frame.maxY+1)
        XCTAssertLessThan(panel.frame.width,app.frame.width*0.85)
        XCTAssertEqual(editor.frame,editorBefore,"Overlay must not resize the composer")
        XCTAssertEqual(model.frame,modelBefore,"Model control must not shift")
        XCTAssertFalse(app.buttons["lab-composer-back"].exists)
        XCTAssertFalse(app.buttons["lab-tile-thinking"].exists)
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists)
        XCTAssertEqual(picker.value as? String,"כבויה")
        // Verify exact public values, not merely inequality against a stale
        // accessibility snapshot. The direction-specific glow can keep the
        // simulator busy while its AX snapshot is regenerated.
        func selectDepth(at x: CGFloat, expected: String) {
            picker.coordinate(withNormalizedOffset:CGVector(dx:x,dy:0.50)).tap()
            let chosen = NSPredicate(format:"value == %@",expected)
            XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:chosen,object:shortcut)],timeout:15),.completed)
            XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:chosen,object:picker)],timeout:15),.completed)
        }
        selectDepth(at:0.50,expected:"קצרה")
        capture("48-increase-to-brief",app)
        selectDepth(at:0.08,expected:"עמוקה")
        capture("48-deep-full-ring",app)
        selectDepth(at:0.50,expected:"קצרה")
        capture("48-decrease-to-brief",app)
        XCTAssertFalse(app.buttons["lab-thinking-panel-close"].exists)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.40,dy:0.35)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:panel)],timeout:5),.completed)
        XCTAssertFalse(app.buttons["lab-drawer-handle"].exists,"Thinking must not become an attachment")
        XCTAssertTrue(shortcut.exists)
        shortcut.tap()
        XCTAssertTrue(picker.waitForExistence(timeout:8))
        XCTAssertEqual(picker.value as? String,"קצרה","Thinking choice must survive reopening")
        XCTAssertFalse(app.buttons["lab-thinking-panel-close"].exists)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.40,dy:0.35)).tap()
        let plus = app.buttons["hanlin-composer-general-menu"]
        XCTAssertTrue(plus.waitForExistence(timeout:8))
        plus.tap()
        XCTAssertTrue(app.buttons["lab-tile-parameters"].waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["lab-tile-thinking"].exists)
        app.buttons["lab-tile-parameters"].tap()
        let temperature = element(app,"lab-temperature")
        XCTAssertTrue(temperature.waitForExistence(timeout:8))
        XCTAssertTrue(element(app,"lab-top-p").exists && element(app,"lab-token-budget").exists)
        capture("46-inference-separate-from-thinking",app)
    }

    func testOriginalThinkingOverlayEnglishAndDismissal() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture","-LabThinkingOverlayFixture","-LabSentLTR"]
        app.launch()
        let model = app.buttons["lab-model-picker-button"]
        XCTAssertTrue(model.waitForExistence(timeout:15))
        let icon = app.buttons["lab-thinking-shortcut"]
        XCTAssertTrue(icon.waitForExistence(timeout:8))
        XCTAssertLessThanOrEqual(max(0,icon.frame.minX-model.frame.maxX),16)
        let editor = app.textViews["hanlin-chat-input"]
        let originalFrame = editor.frame
        icon.tap()
        let picker = element(app,"hanlin-general-thinking-length-picker")
        XCTAssertTrue(picker.waitForExistence(timeout:8))
        let before = picker.value as? String
        picker.coordinate(withNormalizedOffset:CGVector(dx:0.90,dy:0.50)).tap()
        let changed = NSPredicate { _,_ in picker.value as? String != before }
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:changed,object:picker)],timeout:5),.completed)
        capture("46-original-slider-english",app)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.35)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:picker)],timeout:5),.completed)
        XCTAssertEqual(editor.frame,originalFrame)
        XCTAssertEqual(icon.value as? String,"Deep")
        XCTAssertTrue(editor.value as? String == "Sample text stays in the composer while selecting thinking depth.")
    }

    func testSDKThinkingAndModelControlsInheritParentAccent() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture","-LabThinkingOverlayFixture","-LabParentAccentFixture","-LabSentLTR"]
        app.launch()
        let model = app.buttons["lab-model-picker-button"]
        XCTAssertTrue(model.waitForExistence(timeout:15))
        capture("49-purple-parent-model-capsule",app)
        model.tap()
        let popup = element(app,"hanlin-model-picker-popover")
        XCTAssertTrue(popup.waitForExistence(timeout:10))
        capture("49-purple-parent-native-model-picker",app)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.25)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:popup)],timeout:10),.completed)
        let icon = app.buttons["lab-thinking-shortcut"]
        icon.tap()
        let rail = element(app,"hanlin-general-thinking-length-picker")
        XCTAssertTrue(rail.waitForExistence(timeout:10))
        rail.coordinate(withNormalizedOffset:CGVector(dx:0.50,dy:0.50)).tap()
        let selected = NSPredicate(format:"value == %@","Brief")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:selected,object:icon)],timeout:15),.completed)
        capture("49-purple-parent-slider-ring",app)
        rail.coordinate(withNormalizedOffset:CGVector(dx:0.90,dy:0.50)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","Deep"),object:icon)],timeout:15),.completed)
        capture("49-purple-parent-deep-ring",app)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.25)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:rail)],timeout:10),.completed)
    }

    func testThinkingOverlayPreservesExpandedToolPage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture","-LabThinkingOverlayFixture"]
        app.launch()
        let plus = app.buttons["hanlin-composer-general-menu"]
        XCTAssertTrue(plus.waitForExistence(timeout:15))
        plus.tap()
        let parameters = app.buttons["lab-tile-parameters"]
        XCTAssertTrue(parameters.waitForExistence(timeout:10))
        if !parameters.isHittable { app.scrollViews["hanlin-composer-page-scroll"].swipeUp() }
        parameters.tap()
        let temperature = element(app,"lab-temperature")
        let back = app.buttons["lab-composer-back"]
        XCTAssertTrue(temperature.waitForExistence(timeout:10))
        XCTAssertTrue(back.exists)
        let value = temperature.value as? String
        let position = app.buttons["lab-thinking-shortcut"].frame
        capture("48-expanded-parameters-before-thinking",app)
        let icon = app.buttons["lab-thinking-shortcut"]
        icon.tap()
        let overlay = element(app,"lab-thinking-overlay")
        XCTAssertTrue(overlay.waitForExistence(timeout:8),app.debugDescription)
        XCTAssertEqual(overlay.value as? String,"backdrop-ready")
        XCTAssertTrue(back.exists && temperature.exists,"Thinking must not pop the tool detail route")
        let rail = element(app,"hanlin-general-thinking-length-picker")
        XCTAssertTrue(rail.waitForExistence(timeout:8))
        rail.coordinate(withNormalizedOffset:CGVector(dx:0.08,dy:0.50)).tap()
        capture("48-thinking-over-expanded-tool-page",app)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.25)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:overlay)],timeout:6),.completed)
        XCTAssertTrue(back.exists && temperature.exists)
        XCTAssertEqual(temperature.value as? String,value)
        XCTAssertEqual(icon.frame,position)
        capture("48-expanded-parameters-preserved",app)
    }

    func testThinkingOverlayPreservesAttachmentDrawerAndSelections() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture","-LabThinkingOverlayFixture","-LabDrawerFixture"]
        app.launch()
        let drawer = app.buttons["lab-drawer-handle"]
        XCTAssertTrue(drawer.waitForExistence(timeout:15))
        let chip = app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "hanlin-capability-edit-")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout:10))
        let identity = chip.identifier
        let value = drawer.value as? String
        let frame = drawer.frame
        let icon = app.buttons["lab-thinking-shortcut"]
        XCTAssertTrue(icon.waitForExistence(timeout:10))
        icon.tap()
        let overlay = element(app,"lab-thinking-overlay")
        XCTAssertTrue(overlay.waitForExistence(timeout:8),app.debugDescription)
        XCTAssertTrue(drawer.exists)
        XCTAssertEqual(overlay.value as? String,"backdrop-ready")
        capture("48-thinking-over-attached-drawer",app)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.25)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:overlay)],timeout:6),.completed)
        XCTAssertTrue(drawer.exists)
        XCTAssertEqual(drawer.value as? String,value)
        XCTAssertEqual(drawer.frame,frame)
        XCTAssertTrue(app.buttons[identity].exists)
        capture("48-attachment-drawer-preserved",app)
    }

    func testVisibleModelPickerSelectSearchCloseAndCapabilityGate() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabModelControlFixture"]
        app.launch()
        let source = app.buttons["lab-model-picker-button"]
        XCTAssertTrue(source.waitForExistence(timeout:15),app.debugDescription)
        XCTAssertEqual(source.value as? String,"Hanlin Reasoning")
        capture("48-single-model-capsule",app)
        source.tap()
        let standard = app.buttons["hanlin-model-picker-option-1"]
        XCTAssertTrue(standard.waitForExistence(timeout:8),app.debugDescription)
        let popover = element(app,"hanlin-model-picker-popover")
        XCTAssertTrue(popover.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["hanlin-model-picker-close"].exists)
        capture("44-original-native-model-compact",app)
        standard.tap()
        let dismissed = NSPredicate(format:"exists == false")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:dismissed,object:standard)],timeout:6),.completed)
        XCTAssertEqual(source.value as? String,"Hanlin Standard")
        XCTAssertFalse(app.buttons["lab-thinking-shortcut"].exists)
        source.tap()
        let all = app.buttons["hanlin-model-picker-all-models-button"]
        XCTAssertTrue(all.waitForExistence(timeout:8),app.debugDescription)
        // AX container frames enclose visible children, not the hosting
        // layout bounds. Read the actual SwiftUI root's measured size.
        let validLayout = NSPredicate { _,_ in
            guard let v = popover.value as? String else { return false }
            return v.hasPrefix("layout-") && v != "layout-0x0"
        }
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:validLayout,object:popover)],timeout:5),.completed)
        let compactLayout = popover.value as? String
        all.tap()
        let search = element(app,"hanlin-model-picker-search")
        XCTAssertTrue(search.waitForExistence(timeout:8),app.debugDescription)
        XCTAssertNotNil(compactLayout)
        XCTAssertEqual(popover.value as? String,compactLayout,
            "Actual host layout must not resize when catalog replaces compact content")
        XCTAssertFalse(app.buttons["hanlin-model-picker-close"].exists)
        capture("44-original-native-model-catalog",app)
        let local = app.buttons["hanlin-model-picker-option-4"]
        if !local.isHittable {
            let list = popover.scrollViews.firstMatch
            if list.exists { list.swipeUp() }
        }
        XCTAssertTrue(local.waitForExistence(timeout:8),app.debugDescription)
        local.tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:dismissed,object:local)],timeout:6),.completed)
        XCTAssertEqual(source.value as? String,"Hanlin Local")
        source.tap()
        XCTAssertTrue(popover.waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["hanlin-model-picker-close"].exists)
        app.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.35)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:dismissed,object:popover)],timeout:6),.completed)
        source.tap()
        let reasoning = app.buttons["hanlin-model-picker-option-0"]
        XCTAssertTrue(reasoning.waitForExistence(timeout:8))
        reasoning.tap()
        XCTAssertTrue(app.buttons["lab-thinking-shortcut"].waitForExistence(timeout:8))
    }

    func testPublicPlanCompletesAndCollapses() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabWorkPlanFixture"]
        app.launch()
        let plan = app.buttons["hanlin-work-plan-toggle"]
        XCTAssertTrue(plan.waitForExistence(timeout: 15),app.debugDescription)
        capture("39-plan-visible",app)
        let complete = NSPredicate(format:"value == %@", "3/3")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:complete,object:plan)],timeout:20),.completed)
        plan.tap()
        capture("39-plan-collapsed",app)
        plan.tap()
        XCTAssertTrue(element(app,"hanlin-work-plan-toggle").exists)
    }

    func testMessageIndexJumpsToActualMessage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabScrollStabilityFixture"]
        app.launch()
        let toggle = app.buttons["lab-message-index-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        toggle.tap()
        let rail = element(app,"hanlin-message-index")
        XCTAssertTrue(rail.waitForExistence(timeout: 8),app.debugDescription)
        rail.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.02)).tap()
        let expected = NSPredicate(format:"value == %@", "1")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:expected,object:rail)],timeout:8),.completed)
        XCTAssertTrue(app.staticTexts["Earlier message 0"].exists)
        capture("41-original-index-first",app)
        app.buttons["lab-index-close"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:rail)],timeout:5),.completed)
    }

    func testRemoteHistoryLoadsAndRetainsRows() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabHistoryLoadFixture"]
        app.launch()
        let menu = app.buttons["lab-remote-history-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 15),app.debugDescription)
        menu.tap()
        let cold = app.buttons["lab-history-cold-load"]
        XCTAssertTrue(cold.waitForExistence(timeout: 8))
        cold.tap()
        let loading = element(app,"hanlin-sidebar-loading")
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        capture("39-history-skeleton",app)
        let loaded = app.buttons.matching(identifier:"lab-remote-conversation").firstMatch
        XCTAssertTrue(loaded.waitForExistence(timeout: 12),app.debugDescription)
        XCTAssertFalse(loading.exists)
        capture("39-history-loaded",app)
        loaded.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "שיחת דוגמה בלבד")).firstMatch.waitForExistence(timeout: 8))
    }


    func testToolbarOrbUsesSingleCanonicalActivityAndMoreMenu() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-LabToolbarOrbFixture", "-LabSentLTR"]
        app.launch()
        let more = app.buttons["hanlin-chat-more-menu"].firstMatch
        let compose = app.buttons["hanlin-chat-compose-new"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 12), app.debugDescription)
        XCTAssertTrue(compose.exists, app.debugDescription)
        XCTAssertFalse(app.buttons["lab-top-plugin-center"].exists)
        more.tap()
        let pluginCenter = app.buttons["lab-top-plugin-center"]
        XCTAssertTrue(pluginCenter.waitForExistence(timeout: 5), app.debugDescription)
        pluginCenter.tap()
        let close = app.buttons["plugin-library-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10), app.debugDescription)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), app.debugDescription)
        let run = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label IN %@",
            ["motion-run", "motion-inline-controls"], ["Run", "הפעל"])).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(run.isHittable, app.debugDescription)
        run.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let breathing = app.descendants(matching: .any)["hanlin-toolbar-orb-phase-3"].firstMatch
        XCTAssertTrue(breathing.waitForExistence(timeout: 8), app.debugDescription)
        let search = app.descendants(matching: .any)["hanlin-toolbar-orb-phase-0"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 12), app.debugDescription)
        let root = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(root.staticTexts["Searching the web"].exists, app.debugDescription)
        XCTAssertFalse(root.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}")).firstMatch.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Toolbar Orb while searching"; attachment.lifetime = .keepAlways; add(attachment)
        let stop = app.buttons["motion-stop"].firstMatch
        XCTAssertTrue(stop.exists)
        stop.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-toolbar-orb-idle"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertFalse(search.exists)
        XCTAssertTrue(root.exists)
        compose.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-toolbar-orb-idle"].firstMatch.waitForExistence(timeout: 6))
    }
}
