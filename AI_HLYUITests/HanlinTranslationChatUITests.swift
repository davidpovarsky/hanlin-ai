import Foundation
import XCTest
import XCUIAutomation

/// Uses the original system provider on an owned test device, not a replacement context.
/// The preparation supplies a real Safari page and selects Hanlin as Translation provider.
/// The navigation case invokes no provider; the Stop case explicitly requires
/// a prepared held-open stream through the original provider configuration.
@MainActor
final class HanlinTranslationChatUITests: XCTestCase {
    func testOriginalSystemTranslationKeepsDraftAndSelectedSourceAcrossNavigation() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
        let (safari, sourceText) = try openOriginalTranslationSheet()

        let openChat = safari.buttons["hanlin-translation-open-chat"].firstMatch
        XCTAssertTrue(openChat.waitForExistence(timeout: 30),
            "The original installed provider must own the real system sheet.")
        let selectedSource = safari.staticTexts["hanlin-translation-home-source"].firstMatch
        XCTAssertTrue(selectedSource.waitForExistence(timeout: 5))
        XCTAssertTrue(selectedSource.label.contains(sourceText))
        capture(safari, "translation-original-home-source")
        openChat.tap()

        let editor = safari.textViews["hanlin-chat-input"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        let draft = "טיוטה בעברית English 👋 — מחיר $5 ונוסחה $x^2$ — התוכן נשמר במעבר בין המסכים"
        editor.tap()
        editor.typeText(draft)
        XCTAssertEqual(editor.value as? String, draft)
        let expand = safari.buttons["hanlin-composer-expand-editor"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        expand.tap()
        XCTAssertEqual(editor.value as? String, draft)
        capture(safari, "translation-original-expanded-editor")
        expand.tap()
        XCTAssertEqual(editor.value as? String, draft)

        let launcher = safari.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(launcher.waitForExistence(timeout: 5))
        launcher.tap()
        let sourceAction = safari.buttons["hanlin-translation-chat-source"].firstMatch
        XCTAssertTrue(sourceAction.waitForExistence(timeout: 5))
        sourceAction.tap()
        let currentSource = safari.staticTexts["hanlin-translation-source-text"].firstMatch
        XCTAssertTrue(currentSource.waitForExistence(timeout: 5))
        XCTAssertTrue(currentSource.label.contains(sourceText))
        capture(safari, "translation-original-source-panel")
        let back = safari.buttons["hanlin-translation-action-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        let home = safari.buttons["hanlin-translation-chat-home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(openChat.waitForExistence(timeout: 10))
        XCTAssertTrue(selectedSource.label.contains(sourceText))
        openChat.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, draft,
            "The shared draft belongs to the provider root, not the popped chat view.")
        capture(safari, "translation-draft-after-home-round-trip")
    }


    /// Requires an explicitly prepared real SSE fixture through the original
    /// extension configuration. A missing fixture is a skip, never acceptance.
    func testOriginalSystemTranslationStopsStreamingAndPreservesTypedDraft() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
        let environment = ProcessInfo.processInfo.environment
        guard environment["HANLIN_TRANSLATION_STREAM_FIXTURE_READY"] == "1",
              let prompt = environment["HANLIN_TRANSLATION_CHAT_PROMPT"], !prompt.isEmpty,
              let partialMarker = environment["HANLIN_TRANSLATION_EXPECTED_PARTIAL"],
              !partialMarker.isEmpty else {
            throw XCTSkip("Requires an explicit original-provider fixture that emits the partial marker and holds the response open until cancellation.")
        }
        XCTAssertNil(prompt.rangeOfCharacter(from: .newlines),
            "Use a one-line fixture prompt; the original editor handles hardware Return.")
        XCTAssertFalse(prompt.contains(partialMarker),
            "The response oracle must not match the sent prompt.")
        let (safari, sourceText) = try openOriginalTranslationSheet()
        XCTAssertFalse(sourceText.contains(partialMarker),
            "The response oracle must not match the selected source.")
        let openChat = safari.buttons["hanlin-translation-open-chat"].firstMatch
        XCTAssertTrue(openChat.waitForExistence(timeout: 30),
            "The original installed provider must own the real system sheet.")
        openChat.tap()
        let editor = safari.textViews["hanlin-chat-input"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        editor.tap()
        editor.typeText(prompt)
        XCTAssertEqual(editor.value as? String, prompt)
        let send = safari.buttons["hanlin-chat-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertTrue(send.isEnabled)
        send.tap()
        let stop = safari.buttons["hanlin-chat-stop"].firstMatch
        defer { if stop.exists && stop.isHittable { stop.tap() } }
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        let transcript = safari.descendants(matching: .any)["hanlin-translation-transcript"].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 5))
        let partial = transcript.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", partialMarker)).firstMatch
        XCTAssertTrue(partial.waitForExistence(timeout: 30),
            "The original engine must deliver rendered partial content before Stop is exercised.")
        XCTAssertTrue(partial.frame.intersects(transcript.frame))
        XCTAssertFalse(transcript.staticTexts["Hanlin"].exists,
            "The original translation transcript must not inject an assistant brand header.")
        let draft = "טיוטה חדשה בזמן הזרמה English 👋 — מחיר $5 ונוסחה $x^2$"
        XCTAssertFalse(draft.contains(partialMarker))
        editor.tap()
        editor.typeText(draft)
        XCTAssertEqual(editor.value as? String, draft,
            "Typing must remain available during the active response.")
        XCTAssertTrue(stop.exists && stop.isHittable,
            "The prepared original stream must still be active after typing.")
        capture(safari, "translation-original-streaming-with-draft")
        stop.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 10),
            "The real session cancellation must restore the original Send control.")
        XCTAssertFalse(stop.exists)
        XCTAssertEqual(editor.value as? String, draft)
        XCTAssertTrue(partial.exists,
            "Stopping the real producer must retain already rendered response text.")
        XCTAssertFalse(safari.descendants(matching: .any)["hanlin-translation-chat-error"].exists,
            "User cancellation must not become a provider failure.")
        capture(safari, "translation-original-stopped-partial-and-draft")
        XCTAssertFalse(transcript.staticTexts["Hanlin"].exists,
            "The original translation transcript must not inject an assistant brand header.")

        let launcher = safari.buttons["hanlin-composer-general-menu"].firstMatch
        XCTAssertTrue(launcher.waitForExistence(timeout: 5))
        launcher.tap()
        let home = safari.buttons["hanlin-translation-chat-home"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(openChat.waitForExistence(timeout: 10))
        openChat.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, draft)
        XCTAssertTrue(partial.waitForExistence(timeout: 10))
        XCTAssertTrue(send.exists && send.isEnabled)
        XCTAssertFalse(stop.exists)
        capture(safari, "translation-stopped-response-after-home-round-trip")
        XCTAssertFalse(transcript.staticTexts["Hanlin"].exists,
            "The original translation transcript must not inject an assistant brand header.")
    }

    private func openOriginalTranslationSheet() throws -> (app: XCUIApplication, sourceText: String) {
        let environment = ProcessInfo.processInfo.environment
        guard let rawURL = environment["HANLIN_TRANSLATION_SOURCE_URL"],
              let sourceURL = URL(string: rawURL),
              ["http", "https"].contains(sourceURL.scheme ?? ""),
              let sourceText = environment["HANLIN_TRANSLATION_SOURCE_TEXT"],
              !sourceText.isEmpty else {
            throw XCTSkip("Requires a genuine source page and the original Hanlin system Translation provider.")
        }
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(sourceURL)
        let source = safari.staticTexts[sourceText].firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 30))
        source.press(forDuration: 1.2)
        let selectAll = button(in: safari, labels: ["Select All", "בחר הכל"])
        if selectAll.exists { selectAll.tap() }
        let translate = button(in: safari, labels: ["Translate", "תרגם", "תרגום"])
        XCTAssertTrue(translate.waitForExistence(timeout: 10), "Use the actual system Translate action.")
        translate.tap()
        return (safari, sourceText)
    }

    private func button(in app: XCUIApplication, labels: [String]) -> XCUIElement {
        let predicate = NSPredicate(format: "label IN %@ OR identifier IN %@", argumentArray: [labels, labels])
        return app.buttons.matching(predicate).firstMatch
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
