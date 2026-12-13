import XCTest

/// The real app bootstraps an isolated in-memory store before preloads and replaces only HTTP.
/// These controls require the enabled combined app graph. No legacy runtime fixture flag,
/// direct renderer mounting, synthetic action callback or separate model engine is used here.
@MainActor
final class HanlinNativeA2UIChatUITests: XCTestCase {
    private var app: XCUIApplication!
    private let prompt = "NATIVE_A2UI_FIRST"
    override func setUp() { continueAfterFailure = false }

    func testOriginalFormSubmitsEditedValueAndPreservesUnsentComposerDraft() throws {
        try launch(continuation: true)
        sendFirstPrompt()
        let originalPart = surface().identifier
        let draft = "UNSENT_DRAFT_MUST_STAY_LOCAL"
        let composer = input()
        composer.tap(); composer.typeText(draft)
        try submitEditedForm()
        assertText("NATIVE_A2UI_CONTINUATION_OK")
        assertTransport(count: 2)
        XCTAssertEqual(input().value as? String, draft)
        XCTAssertTrue(app.descendants(matching: .any)[originalPart].firstMatch.exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "hanlin-assistant-bubble").count, 2)
        record("original-action-continuation-kept-draft")
    }

    func testExpandedDismissalRetainsTheOriginalFormAndDoesNotIssueARequest() throws {
        try launch(continuation: true)
        sendFirstPrompt()
        let originalPart = surface().identifier
        let expand = app.buttons["expansion_action_sheet"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 10))
        expand.tap()
        let done = app.navigationBars["Result"].buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        record("original-surface-expanded")
        done.tap()
        XCTAssertTrue(app.descendants(matching: .any)[originalPart].firstMatch.waitForExistence(timeout: 10))
        assertTransport(count: 1)
        try submitEditedForm()
        assertText("NATIVE_A2UI_CONTINUATION_OK")
        assertTransport(count: 2)
    }

    func testSameProcessReopenRestoresCanonicalReadOnlyMediaWithoutAnotherModelRequest() throws {
        try launch(continuation: false)
        sendFirstPrompt()
        let originalPart = surface().identifier
        let originalChat = element("hanlin-native-a2ui-chat-id").label
        XCTAssertNotNil(UUID(uuidString: originalChat))
        let back = app.navigationBars.buttons.matching(NSPredicate(
            format: "identifier == 'BackButton' OR label == 'Hylic.AI' OR label == 'Back'"
        )).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10), "The forced compact workspace must expose its native back control")
        back.tap()
        XCTAssertTrue(element("hanlin-compact-home-screen").waitForExistence(timeout: 10))
        let originalRecent = app.buttons["hanlin-compact-recent-row-0"].firstMatch
        XCTAssertTrue(originalRecent.waitForExistence(timeout: 10))
        originalRecent.tap()
        XCTAssertTrue(app.descendants(matching: .any)[originalPart].firstMatch.waitForExistence(timeout: 20),
                      "Rich history must appear before any second model request")
        XCTAssertEqual(element("hanlin-native-a2ui-chat-id").label, originalChat)
        assertTransport(count: 1)
        let submit = app.buttons["Submit replay form"].firstMatch
        XCTAssertTrue(submit.exists)
        XCTAssertFalse(submit.isEnabled)
        XCTAssertFalse(app.textFields["Replay name"].firstMatch.isEnabled)
        XCTAssertTrue(app.buttons["Load YouTube player"].firstMatch.isEnabled)
        XCTAssertTrue(app.links["Open in YouTube"].firstMatch.isEnabled)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        XCTAssertFalse(element("hanlin-a2ui-history-unavailable").exists)
        app.buttons["Load YouTube player"].firstMatch.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(submit.isEnabled, "Real local media interaction must not re-enable the original form")
        let unexpected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != 'idle'"),
                                                  object: element("hanlin-native-a2ui-state"))
        unexpected.isInverted = true
        wait(for: [unexpected], timeout: 2)
        assertTransport(count: 1)
        record("same-original-chat-canonical-history-before-request")
    }

    func testOriginalGalleryAndLinkRetainSourcesAndReadOnlyHistory() throws {
        try launch(continuation: false, fixtureName: "A2UIGalleryLinkReplay")
        sendFirstPrompt()
        let originalPart = surface().identifier
        let originalChat = element("hanlin-native-a2ui-chat-id").label
        XCTAssertNotNil(UUID(uuidString: originalChat))

        func inspectExpandedMedia(readOnly: Bool) {
            let expand = app.buttons["expansion_action_sheet"].firstMatch
            XCTAssertTrue(expand.waitForExistence(timeout: 10))
            expand.tap()
            let done = app.navigationBars["Result"].buttons["Done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            let submit = app.buttons["Submit replay form"].firstMatch
            XCTAssertTrue(submit.exists)
            XCTAssertEqual(submit.isEnabled, !readOnly)
            let loadImages = app.buttons["Load images"].firstMatch
            XCTAssertTrue(loadImages.waitForExistence(timeout: 10))
            XCTAssertTrue(loadImages.isEnabled)
            loadImages.tap()
            XCTAssertTrue(app.buttons["SwiftUI framework icon"].firstMatch.waitForExistence(timeout: 30),
                          "The original assistant surface must retrieve an actual bounded HTTPS image")
            XCTAssertTrue(app.links["Open source: SwiftUI"].firstMatch.exists,
                          "The image must retain its own original citation")
            let loadLink = app.buttons["Load link preview"].firstMatch
            if !loadLink.isHittable { app.swipeUp() }
            XCTAssertTrue(loadLink.isHittable)
            loadLink.tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(
                format: "label CONTAINS 'SwiftUI' AND label CONTAINS 'Apple'"
            )).firstMatch.waitForExistence(timeout: 30),
                          "Link metadata must come from the real cited page inside the original app")
            XCTAssertTrue(app.links["Open linked source"].firstMatch.exists)
            // Local loading is not permission to submit a restored model action.
            if !submit.exists { app.swipeDown() }
            XCTAssertEqual(submit.isEnabled, !readOnly)
            record(readOnly ? "original-gallery-link-history" : "original-gallery-link-live")
            done.tap()
            assertTransport(count: 1)
        }

        inspectExpandedMedia(readOnly: false)
        let back = app.navigationBars.buttons.matching(NSPredicate(
            format: "identifier == 'BackButton' OR label == 'Hylic.AI' OR label == 'Back'"
        )).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(element("hanlin-compact-home-screen").waitForExistence(timeout: 10))
        app.buttons["hanlin-compact-recent-row-0"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)[originalPart].firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(element("hanlin-native-a2ui-chat-id").label, originalChat)
        inspectExpandedMedia(readOnly: true)
        XCTAssertFalse(element("hanlin-a2ui-history-unavailable").exists)
    }

    func testSurfaceOnlyNativeResponseUsesTheOriginalAssistantRow() throws {
        try launch(continuation: false, surfaceOnly: true)
        sendFirstPrompt(expectText: false)
        assertTransport(count: 1)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "hanlin-assistant-bubble").count, 1)
        XCTAssertTrue(app.textFields["Replay name"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Submit replay form"].firstMatch.isEnabled)
        XCTAssertFalse(element("hanlin-a2ui-model-fallback").exists)
        record("surface-only-original-assistant-row")
    }

    func testOriginalMixedOpenUIReactAndNativeShareStateAndKeepDraft() throws {
        let output = """
        OPENUI_BEFORE
        ```openui-lang renderTarget=react
        $budget = [1200]
        $nights = "3"
        nights = Input("nights", "React nights", "text", null, $nights)
        root = Stack([TextContent("Original React controls"), nights])
        ```
        OPENUI_BETWEEN
        ```openui-lang renderTarget=swiftui
        nights = Input("nativeNights", "Native nights", "text", null, $nights)
        send = Button("Use these dates", @ToAssistant("Use these dates"))
        root = Stack([TextContent("Budget: " + $budget[0] + ", nights: " + $nights), nights, Buttons([send])])
        ```
        OPENUI_AFTER
        """
        try launch(continuation: true, openUI: output, persistentStore: true)
        let conversationID = element("hanlin-native-a2ui-chat-id").label
        XCTAssertNotNil(UUID(uuidString: conversationID))
        input().tap(); input().typeText(prompt)
        sendReadyPrompt()
        let native = app.textFields["openui-native-Input-nativeNights"].firstMatch
        XCTAssertTrue(native.waitForExistence(timeout: 45), "The original streamed text must mount native SwiftUI controls")
        assertText("OPENUI_BEFORE"); assertText("OPENUI_BETWEEN"); assertText("OPENUI_AFTER")
        assertTransport(count: 1)
        let react = app.webViews.textFields["React nights"].firstMatch
        XCTAssertTrue(react.waitForExistence(timeout: 15), "The original React library must render inside the same assistant message")
        let initialNative = native.value as? String ?? "<nil>"
        let initialReact = react.value as? String ?? "<nil>"
        func openUIDiag(_ phase: String) -> String {
            let budgets = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Budget:"))
                .allElementsBoundByIndex.map(\.label)
            return [
                "phase=\(phase)",
                "initial=(native:\(initialNative),react:\(initialReact))",
                "native=(exists:\(native.exists),enabled:\(native.isEnabled),hittable:\(native.isHittable),val:\(native.value as? String ?? "<nil>"))",
                "react=(exists:\(react.exists),enabled:\(react.isEnabled),hittable:\(react.isHittable),val:\(react.value as? String ?? "<nil>"))",
                "webViews=\(app.webViews.count)",
                "webTextFields=\(app.webViews.textFields.count)",
                "budgets=\(budgets)",
                "requests=\(element("hanlin-native-a2ui-request-count").label)"
            ].joined(separator: " ")
        }
        native.tap()
        native.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (native.value as? String ?? "").count) + "7")
        let reactSynced7 = wait(NSPredicate(format: "value == '7'"), on: react)
        if !reactSynced7 { record("openui-mixed-react-7-failure") }
        XCTAssertTrue(reactSynced7, openUIDiag("native-to-react-7"))
        react.tap()
        react.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (react.value as? String ?? "").count) + "9")
        let reactTyped9 = wait(NSPredicate(format: "value == '9'"), on: react)
        if !reactTyped9 { record("openui-mixed-react-type-9-failure") }
        XCTAssertTrue(reactTyped9, openUIDiag("react-typed-9"))
        let nativeSynced9 = wait(NSPredicate(format: "value == '9'"), on: native)
        if !nativeSynced9 { record("openui-mixed-native-9-failure") }
        XCTAssertTrue(nativeSynced9, openUIDiag("react-to-native-9"))
        assertText("Budget: 1200, nights: 9")
        assertTransport(count: 1) // Cross-renderer state updates must remain local.
        input().tap(); input().typeText("UNSENT_DRAFT_MUST_STAY_LOCAL")
        let submit = app.buttons["Use these dates"].firstMatch
        if !submit.isHittable { app.swipeUp() }
        submit.tap()
        assertText("NATIVE_A2UI_CONTINUATION_OK")
        assertTransport(count: 2)
        XCTAssertEqual(input().value as? String, "UNSENT_DRAFT_MUST_STAY_LOCAL")
        record("original-mixed-openui-react-native-state-and-action")

        // Destroy the process and both renderer runtimes. Restoration must come
        // from the original message's SwiftData snapshot, with no provider replay.
        app.terminate()
        app.launch()
        openAcceptanceConversation()
        XCTAssertEqual(element("hanlin-native-a2ui-chat-id").label, conversationID)
        XCTAssertTrue(native.waitForExistence(timeout: 45))
        XCTAssertTrue(react.waitForExistence(timeout: 15))
        XCTAssertTrue(wait(NSPredicate(format: "value == '9'"), on: native))
        XCTAssertTrue(wait(NSPredicate(format: "value == '9'"), on: react))
        assertText("OPENUI_BEFORE"); assertText("OPENUI_BETWEEN"); assertText("OPENUI_AFTER")
        assertText("Budget: 1200, nights: 9")
        assertText("NATIVE_A2UI_CONTINUATION_OK")
        XCTAssertEqual(input().value as? String, "UNSENT_DRAFT_MUST_STAY_LOCAL")
        assertTransport(count: 0)
        record("original-mixed-openui-cold-reopen")
    }

    func testNewConversationWorksWithoutOptimizationModel() throws {
        try launch(continuation: false, noOptimizer: true)
        let seededID = element("hanlin-native-a2ui-chat-id").label
        func returnHome() {
            let back = app.navigationBars.buttons.matching(NSPredicate(
                format: "identifier == 'BackButton' OR label == 'Hanlin' OR label == 'Hylic.AI' OR label == 'Back'"
            )).firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            back.tap()
            XCTAssertTrue(element("hanlin-compact-home-screen").waitForExistence(timeout: 10))
        }
        returnHome()
        let create = app.buttons["hanlin-new-chat-button"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 10) && create.isHittable)
        create.tap()
        XCTAssertTrue(input().waitForExistence(timeout: 15),
                      "An optional optimization model must not block a configured ordinary chat")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        let createdID = element("hanlin-native-a2ui-chat-id").label
        XCTAssertNotNil(UUID(uuidString: createdID))
        XCTAssertNotEqual(createdID, seededID)
        sendFirstPrompt()
        let originalPart = surface().identifier
        returnHome()
        let recent = app.buttons["hanlin-compact-recent-row-0"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        recent.tap()
        XCTAssertEqual(element("hanlin-native-a2ui-chat-id").label, createdID)
        XCTAssertTrue(app.descendants(matching: .any)[originalPart].firstMatch.waitForExistence(timeout: 15))
        let restoredSubmit = app.buttons["Submit replay form"].firstMatch
        XCTAssertTrue(restoredSubmit.waitForExistence(timeout: 10))
        XCTAssertFalse(restoredSubmit.isEnabled)
        assertTransport(count: 1)
        record("new-chat-without-optimizer-reopens-original-history")
    }

    /// Diagnostic only: system AX and genuine taps on the shipping image controls.
    /// This does not replace the package's TLS, acquisition or policy obligations.
    func testOriginalOpenUIGalleryAndDepthPhotosOpenThroughSystemAccessibility() throws {
        // Reuse the real HTTPS image already named by A2UIGalleryLinkReplay.
        let imageURL = "https://developer.apple.com/assets/elements/icons/swiftui/swiftui-96x96_2x.png"
        let secondURL = "https://developer.apple.com/assets/elements/icons/swift/swift-96x96_2x.png"
        let output = """
        OPENUI_SYSTEM_AX_START
        ```openui-lang renderTarget=swiftui
        witness = Image("System AX loaded image witness", "\(imageURL)")
        gallery = ImageGallery([{src: "\(imageURL)", alt: "System AX gallery image"}, {src: "\(secondURL)", alt: "System AX second gallery image"}])
        parallax = MotionParallaxPhotos([{id: "system-ax-parallax", src: "\(imageURL)", alt: "System AX parallax image"}], 180, "parallax")
        layered = MotionParallaxPhotos([{id: "system-ax-layered", src: "\(imageURL)", alt: "System AX layered image"}], 180, "layered")
        root = Stack([witness, gallery, parallax, layered])
        ```
        OPENUI_SYSTEM_AX_END
        """
        try launch(continuation: false, openUI: output, fixtureName: "A2UIGalleryLinkReplay")
        input().tap(); input().typeText(prompt)
        sendReadyPrompt()
        assertTransport(count: 1)

        let gallery = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "openui-native-gallery-image-", "System AX gallery image")).firstMatch
        let cases: [(name: String, button: XCUIElement, alt: String)] = [
            ("loaded-image-witness", app.buttons["hanlin-editorial-photo"].firstMatch,
             "System AX loaded image witness"),
            ("gallery", gallery, "System AX gallery image"),
            ("parallax", app.buttons["hanlin-depth-photo-system-ax-parallax"].firstMatch,
             "System AX parallax image"),
            ("layered", app.buttons["hanlin-depth-photo-system-ax-layered"].firstMatch,
             "System AX layered image")
        ]
        var missingScrollControls: [String] = []
        for item in cases {
            // Use the original app's real scroll gestures; never activate a
            // local UIKit object or invoke the image action from the fixture.
            for scrollUp in [false, true] {
                for _ in 0..<6 {
                    if item.button.exists && item.button.isHittable { break }
                    if scrollUp { app.swipeUp() } else { app.swipeDown() }
                }
            }
            let reachable = wait(NSPredicate(
                format: "exists == true AND enabled == true AND hittable == true"), on: item.button)
            record("original-openui-system-ax-\(item.name)-before")
            XCTAssertFalse(element("hanlin-openui-unsupported-component").exists)
            guard reachable else {
                if item.name == "loaded-image-witness" {
                    XCTFail("The original non-scroll HTTPS image must load before scroll AX is diagnosed.")
                    return
                }
                missingScrollControls.append(item.name)
                continue
            }
            XCTAssertEqual(item.button.label, item.alt)
            item.button.tap()

            let inspected = element("openui-native-gallery-preview-image")
            let presented = wait(NSPredicate(
                format: "exists == true AND label == %@", item.alt), on: inspected)
            record("original-openui-system-ax-\(item.name)-inspection")
            XCTAssertTrue(presented, "A genuine image tap must open the original inspection sheet.")
            guard presented else { return }
            let close = app.buttons["openui-native-gallery-preview-close"].firstMatch
            let closable = wait(NSPredicate(
                format: "exists == true AND enabled == true AND hittable == true"), on: close)
            XCTAssertTrue(closable)
            guard closable else { return }
            close.tap()
            XCTAssertTrue(inspected.waitForNonExistence(timeout: 10))
            assertTransport(count: 1)
            record("original-openui-system-ax-\(item.name)-closed")
        }
        XCTAssertTrue(missingScrollControls.isEmpty,
                      "Original scroll image controls absent or unreachable through system AX: \(missingScrollControls)")
    }

    private func launch(continuation: Bool, surfaceOnly: Bool = false, openUI: String? = nil,
                        fixtureName: String = "A2UIReplayMedia", noOptimizer: Bool = false,
                        persistentStore: Bool = false) throws {
        let bundle = Bundle(for: Self.self)
        let url = bundle.url(forResource: fixtureName, withExtension: "jsonl", subdirectory: "Fixtures")
            ?? bundle.url(forResource: fixtureName, withExtension: "jsonl")
        let fixture = try XCTUnwrap(url, "The synchronized UI target must include the real JSONL fixture resource")
        let frames = try String(contentsOf: fixture, encoding: .utf8).split(separator: "\n").map(String.init)
        var parts: [[String: Any]] = []
        if !surfaceOnly { parts.append(textPart("before", openUI ?? "NATIVE_A2UI_BEFORE\n")) }
        parts += frames.map { ["part": "form", "kind": "a2ui", "text": NSNull(), "a2uiJSON": $0] }
        if !surfaceOnly { parts.append(textPart("after", "NATIVE_A2UI_AFTER\n")) }
        func wire(_ parts: [[String: Any]]) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: ["parts": parts]), as: UTF8.self)
        }
        var steps: [[String: Any]] = [["expectedInputContains": [prompt], "forbiddenInputContains": [],
            "expectedActionID": NSNull(), "expectedSubmittedValue": NSNull(),
            "structuredObjectJSON": try wire(parts), "delayMilliseconds": 0]]
        if continuation {
            steps.append(["expectedInputContains": [openUI == nil ? "Grace" : "9"],
                "forbiddenInputContains": ["UNSENT_DRAFT_MUST_STAY_LOCAL"],
                "expectedActionID": openUI == nil ? "submit" : "continue_conversation", "expectedSubmittedValue": openUI == nil ? "Grace" : "9",
                "structuredObjectJSON": try wire([textPart("answer", "NATIVE_A2UI_CONTINUATION_OK")]),
                "delayMilliseconds": 0])
        }
        let plan = String(decoding: try JSONSerialization.data(withJSONObject: ["steps": steps]), as: UTF8.self)
        XCTAssertLessThan(plan.utf8.count, 262_144)
        app = XCUIApplication()
        addTeardownBlock { @MainActor [weak self] () async throws in
            guard let self, let app = self.app else { return }
            self.record("original-app-final"); app.terminate(); self.app = nil
        }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_SIMULATE_CONTAINER_WIDTH"] = "390"
        app.launchEnvironment["HANLIN_NATIVE_A2UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_NATIVE_A2UI_FIXTURE_PLAN"] = plan
        app.launchEnvironment["HANLIN_NATIVE_A2UI_NO_OPTIMIZER"] = noOptimizer ? "1" : "0"
        if persistentStore {
            app.launchEnvironment["HANLIN_NATIVE_A2UI_STORE_ID"] = UUID().uuidString
        }
        app.launch()
        openAcceptanceConversation()
        assertTransport(count: 0)
    }
    private func openAcceptanceConversation() {
        let home = element("hanlin-home-tab")
        if home.waitForExistence(timeout: 10), home.isHittable { home.tap() }
        let original = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Native A2UI Acceptance")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 20), "The isolated SDK bootstrap did not expose its original seeded conversation")
        original.tap()
        XCTAssertTrue(input().waitForExistence(timeout: 15))
    }
    private func textPart(_ id: String, _ text: String) -> [String: Any] {
        ["part": id, "kind": "text", "text": text, "a2uiJSON": NSNull()]
    }
    private func sendFirstPrompt(expectText: Bool = true) {
        input().tap(); input().typeText(prompt)
        sendReadyPrompt()
        let rendered = surface().waitForExistence(timeout: 45)
        if !rendered { record("missing-original-native-surface") }
        XCTAssertTrue(rendered, "The real native-schema/validator/owner path did not render its Surface")
        if expectText { assertText("NATIVE_A2UI_BEFORE"); assertText("NATIVE_A2UI_AFTER") }
        assertTransport(count: 1)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        record("original-native-response")
    }
    private func sendReadyPrompt() {
        let send = app.buttons["hanlin-chat-send"].firstMatch
        // The editor commits its binding on the next UI turn. A tap while the
        // keyboard/Composer is still settling must not masquerade as a send.
        XCTAssertTrue(wait(NSPredicate(format: "exists == true AND enabled == true AND hittable == true"), on: send),
                      "The original send control must be enabled and hittable before the single tap")
        send.tap()
    }
    private func submitEditedForm() throws {
        let field = app.textFields["Replay name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10) && field.isEnabled)
        field.tap()
        let old = try XCTUnwrap(field.value as? String)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "Grace")
        let submit = app.buttons["Submit replay form"].firstMatch
        XCTAssertTrue(submit.isEnabled); submit.tap()
    }
    private func assertTransport(count: Int) {
        XCTAssertTrue(wait(NSPredicate(format: "label == 'idle'"), on: element("hanlin-native-a2ui-state")))
        XCTAssertTrue(wait(NSPredicate(format: "label == %@", String(count)), on: element("hanlin-native-a2ui-request-count")))
        XCTAssertEqual(element("hanlin-native-a2ui-request-failure").label, "none", "A rejected HTTP attempt invalidates integration acceptance")
    }
    private func assertText(_ marker: String) {
        let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", marker, marker)).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 30))
    }
    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func input() -> XCUIElement {
        if app.textFields["hanlin-chat-input"].firstMatch.exists { return app.textFields["hanlin-chat-input"].firstMatch }
        return app.textViews["hanlin-chat-input"].firstMatch
    }
    private func surface() -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-a2ui-model-part-")).firstMatch
    }
    private func wait(_ predicate: NSPredicate, on element: XCUIElement) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 30) == .completed
    }
    private func record(_ name: String) {
        let pixels = XCTAttachment(screenshot: app.screenshot())
        pixels.name = name; pixels.lifetime = .keepAlways; add(pixels)
        let ax = XCTAttachment(string: app.debugDescription)
        ax.name = name + "-AX"; ax.lifetime = .keepAlways; add(ax)
    }
}
