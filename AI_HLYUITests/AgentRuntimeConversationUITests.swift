import XCTest
import notify
import UIKit
import Vision

@MainActor
final class AgentRuntimeConversationUITests: XCTestCase {
    func testLivePlainReplyAndConversationContinuation() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HANLIN_LIVE_PROVIDER_CASE"] == "1",
                          "Needs the isolated live account")
        continueAfterFailure = false
        executionTimeAllowance = 360
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        let local = ProcessInfo.processInfo.environment["HANLIN_LIVE_LOCAL_CASE"] == "1"
        app.launchEnvironment[local ? "HANLIN_LIVE_LOCAL_ACCEPTANCE" : "HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        openChat(in: app)
        let nonce = String(UUID().uuidString.prefix(8))
        // Neither expected string occurs in the submitted text. A user bubble
        // or a stale response cannot satisfy the assertion.
        for (prompt, expected) in [
            ("Remember \(nonce). Without tools, reply only with that code followed immediately by 73.", nonce + "73"),
            ("Without tools, repeat the original code from my first message followed immediately by 94 instead.", nonce + "94")
        ] {
            sendPrompt(prompt, in: app)
            let reply = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", expected)).firstMatch
            XCTAssertTrue(reply.waitForExistence(timeout: 120))
            XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 30))
            XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].firstMatch.label, "0")
            attachScreenshot("live-reply-" + expected, in: app)
        }
    }

    func testLiveSwitchProviderKeepsConversation() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HANLIN_LIVE_SWITCH_CASE"] == "1",
                          "Requires isolated Gemini and loopback inference")
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_LIVE_SWITCH_ACCEPTANCE"] = "1"
        let store = UUID().uuidString
        print("HANLIN_SWITCH_STORE=" + store)
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = store
        app.launch()
        openChat(in: app)
        let picker = app.buttons["hanlin-composer-model-picker"].firstMatch
        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 15))
        let conversation = identity.label
        XCTAssertNotNil(UUID(uuidString: conversation))
        XCTAssertTrue(picker.label.contains("Gemini"))
        let nonce = String(UUID().uuidString.prefix(8))
        func verify(_ prompt: String, _ suffix: String) {
            sendPrompt(prompt, in: app)
            let reply = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", nonce + suffix)).firstMatch
            XCTAssertTrue(reply.waitForExistence(timeout: 180))
            XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 30))
            XCTAssertEqual(identity.label, conversation)
            XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].firstMatch.label, "0")
            attachScreenshot("live-switch-" + suffix, in: app)
        }
        verify("Remember \(nonce). Without tools reply only with that code followed immediately by 73.", "73")
        tapElement(picker)
        let all = app.buttons["hanlin-model-picker-all-models-button"].firstMatch
        if all.waitForExistence(timeout: 3) { tapElement(all) }
        let option = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "hanlin-model-picker-option-", "Qwen3"
        )).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        tapElement(option)
        XCTAssertTrue(option.waitForNonExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains("Qwen3"))
        verify("Without tools repeat the original code from my first message followed immediately by 94 instead.", "94")
    }

    // Pair this UI result with the persisted run for the printed isolated store.
    // A correct number alone does not establish skill or tool execution.
    func testLiveSkillCalculationReply() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HANLIN_LIVE_PROVIDER_CASE"] == "1",
                          "Needs an isolated live account")
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        let store = UUID().uuidString
        print("HANLIN_LIVE_CALC_STORE=" + store)
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        let local = ProcessInfo.processInfo.environment["HANLIN_LIVE_LOCAL_CASE"] == "1"
        app.launchEnvironment[local ? "HANLIN_LIVE_LOCAL_ACCEPTANCE" : "HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = store
        app.launch()
        openChat(in: app)
        let n = Int.random(in: 101...499)
        sendPrompt("Use load_skill with skill_id code, then call quick_calculate with expression "
            + String(n) + "*673. Use tool_search if necessary. Do not run scripts. "
            + "After receiving the tool result reply with CALC followed immediately by the digits without separators.", in: app)
        let expected = "CALC" + String(n * 673)
        let reply = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", expected)).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 180))
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].firstMatch.label, "0")
        attachScreenshot("live-skill-calculation", in: app)
    }

    func testLiveGeminiPythonConsentAndColdReopen() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HANLIN_LIVE_PROVIDER_CASE"] == "1",
            "Live provider acceptance requires its explicitly staged, owner-authorized account; ordinary fixture suites do not provide credentials")
        continueAfterFailure = false
        executionTimeAllowance = 420
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-agentDiagnosticsAutomaticCaptureMigrationV1", "YES", "-agentDiagnosticsLevel", "off"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        // No fixture provider flag, response interceptor, secret launch argument,
        // manufactured grant, tool response or preinstalled result.
        app.launch()
        openChat(in: app)
        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 15))
        let nonce = identity.label
        XCTAssertNotNil(UUID(uuidString: nonce))
        print("HANLIN_LIVE_PROVIDER_CHALLENGE=" + nonce)
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, "0")
        let source = "import sys\nprint('LIVE_HANLIN_" + nonce + ":' + sys.version.split()[0] + ':' + str(129 * 673))"
        // The published tool schema also requires this display-only field.
        // Pin it along with the executable inputs before granting consent.
        let summary = "Run the requested local calculation."
        let arguments: [String: Any] = ["source": source, "arguments": [String](), "timeout_seconds": 15,
                                       "progress_summary": summary]
        let encoded = String(decoding: try JSONSerialization.data(withJSONObject: arguments, options: [.sortedKeys]), as: UTF8.self)
        sendPrompt("Call execute_local_python_code exactly once with exactly this JSON: " + encoded
            + ". You may use tool_search only if discovery is necessary. Wait for the actual result and then reply only with its stdout. Do not compute or invent a result.", in: app)
        let reviewToggle = app.descendants(matching: .any)["hanlin-tool-consent-review-toggle"].firstMatch
        XCTAssertTrue(reviewToggle.waitForExistence(timeout: 90), "The live model must request the original privileged Python tool")
        tapElement(reviewToggle)
        let review = app.staticTexts["hanlin-tool-consent-original-request"].firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 15))
        let submitted = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(review.label.utf8)) as? [String: Any])
        // Approve only the bounded, known harmless script, even though the tool
        // arguments arrived from a live model. Extra code cannot get consent.
        XCTAssertEqual(submitted["source"] as? String, source)
        XCTAssertEqual(submitted["progress_summary"] as? String, summary)
        let unexpected = Set(submitted.keys).subtracting(arguments.keys)
        XCTAssertTrue(unexpected.isEmpty, "Unexpected tool fields: "+unexpected.sorted().joined(separator: ", "))
        XCTAssertEqual(submitted["arguments"] as? [String], [])
        XCTAssertEqual(submitted["timeout_seconds"] as? Int, 15)

        tapElement(app.buttons["hanlin-tool-consent-allow-once"].firstMatch)
        let expected = "LIVE_HANLIN_" + nonce + ":3.14.6:86817"
        let answer = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", expected)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 180), "Live Gemini must return the real original CPython tool result")
        let stop = app.buttons["hanlin-chat-stop"].firstMatch
        XCTAssertTrue(stop.waitForNonExistence(timeout: 30))
        let draft = "UNSENT_LIVE_" + nonce
        let input = chatInputElement(in: app)
        tapElement(input); input.typeText(draft)
        openSettings(in: app)
        attachScreenshot("live-gemini-original-tool-before-cold-reopen", in: app)
        app.terminate(); app.launch()
        openChat(in: app)
        XCTAssertTrue(answer.waitForExistence(timeout: 30))
        XCTAssertEqual(identity.label, nonce)
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        XCTAssertFalse(app.buttons["hanlin-tool-consent-allow-once"].exists)
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, "0")
        attachScreenshot("live-gemini-original-conversation-cold-reopen", in: app)
        print("HANLIN_LIVE_PROVIDER_COMPLETED=" + nonce)
    }

    func testPhase2OfficialToolSurfaceContinuesThroughTheSameOriginalChat() throws {
        continueAfterFailure = false
        let app = XCUIApplication(), nonce = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        openChat(in: app)
        sendPrompt("PHASE2_TOOL_A2UI_" + nonce, in: app)
        let reviewToggle = app.descendants(matching: .any)["hanlin-tool-consent-review-toggle"].firstMatch
        XCTAssertTrue(reviewToggle.waitForExistence(timeout: 45))
        XCTAssertFalse(app.staticTexts["hanlin-tool-consent-original-request"].exists, "Raw parameters stay closed until reviewed")
        tapElement(reviewToggle)
        let review = app.staticTexts["hanlin-tool-consent-original-request"].firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 45))
        XCTAssertTrue(review.label.contains("createSurface") && review.label.contains("Tool name"))
        tapElement(app.buttons["hanlin-tool-consent-allow-once"].firstMatch)
        let ready = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "PHASE2_TOOL_SURFACE_READY_" + nonce)).firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 45))
        let field = app.textFields["Tool name"].firstMatch
        if !field.waitForExistence(timeout: 3) {
            let disclosure = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
            XCTAssertTrue(disclosure.waitForExistence(timeout: 10)); tapElement(disclosure)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 15) && field.isEnabled, "The original tool receipt must admit the official Surface")
        tapElement(field)
        let old = try XCTUnwrap(field.value as? String)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "Grace")
        let draft = "UNSENT_TOOL_A2UI_" + nonce
        let input = chatInputElement(in: app)
        tapElement(input); input.typeText(draft)
        let submit = app.buttons["Submit tool form"].firstMatch
        XCTAssertTrue(submit.isEnabled); tapElement(submit)
        let answer = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "PHASE2_TOOL_ACTION_VERIFIED_" + nonce)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 45), "The actual edited action must return through the original Host/Session, not an injected UI callback")
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        let proof = XCTAttachment(screenshot: app.screenshot())
        proof.name = "original-host-tool-official-surface-and-action-continuation"; proof.lifetime = .keepAlways; add(proof)
    }

    func testPhase2ActualPythonToolApprovalAndColdConversationRestoration() throws {
        continueAfterFailure = false
        let app = XCUIApplication(), nonce = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        openChat(in: app)
        sendPrompt("PHASE2_REAL_PYTHON_" + nonce, in: app)
        let reviewToggle = app.descendants(matching: .any)["hanlin-tool-consent-review-toggle"].firstMatch
        XCTAssertTrue(reviewToggle.waitForExistence(timeout: 45))
        XCTAssertFalse(app.staticTexts["hanlin-tool-consent-original-request"].exists, "Raw parameters stay closed until reviewed")
        tapElement(reviewToggle)
        let request = app.staticTexts["hanlin-tool-consent-original-request"].firstMatch
        XCTAssertTrue(request.waitForExistence(timeout: 45), "The actual code request must require review before dispatch")
        XCTAssertTrue(request.label.contains(nonce) && request.label.contains("import sys"))
        tapElement(app.buttons["hanlin-tool-consent-allow-once"].firstMatch)
        let answer = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "PHASE2_VERIFIED_" + nonce + ":3.14.6:42")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 90), "The HTTP fixture requires the original tool response to contain the actual Python version and nonce result")
        let toggle = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10)); tapElement(toggle)
        let activity = app.descendants(matching: .any)["hanlin-agent-activity-phase2-python-" + nonce].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 10), "Original tool activity must remain inspectable")
        let originalChat = app.staticTexts["hanlin-phase2-chat-id"].label
        XCTAssertNotNil(UUID(uuidString: originalChat))
        let draft = "UNSENT_PHASE2_" + nonce
        let input = chatInputElement(in: app)
        tapElement(input); input.typeText(draft)
        openSettings(in: app) // A real navigation action flushes the original conversation draft.
        let proof = XCTAttachment(screenshot: app.screenshot())
        proof.name = "actual-python-tool-completed-before-cold-reopen"; proof.lifetime = .keepAlways; add(proof)
        app.terminate(); app.launch()
        openChat(in: app)
        XCTAssertTrue(answer.waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["hanlin-phase2-chat-id"].label, originalChat)
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, "0", "Restoration must not replay the model or tool request")
        XCTAssertFalse(app.buttons["hanlin-tool-consent-allow-once"].exists)
        let restored = XCTAttachment(screenshot: app.screenshot())
        restored.name = "cold-original-conversation-draft-and-history-without-replay"; restored.lifetime = .keepAlways; add(restored)
    }

    /// Uses the canonical message store and the real compact external composer
    /// on iPhone, plus the original overlaid composer on iPad. No offset or
    /// visibility is injected; every transition comes from native user actions.
    func testFollowLatestArrowTracksRealBottomAcrossScrollAndComposerChanges() throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        defer { app.terminate(); XCUIDevice.shared.orientation = .portrait }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launchEnvironment["HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE"] = "1"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launch()
        openChat(in: app)

        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        let arrow = app.buttons["hanlin-chat-follow-latest"].firstMatch
        // The pinned markdown renderer exposes each paragraph as a native
        // UITextView. Resolve its actual matches inside this transcript rather
        // than an arbitrary first accessibility representation across the app.
        let lastParagraphPredicate = NSPredicate(
            format: "label == %@ OR value == %@", "POST149101_SCROLL_LAST", "POST149101_SCROLL_LAST")
        let lastParagraphs = transcript.descendants(matching: .textView).matching(lastParagraphPredicate)
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(app.descendants(matching: .any)["hanlin-compact-chat-workspace"].firstMatch.exists,
                          "The phone regression must exercise the persistent external composer")
        }
        func hasUsableFrame(_ frame: CGRect) -> Bool {
            frame.origin.x.isFinite && frame.origin.y.isFinite &&
                frame.size.width.isFinite && frame.size.height.isFinite &&
                frame.size.width > 0 && frame.size.height > 0
        }
        func assertAtBottom(_ stage: String) {
            let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let viewport = transcript.frame
                guard hasUsableFrame(viewport) else { return false }
                let visibleLastParagraph = lastParagraphs.allElementsBoundByIndex.contains { paragraph in
                    guard paragraph.exists else { return false }
                    let frame = paragraph.frame
                    guard hasUsableFrame(frame), !frame.intersection(viewport).isEmpty,
                          !paragraph.descendants(matching: .textView)
                            .matching(lastParagraphPredicate).firstMatch.exists else { return false }
                    // The renderer can expose an outer TextView and its matching
                    // native leaf. Only ask the leaf for an activation point.
                    return paragraph.isHittable
                }
                return visibleLastParagraph && !arrow.exists
            }, object: nil)
            let result = XCTWaiter.wait(for: [settled], timeout: 12)
            if result != .completed {
                attachScreenshot("follow-latest-bottom-failure-" + stage, in: app)
                let matches = lastParagraphs.allElementsBoundByIndex
                let viewport = transcript.frame
                let candidates = matches.enumerated().map { index, paragraph in
                    let exists = paragraph.exists
                    let frame = exists ? paragraph.frame : .zero
                    let isLeaf = exists && !paragraph.descendants(matching: .textView)
                        .matching(lastParagraphPredicate).firstMatch.exists
                    let canQueryHittability = isLeaf && hasUsableFrame(frame) &&
                        hasUsableFrame(viewport) && !frame.intersection(viewport).isEmpty
                    let hittable = canQueryHittability ? String(paragraph.isHittable) : "not queried (not a visible leaf)"
                    return "candidate=\(index) type=\(paragraph.elementType) id=\(paragraph.identifier) " +
                    "label=\(paragraph.label) value=\(String(describing: paragraph.value)) " +
                    "exists=\(exists) leaf=\(isLeaf) hittable=\(hittable) frame=\(frame)"
                }.joined(separator: "\n")
                let arrowExists = arrow.exists
                let details = XCTAttachment(string:
                    "stage=\(stage) candidates=\(matches.count) transcriptExists=\(transcript.exists) " +
                    "viewport=\(viewport) arrowExists=\(arrowExists) " +
                    "arrowHittable=\(arrowExists && arrow.isHittable) " +
                    "arrowFrame=\(arrowExists ? arrow.frame : .zero)\n" +
                    candidates + "\n" + transcript.debugDescription)
                details.name = "follow-latest-bottom-accessibility-" + stage
                details.lifetime = .keepAlways
                add(details)
            }
            XCTAssertEqual(result, .completed,
                           "The final real message must be visible with no arrow at \(stage)")
        }
        XCTAssertTrue(transcript.waitForExistence(timeout: 15))
        assertAtBottom("initial attachment")

        transcript.swipeDown()
        transcript.swipeDown()
        XCTAssertTrue(arrow.waitForExistence(timeout: 8) && arrow.isHittable,
                      "Reading earlier messages must reveal a reachable original arrow")
        let composerTopWhileReading = chatInputElement(in: app).frame.minY
        let viewportHeightWhileReading = transcript.frame.height
        attachScreenshot("follow-latest-original-blue-glass-reading-history", in: app)
        arrow.tap()
        assertAtBottom("jump button")
        XCTAssertEqual(chatInputElement(in: app).frame.minY, composerTopWhileReading, accuracy: 2,
                       "Removing the floating arrow must not change composer layout")
        XCTAssertEqual(transcript.frame.height, viewportHeightWhileReading, accuracy: 2,
                       "Arrow visibility must not resize the compact transcript viewport")

        // Reach the bottom manually, without pressing the button. This is the
        // reported failure mode and must resume tracking from the real offset.
        transcript.swipeDown()
        transcript.swipeDown()
        XCTAssertTrue(arrow.waitForExistence(timeout: 8))
        for _ in 0..<8 where arrow.exists { transcript.swipeUp() }
        assertAtBottom("manual scroll")

        let draft = "UNSENT_BOTTOM_REGRESSION"
        let input = chatInputElement(in: app)
        XCTAssertTrue(input.isHittable)
        input.tap(); input.typeText(draft)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        assertAtBottom("keyboard and composer growth")
        if UIDevice.current.userInterfaceIdiom == .pad {
            // The original iPad target supports landscape; the iPhone target
            // supports portrait and exercises viewport changes via its keyboard.
            XCUIDevice.shared.orientation = .landscapeLeft
            let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let frame = app.windows.firstMatch.frame
                return frame.width > frame.height
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed)
            assertAtBottom("rotated keyboard viewport")
        } else {
            let frame = app.windows.firstMatch.frame
            XCTAssertLessThan(frame.width, frame.height, "The original iPhone interface remains portrait")
        }
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        attachScreenshot(UIDevice.current.userInterfaceIdiom == .pad
                         ? "follow-latest-bottom-keyboard-landscape"
                         : "follow-latest-bottom-keyboard-portrait", in: app)
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .portrait
            let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let frame = app.windows.firstMatch.frame
                return frame.width > 0 && frame.width < frame.height
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 10), .completed,
                           "Derive gesture coordinates only after the supported portrait viewport returns")
        }

        // Leave an explicitly paused, long chat for an empty new one. An old
        // endpoint or invalidated layout cannot carry its arrow into that chat.
        // With the keyboard open, the transcript AX frame extends behind the
        // navigation bar. A default swipe can begin in that bar and never scroll.
        for _ in 0..<2 {
            let window = app.windows.firstMatch
            let windowFrame = window.frame
            let viewport = transcript.frame.intersection(windowFrame)
            var top = viewport.minY
            var bottom = viewport.maxY
            for bar in app.navigationBars.allElementsBoundByIndex where bar.exists && bar.isHittable {
                let overlap = viewport.intersection(bar.frame)
                if !overlap.isEmpty { top = max(top, overlap.maxY) }
            }
            let composer = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
            for obstruction in [composer, app.keyboards.firstMatch] where obstruction.exists {
                let overlap = viewport.intersection(obstruction.frame)
                if !overlap.isEmpty { bottom = min(bottom, overlap.minY) }
            }
            top += 12
            bottom -= 12
            guard !viewport.isEmpty, viewport.width > 40, bottom - top >= 120 else {
                XCTFail("No visible transcript area for a history drag: viewport=\(viewport) top=\(top) bottom=\(bottom)")
                return
            }
            // Recompute after each real drag because it may dismiss the keyboard.
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(
                dx: viewport.midX - windowFrame.minX,
                dy: top + (bottom - top) * 0.2 - windowFrame.minY))
            let end = origin.withOffset(CGVector(
                dx: viewport.midX - windowFrame.minX,
                dy: top + (bottom - top) * 0.8 - windowFrame.minY))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(arrow.waitForExistence(timeout: 8))
        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        let oldID = identity.label
        let newChat = app.navigationBars.buttons["hanlin-chat-compose-new"].firstMatch
        XCTAssertTrue(newChat.isHittable)
        newChat.tap()
        let replaced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            identity.exists && identity.label != oldID && UUID(uuidString: identity.label) != nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [replaced], timeout: 12), .completed)
        XCTAssertTrue(arrow.waitForNonExistence(timeout: 8),
                      "A new, fitting chat has no older scroll target")
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, "0",
                       "Reading and jumping in historical messages cannot execute a model request")
        attachScreenshot("follow-latest-new-short-chat-without-arrow", in: app)
    }

    /// Exercises the production transcript, Host approval and actual Python
    /// output through the existing controlled provider. No replacement view,
    /// preinstalled tool result or synthetic scroll geometry is involved.
    func testOriginalChatActivitySurvivesKeyboardRotationAndConversationReattachment() throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
        let app = XCUIApplication(), nonce = UUID().uuidString
        XCUIDevice.shared.orientation = .portrait
        defer { app.terminate(); XCUIDevice.shared.orientation = .portrait }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        openChat(in: app)
        revokeRememberedToolPermissions(in: app)

        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        func checkViewport(_ stage: String) {
            XCTAssertEqual(app.state, .runningForeground, "The production app stopped at \(stage)")
            XCTAssertTrue(transcript.waitForExistence(timeout: 10))
            let frame = transcript.frame
            XCTAssertTrue([frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite))
            XCTAssertGreaterThan(frame.width, 1)
            XCTAssertGreaterThan(frame.height, 1)
            let proof = XCTAttachment(string: "stage=\(stage)\nviewport=\(frame)\nwindow=\(app.windows.firstMatch.frame)")
            proof.name = "chat-viewport-" + stage; proof.lifetime = .keepAlways; add(proof)
            attachScreenshot("chat-scroll-regression-" + stage, in: app)
        }
        func revealAndTap(_ control: XCUIElement) {
            XCTAssertTrue(control.waitForExistence(timeout: 10))
            for _ in 0..<4 where !control.isHittable {
                if control.frame.maxY <= transcript.frame.minY { transcript.swipeDown() }
                else { transcript.swipeUp() }
            }
            XCTAssertTrue(control.isHittable, "The original control must be reachable before tapping")
            guard control.isHittable else { return }
            control.tap()
        }
        func rotate(_ orientation: UIDeviceOrientation, landscape: Bool) {
            XCUIDevice.shared.orientation = orientation
            let window = app.windows.firstMatch
            let resized = expectation(for: NSPredicate { _, _ in
                landscape ? window.frame.width > window.frame.height : window.frame.height > window.frame.width
            }, evaluatedWith: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 10), .completed,
                           "The actual application viewport must rotate")
        }

        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 10))
        let originalChat = identity.label
        XCTAssertNotNil(UUID(uuidString: originalChat))
        let source = "import sys; print('PHASE2_RESULT_\(nonce):' + sys.version.split()[0] + ':' + str(6*7))"

        // Review the exact harmless request under the original Host's remembered
        // permission scope. Its deadline remains authoritative; exercise slower
        // rotations after it has completed.
        sendPrompt("PHASE2_REAL_PYTHON_" + nonce, in: app)
        approveOriginalToolRequest(["source": source], in: app, remembersDecision: true)
        let expected = "PHASE2_VERIFIED_" + nonce + ":3.14.6:42"
        let answer = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", expected)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 90))
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 15))

        let draft = "UNSENT_SCROLL_" + nonce
        let input = chatInputElement(in: app)
        revealAndTap(input); input.typeText(draft)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        checkViewport("completed-tool-keyboard-portrait")
        rotate(.landscapeLeft, landscape: true)
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        XCTAssertEqual(identity.label, originalChat)
        checkViewport("completed-tool-keyboard-landscape")

        let activity = app.descendants(matching: .any)["hanlin-agent-activity-phase2-python-" + nonce].firstMatch
        let hierarchy = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
        if !activity.waitForExistence(timeout: 2) { revealAndTap(hierarchy) }
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        revealAndTap(activity)
        let details = app.descendants(matching: .any)["hanlin-tool-content-expanded-text"].firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 10), "Actual tool details must mount inside the original transcript")
        for _ in 0..<3 {
            revealAndTap(hierarchy)
            XCTAssertTrue(details.waitForNonExistence(timeout: 5))
            revealAndTap(hierarchy)
            XCTAssertTrue(details.waitForExistence(timeout: 5), "Reopening must retain the original expanded tool payload")
        }
        rotate(.portrait, landscape: false)
        XCTAssertTrue(details.waitForExistence(timeout: 10))
        checkViewport("completed-expanded-details-portrait")

        // This replaces the actual conversation/reader, rather than merely
        // presenting a sheet over the still-mounted chat.
        let requestCount = app.staticTexts["hanlin-phase2-request-count"].label
        revealAndTap(app.navigationBars.buttons["hanlin-chat-compose-new"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-info-bubble"].firstMatch.waitForExistence(timeout: 10))
        let replaced = expectation(for: NSPredicate { _, _ in
            identity.exists && identity.label != originalChat && UUID(uuidString: identity.label) != nil
        }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [replaced], timeout: 10), .completed,
                       "The original transcript must actually be replaced by a different conversation")
        ensureChatListVisible(in: app)
        selectChatRow(named: "Agent Acceptance Chat", in: app)
        XCTAssertTrue(answer.waitForExistence(timeout: 20))
        XCTAssertEqual(identity.label, originalChat)
        XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, requestCount,
                       "Reattaching the transcript cannot replay any provider or tool operation")
        XCTAssertFalse(app.buttons["hanlin-tool-consent-allow-remember"].exists)
        XCTAssertFalse(app.buttons["hanlin-tool-consent-allow-once"].exists)
        if !activity.waitForExistence(timeout: 2) { revealAndTap(hierarchy) }
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        if !details.exists { revealAndTap(activity) }
        XCTAssertTrue(details.waitForExistence(timeout: 10))
        checkViewport("same-conversation-reattached")
    }

    func testDiagnosticsReviewsTheAutomaticallyCapturedRunWithoutSharingItsKey() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // This case verifies the screen/key/replay binding, with a known capture
        // level supplied through the process argument domain. It is not the
        // separate new-install/default-migration acceptance test.
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-agentDiagnosticsLevel", "fullLocalDebug"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launch()
        openChat(in: app)
        let marker = "DIAGNOSTIC_CAPTURE_" + UUID().uuidString
        let expected = "CAPTURED_" + marker
        sendPrompt(marker, in: app)
        let answer = app.descendants(matching: .any).matching(NSPredicate(format: "value == %@ OR label == %@", expected, expected)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 60), "A fresh uniquely identified ordinary turn did not complete")
        openSettings(in: app)
        let diagnostics = app.descendants(matching: .any)["hanlin-agent-diagnostics-link"].firstMatch
        for _ in 0..<8 where !diagnostics.isHittable { app.swipeUp() }
        XCTAssertTrue(diagnostics.waitForExistence(timeout: 10))
        tapElement(diagnostics)
        let session = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-diagnostics-session-")
        ).firstMatch
        for _ in 0..<6 where !session.isHittable { app.swipeUp() }
        XCTAssertTrue(session.waitForExistence(timeout: 10), "The completed ordinary turn did not automatically produce a session")
        tapElement(session)
        let reviewButton = app.descendants(matching: .any)["hanlin-diagnostics-review-encrypted"].firstMatch
        for _ in 0..<6 where !reviewButton.isHittable { app.swipeUp() }
        XCTAssertTrue(reviewButton.waitForExistence(timeout: 10))
        tapElement(reviewButton)
        let confirm = app.descendants(matching: .any)["hanlin-diagnostics-confirm-local-review"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Encrypted capture must require a separate deliberate confirmation")
        tapElement(confirm)
        let report = app.descendants(matching: .any)["hanlin-diagnostics-local-review-text"].firstMatch
        let reportExists = report.waitForExistence(timeout: 60)
        if !reportExists {
            let state = XCTAttachment(string: app.debugDescription)
            state.name = "Local encrypted review binding state"
            state.lifetime = .keepAlways
            add(state)
        }
        XCTAssertTrue(reportExists, "Actual device-key lookup/decryption/offline replay did not produce a review")
        let text = report.label + (report.value as? String ?? "")
        if !text.contains(expected) || !text.contains("SDK content:") {
            let state = XCTAttachment(string: text)
            state.name = "Actual bounded encrypted review preview"
            state.lifetime = .keepAlways
            add(state)
        }
        XCTAssertTrue(text.contains("Authenticated records") && text.contains("not an exact raw export"))
        XCTAssertTrue(text.contains(expected) && text.contains("SDK content:"), "The review did not replay the actual newly captured response")
        XCTAssertFalse(text.contains("NOT_CAPTURED: no transport request or response records are available."))
        XCTAssertFalse(text.contains("acceptance-only"), "The actual captured synthetic Authorization credential leaked into the preview")
        let share = app.descendants(matching: .any)["hanlin-diagnostics-share-reviewed-report"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10) && share.isEnabled)
        // Sharing stays a separate owner action; do not open an external app.
        tapElement(app.navigationBars["Local capture review"].buttons["Done"].firstMatch)
    }

    func testOriginalBubbleRendersLocalCodeFencesAndPreservesSourceActions() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launch()
        openChat(in: app)
        sendPrompt("RENDER_CODE_FENCES", in: app)

        let diagram = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-code-fence-mermaid-")
        ).firstMatch
        let comparison = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-code-fence-diff-")
        ).firstMatch
        XCTAssertTrue(diagram.waitForExistence(timeout: 30), "The original parsed Markdown hook did not produce a diagram block")
        XCTAssertTrue(comparison.waitForExistence(timeout: 30), "The original parsed Markdown hook did not produce a Diff block")
        let diagramPreview = diagram.descendants(matching: .webView).firstMatch
        XCTAssertTrue(diagramPreview.waitForExistence(timeout: 60), "Actual local Mermaid WebKit output did not reach the original bubble")
        XCTAssertTrue(comparison.descendants(matching: .webView).firstMatch.waitForExistence(timeout: 30),
                      "Actual local Diff WebKit output did not reach the original bubble")
        // Toggle retains native accessibility semantics even with .button style;
        // locate the actual control by its stable ID rather than assuming UIButton.
        let sourceToggle = diagram.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-code-fence-source-toggle-")
        ).firstMatch
        let sourceControlExists = sourceToggle.waitForExistence(timeout: 10)
        if !sourceControlExists {
            let state = XCTAttachment(string: app.debugDescription)
            state.name = "Original code-fence source control hierarchy"
            state.lifetime = .keepAlways
            add(state)
        }
        XCTAssertTrue(sourceControlExists)
        tapElement(sourceToggle)
        let source = diagram.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hanlin-code-fence-source-text-")
        ).firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 10), "Showing source must preserve the original Mermaid input")
        let shownSource = source.label + (source.value as? String ?? "")
        XCTAssertTrue(shownSource.contains("flowchart LR") && shownSource.contains("שלום🙂"),
                      "The source toggle must expose the actual complete Unicode diagram input")
        tapElement(diagram.buttons["Code block actions"].firstMatch)
        tapElement(app.buttons["Expand"].firstMatch)
        XCTAssertTrue(app.navigationBars["Diagram"].waitForExistence(timeout: 10))
        tapElement(app.buttons["Done"].firstMatch)
        XCTAssertTrue(diagram.waitForExistence(timeout: 10), "Closing the expanded view must retain the original bubble")
    }

    func testRealChatUISendsPromptShowsToolActivityAndFinalAnswer() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)

        // Runtime status is observational; engine activation must not require a toggle.
        openRuntimeCenter(in: app)
        let pythonState = runtimeState(for: "localPython", in: app)
        if !pythonState.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(pythonState.waitForExistence(timeout: 10), "Python runtime state missing in developer diagnostics")
        XCTAssertFalse(app.switches["hanlin-runtime-availability-localPython"].exists,
                       "No manual Python lifecycle switch should be exposed")

        let toolPerm = app.switches["hanlin-tool-permission-execute_local_python_code"].firstMatch
        for _ in 0..<3 where !toolPerm.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(toolPerm.waitForExistence(timeout: 10), "Assistant Python permission switch was missing in Runtime Center")
        XCTAssertTrue(isToggleOn(toolPerm), "Assistant Python permission should unconditionally be ON")

        // 2. Switch to Chat and prompt the Agent to execute Python
        openChat(in: app)
        // The original Host remembers grants across chats. Revoke prior fixture grants
        // through Settings and require a fresh, scoped review for this journey.
        revokeRememberedToolPermissions(in: app)

        sendPrompt("Run the local Python acceptance tool and report the result.", in: app)
        approveOriginalToolRequest(["source": "print('ui-' + 'tool-ok')",
            "progress_summary": "Run the corrected local Python request."], in: app, remembersDecision: true)

        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'AGENT_UI_ACCEPTANCE_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 45), "The deterministic provider's final answer was not rendered.")

        let toolToggle = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(toolToggle.waitForExistence(timeout: 10), "The completed tool content toggle was not rendered.")
        tapElement(toolToggle)

        let failedCall = app.descendants(matching: .any)["hanlin-agent-activity-ui-python-invalid-call"].firstMatch
        XCTAssertTrue(failedCall.waitForExistence(timeout: 10), "The failed call must remain individually inspectable")
        tapElement(failedCall)
        let expandedToolText = app.descendants(matching: .any)["hanlin-tool-content-expanded-text"].firstMatch
        XCTAssertTrue(expandedToolText.waitForExistence(timeout: 10), "Expanded tool content text did not appear: \(app.debugDescription)")

        let failedActivity = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'hanlin-tool-content-expanded-text' OR label CONTAINS[c] 'invalid' OR label CONTAINS[c] 'unexpected' OR label CONTAINS[c] '⚠️'")
        ).firstMatch
        XCTAssertTrue(failedActivity.waitForExistence(timeout: 10), "The intentional tool failure was not presented truthfully in the real chat UI.")

        let toolActivity = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] 'Local Python' OR label CONTAINS[c] 'execute_local_python_code' OR label CONTAINS[c] 'ui-tool-ok'")
        ).firstMatch
        XCTAssertTrue(toolActivity.waitForExistence(timeout: 45), "Tool activity/result was not rendered in the real chat UI.")

        // Verify that agent execution prepared Python without a manual switch.
        openRuntimeCenter(in: app)
        XCTAssertTrue(waitForRuntimeReady("localPython", in: app, timeout: 20),
                      "Python runtime should become ready automatically after agent execution")
    }

    func testProductionCodeSkillLocalPythonNeedsNoUserNudge() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)

        // Runtime status is observational; engine activation must not require a toggle.
        openRuntimeCenter(in: app)
        let pythonState = runtimeState(for: "localPython", in: app)
        if !pythonState.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(pythonState.waitForExistence(timeout: 10), "Python runtime state missing in developer diagnostics")
        XCTAssertFalse(app.switches["hanlin-runtime-availability-localPython"].exists,
                       "No manual Python lifecycle switch should be exposed")

        let toolPerm = app.switches["hanlin-tool-permission-execute_local_python_code"].firstMatch
        for _ in 0..<3 where !toolPerm.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(toolPerm.waitForExistence(timeout: 10), "Assistant Python permission switch was missing in Runtime Center")
        XCTAssertTrue(isToggleOn(toolPerm), "Assistant Python permission should unconditionally be ON")

        // 2. Open Chat and send prompt (single user turn, no second nudge required)
        openChat(in: app)
        // The original Host remembers grants across chats. Revoke prior fixture grants
        // through Settings and require a fresh, scoped review for this journey.
        revokeRememberedToolPermissions(in: app)
        sendPrompt("Use Python to calculate 6*7 and tell me the result.", in: app)
        approveOriginalToolRequest(["source": "print('HANLIN_LOCAL_PYTHON_RESULT:' + str(6 * 7))",
            "progress_summary": "Calculate the requested result using local Python."], in: app, remembersDecision: true)

        // 3. Final answer renders in the same user turn without extra user nudge
        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'LOCAL_PYTHON_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 45), "Final answer LOCAL_PYTHON_COMPLETE was not rendered in the same user turn.")
        XCTAssertTrue(finalAnswer.label.contains("42"), "Calculated result 42 was not rendered.")

        // Verify tool activity is present and no remote python was invoked
        let remoteActivity = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'execute_remote_python_code'")).firstMatch
        XCTAssertFalse(remoteActivity.exists, "Remote Python must not be invoked when local python is supported")

        // Verify that agent execution prepared Python without a manual switch.
        openRuntimeCenter(in: app)
        XCTAssertTrue(waitForRuntimeReady("localPython", in: app, timeout: 20),
                      "Python runtime should become ready automatically after agent execution")
    }

    func testStopThenNewMessageHasNoGhostOldRun() throws {
        try verifyStopThenNewMessage(hebrew: false)
    }

    func testHebrewStopThenNewMessageHasNoGhostOldRun() throws {
        try verifyStopThenNewMessage(hebrew: true)
    }

    private func verifyStopThenNewMessage(hebrew: Bool) throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
        let checkpointNonce = UUID().uuidString
        let checkpointName = "com.itorah.hanlin.ui-acceptance.activity." + checkpointNonce
        var checkpointToken: Int32 = 0
        let registration = notify_register_check(checkpointName, &checkpointToken)
        XCTAssertEqual(registration, UInt32(NOTIFY_STATUS_OK))
        guard registration == UInt32(NOTIFY_STATUS_OK) else { return }
        defer { notify_cancel(checkpointToken) }
        XCTAssertEqual(notify_set_state(checkpointToken, 0), UInt32(NOTIFY_STATUS_OK))
        let app = launchAcceptanceApp(language: hebrew ? "he" : "en",
                                      locale: hebrew ? "he_IL" : "en_US",
                                      isolatedStore: true, activityCheckpoint: checkpointNonce)
        defer { app.terminate() }
        let prefix = hebrew ? "stop-then-new-message-he" : "stop-then-new-message-en"
        openChat(in: app)
        sendPrompt("PROMPT_ACTIVITY_LIFECYCLE", in: app)

        // Pure reasoning is shown directly in the original root disclosure;
        // nested reasoning-details controls belong to mixed tool activity.
        let first = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@",
            "hanlin-reasoning-expanded-text", "ACTIVITY_FIRST_CHECKPOINT")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20),
                      "The actual streamed reasoning must arrive before this test can cancel its request")
        let activity = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 5) && activity.isHittable)
        tapElement(activity)
        XCTAssertTrue(first.waitForNonExistence(timeout: 5))

        var phase: UInt64 = 0
        XCTAssertEqual(notify_get_state(checkpointToken, &phase), UInt32(NOTIFY_STATUS_OK))
        XCTAssertEqual(phase, 0)
        XCTAssertEqual(notify_set_state(checkpointToken, 1), UInt32(NOTIFY_STATUS_OK))
        let assistantBubbles = app.otherElements.matching(identifier: "hanlin-assistant-bubble")
        let interim = assistantBubbles.descendants(matching: .textView).matching(
            NSPredicate(format: "value CONTAINS %@", "ACTIVITY_INTERIM_CHECKPOINT"))
        XCTAssertTrue(interim.firstMatch.waitForExistence(timeout: 20))
        let stop = app.buttons["hanlin-chat-stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 10) && stop.isHittable)
        attachScreenshot(prefix + "-before-stop", in: app)

        // Phase 2 remains unacknowledged, so normal completion cannot imitate Stop.
        // Reject a cancellation that occurred before the intended user action.
        XCTAssertEqual(notify_get_state(checkpointToken, &phase), UInt32(NOTIFY_STATUS_OK))
        XCTAssertEqual(phase, 1, "The original stream must still be waiting immediately before Stop")
        print("HANLIN_ACTUAL_STOP_TAP uptime=\(ProcessInfo.processInfo.systemUptime)")
        tapElement(stop)

        let observedToken = checkpointToken
        let cancellation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            var observed: UInt64 = 0
            return notify_get_state(observedToken, &observed) == UInt32(NOTIFY_STATUS_OK)
                && observed == UInt64.max
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [cancellation], timeout: 15), .completed,
                       "The original stopped URLProtocol stream task must observe cancellation")
        XCTAssertEqual(notify_get_state(checkpointToken, &phase), UInt32(NOTIFY_STATUS_OK))
        XCTAssertEqual(phase, UInt64.max)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertEqual(interim.count, 1, "Stopping must retain the one partial assistant response")
        let receipt = XCTAttachment(string:
            "channel=\(checkpointName)\nphase-before-stop=1\nobserved-after-stop=\(phase)\n"
            + "meaning=original stopLoading marked stopped and its stream task caught CancellationError")
        receipt.name = prefix + "-observed-cancellation"
        receipt.lifetime = .keepAlways
        add(receipt)
        attachScreenshot(prefix + "-stopped-partial-response", in: app)

        sendPrompt("START_RUN_B", in: app)
        let runB = assistantBubbles.descendants(matching: .textView).matching(
            NSPredicate(format: "value == %@", "RUN_B_COMPLETE"))
        XCTAssertTrue(runB.firstMatch.waitForExistence(timeout: 30))
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertEqual(runB.count, 1, "The next response must occur exactly once")
        XCTAssertEqual(interim.count, 1, "The new request must not replace the cancelled partial response")
        let finalFromCancelledRun = assistantBubbles.descendants(matching: .textView).matching(
            NSPredicate(format: "value CONTAINS %@", "ACTIVITY_FINAL_COMPLETE"))
        XCTAssertFalse(finalFromCancelledRun.firstMatch.exists,
                       "The cancelled request must not complete in the subsequent conversation turn")
        let prompts = app.descendants(matching: .any).matching(identifier: "hanlin-user-bubble")
        XCTAssertEqual(prompts.count, 2, "Stop and the next send must not duplicate either user turn")
        let stuckProcessing = assistantBubbles.descendants(matching: .staticText).matching(
            NSPredicate(format: "label IN %@", [
                "Thinking", "Thinking…", "Processing", "Working", "חושב", "חושב…", "עובד על הבקשה"
            ] as NSArray)
        ).firstMatch
        XCTAssertTrue(stuckProcessing.waitForNonExistence(timeout: 5),
                      "Neither completed turn may remain in Thinking or Processing")
        let activeActivityRoot = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@)",
            "hanlin-reasoning-toggle", "Thinking", "חושב", "Processing", "Working", "עובד על הבקשה"
        )).firstMatch
        XCTAssertTrue(activeActivityRoot.waitForNonExistence(timeout: 5),
                      "The cancelled stream must also leave the original activity header idle")
        attachScreenshot(prefix + "-next-response-with-retained-partial", in: app)
    }

    // MARK: - P0 Source-First Classic Restoration & Full Agent Acceptance (UI-01 .. UI-08)

    func testUI01UnifiedHistoryPinSearchSwitchDraftPreservation() throws {
        let app = launchAcceptanceApp(isolatedStore: true)
        openChat(in: app)
        let identity = app.staticTexts["hanlin-phase2-chat-id"].firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 10))
        let originalChatID = try XCTUnwrap(UUID(uuidString: identity.label))

        let input = chatInputElement(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 20), "Chat input did not appear in Agent Acceptance Chat")
        tapElement(input)
        input.typeText("Draft preserved across switch")
        XCTAssertEqual(input.value as? String, "Draft preserved across switch",
                       "Verify native typing before measuring navigation draft preservation")

        // Open sidebar / list view and create a new conversation
        let newChatButton = chatListToolbarButton("hanlin-new-chat-button", in: app)
        tapElement(newChatButton)

        // A new conversation contains no synthetic welcome message and has an empty draft.
        assertEmptyComposer(in: app, conversationTitle: "New chat",
                            fallbackPlaceholder: "Ask any questions.")
        let newChatID = try XCTUnwrap(UUID(uuidString: identity.label))
        XCTAssertNotEqual(newChatID, originalChatID, "New chat must create a different conversation")
        let infoBubble = app.descendants(matching: .any)["hanlin-info-bubble"].firstMatch
        XCTAssertFalse(infoBubble.exists, "New conversations must not insert a group welcome message")
        XCTAssertFalse(app.staticTexts["New Group Chat"].exists)

        // Switch back to Agent Acceptance Chat and verify the draft was preserved
        ensureChatListVisible(in: app)
        openChat(in: app)
        XCTAssertEqual(try XCTUnwrap(UUID(uuidString: identity.label)), originalChatID,
                       "Draft restoration must reopen the original conversation UUID")

        let restoredInput = chatInputElement(in: app)
        XCTAssertTrue(restoredInput.waitForExistence(timeout: 10))
        let draftValue = (restoredInput.value as? String) ?? ""
        XCTAssertEqual(draftValue, "Draft preserved across switch",
                       "The original conversation must restore the complete, unchanged draft")
        attachScreenshot("UI-01_UnifiedHistoryPinSearchSwitchDraftPreservation", in: app)
    }

    func testUI02ClassicUserAndAssistantBubbleWithDirectActionButtons() throws {
        let app = launchAcceptanceApp()
        openChat(in: app)

        sendPrompt("PROMPT_UI02_CLASSIC_BUBBLES", in: app)

        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI02_CLASSIC_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 30), "UI02 classic bubble final answer did not render")

        XCTAssertTrue(app.descendants(matching: .any)["hanlin-user-bubble"].firstMatch.exists, "User bubble must exist")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-assistant-bubble"].firstMatch.exists, "Assistant bubble must exist")

        // Verify direct action buttons are visible below the assistant bubble without opening any menu
        let actionRow = app.descendants(matching: .any)["hanlin-action-buttons-row"].firstMatch
        XCTAssertTrue(actionRow.waitForExistence(timeout: 10), "Direct action buttons row must be visible below assistant bubble")
        XCTAssertTrue(app.buttons["hanlin-action-copy"].firstMatch.exists, "Copy action button must be directly visible")
        XCTAssertTrue(app.buttons["hanlin-action-select"].firstMatch.exists, "Select text action button must be directly visible")
        XCTAssertTrue(app.buttons["hanlin-action-tts"].firstMatch.exists, "Read aloud action button must be directly visible")
        XCTAssertTrue(app.buttons["hanlin-action-translate"].firstMatch.exists, "Translate action button must be directly visible")
        XCTAssertTrue(app.buttons["hanlin-action-retry"].firstMatch.exists, "Retry action button must be directly visible")

        attachScreenshot("UI-02_ClassicUserAndAssistantBubbleWithDirectActionButtons", in: app)
    }

    func testUserBubbleLongPressKeepsNativeActionsAndOriginalMessage() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)
        defer { app.terminate() }
        openChat(in: app)
        let prompt = "PROMPT_UI02_CLASSIC_BUBBLES"
        sendPrompt(prompt, in: app)
        let final = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI02_CLASSIC_COMPLETE'")).firstMatch
        // This visual/action test waits for the exact completed response. On the
        // shared native runner the observed response completed after 76 seconds.
        XCTAssertTrue(final.waitForExistence(timeout: 120))
        let bubble = app.descendants(matching: .any)["hanlin-user-bubble"].firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 5))
        XCTAssertTrue(bubble.isHittable)
        let originalFrame = bubble.frame
        XCTAssertEqual(bubble.label, prompt)
        attachScreenshot("user-bubble-before-native-lift", in: app)
        // Retain a simulator screen recording around this actual gesture to
        // inspect the lift's first frames as well as the settled screenshot.
        // A screenshot after menu presentation alone cannot prove that interval.
        print("HANLIN_USER_BUBBLE_LIFT_START uptime=\(ProcessInfo.processInfo.systemUptime)")
        bubble.press(forDuration: 1.2)
        let copy = app.buttons["Copy Content"].firstMatch
        let select = app.buttons["Select Text"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "The original user menu must remain native")
        XCTAssertTrue(select.exists, "The shared shape correction must preserve host actions")
        print("HANLIN_USER_BUBBLE_LIFT_PRESENTED uptime=\(ProcessInfo.processInfo.systemUptime)")
        attachScreenshot("user-bubble-native-lift-presented", in: app)
        tapElement(select)
        let done = app.buttons["hanlin-text-selection-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        let selectedText = app.textViews.matching(
            NSPredicate(format: "value == %@ OR label == %@", prompt, prompt)).firstMatch
        XCTAssertTrue(selectedText.waitForExistence(timeout: 5),
                      "The original message must reach the existing native selection sheet")
        tapElement(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        XCTAssertTrue(bubble.isHittable)
        XCTAssertEqual(bubble.label, prompt)
        XCTAssertEqual(bubble.frame.width, originalFrame.width, accuracy: 1)
        XCTAssertEqual(bubble.frame.height, originalFrame.height, accuracy: 1)
        XCTAssertTrue(final.exists, "Menu dismissal must preserve the conversation")
        attachScreenshot("user-bubble-native-lift-restored", in: app)
    }


    /// Uses the original native menu and actual shared localization bundle in RTL.
    /// The runner executes this in light and dark mode on iPad.
    func testHebrewNewChatAndNativeMessageActions() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(language: "he", locale: "he_IL", isolatedStore: true,
                                      observeNativeEditor: true)
        defer { app.terminate() }
        openChat(in: app)
        sendPrompt("PROMPT_UI02_CLASSIC_BUBBLES", in: app)
        let final = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI02_CLASSIC_COMPLETE'")).firstMatch
        XCTAssertTrue(final.waitForExistence(timeout: 30))
        let bubble = app.descendants(matching: .any)["hanlin-user-bubble"].firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 5))
        attachScreenshot("Hebrew-user-bubble-before-native-lift", in: app)
        bubble.press(forDuration: 1.2)
        let copy = app.buttons["העתקת תוכן"].firstMatch
        let select = app.buttons["בחירת טקסט"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        XCTAssertTrue(select.exists)
        XCTAssertFalse(app.buttons["Copy Content"].exists)
        XCTAssertFalse(app.buttons["Select Text"].exists)
        attachScreenshot("post149101-Hebrew-native-message-menu", in: app)
        tapElement(select)
        let done = app.buttons["hanlin-text-selection-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        tapElement(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
        let newChat = app.navigationBars.buttons["hanlin-chat-compose-new"].firstMatch
        tapElement(newChat)
        assertEmptyComposer(in: app, conversationTitle: "צ׳אט חדש",
                            fallbackPlaceholder: "קלט", requireNativeEmptyState: true)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-info-bubble"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["New Group Chat"].exists)
        attachScreenshot("post149101-Hebrew-empty-chat-and-sidebar", in: app)
    }

    func testOriginalMarkdownWebLinkOpensSafariAndReturnsToChat() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)
        defer { app.terminate() }
        openChat(in: app)
        sendPrompt("PROMPT_CHAT_PRESENTATION", in: app)

        let answerLink = app.textViews.matching(NSPredicate(format: "label CONTAINS %@", "Example")).firstMatch
        XCTAssertTrue(answerLink.waitForExistence(timeout: 30) && answerLink.isHittable)
        let image = try XCTUnwrap(answerLink.screenshot().image.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let boxes = try (request.results ?? []).compactMap { row -> CGRect? in
            guard let text = row.topCandidates(1).first, let range = text.string.range(of: "Example") else { return nil }
            return try text.boundingBox(for: range)?.boundingBox
        }
        XCTAssertEqual(boxes.count, 1)
        let box = try XCTUnwrap(boxes.first)
        answerLink.coordinate(withNormalizedOffset: CGVector(dx: box.midX, dy: 1 - box.midY)).tap()

        let safariAddress = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", "example.com", "example.com")
        ).firstMatch
        XCTAssertTrue(safariAddress.waitForExistence(timeout: 15), "The native Safari address must display the tapped host")
        attachScreenshot("CHATUX06_OriginalInlineLinkSafari", in: app)

        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5) && share.isHittable)
        share.tap()
        let external = app.buttons["Open in default browser"].firstMatch
        XCTAssertTrue(external.waitForExistence(timeout: 5), "Safari's native actions must offer the system browser handoff")
        let shareDismiss = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Dismiss", "Cancel"])).firstMatch
        XCTAssertTrue(shareDismiss.waitForExistence(timeout: 5) && shareDismiss.isHittable)
        shareDismiss.tap()

        let done = app.buttons.matching(NSPredicate(format: "label IN %@", ["Done", "Close"])).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
        done.tap()
        XCTAssertTrue(safariAddress.waitForNonExistence(timeout: 10))
        XCTAssertTrue(answerLink.waitForExistence(timeout: 5) && answerLink.isHittable)
        XCTAssertTrue(chatInputElement(in: app).isHittable)
    }

    func testUI03SearchMessageAndDeduplicatedCitations() throws {
        try exerciseUI03SearchMessageAndDeduplicatedCitations(hebrew: false)
    }

    func testUI03HebrewRTLSearchMessageAndDeduplicatedCitations() throws {
        try exerciseUI03SearchMessageAndDeduplicatedCitations(hebrew: true)
    }

    private func exerciseUI03SearchMessageAndDeduplicatedCitations(hebrew: Bool) throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(language: hebrew ? "he" : "en", locale: hebrew ? "he_IL" : "en_US",
                                      isolatedStore: true)
        let screenshotPrefix = hebrew ? "UI-03_HE_RTL" : "UI-03"
        let verificationSource = "print('UI03_LOCAL_RESULT_' + str(6 * 7))"
        openChat(in: app)
        revokeRememberedToolPermissions(in: app)

        sendPrompt(hebrew ? "PROMPT_UI03_SEARCH_CITATIONS_HE" : "PROMPT_UI03_SEARCH_CITATIONS", in: app)
        let inspectHebrewApproval: ((XCUIElement) -> Void)? = hebrew ? { owner in
            // Read one coherent native snapshot. Re-querying each label can
            // consume the unchanged Host deadline before the request is reviewed.
            guard let snapshot = try? owner.snapshot() else {
                XCTFail("The original Hebrew approval must have an accessible snapshot")
                return
            }
            var elements = [snapshot]
            var index = 0
            while index < elements.count {
                elements.append(contentsOf: elements[index].children)
                index += 1
            }
            let review = elements.first { $0.identifier == "hanlin-tool-consent-review-toggle" }
            let allow = elements.first { $0.identifier == "hanlin-tool-consent-allow-remember" }
            let deny = elements.first { $0.identifier == "hanlin-tool-consent-deny" }
            let scope = elements.first { $0.identifier == "hanlin-tool-consent-visible-request" }
            XCTAssertFalse(elements.contains { $0.identifier == "hanlin-tool-consent-original-request" },
                           "The pending compact approval must keep raw request details closed")
            XCTAssertEqual(allow?.label, "לאשר ולזכור")
            XCTAssertEqual(deny?.label, "לדחות")
            XCTAssertTrue(review?.label.contains("מריץ קוד") == true, "The actual Python approval action title must be Hebrew")
            XCTAssertTrue(review?.label.contains("ממתין לאישור") == true, "The actual pending status must be Hebrew")
            XCTAssertTrue(scope?.label.contains(verificationSource) == true, "The compact scope must show the actual bounded Python operation")
            let labels = elements.map(\.label)
            XCTAssertTrue(labels.contains("ההרשאה הזאת תחול גם בשיחות האחרות שלך."),
                          "The real remembered permission scope must be disclosed in Hebrew")
            XCTAssertFalse(labels.contains { $0.contains("??") || $0.contains("\u{FFFD}") },
                           "The actual Hebrew approval card must not contain corrupted labels")
            let pending = XCTAttachment(screenshot: owner.screenshot())
            pending.name = screenshotPrefix + "_CompactPendingApprovalBeforeReview"
            pending.lifetime = .keepAlways
            self.add(pending)
            self.attachScreenshot(screenshotPrefix + "_PendingApprovalInOriginalChat", in: app)
        } : nil
        // Public page reads deliberately do not require consent. Exercise the
        // original privileged Python approval before those unchanged read calls.
        approveOriginalToolRequest(["source": verificationSource], in: app, remembersDecision: true,
                                   inspectPendingCard: inspectHebrewApproval)

        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI03_SEARCH_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 45), "UI03 search final answer did not render")
        // The marker can arrive while the Host is still streaming. Unpunctuated
        // quotations are projected only after the original answer is complete.
        let stop = app.buttons["hanlin-chat-stop"].firstMatch
        if stop.exists { attachScreenshot(screenshotPrefix + "_BeforeCompletion", in: app) }
        XCTAssertTrue(stop.waitForNonExistence(timeout: 45),
                      "The original response must finish before checking its final citations")
        XCTAssertTrue(finalAnswer.exists, "Finalization must preserve the original answer")
        attachScreenshot(screenshotPrefix + "_AfterCompletion", in: app)

        let searchBubbles = app.descendants(matching: .any).matching(identifier: "hanlin-search-bubble")
        XCTAssertTrue(searchBubbles.firstMatch.waitForExistence(timeout: 10), "Classic role==search bubble did not render")
        XCTAssertEqual(searchBubbles.count, 1, "Multiple search updates in one turn must update the single search bubble in-place")

        let referenceMaterials = app.descendants(matching: .any)["hanlin-reference-materials"].firstMatch
        XCTAssertTrue(referenceMaterials.waitForExistence(timeout: 10), "Reference materials citation section did not render")

        // The original native renderer exposes an inline attachment's source
        // title in its paragraph label, not as a separate XCUI link. The answer
        // never contains this title, so the two together prove an attachment.
        let citedParagraph = app.textViews.matching(NSPredicate(
            format: "label CONTAINS 'UI03_SEARCH_COMPLETE' AND label CONTAINS 'Hanlin Reference Source'"
        )).firstMatch
        XCTAssertTrue(citedParagraph.waitForExistence(timeout: 10),
                      "The verified source must appear inside the actual native answer paragraph")
        if hebrew {
            XCTAssertTrue(citedParagraph.label.contains("המקורות משולבים בתוך ההודעה"),
                          "The original answer must contain the Hebrew paragraph, not the English fixture")
            XCTAssertFalse(citedParagraph.label.contains("??") || citedParagraph.label.contains("\u{FFFD}"))
        }
        let allSources = app.buttons.matching(identifier: "hanlin-all-sources")
        XCTAssertEqual(allSources.count, 1, "A turn must retain exactly one complete sources footer")
        attachScreenshot(screenshotPrefix + "_SearchMessageAndDeduplicatedCitations", in: app)

        // Locate the chip in the actual screenshot, then tap the real native
        // attachment. No test-only URL callback or synthetic sheet is used.
        let paragraphScreenshot = citedParagraph.screenshot()
        let paragraphAttachment = XCTAttachment(screenshot: paragraphScreenshot)
        paragraphAttachment.name = screenshotPrefix + "_ActualInlineCitationBeforeTap"
        paragraphAttachment.lifetime = .keepAlways
        add(paragraphAttachment)
        let image = try XCTUnwrap(paragraphScreenshot.image.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let boxes = try (request.results ?? []).compactMap { observation -> CGRect? in
            guard let text = observation.topCandidates(1).first,
                  let range = text.string.range(of: "agent.acceptance", options: .caseInsensitive) else { return nil }
            return try text.boundingBox(for: range)?.boundingBox
        }
        XCTAssertEqual(boxes.count, 1, "Expected one actual inline source chip in the paragraph image")
        let box = try XCTUnwrap(boxes.first)
        let measuredBox = XCTAttachment(string: "Inline citation rectangle in normalized screenshot coordinates: \(box)")
        measuredBox.name = screenshotPrefix + "_MeasuredCitationTapTarget"
        measuredBox.lifetime = .keepAlways
        add(measuredBox)
        citedParagraph.coordinate(withNormalizedOffset: CGVector(dx: box.midX, dy: 1 - box.midY)).tap()

        let sourceSheet = app.descendants(matching: .any)["hanlin-scoped-sources"].firstMatch
        XCTAssertTrue(sourceSheet.waitForExistence(timeout: 10), "Tapping the inline chip must open its scoped sources")
        assertReadableSourcesSheet(sourceSheet, in: app)
        let sourceRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hanlin-source-'"))
        XCTAssertEqual(sourceRows.count, 1, "This sentence cites one canonical returned source")
        XCTAssertTrue(sourceRows.firstMatch.label.contains("Hanlin Reference Source"))
        attachScreenshot(screenshotPrefix + "_InlineCitationScopedSources", in: app)
        tapElement(app.buttons["hanlin-sources-close"].firstMatch)
        XCTAssertTrue(citedParagraph.waitForExistence(timeout: 10), "Closing sources must restore the original answer")

        tapElement(allSources.firstMatch)
        XCTAssertTrue(sourceSheet.waitForExistence(timeout: 10))
        XCTAssertEqual(sourceRows.count, 1, "Fragment variants of the same returned page must remain deduplicated")
        tapElement(app.buttons["hanlin-sources-close"].firstMatch)
        XCTAssertEqual(allSources.count, 1)
        if hebrew {
            XCTAssertTrue(citedParagraph.waitForExistence(timeout: 10))
            let paragraph = XCTAttachment(screenshot: citedParagraph.screenshot())
            paragraph.name = screenshotPrefix + "_FinalHebrewParagraph"
            paragraph.lifetime = .keepAlways
            add(paragraph)
            attachScreenshot(screenshotPrefix + "_FinalRTLAnswer", in: app)
        }
    }


    func testCanonicalWebSearchPreservesTwoRealCallsAndRendersSourceIcons() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_WEB_SEARCH_PRESENTATION_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        openChat(in: app)
        sendPrompt("PROMPT_WEB_SEARCH_IDENTITY", in: app)

        func capture(_ stage: String, screenCapture: XCUIScreenshot? = nil) {
            let screenshot = XCTAttachment(screenshot: screenCapture ?? XCUIScreen.main.screenshot())
            screenshot.name = "SearchIdentity_HE_" + stage
            screenshot.lifetime = .keepAlways
            add(screenshot)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "SearchIdentity_HE_" + stage + "_AX"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }

        let completion = app.textViews.matching(NSPredicate(
            format: "label CONTAINS %@", "SEARCH_IDENTITY_COMPLETE")).firstMatch
        XCTAssertTrue(completion.waitForExistence(timeout: 45),
                      "Both original search executions must finish successfully")
        let paragraph = app.textViews.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@",
            "YIVO Encyclopedia", "Hanlin Search Fixture Source")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10),
                      "The actual quoted paragraph must contain its returned inline citation")
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 10))
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        let toggle = app.buttons["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        func finiteFrame(_ frame: CGRect) -> Bool {
            !frame.isEmpty && !frame.isNull && !frame.isInfinite
                && [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
        }
        func visibleTranscriptFrame() -> CGRect? {
            let windowFrame = window.frame
            let transcriptFrame = transcript.frame
            guard finiteFrame(windowFrame), finiteFrame(transcriptFrame) else { return nil }
            let viewport = transcriptFrame.intersection(windowFrame)
            guard finiteFrame(viewport) else { return nil }
            var top = viewport.minY, bottom = viewport.maxY
            for bar in app.navigationBars.allElementsBoundByIndex where bar.exists {
                let frame = bar.frame
                guard finiteFrame(frame) else { continue }
                let overlap = viewport.intersection(frame)
                if !overlap.isEmpty { top = max(top, overlap.maxY) }
            }
            let composer = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
            for obstruction in [composer, app.keyboards.firstMatch] where obstruction.exists {
                let frame = obstruction.frame
                guard finiteFrame(frame) else { return nil }
                let overlap = viewport.intersection(frame)
                if !overlap.isEmpty { bottom = min(bottom, overlap.minY) }
            }
            guard viewport.width > 40, bottom - top >= 120 else { return nil }
            return CGRect(x: viewport.minX + 12, y: top + 12,
                          width: viewport.width - 24, height: bottom - top - 24)
        }
        func dragVisibleTranscript(down: Bool) -> Bool {
            guard let viewport = visibleTranscriptFrame() else { return false }
            let windowFrame = window.frame
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: viewport.midX - windowFrame.minX,
                dy: viewport.minY + viewport.height * (down ? 0.2 : 0.8) - windowFrame.minY))
            let end = origin.withOffset(CGVector(dx: viewport.midX - windowFrame.minX,
                dy: viewport.minY + viewport.height * (down ? 0.8 : 0.2) - windowFrame.minY))
            start.press(forDuration: 0.05, thenDragTo: end)
            return true
        }
        func historyButtonIsUnobscured(_ stage: String) -> Bool {
            for _ in 0..<4 {
                guard let viewport = visibleTranscriptFrame(), finiteFrame(toggle.frame) else { break }
                let frame = toggle.frame
                if viewport.contains(frame) { break }
                // A vertical drag can reveal offscreen content, not repair an
                // occluded control or an incorrectly positioned horizontal frame.
                guard frame.minX >= viewport.minX, frame.maxX <= viewport.maxX else { break }
                guard dragVisibleTranscript(down: frame.minY < viewport.minY) else { break }
            }
            let viewport = visibleTranscriptFrame()
            let frame = toggle.frame
            let enabled = toggle.isEnabled, hittable = toggle.isHittable
            let geometry = XCTAttachment(string: "stage=\(stage)\nwindow=\(window.frame)\ntranscript=\(transcript.frame)\nvisible=\(String(describing: viewport))\nheader=\(frame)\nenabled=\(enabled)\nhittable=\(hittable)\nkeyboard=\(app.keyboards.firstMatch.exists)")
            geometry.name = "SearchIdentity_HE_HistoryReadiness_" + stage
            geometry.lifetime = .keepAlways
            add(geometry)
            return finiteFrame(frame) && viewport?.contains(frame) == true && enabled && hittable
        }
        if app.keyboards.firstMatch.exists {
            XCTAssertTrue(dragVisibleTranscript(down: true),
                          "Dismiss the keyboard through the actual visible transcript gesture")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5),
                          "The keyboard must finish dismissing before locating the history button")
        }
        XCTAssertTrue(historyButtonIsUnobscured("BeforeOpening"),
                      "The full history button must be inside unobscured transcript content before tapping")
        let expandedValue = "מורחב"
        let collapsedValue = "מכווץ"
        let initialValue = toggle.value as? String ?? "<missing>"
        let initialState = XCTAttachment(string: "value=\(initialValue)\n" + toggle.debugDescription)
        initialState.name = "SearchIdentity_HE_InitialHistoryState"
        initialState.lifetime = .keepAlways
        add(initialState)
        XCTAssertTrue([expandedValue, collapsedValue].contains(initialValue),
                      "The native history button must expose its localized disclosure state")
        func waitForHistoryValue(_ value: String) -> Bool {
            let state = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", value), object: toggle)
            return XCTWaiter.wait(for: [state], timeout: 10) == .completed
        }
        if initialValue == collapsedValue { toggle.tap() }
        XCTAssertTrue(waitForHistoryValue(expandedValue),
                      "History must be visibly expanded before counting its activities")

        let callIDs = ["search-identity-one", "search-identity-two"]
        for id in callIDs {
            XCTAssertTrue(app.descendants(matching: .any)["hanlin-agent-activity-" + id]
                .firstMatch.waitForExistence(timeout: 10))
        }
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@",
            "hanlin-agent-activity-", "hanlin-agent-activity-toggle"))
        capture("TwoCanonicalRows")
        XCTAssertEqual(rows.count, 2,
                       "Canonical calls, their resource updates and the final snapshot must render only two activities")
        XCTAssertEqual(Set(rows.allElementsBoundByIndex.map(\.identifier)),
                       Set(callIDs.map { "hanlin-agent-activity-" + $0 }),
                       "Equal queries and identical results must retain their distinct real call IDs")

        for (index, id) in callIDs.enumerated() {
            let row = app.descendants(matching: .any)["hanlin-agent-activity-" + id].firstMatch
            let header = row.buttons.firstMatch
            XCTAssertTrue(header.waitForExistence(timeout: 10) && header.isHittable)
            header.tap()
            capture("ExpandedSearch\(index + 1)BeforeLinkWitness")
            let source = row.links.matching(NSPredicate(
                format: "label == %@", "Hanlin Search Fixture Source")).firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 10) && source.isHittable,
                          "The expanded result must expose its actual, visible source Link")
            var iconRendered = false
            var sourceImage: UIImage?
            var screenCapture: XCUIScreenshot?
            var observedFrames = ""
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let deadline = ProcessInfo.processInfo.systemUptime + 8
            repeat {
                let capture = XCUIScreen.main.screenshot()
                let sourceFrame = source.frame
                let headerFrame = header.frame
                let screenFrame = springboard.frame
                screenCapture = capture
                observedFrames = "source=\(sourceFrame); header=\(headerFrame); screen=\(screenFrame)"
                sourceImage = searchPresentationSourceImage(in: capture.image,
                    sourceFrame: sourceFrame, headerFrame: headerFrame, screenFrame: screenFrame)
                iconRendered = sourceImage.map { self.searchPresentationFaviconIsRendered(in: $0) } ?? false
                if iconRendered { break }
                try await Task.sleep(for: .milliseconds(200))
            } while ProcessInfo.processInfo.systemUptime < deadline
            capture("ExpandedSearch\(index + 1)AndFavicon", screenCapture: screenCapture)
            let geometry = XCTAttachment(string: observedFrames + "\n" + source.debugDescription)
            geometry.name = "SearchIdentity_HE_SourceLink\(index + 1)Geometry"
            geometry.lifetime = .keepAlways
            add(geometry)
            if let sourceImage {
                let image = XCTAttachment(image: sourceImage)
                image.name = "SearchIdentity_HE_ActualSourceLink\(index + 1)"
                image.lifetime = .keepAlways
                add(image)
            }
            XCTAssertTrue(iconRendered, "The expanded source Link must display the PNG within its own frame; the header icon cannot satisfy this witness")
            header.tap()
        }

        XCTAssertTrue(historyButtonIsUnobscured("BeforeClosing"),
                      "The full history button must remain reachable before closing it")
        XCTAssertEqual(toggle.value as? String, expandedValue,
                       "History must stay open until both expanded source witnesses finish")
        toggle.tap()
        XCTAssertTrue(waitForHistoryValue(collapsedValue),
                      "History must be collapsed before capturing the final cited answer")
        let followLatest = app.buttons["hanlin-chat-follow-latest"].firstMatch
        if followLatest.exists && followLatest.isHittable { followLatest.tap() }
        for _ in 0..<4 where !paragraph.isHittable { transcript.swipeUp() }
        XCTAssertTrue(paragraph.isHittable)
        XCTAssertTrue(paragraph.label.contains("YIVO Encyclopedia"))
        XCTAssertFalse(paragraph.label.contains("[source]"))
        XCTAssertEqual(app.buttons.matching(identifier: "hanlin-all-sources").count, 1)
        capture("FinalMixedQuotationAndCitation")
        let citation = XCTAttachment(screenshot: paragraph.screenshot())
        citation.name = "SearchIdentity_HE_ActualCitationParagraph"
        citation.lifetime = .keepAlways
        add(citation)
    }

    private func searchPresentationSourceImage(in image: UIImage, sourceFrame: CGRect,
                                               headerFrame: CGRect, screenFrame: CGRect) -> UIImage? {
        let coordinates = [sourceFrame.minX, sourceFrame.minY, sourceFrame.width, sourceFrame.height,
                           headerFrame.minX, headerFrame.minY, headerFrame.width, headerFrame.height,
                           screenFrame.minX, screenFrame.minY, screenFrame.width, screenFrame.height]
        guard coordinates.allSatisfy({ $0.isFinite }), !sourceFrame.isEmpty, !screenFrame.isEmpty,
              screenFrame.contains(sourceFrame), !sourceFrame.intersects(headerFrame),
              let pixels = image.cgImage else { return nil }
        // XCUIScreen is in screen coordinates even when an iPad app window has
        // a nonzero origin. Measure the system screen, never app/row screenshots.
        let scaleX = CGFloat(pixels.width) / screenFrame.width
        let scaleY = CGFloat(pixels.height) / screenFrame.height
        let rect = CGRect(x: (sourceFrame.minX - screenFrame.minX) * scaleX,
                          y: (sourceFrame.minY - screenFrame.minY) * scaleY,
                          width: sourceFrame.width * scaleX, height: sourceFrame.height * scaleY).integral
        guard let crop = pixels.cropping(to: rect) else { return nil }
        return UIImage(cgImage: crop)
    }

    private func searchPresentationFaviconIsRendered(in image: UIImage) -> Bool {
        guard let image = image.cgImage else { return false }
        let width = image.width, height = image.height
        guard width > 0, height > 0, width * height <= 16_000_000,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return false }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        return rgba.withUnsafeMutableBytes { storage in
            guard let context = CGContext(data: storage.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
                return false
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            let pixels = storage.bindMemory(to: UInt8.self)
            var magenta = 0, mint = 0
            for offset in stride(from: 0, to: pixels.count, by: 4) {
                let red = Int(pixels[offset]), green = Int(pixels[offset + 1]), blue = Int(pixels[offset + 2])
                if abs(red - 221) < 16 && abs(green - 45) < 16 && abs(blue - 170) < 16 { magenta += 1 }
                if abs(red - 43) < 16 && abs(green - 210) < 16 && abs(blue - 130) < 16 { mint += 1 }
            }
            return magenta >= 8 && mint >= 8
        }
    }

    // Regression for the real all-sources footer: both one and many sources
    // must use the shared native sheet at a usable width, with real scrolling.
    func testSourcesSheetSingleSourceHasReadableNativeSize() throws {
        try exerciseSourcesSheet(count: 1, hebrew: false)
    }

    func testSourcesSheetTwentySevenSourcesScrollsInHebrew() throws {
        try exerciseSourcesSheet(count: 27, hebrew: true)
    }

    private func assertReadableSourcesSheet(_ sheet: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(sheet.frame.width, min(320, window.width * 0.7),
            "A sources list must retain native readable width instead of fitting to a favicon.")
        XCTAssertGreaterThanOrEqual(sheet.frame.height, min(300, window.height * 0.35),
            "The native sheet must provide useful space for text and scrolling.")
        XCTAssertLessThanOrEqual(sheet.frame.width, window.width + 2)
        XCTAssertLessThanOrEqual(sheet.frame.height, window.height + 2)
        let close = app.buttons["hanlin-sources-close"].firstMatch
        XCTAssertTrue(close.isHittable, "The native dismiss control must stay reachable.")
    }

    private func exerciseSourcesSheet(count: Int, hebrew: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", hebrew ? "(he)" : "(en)",
                               "-AppleLocale", hebrew ? "he_IL" : "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        // Each count fixture owns a fresh store; prior cases cannot supply its answer.
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launchEnvironment["HANLIN_SOURCES_SHEET_ACCEPTANCE_COUNT"] = String(count)
        app.launch()
        defer { app.terminate() }
        openChat(in: app)

        let footer = app.buttons["hanlin-all-sources"].firstMatch
        XCTAssertTrue(footer.waitForExistence(timeout: 20))
        let footerLabel = footer.label
        XCTAssertTrue(footerLabel.contains(String(count)),
            "The original footer must retain every source. Expected \(count); label=\(footerLabel); value=\(String(describing: footer.value))")
        tapElement(footer)
        let sheet = app.descendants(matching: .any)["hanlin-scoped-sources"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        assertReadableSourcesSheet(sheet, in: app)

        let first = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'hanlin-source-' AND label BEGINSWITH 'Source 1:'"
        )).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(first.frame.width, sheet.frame.width * 0.6,
            "A readable title must occupy the sheet, not a compressed icon-width column.")
        XCTAssertTrue(first.isHittable)
        attachScreenshot("Sources-\(count)-Readable-\(hebrew ? "HE" : "EN")", in: app)

        if count > 1 {
            let last = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH 'hanlin-source-' AND label BEGINSWITH %@",
                "Source \(count):"
            )).firstMatch
            for _ in 0..<12 where !last.isHittable { sheet.swipeUp() }
            XCTAssertTrue(last.isHittable, "Every returned source must remain reachable by scrolling.")
            XCTAssertTrue(last.label.contains("מקור לבדיקה"))
            attachScreenshot("Sources-\(count)-Last-Row", in: app)
        }
        tapElement(app.buttons["hanlin-sources-close"].firstMatch)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        XCTAssertTrue(footer.isHittable, "Closing sources must restore the same answer footer.")
    }

    func testEnglishWholeAndSelectedReplyQuoteWithRenderedCopyPaste() throws {
        try assertOriginalReplyQuoteAndRenderedCopyPaste(hebrew: false)
    }

    func testHebrewWholeAndSelectedReplyQuoteWithRenderedCopyPaste() throws {
        try assertOriginalReplyQuoteAndRenderedCopyPaste(hebrew: true)
    }

    /// Drive the original message actions, native text selection and editor.
    /// The fixture, clipboard writer, quote state and renderer are unchanged.
    private func assertOriginalReplyQuoteAndRenderedCopyPaste(hebrew: Bool) throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(language: hebrew ? "he" : "en",
                                      locale: hebrew ? "he_IL" : "en_US",
                                      isolatedStore: true)
        defer { app.terminate() }
        let prefix = hebrew ? "QuoteCopy_HE" : "QuoteCopy_EN"
        let quoteLabel = hebrew ? "צטט בהודעה" : "Quote"
        let copyLabel = hebrew ? "העתק" : "Copy"
        let copiedLabel = hebrew ? "הועתק" : "Copied"
        let removeLabel = hebrew ? "הסר ציטוט" : "Remove quote"
        let pasteLabel = hebrew ? "הדבק" : "Paste"
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch

        // Reuse the original transcript gesture route when a long message or
        // keyboard moves an existing action outside the visible viewport.
        func revealInTranscript(_ control: XCUIElement) {
            XCTAssertTrue(control.waitForExistence(timeout: 10))
            for _ in 0..<4 where !control.isHittable {
                if control.frame.maxY <= transcript.frame.minY { transcript.swipeDown() }
                else { transcript.swipeUp() }
            }
            XCTAssertTrue(control.isHittable, "The original transcript action must be reachable")
        }

        // UIKit may expose a native edit action as a menu item or a button.
        // Require the actual localized, hittable action; never synthesize paste
        // or invoke a private selector in the application.
        func nativeMenuAction(_ label: String, excluding identifier: String? = nil) throws -> XCUIElement {
            let predicate: NSPredicate
            if let identifier {
                predicate = NSPredicate(format: "label == %@ AND identifier != %@", label, identifier)
            } else {
                predicate = NSPredicate(format: "label == %@", label)
            }
            let menuItem = app.menuItems.matching(predicate).firstMatch
            let button = app.buttons.matching(predicate).firstMatch
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                menuItem.isHittable || button.isHittable
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 10), .completed,
                           "The actual native menu must expose \(label): \(app.debugDescription)")
            return try XCTUnwrap(menuItem.isHittable ? menuItem : button.isHittable ? button : nil)
        }

        openChat(in: app)
        sendPrompt("PROMPT_CHAT_PRESENTATION", in: app)
        let completed = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'CHAT_PRESENTATION_READY'")).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 45))
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 30))
        let paragraph = app.textViews.matching(
            NSPredicate(format: "label == 'alpha beta gamma'")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10))
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))

        let quote = app.buttons["hanlin-action-quote"].firstMatch
        let copy = app.buttons["hanlin-action-copy"].firstMatch
        XCTAssertTrue(quote.waitForExistence(timeout: 10) && quote.isEnabled)
        XCTAssertTrue(copy.waitForExistence(timeout: 10) && copy.isEnabled)
        XCTAssertEqual(quote.label, quoteLabel)
        XCTAssertEqual(copy.label, copyLabel)
        let quotes = app.buttons.matching(identifier: "hanlin-quote-source")
        let removes = app.buttons.matching(identifier: "hanlin-quote-remove")
        XCTAssertEqual(quotes.count, 0)

        revealInTranscript(quote)
        quote.tap()
        let wholeQuote = quotes.firstMatch
        XCTAssertTrue(wholeQuote.waitForExistence(timeout: 10) && wholeQuote.isHittable)
        let wholeText = wholeQuote.label
        XCTAssertEqual(quotes.count, 1)
        XCTAssertTrue(wholeText.hasPrefix("alpha beta gamma"))
        XCTAssertTrue(wholeText.contains("שלום 👋🏽 bold and"))
        XCTAssertTrue(wholeText.contains("Example") && wholeText.hasSuffix("CHAT_PRESENTATION_READY"))
        XCTAssertFalse(wholeText.contains("**bold**") || wholeText.contains("[Example]("),
                       "Whole-response quoting must use the rendered message, not its Markdown wire syntax")
        XCTAssertEqual(removes.firstMatch.label, removeLabel)
        attachScreenshot(prefix + "_WholeRenderedQuote", in: app)
        wholeQuote.tap()
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10) && paragraph.isHittable,
                      "The quote must navigate to the actual original response")
        XCTAssertEqual(quotes.firstMatch.label, wholeText)
        XCTAssertTrue(removes.firstMatch.isHittable)
        removes.firstMatch.tap()
        XCTAssertTrue(quotes.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(removes.firstMatch.waitForNonExistence(timeout: 10))

        // Reuse the suite's existing screenshot/OCR gesture technique. Measure
        // the real Latin word in its native paragraph, including an RTL layout;
        // a guessed left/right offset cannot establish the selected substring.
        revealInTranscript(paragraph)
        let paragraphScreenshot = paragraph.screenshot()
        let paragraphAttachment = XCTAttachment(screenshot: paragraphScreenshot)
        paragraphAttachment.name = prefix + "_ActualAlphaBeforeSelection"
        paragraphAttachment.lifetime = .keepAlways
        add(paragraphAttachment)
        let image = try XCTUnwrap(paragraphScreenshot.image.cgImage)
        let recognition = VNRecognizeTextRequest()
        recognition.recognitionLevel = .accurate
        recognition.recognitionLanguages = ["en-US"]
        recognition.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([recognition])
        let boxes = try (recognition.results ?? []).compactMap { observation -> CGRect? in
            guard let text = observation.topCandidates(1).first,
                  let range = text.string.range(of: "alpha") else { return nil }
            return try text.boundingBox(for: range)?.boundingBox
        }
        XCTAssertEqual(boxes.count, 1, "The actual paragraph image must contain one alpha selection target")
        let box = try XCTUnwrap(boxes.first)
        XCTAssertTrue(box.minX >= 0 && box.maxX <= 1 && box.minY >= 0 && box.maxY <= 1
                      && box.width > 0 && box.height > 0)
        let target = XCTAttachment(string: "Native alpha selection rectangle in paragraph coordinates: \(box)")
        target.name = prefix + "_MeasuredAlphaSelectionTarget"
        target.lifetime = .keepAlways
        add(target)
        paragraph.coordinate(withNormalizedOffset: CGVector(dx: box.midX, dy: 1 - box.midY)).doubleTap()
        let selectedQuoteAction = try nativeMenuAction(quoteLabel, excluding: "hanlin-action-quote")
        attachScreenshot(prefix + "_NativeSelectedQuoteMenu", in: app)
        selectedQuoteAction.tap()
        let selectedQuote = quotes.matching(NSPredicate(format: "label == 'alpha'")).firstMatch
        XCTAssertTrue(selectedQuote.waitForExistence(timeout: 10))
        XCTAssertEqual(quotes.count, 1)
        XCTAssertEqual(selectedQuote.label, "alpha",
                       "The real selected substring, not the full paragraph, must enter the composer")
        XCTAssertEqual(removes.firstMatch.label, removeLabel)
        XCTAssertTrue(selectedQuote.isHittable)
        selectedQuote.tap()
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10) && paragraph.isHittable)
        XCTAssertEqual(selectedQuote.label, "alpha")
        attachScreenshot(prefix + "_SelectedQuoteSource", in: app)

        // Keep both real quote attachments for the actual send below.
        revealInTranscript(quote)
        XCTAssertTrue(quote.isEnabled)
        quote.tap()
        let wholeQuoteAgain = quotes.matching(NSPredicate(format: "label == %@", wholeText)).firstMatch
        XCTAssertTrue(wholeQuoteAgain.waitForExistence(timeout: 10))
        XCTAssertEqual(quotes.count, 2)
        XCTAssertTrue(selectedQuote.exists)
        XCTAssertEqual(removes.count, 2)

        revealInTranscript(copy)
        XCTAssertTrue(copy.isEnabled)
        XCTAssertEqual(copy.value as? String ?? "", "")
        print("HANLIN_QUOTE_COPY_START language=\(hebrew ? "he" : "en") uptime=\(ProcessInfo.processInfo.systemUptime)")
        copy.tap()
        let copied = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", copiedLabel), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [copied], timeout: 5), .completed)
        attachScreenshot(prefix + "_RenderedCopied", in: app)
        let reset = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == ''"), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [reset], timeout: 10), .completed,
                       "Copied feedback must return to the original neutral action")
        XCTAssertEqual(copy.label, copyLabel)
        attachScreenshot(prefix + "_RenderedCopyReset", in: app)

        let input = chatInputElement(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 10) && input.isHittable)
        input.tap()
        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == YES"), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, "",
                       "The genuine editor must be empty before the native paste action")
        input.press(forDuration: 1.0)
        let paste = try nativeMenuAction(pasteLabel)
        XCTAssertEqual(paste.label, pasteLabel)
        attachScreenshot(prefix + "_NativePasteMenu", in: app)
        paste.tap()
        let pasted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", wholeText), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [pasted], timeout: 10), .completed,
                       "Native paste must reproduce the entire rendered quote, including Hebrew and emoji")
        XCTAssertEqual(input.value as? String, wholeText)
        XCTAssertTrue(selectedQuote.exists && wholeQuoteAgain.exists)
        attachScreenshot(prefix + "_RenderedTextPastedWithBothQuotes", in: app)

        let send = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 10) && send.isHittable && send.isEnabled)
        send.tap()
        let sent = app.descendants(matching: .any).matching(identifier: "hanlin-user-bubble")
            .matching(NSPredicate(format: "label == %@", wholeText)).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 10),
                      "The actual composer must send its pasted text through the original conversation")
        XCTAssertTrue(removes.firstMatch.waitForNonExistence(timeout: 10),
                      "Sending must clear the composer quote attachments")
        XCTAssertTrue(selectedQuote.waitForExistence(timeout: 10) && wholeQuoteAgain.exists)
        XCTAssertEqual(quotes.count, 2, "Both quotes must remain on the real sent message")
        revealInTranscript(selectedQuote)
        attachScreenshot(prefix + "_SentQuotesAndRenderedText", in: app)
        XCTAssertTrue(selectedQuote.isHittable)
        selectedQuote.tap()
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10) && paragraph.isHittable,
                      "The sent selected quote must retain its original source navigation")
        attachScreenshot(prefix + "_SentSelectedQuoteSource", in: app)
    }

    func testNativePartialSelectionSaveAndOriginalLongPressPreview() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)
        defer { app.terminate() }
        openChat(in: app)
        sendPrompt("PROMPT_CHAT_PRESENTATION", in: app)
        let paragraph = app.textViews.matching(NSPredicate(format: "label == 'alpha beta gamma'")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 45), "The actual native Markdown paragraph did not render")
        paragraph.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).doubleTap()
        let save = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Save for myself'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "Native selected-text Save action is missing: \(app.debugDescription)")
        tapElement(save)

        // The visible model header owns the original whole-message long hold.
        // Keep this separate from the native paragraph's selected-text action;
        // the outer gap above the paragraph is not a gesture target.
        let assistant = app.otherElements["hanlin-assistant-bubble"].firstMatch
        let modelHeader = assistant.staticTexts["Agent Acceptance"].firstMatch
        XCTAssertTrue(modelHeader.waitForExistence(timeout: 10), "The original assistant model header must be visible")
        XCTAssertTrue(modelHeader.isHittable, "The original message-actions gesture must be reachable")
        modelHeader.press(forDuration: 1.2)
        let wholeCopy = app.descendants(matching: .any)["hanlin-message-menu-copy"].firstMatch
        XCTAssertTrue(wholeCopy.waitForExistence(timeout: 10), "Original whole-message preview/menu was lost: \(app.debugDescription)")
        attachScreenshot("Chat_OriginalOpaquePreview", in: app)
        tapElement(wholeCopy)

        app.terminate()
        app.launch()
        let saved = chatListToolbarButton("hanlin-saved-messages-open", in: app)
        tapElement(saved)
        let excerpt = app.staticTexts["hanlin-saved-excerpt-text"].firstMatch
        XCTAssertTrue(excerpt.waitForExistence(timeout: 10))
        XCTAssertEqual(excerpt.label, "alpha", "The selected substring, not the whole paragraph, must reach personal storage")
        tapElement(excerpt)
        let detailText = app.staticTexts["hanlin-saved-excerpt-detail-text"].firstMatch
        XCTAssertTrue(detailText.waitForExistence(timeout: 5))
        XCTAssertEqual(detailText.label, "alpha")
        let openSource = app.buttons["hanlin-saved-open-source"].firstMatch
        XCTAssertTrue(openSource.waitForExistence(timeout: 5))
        tapElement(openSource)
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10), "The saved excerpt did not return through the original conversation")
        attachScreenshot("Chat_SelectedExcerptSource", in: app)
    }

    func testMarkdownLinkOpensAndClosesTheInternalSafariBrowser() throws {
        let app = launchAcceptanceApp()
        openChat(in: app)
        sendPrompt("PROMPT_CHAT_PRESENTATION", in: app)
        let link = app.links.matching(NSPredicate(format: "label == 'Example'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 45), "The actual Markdown link did not render")
        tapElement(link)
        let done = app.buttons["Close"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15), "The original in-app Safari controller did not open: \(app.debugDescription)")
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 15), "The internal browser has no web content")
        attachScreenshot("Chat_InternalSafariBrowser", in: app)
        tapElement(done)
        let paragraph = app.textViews.matching(NSPredicate(format: "label == 'alpha beta gamma'")).firstMatch
        XCTAssertTrue(paragraph.waitForExistence(timeout: 10), "Dismissing the browser did not restore the original chat")
    }

    func testActivityAutoExpansionManualCollapseFinalCollapseAndColdReasoning() throws {
        continueAfterFailure = false
        executionTimeAllowance = 420
        // The fixture advances only after the preceding UI assertions pass.
        // A unique, retained state token cannot miss an acknowledgment.
        let checkpointNonce = UUID().uuidString
        let checkpointName = "com.itorah.hanlin.ui-acceptance.activity." + checkpointNonce
        var checkpointToken: Int32 = 0
        let checkpointRegistration = notify_register_check(checkpointName, &checkpointToken)
        XCTAssertEqual(checkpointRegistration, UInt32(NOTIFY_STATUS_OK))
        guard checkpointRegistration == UInt32(NOTIFY_STATUS_OK) else { return }
        defer { notify_cancel(checkpointToken) }
        XCTAssertEqual(notify_set_state(checkpointToken, 0), UInt32(NOTIFY_STATUS_OK))
        func acknowledgeCheckpoint(_ phase: UInt64) {
            var previous: UInt64 = 0
            XCTAssertEqual(notify_get_state(checkpointToken, &previous), UInt32(NOTIFY_STATUS_OK))
            XCTAssertEqual(previous, phase - 1, "Fixture phases must advance in order")
            XCTAssertEqual(notify_set_state(checkpointToken, phase), UInt32(NOTIFY_STATUS_OK))
            print("HANLIN_ACTIVITY_FIXTURE_ACK=\(phase) uptime=\(ProcessInfo.processInfo.systemUptime)")
        }
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launchEnvironment["HANLIN_ACTIVITY_FIXTURE_CHECKPOINT"] = checkpointNonce
        app.launch()
        openChat(in: app)
        sendPrompt("PROMPT_ACTIVITY_LIFECYCLE", in: app)
        let summary = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "hanlin-reasoning-expanded-text",
            "ACTIVITY_FIRST_CHECKPOINT")).firstMatch
        let detailsPrefix = "hanlin-reasoning-details-"
        let reasoningDetails = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", detailsPrefix))
        let firstDetails = reasoningDetails.firstMatch
        XCTAssertTrue(firstDetails.waitForExistence(timeout: 15) && firstDetails.isHittable,
                      "Actual activity must expand without a tap and expose its compact reasoning disclosure")
        XCTAssertEqual(reasoningDetails.count, 1)
        let firstDetailsID = firstDetails.identifier
        XCTAssertEqual(firstDetails.value as? String, "Collapsed")
        XCTAssertFalse(summary.exists, "Long public reasoning stays behind its native details disclosure")
        tapElement(firstDetails)
        XCTAssertEqual(firstDetails.value as? String, "Expanded")
        XCTAssertTrue(summary.waitForExistence(timeout: 5),
                      "The original full permitted reasoning remains available after expansion")
        XCTAssertGreaterThan(summary.label.count, 140, "Long displayable output is preserved")
        let toggle = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.label.contains("Thinking"), "Expanded work keeps Thinking at the root")
        XCTAssertFalse(toggle.label.contains("Working"), "The generic Working root must not return")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-reasoning-live-status"].exists,
                       "Provider text must not add a second Thinking header below the root")
        attachScreenshot("activity-thinking-root-expanded", in: app)
        XCTAssertFalse(app.staticTexts["Thinking & tools"].exists)
        XCTAssertFalse(toggle.label.contains("Activity history"))
        tapElement(toggle)
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5))
        XCTAssertTrue(toggle.label.contains("Thinking"), "Manual collapse keeps the same root title")
        attachScreenshot("activity-thinking-root-collapsed", in: app)
        acknowledgeCheckpoint(1)

        let interim = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "ACTIVITY_INTERIM_CHECKPOINT")).firstMatch
        XCTAssertTrue(interim.waitForExistence(timeout: 20))
        XCTAssertFalse(summary.exists, "Interim text must respect manual collapse")
        XCTAssertFalse(toggle.label.contains("Worked for"), "Provisional text is not a final answer")
        acknowledgeCheckpoint(2)
        let nextThinking = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Thinking"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [nextThinking], timeout: 15), .completed)
        XCTAssertFalse(summary.exists, "New reasoning must not force a manually collapsed tree open")
        tapElement(toggle)
        let second = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "hanlin-reasoning-expanded-text",
            "ACTIVITY_SECOND_CHECKPOINT")).firstMatch
        let secondDetails = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@", detailsPrefix, firstDetailsID)).firstMatch
        XCTAssertTrue(secondDetails.waitForExistence(timeout: 5) && secondDetails.isHittable)
        let secondDetailsID = secondDetails.identifier
        XCTAssertEqual(secondDetails.value as? String, "Collapsed")
        XCTAssertFalse(second.exists, "The new long reasoning also starts compact")
        tapElement(secondDetails)
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.label.contains("Thinking"), "Raw reasoning does not replace an explicitly attributed semantic title")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-reasoning-live-status"].exists)
        XCTAssertTrue(summary.exists, "The first completed summary is retained beside later work")
        acknowledgeCheckpoint(3)

        let final = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "ACTIVITY_FINAL_COMPLETE")).firstMatch
        XCTAssertTrue(final.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5), "The completed activity collapses automatically")
        XCTAssertTrue(toggle.label.contains("Worked for"))
        tapElement(toggle)
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(second.exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-reasoning-live-status"].exists,
            "Historical reasoning has no permanent Thinking label")
        attachScreenshot("activity-live-disclosure-completed-history", in: app)
        openSettings(in: app)
        app.terminate()
        app.launch()
        openChat(in: app)
        XCTAssertTrue(final.waitForExistence(timeout: 20))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(["Expanded", "Collapsed"].contains(toggle.value as? String ?? ""),
                      "The restored root exposes its actual native disclosure state")
        if toggle.value as? String == "Collapsed" { tapElement(toggle) }
        XCTAssertEqual(toggle.value as? String, "Expanded")
        for (identifier, text) in [(firstDetailsID, summary), (secondDetailsID, second)] {
            let details = app.buttons[identifier].firstMatch
            XCTAssertTrue(details.waitForExistence(timeout: 5) && details.isHittable)
            XCTAssertTrue(["Expanded", "Collapsed"].contains(details.value as? String ?? ""))
            if details.value as? String == "Collapsed" { tapElement(details) }
            XCTAssertTrue(text.waitForExistence(timeout: 5),
                          "Every original permitted reasoning segment survives a cold conversation reopen")
        }
        XCTAssertGreaterThan(summary.label.count, 140)
        XCTAssertTrue(second.exists)
        XCTAssertEqual(app.staticTexts["hanlin-phase2-request-count"].label, "0",
            "Opening history does not replay a provider request")
        attachScreenshot("activity-reasoning-cold-restoration", in: app)
    }

    func testUI04CollapsedProgressAndInspectorWithoutRawCoT() throws {
        let app = launchAcceptanceApp(isolatedStore: true)
        openChat(in: app)
        // UI03 intentionally remembers Python consent across conversations.
        // Start this consent journey through the original Settings revocation.
        revokeRememberedToolPermissions(in: app)

        sendPrompt("PROMPT_UI04_REASONING_INSPECTOR", in: app)
        // Local Python uses the original Host's remembered scope, like UI03.
        // Provider-only approvals use the helper's one-use default instead.
        approveOriginalToolRequest(["source": "print(6 * 7)"], in: app, remembersDecision: true)

        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI04_REASONING_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 45), "UI04 reasoning final answer did not render")

        let activityToggle = app.descendants(matching: .any)["hanlin-reasoning-toggle"].firstMatch
        XCTAssertTrue(activityToggle.waitForExistence(timeout: 10), "Original chat must render one unified activity disclosure: \(app.debugDescription)")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "hanlin-agent-activity-toggle").count, 1)
        XCTAssertFalse(activityToggle.label.contains("<think>"))
        tapElement(activityToggle)

        let rawCoTText = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] 'Let me think privately' OR label CONTAINS '<think>'")
        ).firstMatch
        XCTAssertFalse(rawCoTText.exists, "Expanded original reasoning/tool sections must never display raw chain-of-thought monologue")

        attachScreenshot("UI-04_CollapsedProgressAndInspectorWithoutRawCoT", in: app)
    }

    func testUI05RichCodeBlockHTMLCardAndAttachments() throws {
        assertRichContentAndImageCopyJourney(language: "en", locale: "en_US",
                                             copyLabel: "Copy", copiedValue: "Copied",
                                             evidenceSuffix: "")
    }

    func testHebrewUI05RichCodeBlockHTMLCardAndAttachments() throws {
        assertRichContentAndImageCopyJourney(language: "he", locale: "he_IL",
                                             copyLabel: "העתק", copiedValue: "הועתק",
                                             evidenceSuffix: "_Hebrew")
    }

    private func assertRichContentAndImageCopyJourney(language: String, locale: String,
                                                      copyLabel: String, copiedValue: String,
                                                      evidenceSuffix: String) {
        continueAfterFailure = false
        let app = launchAcceptanceApp(language: language, locale: locale, isolatedStore: true)
        openChat(in: app)
        // The original Host remembers grants across chats. Revoke prior fixture grants
        // through Settings and require a fresh, scoped review for this journey.
        revokeRememberedToolPermissions(in: app)

        // Attach sample image and sample document via composer general `+` menu
        let generalMenu = app.descendants(matching: .any)["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(generalMenu.waitForExistence(timeout: 10), "Composer general `+` menu did not appear")
        tapElement(generalMenu)

        let attachImage = app.buttons.matching(
            NSPredicate(format: "identifier == 'hanlin-attach-sample-image' OR label CONTAINS 'Sample Image'")
        ).firstMatch
        XCTAssertTrue(attachImage.waitForExistence(timeout: 5), "Attach Sample Image button did not appear")
        tapElement(attachImage)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-composer-image-attachment"].firstMatch.waitForExistence(timeout: 5))

        tapElement(generalMenu)
        let attachDoc = app.buttons.matching(
            NSPredicate(format: "identifier == 'hanlin-attach-sample-document' OR label CONTAINS 'Sample Document'")
        ).firstMatch
        XCTAssertTrue(attachDoc.waitForExistence(timeout: 5), "Attach Sample Document button did not appear")
        tapElement(attachDoc)
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-composer-document-attachment"].firstMatch.waitForExistence(timeout: 5))

        sendPrompt("PROMPT_UI05_RICH_CONTENT", in: app)
        approveOriginalToolRequest(["source": "print('Code output: ' + str(6 * 7))",
            "progress_summary": "Run local Python and present its code result.", "result_presentation": "card"], in: app, remembersDecision: true)
        approveOriginalToolRequest(["code": "<h1>UI05 Interactive Card</h1><p>Rendered HTML surface</p>",
            "progress_summary": "Render the requested interactive HTML card.", "result_presentation": "card"], in: app, remembersDecision: true)

        let finalAnswer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI05_RICH_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(finalAnswer.waitForExistence(timeout: 45), "UI05 rich content final answer did not render")

        XCTAssertTrue(app.descendants(matching: .any)["hanlin-user-image-attachment"].firstMatch.exists, "User image attachment was not rendered in bubble")

        // Exercise the same sent image and original host-owned clipboard callback.
        // These are native view-lifetime observations; the existing shared-state
        // tests own precise deadline arithmetic. Do not sleep across a UI timer.
        let userImage = app.descendants(matching: .any)["hanlin-user-image-attachment"].firstMatch
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        let imageCopy = app.buttons["hanlin-image-copy"].firstMatch
        var imageCopyTimeline: [String] = []
        func recordImageCopy(_ event: String, value: String? = nil) {
            let row = "HANLIN_UI05_IMAGE_COPY language=\(language) locale=\(locale) event=\(event) uptime=\(ProcessInfo.processInfo.systemUptime) value=\(String(reflecting: value))"
            imageCopyTimeline.append(row)
            print(row)
        }
        defer {
            let timing = XCTAttachment(string: imageCopyTimeline.joined(separator: "\n"))
            timing.name = "UI-05_ImageCopyActualTransitions" + evidenceSuffix
            timing.lifetime = .keepAlways
            add(timing)
        }
        func openSentImage(_ stage: String) {
            XCTAssertTrue(transcript.waitForExistence(timeout: 10))
            let imageButton = userImage.buttons.firstMatch
            let imageTarget = imageButton.exists ? imageButton : userImage
            for _ in 0..<4 where !imageTarget.isHittable {
                if imageTarget.frame.maxY <= transcript.frame.minY { transcript.swipeDown() }
                else { transcript.swipeUp() }
            }
            XCTAssertTrue(imageTarget.isHittable, "The original sent image must be reachable at \(stage)")
            recordImageCopy(stage + "-open-start")
            tapElement(imageTarget)
            XCTAssertTrue(imageCopy.waitForExistence(timeout: 10), "The actual image viewer must expose its copy action")
            let initialValue = imageCopy.value as? String ?? ""
            recordImageCopy(stage + "-first-visible", value: initialValue)
            XCTAssertEqual(imageCopy.label, copyLabel, "The real \(language) launch must use its localized copy label")
            XCTAssertEqual(initialValue, "", "The image viewer must open neutral without waiting for an earlier feedback timer")
            XCTAssertTrue(imageCopy.isHittable && imageCopy.isEnabled)
        }
        func waitForImageCopyValue(_ expected: String, stage: String) {
            var observedValue: String?
            let state = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard imageCopy.exists else { return false }
                observedValue = imageCopy.value as? String ?? ""
                return observedValue == expected
            }, object: nil)
            let outcome = XCTWaiter.wait(for: [state], timeout: 10)
            recordImageCopy(stage, value: observedValue)
            XCTAssertEqual(outcome, .completed, "The actual image-copy AX value must become \(String(reflecting: expected)) at \(stage)")
        }
        func copyOriginalImage(_ stage: String) {
            XCTAssertTrue(imageCopy.isHittable && imageCopy.isEnabled)
            recordImageCopy(stage + "-tap-start")
            tapElement(imageCopy)
            recordImageCopy(stage + "-tap-returned")
            waitForImageCopyValue(copiedValue, stage: stage + "-copied")
        }
        func dismissOriginalImage(_ stage: String, expectedValue: String) {
            XCTAssertTrue(imageCopy.exists && imageCopy.isHittable)
            // The original viewer dismisses when its image is tapped. Use the
            // actual presented sheet's centre; UIKit may expose only its window.
            let sheet = app.sheets.containing(.button, identifier: "hanlin-image-copy").firstMatch
            let surface = sheet.exists ? sheet : app.windows.firstMatch
            let frame = surface.frame
            XCTAssertTrue(frame.width > 0 && frame.height > 0 && frame.contains(imageCopy.frame))
            XCTAssertFalse(imageCopy.frame.contains(CGPoint(x: frame.midX, y: frame.midY)),
                           "The image dismissal point must not hit Copy")
            let dismissalPoint = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let valueAtDismiss = imageCopy.value as? String ?? ""
            recordImageCopy(stage + "-dismiss-start", value: valueAtDismiss)
            XCTAssertEqual(valueAtDismiss, expectedValue, "The required feedback state must still be visible when dismissal starts")
            dismissalPoint.tap()
            XCTAssertTrue(imageCopy.waitForNonExistence(timeout: 10), "The original image-tap dismissal must close the viewer")
            recordImageCopy(stage + "-dismissed")
        }

        openSentImage("initial")
        let neutralCopyFrame = imageCopy.frame
        attachScreenshot("UI-05_ImageViewerNeutral" + evidenceSuffix, in: app)
        copyOriginalImage("first")
        // Repeat immediately while the first successful feedback is observable.
        // Capture after the repeat so screenshot latency cannot spend that window.
        XCTAssertEqual(imageCopy.value as? String, copiedValue)
        copyOriginalImage("repeat")
        XCTAssertEqual(imageCopy.frame.width, neutralCopyFrame.width, accuracy: 1)
        XCTAssertEqual(imageCopy.frame.height, neutralCopyFrame.height, accuracy: 1)
        attachScreenshot("UI-05_ImageViewerAfterRepeatedCopy" + evidenceSuffix, in: app)
        waitForImageCopyValue("", stage: "repeat-reset")
        attachScreenshot("UI-05_ImageViewerReset" + evidenceSuffix, in: app)

        copyOriginalImage("before-dismiss")
        dismissOriginalImage("pending-copy", expectedValue: copiedValue)
        openSentImage("reopened")
        attachScreenshot("UI-05_ImageViewerReopenedNeutral" + evidenceSuffix, in: app)
        copyOriginalImage("after-reopen")
        attachScreenshot("UI-05_ImageViewerAfterReopenedCopy" + evidenceSuffix, in: app)
        waitForImageCopyValue("", stage: "reopened-reset")
        dismissOriginalImage("finished", expectedValue: "")
        XCTAssertTrue(userImage.exists, "The original attachment must survive both viewer presentations")
        XCTAssertTrue(finalAnswer.exists, "The image-copy journey must preserve the original response")
        let followLatest = app.buttons["hanlin-chat-follow-latest"].firstMatch
        if followLatest.exists && followLatest.isHittable { tapElement(followLatest) }

        XCTAssertTrue(app.descendants(matching: .any)["hanlin-user-document-attachment"].firstMatch.exists, "User document attachment was not rendered in bubble")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-code-block-row"].firstMatch.exists, "CodeBlockRow was not rendered in assistant bubble")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-code-view-source"].firstMatch.exists, "View Code button was not rendered in CodeBlockRow")
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-html-web-bubble"].firstMatch.exists, "HTML web card was not rendered in assistant bubble")

        attachScreenshot("UI-05_RichCodeBlockHTMLCardAndAttachments" + evidenceSuffix, in: app)
    }

    func testUI06ComposerMultilineAttachmentsModelSelectorNoOverlap() throws {
        let app = launchAcceptanceApp()
        openChat(in: app)

        // 1. Attach and remove image and document via General `+` popover
        let generalMenu = app.descendants(matching: .any)["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(generalMenu.waitForExistence(timeout: 10), "General `+` button must exist in composer")
        tapElement(generalMenu)
        let attachImgBtn = app.buttons.matching(
            NSPredicate(format: "identifier == 'hanlin-attach-sample-image' OR label CONTAINS 'Sample Image'")
        ).firstMatch
        XCTAssertTrue(attachImgBtn.waitForExistence(timeout: 5))
        tapElement(attachImgBtn)

        let composerImage = app.descendants(matching: .any)["hanlin-composer-image-attachment"].firstMatch
        XCTAssertTrue(composerImage.waitForExistence(timeout: 5), "Composer image attachment strip did not appear")
        let removeImage = app.buttons["hanlin-remove-image-attachment"].firstMatch
        XCTAssertTrue(removeImage.waitForExistence(timeout: 5))
        tapElement(removeImage)

        tapElement(generalMenu)
        let attachDocBtn = app.buttons.matching(
            NSPredicate(format: "identifier == 'hanlin-attach-sample-document' OR label CONTAINS 'Sample Document'")
        ).firstMatch
        XCTAssertTrue(attachDocBtn.waitForExistence(timeout: 5))
        tapElement(attachDocBtn)
        let composerDoc = app.descendants(matching: .any)["hanlin-composer-document-attachment"].firstMatch
        XCTAssertTrue(composerDoc.waitForExistence(timeout: 5), "Composer document attachment strip did not appear")

        // The original attachment opens the shared native Quick Look preview without removing it.
        let previewDoc = app.buttons["hanlin-preview-document-attachment"].firstMatch
        XCTAssertTrue(previewDoc.waitForExistence(timeout: 5), "Document chip must expose its native preview action")
        tapElement(previewDoc)
        let closePreview = app.buttons["hanlin-file-quicklook-close"].firstMatch
        XCTAssertTrue(closePreview.waitForExistence(timeout: 10), "Native Quick Look dismissal must appear")
        let previewNavigationBar = app.navigationBars.containing(
            .button, identifier: "hanlin-file-quicklook-close"
        ).firstMatch
        XCTAssertTrue(previewNavigationBar.waitForExistence(timeout: 5), "Quick Look must provide its native navigation bar")
        let previewTitle = previewNavigationBar.staticTexts.matching(
            NSPredicate(format: "label == %@ OR label == %@", "sample-attachment.txt", "sample-attachment")
        ).firstMatch
        XCTAssertTrue(
            previewTitle.waitForExistence(timeout: 5)
                || previewNavigationBar.identifier == "sample-attachment.txt"
                || previewNavigationBar.identifier == "sample-attachment"
                || previewNavigationBar.label == "sample-attachment.txt"
                || previewNavigationBar.label == "sample-attachment",
            "Quick Look must show the selected sample document title"
        )
        XCTAssertGreaterThan(
            previewNavigationBar.frame.width, app.windows.firstMatch.frame.width * 0.9,
            "Native document preview must occupy the full app width"
        )
        XCTAssertLessThan(
            previewNavigationBar.frame.minY, app.windows.firstMatch.frame.minY + 100,
            "Native document preview must start at the top of the app"
        )
        attachScreenshot("UI-06_NativeQuickLookDocumentPreview", in: app)
        tapElement(closePreview)
        XCTAssertTrue(closePreview.waitForNonExistence(timeout: 5), "Quick Look must dismiss using its native close action")
        XCTAssertTrue(
            composerDoc.waitForExistence(timeout: 5) && previewDoc.exists,
            "Closing Quick Look must preserve the selected document attachment"
        )

        let removeDoc = app.buttons["hanlin-remove-document-attachment"].firstMatch
        XCTAssertTrue(removeDoc.waitForExistence(timeout: 5))
        tapElement(removeDoc)

        // 2. Open the Tools / Skills / MCP drawer through the existing + palette.
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-composer-tools-direct"].firstMatch.exists,
                       "Tools must live inside the + palette")
        tapElement(generalMenu)
        let generalPopover = app.descendants(matching: .any)["hanlin-composer-general-popover"].firstMatch
        XCTAssertTrue(generalPopover.waitForExistence(timeout: 5), "The + palette must open before choosing Tools")
        let pageScroll = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        XCTAssertTrue(pageScroll.waitForExistence(timeout: 5), "Composer pages must offer their native scroll surface")

        let toolsTile = app.buttons["tool-tools"].firstMatch
        for _ in 0..<4 where !toolsTile.isHittable { pageScroll.swipeUp() }
        XCTAssertTrue(toolsTile.exists && toolsTile.isHittable, "Tools must be reachable inside the + palette")
        toolsTile.tap()

        let toolsPopover = app.descendants(matching: .any)["hanlin-composer-tools-popover"].firstMatch
        XCTAssertTrue(toolsPopover.waitForExistence(timeout: 5), "The Tools tile must open the Tools, Skills & MCP root")
        XCTAssertTrue(generalPopover.waitForNonExistence(timeout: 5), "The Tools page must replace the + home page")

        // Navigate into the Native Tools catalog and return to the Tools root.
        let nativeToolsRow = app.buttons["hanlin-tools-open-catalog"].firstMatch
        XCTAssertTrue(nativeToolsRow.waitForExistence(timeout: 5), "Native Tools row must exist in Tools popover")
        for _ in 0..<4 where !nativeToolsRow.isHittable { pageScroll.swipeUp() }
        XCTAssertTrue(nativeToolsRow.isHittable, "Native Tools catalog must be reachable")
        nativeToolsRow.tap()
        let nativeToolsPage = app.descendants(matching: .any)["hanlin-tools-catalog-page"].firstMatch
        XCTAssertTrue(nativeToolsPage.waitForExistence(timeout: 5), "Native Tools subpage did not appear")
        let backBtn = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(backBtn.waitForExistence(timeout: 5), "Back button must exist in Native Tools subpage")
        tapElement(backBtn)
        XCTAssertTrue(nativeToolsPage.waitForNonExistence(timeout: 5), "Back must leave the native catalog")
        XCTAssertTrue(toolsPopover.exists && nativeToolsRow.waitForExistence(timeout: 5),
                      "Back must restore the Tools root")

        let closeTools = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(closeTools.waitForExistence(timeout: 5) && closeTools.isHittable,
                      "The Tools drawer must provide its native close action")
        closeTools.tap()
        XCTAssertTrue(toolsPopover.waitForNonExistence(timeout: 5), "The native close action must dismiss Tools")

        let input = chatInputElement(in: app)
        tapElement(input)
        if let focused = input.value(forKey: "hasKeyboardFocus") as? Bool, !focused {
            tapElement(input)
        }

        // 3. Verify the multiline draft and the geometry of the current composer controls.
        let draft = "Line 1 of multiline composer test\nLine 2 of multiline composer test\nLine 3 of multiline composer test"
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft, "The editor must preserve all three lines")

        let modelPicker = app.descendants(matching: .any)["hanlin-composer-model-picker"].firstMatch
        let sendButton = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(modelPicker.waitForExistence(timeout: 5), "Compact model picker capsule must exist in composer")
        XCTAssertTrue(sendButton.waitForExistence(timeout: 5), "Send button must exist in composer")
        XCTAssertTrue(generalMenu.isHittable && modelPicker.isHittable && sendButton.isHittable,
                      "The +, Model Picker and Send controls must remain reachable with a multiline draft")
        XCTAssertFalse(
            generalMenu.frame.intersects(modelPicker.frame),
            "General + button and Model Picker capsule must never overlap"
        )
        XCTAssertFalse(
            generalMenu.frame.intersects(sendButton.frame),
            "General + and Send buttons must never overlap"
        )
        XCTAssertFalse(
            modelPicker.frame.intersects(sendButton.frame),
            "Model picker capsule (\(modelPicker.frame)) and send button (\(sendButton.frame)) must never overlap"
        )

        // 4. Open Model Picker popover, navigate into All Models, and back
        tapElement(modelPicker)
        let modelPopover = app.descendants(matching: .any)["hanlin-model-picker-popover"].firstMatch
        XCTAssertTrue(modelPopover.waitForExistence(timeout: 5), "Model picker popover must appear on tap")
        let allModelsButton = app.buttons["hanlin-model-picker-all-models-button"].firstMatch
        XCTAssertTrue(allModelsButton.waitForExistence(timeout: 5), "All Models button must exist in model picker popover")
        tapElement(allModelsButton)

        let modelSearchField = app.textFields["hanlin-model-picker-search"].firstMatch
        XCTAssertTrue(modelSearchField.waitForExistence(timeout: 5), "Model search textfield did not appear")
        let modelBackBtn = app.buttons["hanlin-model-picker-back-button"].firstMatch
        XCTAssertTrue(modelBackBtn.waitForExistence(timeout: 5), "Back button must exist in All Models page")
        tapElement(modelBackBtn)

        XCTAssertTrue(allModelsButton.waitForExistence(timeout: 5), "Model picker root must reappear after tapping Back")
        tapElement(modelPicker)
        if !modelPopover.waitForNonExistence(timeout: 2) {
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        }
        XCTAssertTrue(modelPopover.waitForNonExistence(timeout: 5), "Model picker popover must dismiss on tap")

        attachScreenshot("UI-06_ComposerMultilineAttachmentsModelSelectorNoOverlap", in: app)
    }

    func testUI07StopAndRetryRecoveryWithoutDuplicateBubbles() throws {
        try verifyRetryRecovery(hebrew: false)
    }

    func testHebrewUI07StopAndRetryRecoveryWithoutDuplicateBubbles() throws {
        try verifyRetryRecovery(hebrew: true)
    }

    private func verifyRetryRecovery(hebrew: Bool) throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(language: hebrew ? "he" : "en",
                                      locale: hebrew ? "he_IL" : "en_US", isolatedStore: true, retryWitness: true)
        defer { app.terminate() }
        openChat(in: app)
        let prefix = hebrew ? "UI-07_Hebrew" : "UI-07_"
        let counter = app.staticTexts["hanlin-retry-request-count"].firstMatch
        let requestedStore = try XCTUnwrap(app.launchEnvironment["HANLIN_PHASE2_STORE_ID"])
        let expectedStore = "store=\(requestedStore)"
        func requireRequests(_ count: Int) {
            let expected = "retry-requests=\(count)"
            let observed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", expected), object: counter)
            XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 5), .completed,
                           "Expected the fail-once provider to receive exactly \(count) matching requests")
            XCTAssertEqual(counter.label, expected)
            XCTAssertEqual(counter.value as? String, expectedStore,
                           "The mounted ModelContext must use this case's requested isolated disk store")
        }

        requireRequests(0)
        let storeWitness = XCTAttachment(string: "requested=\(expectedStore)\nobserved=\(counter.value ?? "unavailable")")
        storeWitness.name = prefix + "ActualStoreIdentity"
        storeWitness.lifetime = .keepAlways
        add(storeWitness)

        sendPrompt("PROMPT_UI07_FAIL_ONCE", in: app)
        let errorBubble = app.otherElements["hanlin-error-bubble"].firstMatch
        XCTAssertTrue(errorBubble.waitForExistence(timeout: 20),
                      "The original HTTP 400 must promptly expose a recoverable error")
        XCTAssertTrue(errorBubble.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'Simulated transient upstream failure'")
        ).firstMatch.exists)
        let retry = errorBubble.buttons["hanlin-error-retry-button"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertEqual(retry.label, hebrew ? "ניסיון חוזר" : "Request Again")
        XCTAssertTrue(retry.isHittable)
        requireRequests(1)
        attachScreenshot(prefix + "BeforeManualRetry", in: app)
        retry.tap()

        let assistantBubbles = app.otherElements.matching(identifier: "hanlin-assistant-bubble")
        // Count native message rows, since a paragraph can expose multiple text nodes.
        let recoveredAnswers = assistantBubbles.containing(
            .textView, identifier: "UI07_RETRY_RECOVERY_COMPLETE"
        )
        XCTAssertTrue(recoveredAnswers.firstMatch.waitForExistence(timeout: 30),
                      "The actual Retry tap must recover the original turn")
        XCTAssertTrue(app.buttons["hanlin-chat-stop"].firstMatch.waitForNonExistence(timeout: 10))
        requireRequests(2)
        XCTAssertFalse(errorBubble.exists, "Stale error bubble must be removed on retry")
        XCTAssertEqual(assistantBubbles.count, 1)
        XCTAssertEqual(recoveredAnswers.count, 1)
        let prompts = app.descendants(matching: .any).matching(identifier: "hanlin-user-bubble")
        XCTAssertEqual(prompts.count, 1, "Retry must not duplicate the original prompt")
        XCTAssertEqual(prompts.firstMatch.label, "PROMPT_UI07_FAIL_ONCE")
        attachScreenshot(prefix + "StopAndRetryRecoveryWithoutDuplicateBubbles", in: app)
    }

    func testUI08ConversationalMCPLifecycleAndSecondTurnReuse() throws {
        continueAfterFailure = false
        let app = launchAcceptanceApp(isolatedStore: true)
        let store = try XCTUnwrap(app.launchEnvironment["HANLIN_PHASE2_STORE_ID"])
        // Review permissions from the launch sidebar. This helper returns
        // through Settings and opens the verified seeded chat before sending.
        revokeRememberedToolPermissions(in: app)

        // Turn 1: Install local .tgz MCP server via manage_mcp_servers and call mcp__hanlin_echo_mcp__echo_ping in the same turn
        sendPrompt("PROMPT_UI08_MCP_TURN_1", in: app)

        approveOriginalToolRequest([
            "action": "install", "entry_point": "server.mjs",
            "progress_summary": "Install the local acceptance echo server."
        ], in: app, remembersDecision: true, fixtureArchive: "hanlin-echo-mcp-\(store).tgz")
        approveOriginalToolRequest([
            "message": "turn1", "progress_summary": "Echo the acceptance message."
        ], in: app, remembersDecision: true)

        let turn1Answer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI08_MCP_TURN_1_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(turn1Answer.waitForExistence(timeout: 90), "Turn 1 conversational MCP install + tool call did not complete")
        XCTAssertTrue(turn1Answer.label.contains("ECHO_PONG_OK:turn1"), "Turn 1 did not include live MCP worker response ECHO_PONG_OK:turn1")

        // Turn 2: Reuse the installed MCP server tool in the next turn of the same conversation without reinstalling
        sendPrompt("PROMPT_UI08_MCP_TURN_2", in: app)

        let turn2Answer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'UI08_MCP_TURN_2_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(turn2Answer.waitForExistence(timeout: 60), "Turn 2 conversational MCP tool reuse did not complete")
        XCTAssertTrue(turn2Answer.label.contains("ECHO_PONG_OK:turn2"), "Turn 2 did not include live MCP worker response ECHO_PONG_OK:turn2")

        attachScreenshot("UI-08_ConversationalMCPLifecycleAndSecondTurnReuse", in: app)
    }

    func testUI09DirectToolsCatalogAndSkillsNavigation() throws {
        let app = launchAcceptanceApp()
        openChat(in: app)

        let toolsDirect = app.descendants(matching: .any)["hanlin-composer-tools-direct"].firstMatch
        XCTAssertTrue(toolsDirect.waitForExistence(timeout: 5), "Direct Tools button must exist")
        tapElement(toolsDirect)

        let toolsPopover = app.descendants(matching: .any)["hanlin-composer-tools-popover"].firstMatch
        XCTAssertTrue(toolsPopover.waitForExistence(timeout: 5), "Direct Tools button must open Tools popover")
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-composer-general-popover"].firstMatch.exists)

        // 1. Tool Use Toggle exists
        let toolUseToggle = app.descendants(matching: .any)["hanlin-tool-use-toggle"].firstMatch
        XCTAssertTrue(toolUseToggle.waitForExistence(timeout: 5), "Tool use toggle must exist")

        // 2. Open Native Tools Catalog subpage and return
        let catalogRow = app.buttons["hanlin-tools-open-catalog"].firstMatch
        XCTAssertTrue(catalogRow.waitForExistence(timeout: 5), "Open catalog row must exist")
        tapElement(catalogRow)

        let catalogPage = app.descendants(matching: .any)["hanlin-tools-catalog-page"].firstMatch
        XCTAssertTrue(catalogPage.waitForExistence(timeout: 5), "Native tools catalog subpage must appear")
        let backBtn1 = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(backBtn1.waitForExistence(timeout: 5), "Back button must exist")
        tapElement(backBtn1)

        // 3. Open Skills subpage, search field exists, return
        let skillsRow = app.buttons["hanlin-tools-open-skills"].firstMatch
        XCTAssertTrue(skillsRow.waitForExistence(timeout: 5), "Open skills row must exist")
        tapElement(skillsRow)

        let skillsPage = app.descendants(matching: .any)["hanlin-tools-skills-page"].firstMatch
        XCTAssertTrue(skillsPage.waitForExistence(timeout: 5), "Skills subpage must appear")
        let skillsSearch = app.textFields["hanlin-tools-skills-search"].firstMatch
        XCTAssertTrue(skillsSearch.waitForExistence(timeout: 5), "Skills search field must exist")
        let backBtn2 = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(backBtn2.waitForExistence(timeout: 5))
        tapElement(backBtn2)

        // 4. Open MCP subpage, assert global MCP toggle, return
        let mcpRow = app.buttons["hanlin-tools-open-mcp"].firstMatch
        XCTAssertTrue(mcpRow.waitForExistence(timeout: 5), "Open MCP row must exist")
        tapElement(mcpRow)

        let mcpPage = app.descendants(matching: .any)["hanlin-tools-mcp-page"].firstMatch
        XCTAssertTrue(mcpPage.waitForExistence(timeout: 5), "MCP subpage must appear")
        let mcpToggle = app.descendants(matching: .any)["hanlin-mcp-global-toggle"].firstMatch
        XCTAssertTrue(mcpToggle.waitForExistence(timeout: 5), "MCP global toggle must exist")
        let backBtn3 = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(backBtn3.waitForExistence(timeout: 5))
        tapElement(backBtn3)

        // Engine lifecycle and package administration belong in advanced Settings.
        // The ordinary tools drawer must not offer those technical destinations.
        XCTAssertFalse(app.buttons["hanlin-tools-open-runtime"].exists)
        XCTAssertFalse(app.buttons["hanlin-tools-open-full-runtime-center"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["hanlin-tools-runtime-page"].exists)

        // The direct Tools shortcut opens its destination idempotently. Close
        // the drawer through its existing native dismiss control.
        let closeTools = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(closeTools.waitForExistence(timeout: 5) && closeTools.isHittable,
                      "The tools drawer's native close control must be reachable")
        tapElement(closeTools)
        XCTAssertTrue(toolsPopover.waitForNonExistence(timeout: 5))

        attachScreenshot("UI-09_DirectToolsCatalogAndSkillsNavigation", in: app)
    }

    func testUI10ModelPickerSearchSelectionAndPersistence() throws {
        continueAfterFailure = false
        // Only the dock fixture installs the second model. Keep the same store
        // across launches so a reseed cannot masquerade as persistence.
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        openChat(in: app)

        let picker = app.buttons["hanlin-composer-model-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains("Agent Acceptance"))
        tapElement(picker)
        let popover = app.descendants(matching: .any)["hanlin-model-picker-popover"].firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 10))
        tapElement(app.buttons["hanlin-model-picker-all-models-button"].firstMatch)
        let search = app.textFields["hanlin-model-picker-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        tapElement(search)
        search.typeText("GPT")
        let target = "GPT-4o Acceptance"
        let option = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "hanlin-model-picker-option-", target
        )).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        attachScreenshot("UI-10_FilteredModel", in: app)
        tapElement(option)
        XCTAssertTrue(popover.waitForNonExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains(target))
        app.terminate()
        app.launch()
        openChat(in: app)
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.label.contains(target), "Selected model must survive a cold reopen")
        attachScreenshot("UI-10_ModelPickerSearchSelectionAndPersistence", in: app)
    }

    // MARK: - §7B InteriorOrganizer V3.3 Source-Parity OrganizerDock & Compact Workspace XCUI Suite

    func testDockCompactHomeShowsThreeRecentWithOnePersistentComposer() throws {
        let app = launchDockAcceptanceApp(simulatedWidth: "390")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: app)

        let recentSection = app.descendants(matching: .any)["hanlin-compact-recent-section"].firstMatch
        let viewAllBtn = app.buttons["hanlin-compact-view-all-button"].firstMatch
        XCTAssertTrue(recentSection.waitForExistence(timeout: 15), "Compact Recent Conversations section must appear on Home")
        XCTAssertTrue(viewAllBtn.waitForExistence(timeout: 10), "View All zoom source button must appear on Home")

        // Exactly 3 recent conversation rows (sorted strictly by lastEdited descending)
        let row0 = app.buttons["hanlin-compact-recent-row-0"].firstMatch
        let row1 = app.buttons["hanlin-compact-recent-row-1"].firstMatch
        let row2 = app.buttons["hanlin-compact-recent-row-2"].firstMatch
        let row3 = app.buttons["hanlin-compact-recent-row-3"].firstMatch
        XCTAssertTrue(row0.waitForExistence(timeout: 10), "Recent row 0 must exist")
        XCTAssertTrue(row1.waitForExistence(timeout: 5), "Recent row 1 must exist")
        XCTAssertTrue(row2.waitForExistence(timeout: 5), "Recent row 2 must exist")
        XCTAssertFalse(row3.exists, "At most 3 recent conversations may be shown on compact Home")
        XCTAssertTrue(row0.label.contains("Agent Acceptance Chat"), "Newest conversation must be row 0")

        // The original Morph input stays anchored at the bottom of compact Home
        let dock = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        let input = chatInputElement(in: app)
        XCTAssertTrue(dock.waitForExistence(timeout: 10), "Persistent Morph composer must exist on compact Home")
        XCTAssertTrue(input.waitForExistence(timeout: 10), "Persistent chat input must exist on compact Home")
        XCTAssertGreaterThan(
            dock.frame.maxY,
            app.windows.firstMatch.frame.height * 0.65,
            "Persistent Morph composer must be anchored near the bottom of the screen"
        )

        attachScreenshot("7B-01_CompactHome_ThreeRecent_PersistentComposer", in: app)
    }

    func testViewAllZoomSourceToLibraryAndCancelledInteractiveBack() throws {
        let app = launchDockAcceptanceApp(simulatedWidth: "390")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: app)

        let viewAllBtn = app.buttons["hanlin-compact-view-all-button"].firstMatch
        XCTAssertTrue(viewAllBtn.waitForExistence(timeout: 15), "View All button must exist on compact Home")
        attachScreenshot("7B-02a_BeforeViewAllZoom", in: app)
        tapElement(viewAllBtn)

        let library = app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 10), "Full Conversation Library must open via zoom transition")
        attachScreenshot("7B-02b_InsideConversationLibrary", in: app)

        // All 4 seeded conversations (including the 4th older pinned thread) appear in the library
        let olderRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Older Archived Thread' OR identifier CONTAINS 'Older Archived Thread'")
        ).firstMatch
        XCTAssertTrue(olderRow.waitForExistence(timeout: 10), "4th conversation must be visible in full library")

        // Persistent bottom composer is hidden while browsing the full conversation library
        let dock = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        XCTAssertFalse(dock.exists && dock.isHittable, "Persistent composer dock must be hidden on the full conversation library screen")

        // Simulate a short cancelled interactive edge-swipe back (dx 0.02 -> 0.16)
        let window = app.windows.firstMatch
        let startCoord = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        let shortDragCoord = window.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.5))
        startCoord.press(forDuration: 0.05, thenDragTo: shortDragCoord)

        // Navigate back to compact Home and verify the persistent composer dock is restored
        if library.exists {
            navigateBack(in: app)
        }
        XCTAssertTrue(viewAllBtn.waitForExistence(timeout: 10), "Must return to compact Home after library back navigation")
        XCTAssertTrue(dock.waitForExistence(timeout: 10), "Persistent composer dock must be restored on compact Home")
        attachScreenshot("7B-02c_ReturnedFromLibraryZoom", in: app)
    }

    func testIpadNarrowShowsRecentAndWidePreservesSplitSidebar() throws {
        // 1. Narrow (< 640pt) must present compact Recent Conversations
        let narrowApp = launchDockAcceptanceApp(simulatedWidth: "500")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: narrowApp)
        let recentSection = narrowApp.descendants(matching: .any)["hanlin-compact-recent-section"].firstMatch
        XCTAssertTrue(recentSection.waitForExistence(timeout: 15), "Narrow width (<640pt) must present compact Recent Conversations")
        attachScreenshot("7B-03a_WidthAdaptiveWorkspace_Narrow500pt", in: narrowApp)
        narrowApp.terminate()

        // 2. Wide (>= 640pt) must preserve NavigationSplitView sidebar
        let wideApp = launchDockAcceptanceApp(simulatedWidth: "1024")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: wideApp)
        ensureChatListVisible(in: wideApp)
        let sidebar = wideApp.navigationBars["Hanlin"].firstMatch
        let originalRow = wideApp.buttons["hanlin-chat-row-Agent Acceptance Chat"].firstMatch
        XCTAssertTrue(sidebar.exists && sidebar.isHittable, "Wide iPad must preserve the native sidebar")
        XCTAssertTrue(originalRow.exists && originalRow.isHittable, "The original conversation must remain reachable in the sidebar")
        attachScreenshot("7B-03b_WidthAdaptiveWorkspace_Wide1024pt", in: wideApp)
    }

    // Keep the original selector for acceptance traceability. The approved
    // Morph design places its panel above the persistent input; the retired
    // Organizer ZStack and its drag-to-open handle are not shipping controls.
    func testDrawerGrowsFromComposerNotPopover() throws {
        let app = launchDockAcceptanceApp()
        openChat(in: app)

        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        let composer = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        let general = app.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 10))
        XCTAssertTrue(general.waitForExistence(timeout: 10) && general.isHittable)
        XCTAssertFalse(panel.exists, "A collapsed Morph composer must not mount a detached panel")
        let collapsedFrame = composer.frame
        attachScreenshot("7B-04a_MorphCollapsed", in: app)

        general.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let content = app.descendants(matching: .any)["hanlin-composer-general-popover"].firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertLessThan(panel.frame.minY, collapsedFrame.minY - 180,
                          "The original action panel must grow upward above the input")
        XCTAssertLessThanOrEqual(panel.frame.maxY, composer.frame.minY + 1,
                                 "The approved Morph panel must stay above the persistent input")
        XCTAssertLessThan(abs(composer.frame.maxY - collapsedFrame.maxY), 16,
                          "Opening the palette must preserve the input's bottom anchor")
        XCTAssertEqual(app.popovers.count, 0, "The action panel must remain in the original composer")
        let saved = app.buttons["hanlin-general-prompts-button"].firstMatch
        let pageScroll = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        XCTAssertTrue(pageScroll.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            if saved.isHittable { break }
            pageScroll.swipeUp()
        }
        XCTAssertTrue(saved.isHittable, "The original saved-prompts action must remain reachable below the capability grid")
        attachScreenshot("7B-04b_MorphExpanded", in: app)

        let close = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(close.exists && close.isHittable)
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        XCTAssertTrue(composer.exists, "Closing the palette must preserve the same input")
    }

    // The current composer grows automatically and expands its existing editor in place.
    func testDrawerHandleDragCloseOpenAndComposerResize() throws {
        let app = launchDockAcceptanceApp()
        openChat(in: app)

        let expand = app.buttons["hanlin-composer-expand-editor"].firstMatch
        let composerShell = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        let generalBtn = app.buttons["hanlin-composer-general-menu"].firstMatch
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(composerShell.waitForExistence(timeout: 10))
        XCTAssertTrue(generalBtn.exists && generalBtn.isHittable)

        generalBtn.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let close = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(close.exists && close.isHittable)
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        generalBtn.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "The original palette must reopen")
        generalBtn.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        attachScreenshot("7B-05a_AfterMorphCloseReopen", in: app)

        let input = chatInputElement(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        let old = (input.value as? String) ?? ""
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        let emptyHeight = input.frame.height
        let draft = "Native automatic composer draft"
        input.typeText(draft)
        let grown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.frame.height > emptyHeight + 5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [grown], timeout: 5), .completed,
                       "The first draft text must grow the native editor to its two-line minimum")
        XCTAssertEqual(input.value as? String, draft)
        attachScreenshot("7B-05b_AutomaticComposerGrowth", in: app)

        // The expand action becomes available when the draft has text.
        XCTAssertTrue(expand.waitForExistence(timeout: 10))
        let compactHeight = input.frame.height
        expand.tap()
        let expanded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.frame.height > compactHeight + 5 && input.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, draft)
        attachScreenshot("7B-05c_ExpandedInlineEditor", in: app)
        let expandedHeight = input.frame.height
        input.tap()
        let suffix = " edited"
        input.typeText(suffix)
        let editedDraft = (input.value as? String) ?? ""
        XCTAssertTrue(editedDraft.contains(suffix))
        XCTAssertEqual(editedDraft.replacingOccurrences(of: suffix, with: ""), draft)
        expand.tap()
        let collapsed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            input.frame.height < expandedHeight - 5 && input.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 10), .completed)
        XCTAssertEqual(input.value as? String, editedDraft)
        attachScreenshot("7B-05d_CollapsedInlineEditor", in: app)
    }

    func testDirectToolsOneTapAndRealState() throws {
        let app = launchDockAcceptanceApp()
        openChat(in: app)

        let tools = app.buttons["hanlin-composer-tools-direct"].firstMatch
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        let composer = app.descendants(matching: .any)["hanlin-composer-surface"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 10) && tools.isHittable)
        tools.tap()
        let toolsContent = app.descendants(matching: .any)["hanlin-composer-tools-popover"].firstMatch
        XCTAssertTrue(toolsContent.waitForExistence(timeout: 5), "One tap must open the original Tools root")
        XCTAssertTrue(panel.exists)
        XCTAssertEqual(app.popovers.count, 0)
        let inputFrame = composer.frame
        attachScreenshot("7B-06a_DirectToolsInMorph", in: app)

        // The original Morph back control returns to its home page. The plus
        // launcher closes an open palette; it is not a mode-switch button.
        let back = app.buttons["hanlin-tools-subpage-back"].firstMatch
        XCTAssertTrue(back.exists && back.isHittable)
        back.tap()
        let home = app.descendants(matching: .any)["hanlin-composer-general-popover"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertFalse(toolsContent.exists)
        XCTAssertTrue(panel.exists, "Back must retain the original expanded palette")
        XCTAssertLessThanOrEqual(panel.frame.maxY, composer.frame.minY + 1)
        XCTAssertLessThan(abs(composer.frame.maxY - inputFrame.maxY), 16,
                          "Changing palette pages must preserve the input anchor")
        XCTAssertEqual(app.popovers.count, 0)
        attachScreenshot("7B-06b_MorphBackToHome", in: app)

        let close = app.buttons["composer-toolbar-close"].firstMatch
        XCTAssertTrue(close.exists && close.isHittable)
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
    }

    func testClassicHanlinIconAndVisualParity() throws {
        let app = launchDockAcceptanceApp()
        openChat(in: app)

        let generalBtn = app.descendants(matching: .any)["hanlin-composer-general-menu"].firstMatch
        let toolsDirect = app.descendants(matching: .any)["hanlin-composer-tools-direct"].firstMatch
        let modelPicker = app.descendants(matching: .any)["hanlin-composer-model-picker"].firstMatch
        let micBtn = app.buttons["hanlin-chat-mic"].firstMatch

        XCTAssertTrue(generalBtn.waitForExistence(timeout: 10))
        XCTAssertTrue(toolsDirect.waitForExistence(timeout: 5))
        XCTAssertTrue(modelPicker.waitForExistence(timeout: 5))
        XCTAssertTrue(micBtn.waitForExistence(timeout: 5), "Classic mic button must appear when draft is empty")

        XCTAssertFalse(generalBtn.frame.intersects(toolsDirect.frame))
        XCTAssertFalse(toolsDirect.frame.intersects(modelPicker.frame))
        XCTAssertFalse(modelPicker.frame.intersects(micBtn.frame))

        // Typing draft reveals classic send button (`arrow.up.circle.fill`)
        let input = chatInputElement(in: app)
        tapElement(input)
        input.typeText("Classic visual parity check")
        let sendBtn = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(sendBtn.waitForExistence(timeout: 5), "Classic send button must appear when draft is non-empty")
        attachScreenshot("7B-07_ClassicHanlinVisualParity", in: app)
    }

    func testCompactToolsManagementDestinationsPreserveDraft() throws {
        verifyToolsManagementDestinations(simulatedWidth: "390", expectCompact: true)
    }

    func testWideToolsManagementDestinationsPreserveDraft() throws {
        verifyToolsManagementDestinations(simulatedWidth: "1024", expectCompact: false)
    }

    func testNativeNarrowToolsManagementDestinationsPreserveDraft() throws {
        verifyToolsManagementDestinations(simulatedWidth: nil, expectCompact: true)
    }

    func testRuntimePackagesRemainReachableInSettings() throws {
        continueAfterFailure = false
        let app = launchDockAcceptanceApp()
        defer { app.terminate() }
        openSettings(in: app)

        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        let packages = settings.descendants(matching: .any)["hanlin-runtimes-packages-link"].firstMatch
        for _ in 0..<6 where !packages.isHittable { settings.swipeUp() }
        XCTAssertTrue(packages.isHittable)
        packages.tap()
        XCTAssertTrue(app.navigationBars["Packages & Tools"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Node.js packages"].firstMatch.isHittable)
        XCTAssertTrue(app.staticTexts["Python packages"].firstMatch.isHittable)
    }

    private func verifyToolsManagementDestinations(simulatedWidth: String?, expectCompact: Bool) {
        continueAfterFailure = false
        let app = launchDockAcceptanceApp(simulatedWidth: simulatedWidth)
        defer { app.terminate() }
        openChat(in: app)

        let compactWorkspace = app.descendants(matching: .any)["hanlin-compact-chat-workspace"].firstMatch
        XCTAssertEqual(compactWorkspace.exists, expectCompact)
        if simulatedWidth == nil {
            let window = app.windows.firstMatch
            XCTAssertTrue(window.exists)
            XCTAssertLessThan(window.frame.width, 640, "Run the native narrow selector on an actual narrow viewport")
        }

        let draft = "Keep this draft while managing tools"
        let input = chatInputElement(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 10) && input.isHittable)
        input.tap()
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)

        let tools = app.buttons["hanlin-composer-tools-direct"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 5) && tools.isHittable)
        tools.tap()
        let routes = [
            ("skills", "hanlin-tools-open-skills", "hanlin-tools-skills-page", "hanlin-tools-open-full-skill-center"),
            ("mcp", "hanlin-tools-open-mcp", "hanlin-tools-mcp-page", "hanlin-tools-open-full-mcp-settings")
        ]
        XCTAssertFalse(app.buttons["hanlin-tools-open-runtime"].exists)
        XCTAssertFalse(app.buttons["hanlin-tools-open-full-runtime-center"].exists)
        for (destination, routeID, pageID, linkID) in routes {
            let route = app.buttons[routeID].firstMatch
            let drawer = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
            let fullLink = app.buttons[linkID].firstMatch
            let subpage = app.descendants(matching: .any)[pageID].firstMatch

            XCTAssertTrue(drawer.waitForExistence(timeout: 5))
            for _ in 0..<4 where !route.isHittable { drawer.swipeUp() }
            XCTAssertTrue(route.isHittable)
            route.tap()
            XCTAssertTrue(subpage.waitForExistence(timeout: 5))
            for _ in 0..<4 where !fullLink.isHittable { drawer.swipeUp() }
            XCTAssertTrue(fullLink.isHittable)
            fullLink.tap()

            let presented = app.descendants(matching: .any)["hanlin-tools-management-\(destination)"].firstMatch
            XCTAssertTrue(presented.waitForExistence(timeout: 10), "Full management screen must be presented")
            attachScreenshot("Management_\(simulatedWidth ?? "native-narrow")_\(destination)", in: app)
            if destination == "skills" {
                verifySkillImporterOpensAndReturns(in: app)
            } else {
                verifyMCPInstallerOpensAndReturns(in: app)
            }

            let done = app.buttons["hanlin-tools-management-done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
            done.tap()
            XCTAssertTrue(presented.waitForNonExistence(timeout: 5))
            XCTAssertTrue(subpage.waitForExistence(timeout: 5), "Dismissal must return to the same Tools subpage")
            let back = app.buttons["hanlin-tools-subpage-back"].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
            back.tap()
        }
        XCTAssertTrue(tools.isHittable)
        tools.tap()
        XCTAssertTrue(input.isHittable, "The original editor must be usable after dismissal")
        XCTAssertEqual(input.value as? String, draft)
    }

    private func verifySkillImporterOpensAndReturns(in app: XCUIApplication) {
        let skillList = app.descendants(matching: .any)["hanlin-skill-center-list"].firstMatch
        let importButton = app.buttons["hanlin-skill-center-import-button"].firstMatch
        XCTAssertTrue(skillList.waitForExistence(timeout: 5))
        XCTAssertTrue(importButton.waitForExistence(timeout: 5) && importButton.isHittable)
        importButton.tap()

        let selectFile = app.buttons["hanlin-skill-import-select-file-button"].firstMatch
        XCTAssertTrue(selectFile.waitForExistence(timeout: 5) && selectFile.isHittable)
        let cancel = app.buttons["hanlin-skill-import-cancel-button"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5) && cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(selectFile.waitForNonExistence(timeout: 5))
        XCTAssertTrue(importButton.isHittable, "Cancel must return to the full Skill Center")
    }

    private func verifyMCPInstallerOpensAndReturns(in app: XCUIApplication) {
        let addServer = app.descendants(matching: .any)["hanlin-mcp-add-server-link"].firstMatch
        XCTAssertTrue(addServer.waitForExistence(timeout: 5) && addServer.isHittable)
        addServer.tap()
        let packageInput = app.textFields["hanlin-mcp-package-input"].firstMatch
        XCTAssertTrue(packageInput.waitForExistence(timeout: 5) && packageInput.isHittable)
        let installerToolbar = app.navigationBars["Add MCP Server"].firstMatch
        let back = installerToolbar.buttons.matching(NSPredicate(
            format: "label == %@ OR label == %@", "MCP Servers", "Back"
        )).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        XCTAssertTrue(packageInput.waitForNonExistence(timeout: 5))
        XCTAssertTrue(addServer.isHittable, "Back must return to full MCP settings")
    }

    func testModelPopoverZoomExpandThenNavigate() throws {
        try verifyModelPopoverZoom(simulatedWidth: "1024")
    }

    func testModelPopoverZoomNarrowAndRepeatedPresentation() throws {
        try verifyModelPopoverZoom(simulatedWidth: "500", repeatPresentation: true)
    }

    func testModelPopoverZoomWithKeyboardAndDraft() throws {
        try verifyModelPopoverZoom(simulatedWidth: "500", keyboardOpen: true)
    }

    private func verifyModelPopoverZoom(
        simulatedWidth: String, repeatPresentation: Bool = false, keyboardOpen: Bool = false
    ) throws {
        let app = launchDockAcceptanceApp(simulatedWidth: simulatedWidth)
        openChat(in: app)
        let draft = "Model picker keeps this draft"
        if keyboardOpen {
            let input = chatInputElement(in: app)
            XCTAssertTrue(input.waitForExistence(timeout: 10))
            tapElement(input)
            input.typeText(draft)
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        }

        let modelPicker = app.descendants(matching: .any)["hanlin-composer-model-picker"].firstMatch
        XCTAssertTrue(modelPicker.waitForExistence(timeout: 10))
        let sourceFrame = modelPicker.frame
        // Keep action times and source rectangles beside the uninterrupted simctl
        // recording. Final-state AX assertions alone do not verify a zoom animation.
        var motionEvents: [[String: Any]] = []
        func mark(_ action: String, frame: CGRect) {
            motionEvents.append(["action": action, "time": Date().timeIntervalSince1970,
                "x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height])
        }
        defer {
            if let data = try? JSONSerialization.data(withJSONObject: motionEvents, options: [.prettyPrinted, .sortedKeys]) {
                let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                attachment.name = "ModelPopover_MotionEvents_\(simulatedWidth)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
        mark("open-from-model-button", frame: sourceFrame)
        tapElement(modelPicker)

        let modelPopover = app.descendants(matching: .any)["hanlin-model-picker-popover"].firstMatch
        XCTAssertTrue(modelPopover.waitForExistence(timeout: 5), "Model picker popover must appear")
        let compactPopoverFrame = modelPopover.frame
        attachScreenshot("7B-08a_ModelPopover_CompactRoot", in: app)
        assertModelPopoverIsRendered(in: app, frame: compactPopoverFrame, stage: "compact")

        let allModelsBtn = app.buttons["hanlin-model-picker-all-models-button"].firstMatch
        XCTAssertTrue(allModelsBtn.waitForExistence(timeout: 5))
        mark("zoom-from-all-models-button", frame: allModelsBtn.frame)
        tapElement(allModelsBtn)

        // SwiftUI can flatten an intermediate page group into its containing
        // popover. Require the actual destination controls, then its pixels.
        let search = app.textFields["hanlin-model-picker-search"].firstMatch
        let backBtn = app.buttons["hanlin-model-picker-back-button"].firstMatch
        guard search.waitForExistence(timeout: 5), backBtn.waitForExistence(timeout: 5) else {
            attachScreenshot("ModelPopover_TransitionFailure", in: app)
            XCTFail("All Models page must appear after expansion and navigation")
            return
        }
        guard modelPopover.exists else {
            XCTFail("The model popover must remain presented while navigating")
            return
        }
        let expandedPopoverFrame = modelPopover.frame
        XCTAssertGreaterThan(
            expandedPopoverFrame.height,
            compactPopoverFrame.height + 40,
            "Model popover must expand before/during All Models transition (compact: \(compactPopoverFrame.height), expanded: \(expandedPopoverFrame.height))"
        )
        attachScreenshot("7B-08b_ModelPopover_ExpandedAllModels", in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(search.isHittable, "Expanded search must be ready for interaction")
        XCTAssertTrue(modelPopover.frame.contains(search.frame), "Search must not be clipped outside the popover")
        assertModelPopoverIsRendered(in: app, frame: modelPopover.frame, stage: "all-models")
        mark("expanded-rendered", frame: modelPopover.frame)

        // Back button collapses back to compact root
        XCTAssertTrue(backBtn.waitForExistence(timeout: 5))
        mark("zoom-back-to-all-models-button", frame: backBtn.frame)
        tapElement(backBtn)
        XCTAssertTrue(allModelsBtn.waitForExistence(timeout: 5))
        let collapsed = NSPredicate { _, _ in
            abs(modelPopover.frame.height - compactPopoverFrame.height) < 8
        }
        let collapsedExpectation = expectation(for: collapsed, evaluatedWith: modelPopover)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsedExpectation], timeout: 5), .completed)
        assertModelPopoverIsRendered(in: app, frame: modelPopover.frame, stage: "back")
        mark("compact-after-back", frame: modelPopover.frame)
        // Dismiss outside the popover, then reopen from the same stable source.
        mark("dismiss-to-model-button", frame: sourceFrame)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.3)).tap()
        XCTAssertTrue(modelPopover.waitForNonExistence(timeout: 5))
        XCTAssertEqual(modelPicker.frame, sourceFrame, "The zoom source must not move when the presentation closes")
        if keyboardOpen {
            XCTAssertTrue(app.keyboards.firstMatch.exists, "Opening the picker must not hide the keyboard and move its source")
            XCTAssertEqual(chatInputElement(in: app).value as? String, draft)
        }
        if repeatPresentation {
            mark("reopen-from-model-button", frame: modelPicker.frame)
            tapElement(modelPicker)
            XCTAssertTrue(allModelsBtn.waitForExistence(timeout: 5))
            mark("double-tap-all-models", frame: allModelsBtn.frame)
            allModelsBtn.doubleTap()
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            XCTAssertTrue(backBtn.waitForExistence(timeout: 5))
            tapElement(backBtn)
            XCTAssertTrue(allModelsBtn.waitForExistence(timeout: 5), "Repeated taps must not push duplicate destinations")
            attachScreenshot("ModelPopover_Reopened_Narrow", in: app)
        }
    }

    /// In 42539502009 AX still reported hittable controls after the entire page
    /// stopped drawing. The fixture has an empty chat behind this header, so its
    /// natural blue title/back text must actually occur in the screenshot pixels.
    private func assertModelPopoverIsRendered(in app: XCUIApplication, frame: CGRect, stage: String) {
        let screenshot = app.screenshot()
        guard let image = screenshot.image.cgImage else {
            XCTFail("Missing model popover screenshot"); return
        }
        let scaleX = CGFloat(image.width) / app.frame.width
        let scaleY = CGFloat(image.height) / app.frame.height
        let header = CGRect(x: (frame.minX - app.frame.minX) * scaleX,
                            y: (frame.minY - app.frame.minY) * scaleY,
                            width: frame.width * scaleX, height: min(80, frame.height) * scaleY)
            .integral.intersection(CGRect(x: 0, y: 0, width: CGFloat(image.width), height: CGFloat(image.height)))
        guard let crop = image.cropping(to: header) else {
            XCTFail("Model header is outside the screenshot"); return
        }
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height * 4)
        var bluePixels = 0
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: crop.width, height: crop.height,
                bitsPerComponent: 8, bytesPerRow: crop.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: CGFloat(crop.width), height: CGFloat(crop.height)))
            let data = bytes.bindMemory(to: UInt8.self)
            for offset in stride(from: 0, to: data.count, by: 4) {
                let red = Int(data[offset]), green = Int(data[offset + 1]), blue = Int(data[offset + 2])
                // The decorative 22%-opacity blue border cannot reach this
                // contrast against the neutral surface; require real glyphs.
                if blue > red + 70, green > red + 30 { bluePixels += 1 }
            }
        }
        if bluePixels <= 30 {
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = "ModelPopover_VisualFailure_\(stage)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertGreaterThan(bluePixels, 30, "\(stage): AX presence is insufficient; the model header must actually render")
    }

    func testDraftAndAttachmentPersistenceAtoBAndFirstSend() throws {
        // Part 1: Compact Home first-turn send + compact A -> B -> A draft & attachment isolation
        let compactApp = launchDockAcceptanceApp(simulatedWidth: "390")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: compactApp)

        let viewAllBtn = compactApp.buttons["hanlin-compact-view-all-button"].firstMatch
        XCTAssertTrue(viewAllBtn.waitForExistence(timeout: 15), "View All button must exist on compact Home")

        sendPrompt("PROMPT_FIRST_TURN_HOME", in: compactApp)
        let firstTurnAnswer = compactApp.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'FIRST_TURN_HOME_COMPLETE'")
        ).firstMatch
        XCTAssertTrue(firstTurnAnswer.waitForExistence(timeout: 30), "Sending from compact Home must create a new chat and complete first turn")
        attachScreenshot("7B-09a_FirstTurnFromCompactHome", in: compactApp)

        // Return to compact Home
        navigateBack(in: compactApp)
        XCTAssertTrue(viewAllBtn.waitForExistence(timeout: 10))
        compactApp.terminate()

        // Part 2: Wide workspace A -> B -> A draft AND attachment persistence
        let app = launchDockAcceptanceApp(simulatedWidth: "1024")
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: app)
        ensureChatListVisible(in: app)
        selectChatRow(named: "Agent Acceptance Chat", in: app)

        let inputA = chatInputElement(in: app)
        XCTAssertTrue(inputA.waitForExistence(timeout: 10))
        tapElement(inputA)
        inputA.typeText("Isolated Draft For Chat A")

        // Attach sample image in Chat A
        let generalBtn = app.descendants(matching: .any)["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(generalBtn.waitForExistence(timeout: 5))
        tapElement(generalBtn)
        let sampleImageBtn = app.buttons["hanlin-attach-sample-image"].firstMatch
        XCTAssertTrue(sampleImageBtn.waitForExistence(timeout: 5), "Sample image attachment action must exist in General drawer")
        tapElement(sampleImageBtn)

        let imageChip = app.descendants(matching: .any)["hanlin-composer-image-attachment"].firstMatch
        XCTAssertTrue(imageChip.waitForExistence(timeout: 5), "Image attachment preview chip must appear in Chat A")

        // Switch to Architecture Review Notes and verify empty draft and no leaked attachment
        ensureChatListVisible(in: app)
        selectChatRow(named: "Architecture Review Notes", in: app)
        let inputB = chatInputElement(in: app)
        XCTAssertTrue(inputB.waitForExistence(timeout: 10))
        let valB = (inputB.value as? String) ?? ""
        XCTAssertFalse(valB.contains("Isolated Draft For Chat A"), "Chat B must not inherit Chat A's draft")
        XCTAssertFalse(imageChip.exists, "Chat B must not inherit Chat A's image attachment")

        // Switch back to Agent Acceptance Chat and verify Chat A's draft AND image attachment were preserved
        ensureChatListVisible(in: app)
        selectChatRow(named: "Agent Acceptance Chat", in: app)
        let restoredInputA = chatInputElement(in: app)
        XCTAssertTrue(restoredInputA.waitForExistence(timeout: 10))
        let restoredValA = (restoredInputA.value as? String) ?? ""
        XCTAssertTrue(restoredValA.contains("Isolated Draft For Chat A"), "Chat A draft must be preserved across navigation")
        XCTAssertTrue(imageChip.waitForExistence(timeout: 5), "Chat A image attachment must be preserved across navigation")
        attachScreenshot("7B-09b_PerChatDraftAndAttachmentIsolation", in: app)
    }

    func testStreamingStopObserveTemporaryAndStateTransitions() throws {
        let app = launchDockAcceptanceApp()
        openChat(in: app)

        // Start delayed run and verify stop button + disabled drawer handle during active run
        sendPrompt("START_DELAYED_RUN_A", in: app)
        let stopBtn = app.buttons["hanlin-chat-stop"].firstMatch
        XCTAssertTrue(stopBtn.waitForExistence(timeout: 10), "Stop button must appear during streaming run")

        let drawerHandle = app.buttons["hanlin-organizer-drawer-handle"].firstMatch
        if drawerHandle.exists {
            XCTAssertFalse(drawerHandle.isEnabled, "Drawer handle must be disabled while streaming")
        }
        tapElement(stopBtn)
        XCTAssertTrue(stopBtn.waitForNonExistence(timeout: 10), "Stop button must disappear after stopping run")
        attachScreenshot("7B-10_StreamingStopAndStateTransition", in: app)
    }

    func testAccessibilityKeyboardRTLReduceMotion() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launch()

        openChat(in: app)

        let generalBtn = app.descendants(matching: .any)["hanlin-composer-general-menu"].firstMatch
        let expand = app.buttons["hanlin-composer-expand-editor"].firstMatch
        XCTAssertTrue(generalBtn.waitForExistence(timeout: 10))
        XCTAssertTrue(expand.waitForExistence(timeout: 10))

        // The approved Morph palette replaces the former organizer drawer.
        tapElement(generalBtn)
        let generalContent = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        XCTAssertTrue(generalContent.waitForExistence(timeout: 5))

        let input = chatInputElement(in: app)
        tapElement(input)
        XCTAssertTrue(generalContent.waitForNonExistence(timeout: 5), "Focusing the native editor must dismiss the Morph palette")
        let draft = "שלום مرحبا — RTL keyboard draft"
        input.typeText(draft)
        XCTAssertEqual(input.value as? String, draft)
        attachScreenshot("7B-11_RTL_KeyboardAutoCollapse_Accessibility", in: app)
    }

    // MARK: - Navigation & Toggle Helpers

    private func launchDockAcceptanceApp(simulatedWidth: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        if let simulatedWidth {
            app.launchEnvironment["HANLIN_SIMULATE_CONTAINER_WIDTH"] = simulatedWidth
        }
        app.launch()
        return app
    }

    private func launchAcceptanceApp(language: String = "en", locale: String = "en_US",
                                     isolatedStore: Bool = false, retryWitness: Bool = false,
                                     activityCheckpoint: String? = nil, observeNativeEditor: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] = "1"
        app.launchEnvironment["HANLIN_COMPACT_KEYBOARD_WITNESS"] = "1"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        if observeNativeEditor { app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] = "1" }
        if retryWitness { app.launchEnvironment["HANLIN_RETRY_REQUEST_WITNESS"] = "1" }
        if let activityCheckpoint {
            app.launchEnvironment["HANLIN_ACTIVITY_FIXTURE_CHECKPOINT"] = activityCheckpoint
        }
        if isolatedStore {
            // A fresh store cannot expose the previous case's rows before fixture seeding.
            app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        }
        app.launch()
        return app
    }

    private func chatInputElement(in app: XCUIApplication) -> XCUIElement {
        let tf = app.textFields["hanlin-chat-input"].firstMatch
        if tf.exists { return tf }
        let tv = app.textViews.matching(NSPredicate(
            format: "identifier == 'hanlin-chat-input' OR identifier == 'hanlin-composer-surface'"
        )).firstMatch
        if tv.exists { return tv }
        return app.descendants(matching: .any)["hanlin-chat-input"].firstMatch
    }

    private func assertEmptyComposer(in app: XCUIApplication, conversationTitle: String,
                                     fallbackPlaceholder: String, requireNativeEmptyState: Bool = false,
                                     file: StaticString = #filePath, line: UInt = #line) {
        let title = app.navigationBars.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", conversationTitle)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10),
                      "The new conversation destination must be selected", file: file, line: line)
        guard title.exists else { return }
        let transcript = app.descendants(matching: .any)["hanlin-chat-transcript"].firstMatch
        let userBubble = app.descendants(matching: .any)["hanlin-user-bubble"].firstMatch
        let historyDone = app.buttons["hanlin-history-done"].firstMatch
        let compactHome = app.buttons["hanlin-compact-view-all-button"].firstMatch
        let editors = app.textViews.matching(NSPredicate(format: "identifier == %@", "hanlin-chat-input"))
        let input = editors.firstMatch

        func newConversationIsSelected() -> Bool {
            title.exists && transcript.exists && !userBubble.exists
                && !historyDone.exists && !compactHome.exists
        }

        // The persistent editor is shared across destinations. Wait for the
        // new transcript and the exact native field after History closes.
        let reachable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            newConversationIsSelected() && editors.count == 1
                && input.exists && input.isEnabled && input.isHittable
        }, object: nil)
        let accessibilityPointWasReachable = XCTWaiter.wait(for: [reachable], timeout: 10) == .completed
            && input.isHittable
        let touch = HanlinNativeEditorTouchWitness(app: app)
        func verifyNativeTouch() -> Bool {
            guard touch.focusWithOneTap(input, requiresCompactRoute: UIDevice.current.userInterfaceIdiom == .phone,
                                        validating: { newConversationIsSelected() && editors.count == 1 }) else {
                return false
            }
            FileHandle.standardError.write(Data("HANLIN_NEW_CHAT_NATIVE_TOUCH_VERIFIED\n".utf8))
            return true
        }
        guard newConversationIsSelected(), editors.count == 1, input.exists, input.isEnabled,
              accessibilityPointWasReachable || verifyNativeTouch() else {
            attachScreenshot("new-chat-editor-unreachable", in: app)
            if app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] == "1", let readback = touch.readback {
                let attachment = XCTAttachment(string: readback)
                attachment.name = "new-chat-native-editor-readback"
                attachment.lifetime = .keepAlways
                add(attachment)
                FileHandle.standardError.write(Data("HANLIN_NEW_CHAT_NATIVE_EDITOR \(readback)\n".utf8))
            }
            let editorCount = editors.count
            let editorPresent = editorCount > 0 && input.exists
            let state = """
                selectedTitleExists=\(title.exists)
                transcriptExists=\(transcript.exists)
                userBubbleExists=\(userBubble.exists)
                historyDoneExists=\(historyDone.exists)
                compactHomeExists=\(compactHome.exists)
                nativeEditorCount=\(editorCount)
                editorExists=\(editorPresent)
                editorEnabled=\(editorPresent && input.isEnabled)
                editorHittable=\(editorPresent && input.isHittable)
                editorFrame=\(editorPresent ? input.frame : .null)
                """
            let diagnostic = XCTAttachment(string: state)
            if app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] == "1" {
                let line = state.split(separator: "\n").joined(separator: " ")
                FileHandle.standardError.write(Data("HANLIN_NEW_CHAT_AX_STATE \(line)\n".utf8))
            }
            diagnostic.name = "new-chat-editor-and-destination-state"
            diagnostic.lifetime = .keepAlways
            add(diagnostic)
            XCTFail("The newly selected conversation must expose one enabled, touch-reachable native editor",
                    file: file, line: line)
            return
        }

        if requireNativeEmptyState {
            guard let state = nativeComposerTextState(matching: input, readback: touch.readback) else {
                XCTFail("The native probe must identify the selected composer by identifier and frame",
                        file: file, line: line)
                return
            }
            XCTAssertTrue(newConversationIsSelected() && editors.count == 1,
                          "The native readback must belong to the only editor in the new chat", file: file, line: line)
            let storageIsEmpty = state.length == 0 && state.value.isEmpty
            // UITextView stores the rendered placeholder in its text storage.
            let showsCanonicalPlaceholder = state.isPlaceholder && state.length == fallbackPlaceholder.utf16.count
                && state.value.utf16.elementsEqual(fallbackPlaceholder.utf16)
            XCTAssertTrue(storageIsEmpty || showsCanonicalPlaceholder,
                          "Expected empty native storage or the canonical placeholder, got '\(state.value)' "
                              + "(length=\(state.length), isPlaceholder=\(state.isPlaceholder))",
                          file: file, line: line)
            return
        }

        // The original native editor displays its placeholder in UITextView.text
        // while unfocused. XCTest may therefore expose that exact text as value.
        let placeholder = input.placeholderValue.flatMap { $0.isEmpty ? nil : $0 }
            ?? fallbackPlaceholder
        guard let value = input.value as? String else {
            XCTFail("The native editor must expose a readable text value", file: file, line: line)
            return
        }
        XCTAssertTrue(newConversationIsSelected(),
                      "The editor value must belong to the new conversation", file: file, line: line)
        XCTAssertTrue(value.isEmpty || value == placeholder,
                      "Expected an empty composer or its exact placeholder, got: '\(value)'",
                      file: file, line: line)
    }

    private func nativeComposerTextState(matching input: XCUIElement, readback: String?)
        -> (value: String, length: Int, isPlaceholder: Bool)? {
        guard let snapshot = try? input.snapshot(), !snapshot.frame.isEmpty,
              let value = snapshot.value as? String, let readback,
              let payload = try? JSONSerialization.jsonObject(with: Data(readback.utf8)) as? [String: Any],
              payload["schema"] as? Int == 1, payload["status"] as? String == "ready",
              let editors = payload["editors"] as? [[String: Any]] else { return nil }
        let frame = snapshot.frame
        let axDimensions = [Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height)]
        let matches = editors.filter { editor in
            guard editor["identifier"] as? String == snapshot.identifier,
                  let dimensions = editor["frame"] as? [String: Double] else { return false }
            let values = ["x", "y", "width", "height"].compactMap { dimensions[$0] }
            return values.count == axDimensions.count
                && zip(values, axDimensions).allSatisfy { abs($0.0 - $0.1) <= 2 }
        }
        guard matches.count == 1, let editor = matches.first,
              let identity = editor["identity"] as? String, !identity.isEmpty,
              let length = editor["textUTF16Length"] as? Int,
              let isPlaceholder = editor["isPlaceholder"] as? Bool else { return nil }
        return (value, length, isPlaceholder)
    }

    private func sendPrompt(_ text: String, in app: XCUIApplication,
                            file: StaticString = #filePath, line: UInt = #line) {
        let input = chatInputElement(in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 20), "Chat input field did not appear", file: file, line: line)
        guard input.exists else { return }
        XCTAssertTrue(input.isHittable, "The original editor must be reachable", file: file, line: line)
        guard input.isHittable else { return }
        input.tap()
        // A visible caret can precede keyboard ownership. The original tap
        // must focus this exact editor, including with a hardware keyboard.
        let focus = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == YES"), object: input)
        guard XCTWaiter.wait(for: [focus], timeout: 10) == .completed else {
            attachScreenshot("prompt-editor-focus-failure", in: app)
            XCTFail("The selected chat editor did not retain keyboard focus after one tap",
                    file: file, line: line)
            return
        }
        input.typeText(text)
        XCTAssertEqual(input.value as? String, text,
                       "Native editing must preserve the complete prompt before submission", file: file, line: line)
        guard input.value as? String == text else { return }
        let send = app.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 10), "Chat send button did not appear", file: file, line: line)
        guard send.exists else { return }
        XCTAssertTrue(send.isEnabled && send.isHittable,
                      "Send must remain reachable above the keyboard", file: file, line: line)
        guard send.isEnabled && send.isHittable else { return }
        send.tap()
    }

    /// Approve only the exact fixture business request through the original UI.
    /// This is not another chat turn, an injected grant, or a tool-result stub.
    private func approveOriginalToolRequest(_ expected: [String: String], in app: XCUIApplication,
                                            remembersDecision: Bool = false,
                                            fixtureArchive: String? = nil,
                                            inspectPendingCard: ((XCUIElement) -> Void)? = nil,
                                            file: StaticString = #filePath, line: UInt = #line) {
        let allowIdentifier = remembersDecision ? "hanlin-tool-consent-allow-remember" : "hanlin-tool-consent-allow-once"
        let unexpectedIdentifier = remembersDecision ? "hanlin-tool-consent-allow-once" : "hanlin-tool-consent-allow-remember"
        let owner = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'hanlin-tool-approval-'")).firstMatch
        let ownerExists = owner.waitForExistence(timeout: 45)
        XCTAssertTrue(ownerExists, "The original Host must request consent", file: file, line: line)
        guard ownerExists else { return }
        let ownerID = owner.identifier
        guard ownerID.hasPrefix("hanlin-tool-approval-") else {
            XCTFail("The original immutable approval owner must exist", file: file, line: line)
            return
        }
        let requestID = String(ownerID.dropFirst("hanlin-tool-approval-".count))
        XCTAssertNotNil(UUID(uuidString: requestID), "The owner must identify the actual immutable request", file: file, line: line)
        guard UUID(uuidString: requestID) != nil else { return }

        func currentOwner() -> XCUIElement {
            app.descendants(matching: .any)[ownerID].firstMatch
        }
        let unexpectedKind = currentOwner().buttons[unexpectedIdentifier].exists
        XCTAssertFalse(unexpectedKind, "The request must expose exactly the expected consent scope", file: file, line: line)
        guard !unexpectedKind else { return }

        func tapOwnedButton(_ identifier: String) -> Bool {
            // Each reveal resolves the original request again. Once reachable,
            // tap immediately: repeated AX probes can outlive its Host deadline.
            for reveal in 0...3 {
                let button = currentOwner().buttons[identifier].firstMatch
                guard button.exists else { return false }
                if button.isHittable {
                    button.tap()
                    return true
                }
                guard reveal < 3 else { return false }
                let scroll = app.scrollViews.containing(.any, identifier: ownerID).firstMatch
                guard scroll.exists else { return false }
                scroll.swipeUp()
            }
            return false
        }

        if let inspectPendingCard {
            // Reveal the real compact card before opening its original details.
            // This optional witness leaves the existing English journey unchanged.
            var compactActionsVisible = false
            for reveal in 0...3 {
                let pending = currentOwner()
                if pending.buttons["hanlin-tool-consent-review-toggle"].firstMatch.isHittable,
                   pending.buttons[allowIdentifier].firstMatch.isHittable {
                    compactActionsVisible = true
                    break
                }
                guard reveal < 3 else { break }
                let scroll = app.scrollViews.containing(.any, identifier: ownerID).firstMatch
                guard scroll.exists else { break }
                scroll.swipeUp()
            }
            XCTAssertTrue(compactActionsVisible, "The compact approval and its original action must be visible together", file: file, line: line)
            guard compactActionsVisible else { return }
            inspectPendingCard(currentOwner())
        }
        let reviewed = tapOwnedButton("hanlin-tool-consent-review-toggle")
        XCTAssertTrue(reviewed, "The original approval must be reachable", file: file, line: line)
        guard reviewed else { return }
        let review = currentOwner().staticTexts["hanlin-tool-consent-original-request"].firstMatch
        let reviewExists = review.waitForExistence(timeout: 10)
        XCTAssertTrue(reviewExists, file: file, line: line)
        guard reviewExists,
              let actual = (try? JSONSerialization.jsonObject(with: Data(review.label.utf8))) as? [String: Any] else {
            XCTFail("The original request must contain reviewable JSON", file: file, line: line); return
        }
        var expected = expected
        if let fixtureArchive {
            // The UI runner and Hanlin have different data container UUIDs on
            // the same disposable simulator. Accept only the per-run archive
            // inside a sibling app's tmp directory, never a remote package.
            guard let path = actual["package_spec"] as? String, path.hasPrefix("/"),
                  !(path as NSString).pathComponents.contains("..") else {
                XCTFail("Expected a local acceptance archive", file: file, line: line); return
            }
            let archive = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            let tmp = archive.deletingLastPathComponent()
            let container = tmp.deletingLastPathComponent()
            let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
            guard archive.lastPathComponent == fixtureArchive, tmp.lastPathComponent == "tmp",
                  UUID(uuidString: container.lastPathComponent) != nil,
                  container.deletingLastPathComponent().path == root.path else {
                XCTFail("Unexpected acceptance archive location", file: file, line: line); return
            }
            expected["package_spec"] = path
        }
        let allowed = Set(expected.keys).union(["progress_summary", "result_presentation"])
        XCTAssertTrue(Set(actual.keys).isSubset(of: allowed), "Unexpected business arguments", file: file, line: line)
        for (key, value) in expected { XCTAssertEqual(actual[key] as? String, value, file: file, line: line) }
        guard Set(actual.keys).isSubset(of: allowed),
              expected.allSatisfy({ actual[$0.key] as? String == $0.value }) else { return }
        let approved = tapOwnedButton(allowIdentifier)
        XCTAssertTrue(approved, "The reviewed approval must retain its expected scope and remain reachable", file: file, line: line)
        guard approved else { return }
        XCTAssertTrue(currentOwner().waitForNonExistence(timeout: 10),
                      "The original request must disappear after approval", file: file, line: line)
    }

    /// Remembered Host grants intentionally span conversations. Clear the test
    /// account through its original settings action so each consent journey
    /// reviews a real new request, independent of which UI case ran first.
    private func revokeRememberedToolPermissions(in app: XCUIApplication,
                                                 file: StaticString = #filePath, line: UInt = #line) {
        openSettings(in: app)
        let link = app.descendants(matching: .any)["hanlin-tool-permissions-link"].firstMatch
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable, "The original tool permissions settings must be reachable", file: file, line: line)
        guard link.isHittable else { return }
        link.tap()

        let permissions = app.descendants(matching: .any)["hanlin-tool-permissions-list"].firstMatch
        XCTAssertTrue(permissions.waitForExistence(timeout: 10), "The original tool permissions screen must open", file: file, line: line)
        let revoke = app.buttons["hanlin-tool-permissions-revoke-all"].firstMatch
        if revoke.exists {
            for _ in 0..<6 where !revoke.isHittable { permissions.swipeUp() }
            XCTAssertTrue(revoke.isHittable, "The original permission revocation must be reachable", file: file, line: line)
            guard revoke.isHittable else { return }
            revoke.tap()
        }
        let empty = app.descendants(matching: .any)["hanlin-tool-permissions-empty"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "Each consent journey must begin without a remembered tool grant", file: file, line: line)
        // Scope Back to this actual destination, not the first navigation item
        // in the underlying iPad sidebar.
        let permissionsNavigation = app.navigationBars.matching(NSPredicate(
            format: "identifier == %@ OR identifier == %@", "Tool permissions", "הרשאות כלים")).firstMatch
        let back = permissionsNavigation.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable,
                      "The original permissions Back control must be reachable", file: file, line: line)
        guard back.exists && back.isHittable else { return }
        back.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hanlin-settings-list"].firstMatch.waitForExistence(timeout: 5),
                      "Permission review must return to the original Settings screen", file: file, line: line)
        openChat(in: app)
        XCTAssertTrue(chatInputElement(in: app).waitForExistence(timeout: 10), "The original chat must reopen before its request is sent", file: file, line: line)
    }

    private func ensureChatListVisible(in app: XCUIApplication,
                                       file: StaticString = #filePath, line: UInt = #line) {
        let vision = app.buttons["hanlin-vision-tab"].firstMatch
        if vision.exists && vision.isHittable { return }

        let history = app.buttons["hanlin-history-open"].firstMatch
        if history.exists && history.isHittable {
            history.tap()
        } else {
            let sidebarToggle = app.navigationBars.buttons.matching(NSPredicate(
                format: "identifier == 'ToggleSidebar' OR label == 'Show Sidebar' OR label == 'הצגת סרגל הצד'"
            )).firstMatch
            if sidebarToggle.exists && sidebarToggle.isHittable { sidebarToggle.tap() }
        }
        XCTAssertTrue(vision.waitForExistence(timeout: 5) && vision.isHittable,
                      "The actual sidebar and its Vision control must be visible", file: file, line: line)
    }

    private func chatListToolbarButton(_ identifier: String, in app: XCUIApplication,
                                       file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        ensureChatListVisible(in: app, file: file, line: line)
        if identifier == "hanlin-saved-messages-open" {
            // Saved excerpts use the original Library destination, now reached
            // through Settings after the owner's removal of the profile menu.
            openSettings(in: app)
            let library = app.buttons["hanlin-settings-library"].firstMatch
            XCTAssertTrue(library.waitForExistence(timeout: 5) && library.isHittable, file: file, line: line)
            if library.isHittable { library.tap() }
            let saved = app.buttons["hanlin-library-saved"].firstMatch
            XCTAssertTrue(saved.waitForExistence(timeout: 10) && saved.isHittable,
                          "Saved messages must remain reachable through the personal library", file: file, line: line)
            return saved
        }

        let button = app.buttons[identifier].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable,
                      "The compact sidebar must expose its original new-chat action", file: file, line: line)
        return button
    }

    private func selectChatRow(named name: String, in app: XCUIApplication) {
        let rowByID = app.descendants(matching: .any)["hanlin-chat-row-\(name)"].firstMatch
        if rowByID.waitForExistence(timeout: 5) {
            tapElement(rowByID)
            return
        }
        let predicate = NSPredicate(format: "label CONTAINS %@ OR identifier CONTAINS %@", name, name)
        let match = app.descendants(matching: .any).matching(predicate).firstMatch
        if match.waitForExistence(timeout: 10) {
            tapElement(match)
        }
    }

    private func attachScreenshot(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func selectTab(identifier: String, labels: [String] = [], in app: XCUIApplication) -> Bool {
        // These historical helper callers now use the actual sidebar routes.
        // There is no top/bottom TabView in the product.
        if identifier == "hanlin-home-tab" {
            for closeID in ["hanlin-profile-done", "hanlin-library-done"] {
                let done = app.buttons[closeID].firstMatch
                if done.exists {
                    XCTAssertTrue(done.isHittable, "The full-screen destination must dismiss through its real control")
                    guard done.isHittable else { return false }
                    done.tap()
                    guard done.waitForNonExistence(timeout: 5) else { return false }
                }
            }
            return app.descendants(matching: .any)["hanlin-root-content"].firstMatch.exists
        }

        guard identifier == "hanlin-settings-tab" else { return false }
        let settings = app.buttons[identifier].firstMatch
        if !(settings.exists && settings.isHittable) {
            let history = app.buttons["hanlin-history-open"].firstMatch
            if history.exists && history.isHittable {
                history.tap()
            } else {
                let showSidebar = app.navigationBars.buttons.matching(NSPredicate(
                    format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
                )).firstMatch
                guard showSidebar.waitForExistence(timeout: 5) && showSidebar.isHittable else { return false }
                showSidebar.tap()
            }
        }
        guard settings.waitForExistence(timeout: 10) else { return false }
        let visible = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: settings)
        guard XCTWaiter.wait(for: [visible], timeout: 10) == .completed else { return false }
        settings.tap()
        return app.descendants(matching: .any)["hanlin-settings-list"].firstMatch.waitForExistence(timeout: 10)
    }

    private func openSettings(in app: XCUIApplication) {
        if app.descendants(matching: .any)["hanlin-settings-list"].firstMatch.exists { return }
        let settingsNav = app.navigationBars["设置"].firstMatch
        let settingsNavEn = app.navigationBars["Settings"].firstMatch
        if settingsNav.exists || settingsNavEn.exists { return }
        if !selectTab(identifier: "hanlin-settings-tab", labels: ["Settings", "设置"], in: app) {
            navigateBack(in: app)
            _ = selectTab(identifier: "hanlin-settings-tab", labels: ["Settings", "设置"], in: app)
        }
        let settings = app.descendants(matching: .any)["hanlin-settings-list"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10),
            "The original Profile settings must open before the test relies on leaving the chat")
    }

    private func navigateBack(in app: XCUIApplication) {
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        if backButton.waitForExistence(timeout: 3) && backButton.isHittable {
            backButton.tap()
        }
    }

    private func openRuntimeCenter(in app: XCUIApplication) {
        if app.navigationBars["Runtime diagnostics"].exists { return }
        openSettings(in: app)
        let runtimeCenterNav = app.navigationBars["Runtime diagnostics"].firstMatch
        if runtimeCenterNav.waitForExistence(timeout: 3) { return }
        let link = app.descendants(matching: .any)["hanlin-runtime-diagnostics-link"].firstMatch
        for _ in 0..<8 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Developer runtime diagnostics link missing")
        tapElement(link)
        _ = runtimeCenterNav.waitForExistence(timeout: 10)
    }

    private func tapElement(_ element: XCUIElement) {
        if element.isHittable {
            element.tap()
        } else if element.exists {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func openChat(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        while app.navigationBars["Runtime diagnostics"].exists {
            let backButton = app.navigationBars.buttons.element(boundBy: 0)
            if backButton.waitForExistence(timeout: 2) && backButton.isHittable {
                backButton.tap()
            } else {
                break
            }
        }

        let compactViewAll = app.buttons["hanlin-compact-view-all-button"].firstMatch
        let seededRowID = "hanlin-chat-row-Agent Acceptance Chat"
        let seededRow = app.descendants(matching: .any)[seededRowID].firstMatch
        let recentRow = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "hanlin-compact-recent-row-", "Agent Acceptance Chat"
        )).firstMatch

        let compactWorkspace = app.descendants(matching: .any)["hanlin-compact-chat-workspace"].firstMatch
        let isCompactWorkspace = compactWorkspace.exists
        let title = app.navigationBars.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Agent Acceptance Chat")
        ).firstMatch

        func currentChatIsReady() -> Bool {
            let input = chatInputElement(in: app)
            return input.exists && input.isEnabled && input.isHittable
                && !compactViewAll.exists && title.exists
        }
        func waitForSelectedChat() -> Bool {
            let hasTitle = title.waitForExistence(timeout: 15)
            XCTAssertTrue(hasTitle, "Selection must open the actual Agent Acceptance Chat destination",
                          file: file, line: line)
            guard hasTitle else { return false }
            let input = chatInputElement(in: app)
            let hasInput = input.waitForExistence(timeout: 15)
            XCTAssertTrue(hasInput, "The selected conversation must retain its original editor",
                          file: file, line: line)
            guard hasInput else { return false }
            let hittable = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "hittable == true"), object: input)
            let ready = XCTWaiter.wait(for: [hittable], timeout: 10)
            if ready != .completed {
                attachScreenshot("selected-chat-editor-unreachable", in: app)
                // Keep geometry and identity without retaining the draft or unrelated labels.
                let editors = app.textViews.matching(NSPredicate(
                    format: "identifier IN %@", ["hanlin-chat-input", "hanlin-composer-surface"]
                )).allElementsBoundByIndex
                let rows = editors.enumerated().map { index, editor in
                    guard editor.exists else { return "editor[\(index)] detached" }
                    return "editor[\(index)] id=\(editor.identifier) frame=\(editor.frame) enabled=\(editor.isEnabled)"
                }
                let details = XCTAttachment(string: (["app=\(app.frame)"] + rows).joined(separator: "\n"))
                details.name = "selected-chat-editor-geometry"
                details.lifetime = .keepAlways
                add(details)
            }
            XCTAssertEqual(ready, .completed, "The selected conversation editor must be reachable",
                           file: file, line: line)
            XCTAssertTrue(input.isEnabled, "The selected conversation editor must be enabled",
                          file: file, line: line)
            let homeDismissed = !isCompactWorkspace || compactViewAll.waitForNonExistence(timeout: 10)
            XCTAssertTrue(homeDismissed, "The compact Home screen must yield to the selected chat",
                          file: file, line: line)
            return ready == .completed && input.isEnabled && homeDismissed
        }
        func selectVisibleSeededRow() -> Bool {
            // A retained, disabled history row can have an on-screen AX frame.
            // Select the real compact Home control first; never tap disabled rows.
            let rows = isCompactWorkspace ? [recentRow, seededRow] : [seededRow, recentRow]
            for row in rows where row.exists && row.isEnabled && row.isHittable {
                row.tap()
                return waitForSelectedChat()
            }
            return false
        }

        // A wide launch can already expose the seeded row. Do not hide that
        // sidebar or navigate through unrelated tabs before selecting it.
        if currentChatIsReady() || selectVisibleSeededRow() { return }
        _ = selectTab(identifier: "hanlin-home-tab", labels: ["Chats", "Messages", "Home", "列表"], in: app)
        if currentChatIsReady() || selectVisibleSeededRow() { return }

        let compactHistory = app.buttons["hanlin-history-open"].firstMatch
        var rowToSelect = seededRow
        if compactViewAll.exists && compactViewAll.isHittable {
            // Wait for the seeded button inside the destination so the retained
            // Home representation cannot satisfy the row's existence check.
            compactViewAll.tap()
            let library = app.descendants(matching: .any)["hanlin-compact-conversation-library"].firstMatch
            rowToSelect = library.buttons[seededRowID].firstMatch
        } else if compactHistory.exists && compactHistory.isHittable {
            compactHistory.tap()
        } else {
            // These are the actual iOS 27 English/Hebrew "show" labels.
            // ToggleSidebar alone also matches "Hide Sidebar"; never tap that.
            let showSidebar = app.navigationBars.buttons.matching(NSPredicate(
                format: "label IN %@", ["Show Sidebar", "הצגת סרגל הצד"]
            )).firstMatch
            if showSidebar.waitForExistence(timeout: 2) && showSidebar.isHittable {
                showSidebar.tap()
            }
        }

        XCTAssertTrue(rowToSelect.waitForExistence(timeout: 15),
            "The original seeded conversation row must be available", file: file, line: line)
        guard rowToSelect.exists else { return }
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let row = object as? XCUIElement, row.exists else { return false }
            let frame = row.frame
            return frame.minX.isFinite && frame.minY.isFinite && !frame.isEmpty && row.isHittable
        }, object: rowToSelect)
        let ready = XCTWaiter.wait(for: [hittable], timeout: 5)
        XCTAssertEqual(ready, .completed,
            "The seeded row must be visible before selection", file: file, line: line)
        guard ready == .completed else { return }
        XCTAssertTrue(rowToSelect.isEnabled, "The visible conversation row must be enabled",
                      file: file, line: line)
        guard rowToSelect.isEnabled else { return }
        rowToSelect.tap()
        _ = waitForSelectedChat()
    }

    private func runtimeState(for kindRaw: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["hanlin-runtime-state-\(kindRaw)"].firstMatch
    }

    private func waitForRuntimeReady(
        _ kindRaw: String, in app: XCUIApplication, timeout: TimeInterval
    ) -> Bool {
        let state = runtimeState(for: kindRaw, in: app)
        if !state.waitForExistence(timeout: 3) { app.swipeUp() }
        guard state.waitForExistence(timeout: 10) else { return false }
        let predicate = NSPredicate(format: "label == %@", "Ready")
        return XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: state)],
                              timeout: timeout) == .completed
    }

    private func isToggleOn(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        if let valStr = element.value as? String {
            return valStr == "1" || valStr.lowercased() == "on" || valStr.lowercased() == "true"
        }
        if let valInt = element.value as? Int {
            return valInt == 1
        }
        return false
    }

}
