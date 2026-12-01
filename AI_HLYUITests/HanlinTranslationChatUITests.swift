import Foundation
import XCTest
import XCUIAutomation

/// Uses the original system provider on an owned test device, not a replacement context.
/// The preparation supplies a real Safari page and selects Hanlin as Translation provider.
/// This case proves draft/navigation behavior without invoking an AI provider.
@MainActor
final class HanlinTranslationChatUITests: XCTestCase {
    func testOriginalSystemTranslationKeepsDraftAndSelectedSourceAcrossNavigation() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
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
