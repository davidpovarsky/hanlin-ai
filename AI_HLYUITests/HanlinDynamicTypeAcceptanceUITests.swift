import Foundation
import UIKit
import XCTest

/// Real original-app scenarios. Launch preferences request a size; the mounted
/// SwiftUI environment, UIWindow and canonical native editor must independently
/// report it. No synthetic view, geometry, provider or editor is supplied here.
@MainActor
final class HanlinDynamicTypeAcceptanceUITests: XCTestCase {
    private let app = XCUIApplication()
    private var savedArguments: [String] = []
    private var savedEnvironment: [String: String] = [:]
    private var savedOrientation: UIDeviceOrientation = .unknown
    private var draftToRestore: String?

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        savedArguments = app.launchArguments
        savedEnvironment = app.launchEnvironment
    }

    @MainActor
    override func tearDown() async throws {
        if app.state == .runningForeground {
            capture("Final Dynamic Type application screen")
            attachRawRuntime(name: "Final actual Dynamic Type readback")
        }
        // Normal completion restores the draft before each relaunch. If a UI
        // assertion failed, attempt the same original editing route before closing
        // this test's app; do not mutate the database to manufacture restoration.
        if let draftToRestore, app.state == .runningForeground {
            let input = HanlinSidebarAcceptanceNavigation(app: app).editor
            if input.exists && input.isHittable {
                try? replaceDraft(draftToRestore, in: input)
            }
        }
        app.terminate()
        app.launchArguments = savedArguments
        app.launchEnvironment = savedEnvironment
        if savedOrientation != .unknown {
            XCUIDevice.shared.orientation = savedOrientation
        }
    }

    func testEnglishObservedLargeTextKeyboardAndRotationPreserveDraft() throws {
        try exercise(language: "en", locale: "en_US")
    }

    func testHebrewObservedLargeTextKeyboardAndRotationPreserveDraft() throws {
        try exercise(language: "he", locale: "he_IL")
    }

    private func exercise(language: String, locale: String) throws {
        let cohort = try XCTUnwrap(ProcessInfo.processInfo.environment["HANLIN_SIM_ACCEPTANCE_LOCALE"],
                                   "The runner must supply the actual EN/HE locale cohort.")
        try XCTSkipIf(cohort != language, "This fixed-language scenario requires the \(language) cohort.")
        let fixtureID = UUID().uuidString
        let marker = UUID().uuidString
        // A long, mixed-direction draft is entered through the real software
        // keyboard. No newline is injected because the original Return action can send.
        let draft = (1...12).map { "\($0) Dynamic Type שלום — keyboard and rotation preserve every word \(marker). " }
            .joined()

        let baseline = try exerciseSize(.large, swiftUICategory: "large", language: language,
                                        locale: locale, fixtureID: fixtureID, draft: draft)
        let enlarged = try exerciseSize(.accessibilityExtraExtraExtraLarge, swiftUICategory: "accessibility5",
                                        language: language, locale: locale, fixtureID: fixtureID, draft: draft)
        XCTAssertGreaterThan(enlarged.fontPointSize, baseline.fontPointSize,
                             "The original mounted editor must actually render a larger font.")
        XCTAssertGreaterThan(enlarged.fontLineHeight, baseline.fontLineHeight,
                             "The original font's measured line height must increase.")
    }

    private func exerciseSize(_ category: UIContentSizeCategory, swiftUICategory: String,
                              language: String, locale: String, fixtureID: String,
                              draft: String) throws -> EditorReadback {
        app.terminate()
        app.launchArguments = argumentsWithoutOwnedPreferences() + [
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
            "-UIPreferredContentSizeCategoryName", category.rawValue
        ]
        app.launchEnvironment = savedEnvironment
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] = "1"
        // The existing Phase2 store is honored in Debug/HANLIN_TESTING only.
        // Genuine Release deliberately uses the existing fixture's reseeding path
        // on the runner's owned clean simulator. This test claims no cold persistence.
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = fixtureID
        app.launch()

        let input = HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
        // A fresh simulator can report unknown before the first scene mounts.
        // Preserve the actual starting direction before requesting any rotation.
        if savedOrientation == .unknown {
            let device = XCUIDevice.shared.orientation
            if device.isPortrait || device.isLandscape {
                savedOrientation = device
            } else {
                let start = try observed(input, category: category, swiftUICategory: swiftUICategory)
                attach(start.runtime, name: "Original mounted scene orientation")
                switch UIInterfaceOrientation(rawValue: start.runtime.interfaceOrientation) {
                case .portrait: savedOrientation = .portrait
                case .portraitUpsideDown: savedOrientation = .portraitUpsideDown
                case .landscapeLeft: savedOrientation = .landscapeRight
                case .landscapeRight: savedOrientation = .landscapeLeft
                default: throw NSError(domain: "HanlinDynamicTypeAcceptance", code: 1, userInfo: [NSLocalizedDescriptionKey: "Neither device nor mounted scene reported its starting orientation"])
                }
            }
        }
        XCUIDevice.shared.orientation = .portrait
        let initial = try observed(input, category: category, swiftUICategory: swiftUICategory)
        let editorIdentity = initial.editor.identity
        XCTAssertFalse(editorIdentity.isEmpty)
        let originalDraft = initial.editor.isPlaceholder ? "" : try XCTUnwrap(input.value as? String)
        draftToRestore = originalDraft
        try replaceDraft(draft, in: input)

        let portrait = try assertKeyboardLayout(input, draft: draft, category: category,
                                                swiftUICategory: swiftUICategory, isLandscape: false,
                                                editorIdentity: editorIdentity,
                                                name: "\(language)-\(swiftUICategory)-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: true,
                                     editorIdentity: editorIdentity,
                                     name: "\(language)-\(swiftUICategory)-landscape")
        XCUIDevice.shared.orientation = .portrait
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: false,
                                     editorIdentity: editorIdentity,
                                     name: "\(language)-\(swiftUICategory)-portrait-return")

        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        waitUntilReachable(launcher, named: "hanlin-composer-general-menu")
        launcher.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        waitUntilReachable(panel, named: "morphing-action-panel")
        if category.isAccessibilityCategory {
            let compact = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let runtime = self.runtime(),
                      let editor = self.correlatedEditor(in: runtime, input: input) else { return false }
                let fullLine = editor.fontLineHeight + editor.insetTop + editor.insetBottom
                return editor.identity == editorIdentity && editor.frame.height >= fullLine - 2
                    && editor.frame.height <= fullLine + 2
            }, object: input)
            XCTAssertEqual(XCTWaiter.wait(for: [compact], timeout: 15), .completed,
                           "The open action page must keep one full native font line without a six-line draft consuming its viewport.")
        }
        let panelReadback = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(panelReadback.editor.identity, editorIdentity,
                       "The original mounted editor must survive opening the original panel.")
        assertInside(panel.frame, window: panelReadback.runtime.windowFrame.rect, name: "Original Morph panel")
        XCTAssertGreaterThanOrEqual(panel.frame.minY, try observedNavigationBottom(panelReadback) - 2,
                                    "The original Morph panel must remain below the actual navigation bar.")
        XCTAssertEqual(input.value as? String, draft)
        attach(panelReadback.runtime, name: "\(language)-\(swiftUICategory)-panel-runtime")
        capture("\(language)-\(swiftUICategory)-original-Morph-panel", isLandscape: false)

        let toolsTile = app.buttons["tool-tools"].firstMatch
        tapCompleteRowInComposer(toolsTile, named: "Tools tile in the + palette")
        let tools = app.descendants(matching: .any)["hanlin-composer-tools-popover"].firstMatch
        XCTAssertTrue(tools.waitForExistence(timeout: 10), "The + palette must open Tools, Skills & MCP.")
        let toolsReadback = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(toolsReadback.editor.identity, editorIdentity)
        XCTAssertTrue((input.value as? String)?.utf16.elementsEqual(draft.utf16) == true,
                      "Opening Tools must preserve the exact original draft.")
        assertInside(panel.frame, window: toolsReadback.runtime.windowFrame.rect, name: "Tools panel")
        XCTAssertGreaterThanOrEqual(panel.frame.minY, try observedNavigationBottom(toolsReadback) - 2,
                                    "Tools must remain below the actual navigation bar.")
        capture("\(language)-\(swiftUICategory)-tools-from-plus", isLandscape: false)
        let toolsBack = app.buttons["hanlin-tools-subpage-back"].firstMatch
        waitUntilReachable(toolsBack, named: "hanlin-tools-subpage-back")
        toolsBack.tap()
        XCTAssertTrue(tools.waitForNonExistence(timeout: 10))
        let general = app.descendants(matching: .any)["hanlin-composer-general-popover"].firstMatch
        XCTAssertTrue(general.waitForExistence(timeout: 10), "Back must return to the original + palette.")

        // Exercise a real action near the end of the original scroll content.
        // An in-bounds outer panel and a reachable Close button are insufficient.
        let prompts = app.buttons["hanlin-general-prompts-button"].firstMatch
        tapCompleteRowInComposer(prompts, named: "Saved Prompts action")
        let back = app.buttons["hanlin-general-subpage-back"].firstMatch
        waitUntilReachable(back, named: "hanlin-general-subpage-back")
        let detail = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(detail.editor.identity, editorIdentity)
        XCTAssertEqual(input.value as? String, draft)
        capture("\(language)-\(swiftUICategory)-scrolled-Saved-Prompts", isLandscape: false)
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 10))
        waitUntilReachable(panel, named: "morphing-action-panel")
        let returned = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(returned.editor.identity, editorIdentity,
                       "Internal action navigation must retain the same original editor.")
        XCTAssertEqual(input.value as? String, draft,
                       "Scrolling, opening and returning from the original action must preserve the exact draft.")
        capture("\(language)-\(swiftUICategory)-panel-home-after-scroll", isLandscape: false)

        let close = app.buttons["composer-toolbar-close"].firstMatch
        waitUntilReachable(close, named: "composer-toolbar-close")
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, draft, "The exact long draft must survive the original panel.")
        input.tap()
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: false,
                                     editorIdentity: editorIdentity,
                                     name: "\(language)-\(swiftUICategory)-keyboard-after-panel")
        try replaceDraft(originalDraft, in: input)
        let restored = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(restored.editor.identity, editorIdentity,
                       "Draft restoration must use the same original mounted editor.")
        if originalDraft.isEmpty {
            XCTAssertTrue(restored.editor.isPlaceholder || (input.value as? String) == "")
        } else {
            XCTAssertEqual(input.value as? String, originalDraft)
        }
        draftToRestore = nil
        return portrait.editor
    }

    private func argumentsWithoutOwnedPreferences() -> [String] {
        let names = ["-AppleLanguages", "-AppleLocale", "-UIPreferredContentSizeCategoryName"]
        var result: [String] = []
        var index = 0
        while index < savedArguments.count {
            if names.contains(savedArguments[index]) { index += 2 }
            else { result.append(savedArguments[index]); index += 1 }
        }
        return result
    }

    private func assertKeyboardLayout(_ input: XCUIElement, draft: String,
                                      category: UIContentSizeCategory, swiftUICategory: String,
                                      isLandscape: Bool, editorIdentity: String, name: String) throws -> Observed {
        let keyboard = app.keyboards.firstMatch
        let orientation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let runtime = self.runtime(), runtime.status == "ready" else { return false }
            let frame = runtime.windowFrame.rect
            let scene = UIInterfaceOrientation(rawValue: runtime.interfaceOrientation)
            let device = XCUIDevice.shared.orientation
            guard isLandscape
                ? (frame.width > frame.height && scene?.isLandscape == true && device.isLandscape)
                : (frame.height > frame.width && scene?.isPortrait == true && device.isPortrait)
            else { return false }
            // app.screenshot() can retain a portrait crop after the scene has
            // rotated. Observe the real screen before accepting a capture.
            let screen = XCUIScreen.main.screenshot().image.size
            return isLandscape ? screen.width > screen.height : screen.height > screen.width
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [orientation], timeout: 15), .completed,
                       "The original app window must actually complete the requested rotation.")
        waitForSoftwareKeyboard()
        let value = try observed(input, category: category, swiftUICategory: swiftUICategory)
        XCTAssertEqual(value.editor.identity, editorIdentity,
                       "Rotation and layout must preserve the same original mounted editor.")
        XCTAssertTrue(value.editor.firstResponder)
        XCTAssertEqual(input.value as? String, draft)
        XCTAssertTrue(value.editor.adjustsFont)
        XCTAssertEqual(value.editor.isAccessibilityCategory, category.isAccessibilityCategory)
        XCTAssertGreaterThan(value.editor.fontPointSize, 0)
        XCTAssertGreaterThan(value.editor.fontLineHeight, 0)
        XCTAssertGreaterThanOrEqual(value.editor.frame.height,
                                   value.editor.fontLineHeight + value.editor.insetTop + value.editor.insetBottom - 2,
                                   "The native editor must expose at least one full actual font line.")
        assertInside(value.editor.frame.rect, window: value.runtime.windowFrame.rect, name: "Original native editor")
        assertSameFrame(value.editor.frame.rect, value.editor.visibleFrame.rect,
                        name: "The original editor must not be clipped by an ancestor")
        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        waitUntilReachable(launcher, named: "hanlin-composer-general-menu")
        assertInside(launcher.frame, window: value.runtime.windowFrame.rect, name: "Original action launcher")
        let navigationBottom = try observedNavigationBottom(value)
        XCTAssertGreaterThanOrEqual(value.editor.frame.y, navigationBottom - 2,
                                    "The original editor must remain below the actual navigation bar.")
        XCTAssertGreaterThanOrEqual(launcher.frame.minY, navigationBottom - 2,
                                    "The original action launcher must remain below the actual navigation bar.")
        let detachedChips = app.descendants(matching: .any)["active-tool-chips-above-composer"].firstMatch
        XCTAssertFalse(detachedChips.exists, "Default tools must stay in the + palette.")
        let attachments = app.descendants(matching: .any)["hanlin-capability-attachments"].firstMatch
        XCTAssertFalse(attachments.exists, "The fixture has no explicitly attached capabilities.")
        let keyboardTop = min(keyboard.frame.minY, value.runtime.keyboardFrame.rect.minY)
        XCTAssertLessThanOrEqual(input.frame.maxY, keyboardTop + 2,
                                 "The actual keyboard must not cover the original editor.")
        XCTAssertLessThanOrEqual(launcher.frame.maxY, keyboardTop + 2,
                                 "The actual keyboard must not cover the original launcher.")
        attach(value.runtime, name: name + "-runtime")
        capture(name, isLandscape: isLandscape)
        return value
    }

    private func observedNavigationBottom(_ value: Observed) throws -> CGFloat {
        let window = value.runtime.windowFrame.rect
        let editorMidX = value.editor.frame.rect.midX
        func overlapsEditorColumn(_ frame: CGRect) -> Bool {
            frame.width > 0 && frame.height > 0 && frame.intersects(window)
                && frame.minX <= editorMidX && frame.maxX >= editorMidX
        }
        let nativeBars = value.runtime.navigationBars.map(\.rect).filter(overlapsEditorColumn)
        let accessibleBars = app.navigationBars.allElementsBoundByIndex
            .filter(\.exists).map(\.frame).filter(overlapsEditorColumn)
        let nativeBottom = try XCTUnwrap(nativeBars.map(\.maxY).max(),
                                        "UIKit must report the actual visible navigation bar above this editor.")
        let accessibleBottom = try XCTUnwrap(accessibleBars.map(\.maxY).max(),
                                            "The original navigation bar must remain exposed to accessibility.")
        return max(nativeBottom, accessibleBottom)
    }

    private func observed(_ input: XCUIElement, category: UIContentSizeCategory,
                          swiftUICategory: String) throws -> Observed {
        var result: Observed?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard input.exists, let runtime = self.runtime(), runtime.schema == 1, runtime.status == "ready",
                  runtime.windowCategory == category.rawValue, runtime.swiftUICategory == swiftUICategory,
                  let editor = self.correlatedEditor(in: runtime, input: input),
                  editor.category == category.rawValue else { return false }
            result = Observed(runtime: runtime, editor: editor)
            return true
        }, object: app)
        let outcome = XCTWaiter.wait(for: [ready], timeout: 15)
        if outcome != .completed { attachRawRuntime(name: "Unmatched actual Dynamic Type readback") }
        XCTAssertEqual(outcome, .completed,
                       "Actual SwiftUI, window and editor categories must agree; launch arguments are not proof.")
        return try XCTUnwrap(result, "No unique original editor matched the observed AX frame and category.")
    }

    private func runtime() -> RuntimeReadback? {
        let probe = app.descendants(matching: .any)["hanlin-dynamic-type-runtime"].firstMatch
        guard probe.exists, let value = probe.value as? String,
              let data = value.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(RuntimeReadback.self, from: data)
    }

    private func correlatedEditor(in runtime: RuntimeReadback, input: XCUIElement) -> EditorReadback? {
        guard let snapshot = try? input.snapshot() else { return nil }
        return correlatedEditor(in: runtime, snapshot: snapshot)
    }

    private func correlatedEditor(in runtime: RuntimeReadback,
                                  snapshot: any XCUIElementSnapshot) -> EditorReadback? {
        let frame = snapshot.frame
        let matches = runtime.editors.filter {
            $0.identifier == snapshot.identifier && sameFrame($0.frame.rect, frame)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func replaceDraft(_ draft: String, in input: XCUIElement) throws {
        waitUntilReachable(input, named: "native editor")
        // Retapping an already focused editor can open its caret menu.
        let alreadyFocused = runtime().flatMap { correlatedEditor(in: $0, input: input) }?.firstResponder == true
        if !alreadyFocused { input.tap() }
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let runtime = self.runtime(),
                  let editor = self.correlatedEditor(in: runtime, input: input) else { return false }
            return editor.firstResponder
        }, object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: 10), .completed)
        waitForSoftwareKeyboard()
        let snapshot = try XCTUnwrap(runtime())
        let editor = try XCTUnwrap(correlatedEditor(in: snapshot, input: input))
        let current = editor.isPlaceholder ? "" : try XCTUnwrap(input.value as? String)
        if current.utf16.elementsEqual(draft.utf16) { return }
        if !current.isEmpty {
            let draftLength = current.utf16.count
            XCTAssertEqual(editor.textUTF16Length, draftLength,
                           "The full original AX value must match native storage before selection.")
            guard selectNativeDraft(in: input, identity: editor.identity, utf16Length: draftLength,
                                    allowsParagraphGesture: !current.contains(where: \.isNewline)) else {
                capture("Native full selection unavailable")
                attachRawRuntime(name: "Native selection before draft replacement")
                XCTFail("UIKit must select the entire original draft before replacement.")
                return
            }
        }
        input.typeText(draft.isEmpty ? XCUIKeyboardKey.delete.rawValue : draft)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            // Keep identity and geometry in one snapshot, but request the full value.
            // XCTest can populate a snapshot with its truncated accessibility value.
            guard let runtime = self.runtime(), let snapshot = try? input.snapshot(),
                  let actual = self.correlatedEditor(in: runtime, snapshot: snapshot),
                  actual.identity == editor.identity, actual.firstResponder,
                  actual.textUTF16Length == draft.utf16.count else { return false }
            let value = input.value as? String
            if draft.isEmpty { return actual.isPlaceholder || value == "" }
            return value?.utf16.elementsEqual(draft.utf16) == true
        }, object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 10), .completed,
                       "Native editing must produce the exact requested draft.")
    }

    private func selectNativeDraft(in input: XCUIElement, identity: String, utf16Length: Int,
                                   allowsParagraphGesture: Bool) -> Bool {
        func waitForFullSelection() -> Bool {
            var readback: RuntimeReadback?
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let runtime = self.runtime(),
                      let editor = self.correlatedEditor(in: runtime, input: input),
                      editor.identity == identity, editor.firstResponder, !editor.hasMarkedText,
                      editor.textUTF16Length == utf16Length, editor.selectionLocation == 0,
                      editor.selectionLength == utf16Length else { return false }
                readback = runtime
                return true
            }, object: input)
            guard XCTWaiter.wait(for: [selected], timeout: 3) == .completed, let readback else { return false }
            attach(readback, name: "Verified native full UTF-16 selection before replacement")
            return true
        }

        if !tapNativeSelectAll() { input.typeKey("a", modifierFlags: .command) }
        if waitForFullSelection() { return true }

        if tapNativeSelectAll() {
            if waitForFullSelection() { return true }
        } else if allowsParagraphGesture {
            let reachable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard input.exists, input.isEnabled, input.isHittable,
                      let runtime = self.runtime(),
                      let editor = self.correlatedEditor(in: runtime, input: input),
                      editor.identity == identity, editor.firstResponder else { return false }
                return self.sameFrame(editor.frame.rect, editor.visibleFrame.rect)
                    && editor.visibleFrame.rect.intersection(runtime.keyboardFrame.rect).height <= 2
            }, object: input)
            if XCTWaiter.wait(for: [reachable], timeout: 4) == .completed {
                // A scrolled mixed-direction paragraph can yield a partial
                // selection. Give UIKit a chance to finish before trying Select All.
                input.tap(withNumberOfTaps: 3, numberOfTouches: 1)
                if waitForFullSelection() { return true }
            }
        }

        input.typeKey("a", modifierFlags: .command)
        return waitForFullSelection()
    }

    private func tapNativeSelectAll() -> Bool {
        let labels = NSPredicate(format: "label IN %@", ["Select All", "בחר הכל", "בחר הכול", "בחירת הכול"])
        let actions = [app.menuItems.matching(labels).firstMatch, app.buttons.matching(labels).firstMatch]
        // UIKit's own localized pagination action; no coordinate or generic
        // Next/More button can accidentally activate a composer control.
        let moreLabels = NSPredicate(format: "label IN %@", ["Show more items", "הצגת פריטים נוספים"])
        let nextPages = [app.menuItems.matching(moreLabels).firstMatch, app.buttons.matching(moreLabels).firstMatch]
        let selectLabel = NSPredicate(format: "label IN %@", ["Select", "בחירה"])
        let pasteLabel = NSPredicate(format: "label IN %@", ["Paste", "הדבקה"])
        let selectWord = [app.menuItems.matching(selectLabel).firstMatch,
                          app.buttons.matching(selectLabel).firstMatch]
        let paste = [app.menuItems.matching(pasteLabel).firstMatch,
                     app.buttons.matching(pasteLabel).firstMatch]
        var openedWordSelection = false
        for _ in 0..<4 {
            if let action = actions.first(where: { $0.exists && $0.isHittable }) {
                action.tap()
                return true
            }
            if let next = nextPages.first(where: { $0.exists && $0.isHittable }) {
                next.tap()
                continue
            }
            // At a caret, UIKit can show Select and Paste while intercepting
            // Command-A. Ask the native edit menu to select a word first.
            guard !openedWordSelection,
                  paste.contains(where: { $0.exists && $0.isHittable }),
                  let select = selectWord.first(where: { $0.exists && $0.isHittable }) else { return false }
            openedWordSelection = true
            select.tap()
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (actions + nextPages).contains { $0.exists && $0.isHittable }
            }, object: app)
            guard XCTWaiter.wait(for: [updated], timeout: 3) == .completed else { return false }
        }
        return false
    }

    private func waitForSoftwareKeyboard() {
        let keyboard = app.keyboards.firstMatch
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            // iOS 27 exposes the key plane as a leaf. Correlate it with the
            // UIKit end frame, including the prediction strip.
            guard keyboard.exists, let runtime = self.runtime() else { return false }
            let keys = keyboard.frame
            let reported = runtime.keyboardFrame.rect
            let visible = keys.intersection(runtime.windowFrame.rect)
            guard !visible.isEmpty, reported.intersects(visible) else { return false }
            // The first AX key can be outside the active plane. Require the
            // plane or a visible key to accept hits and the native editor to
            // own focus. Exact real typing and per-rotation screenshots follow.
            guard runtime.editors.contains(where: { $0.firstResponder }) else { return false }
            guard keyboard.isHittable || keyboard.keys.allElementsBoundByIndex.contains(where: {
                $0.exists && visible.intersects($0.frame) && $0.isHittable
            }) else { return false }
            return reported.intersection(visible).height >= visible.height - 2
                && reported.intersection(visible).width >= visible.width - 2
        }, object: keyboard)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 10), .completed,
                       "A real visible software keyboard is required; hardware-only input is not acceptance.")
    }

    private func tapCompleteRowInComposer(_ element: XCUIElement, named name: String) {
        let viewport = app.scrollViews["hanlin-composer-page-scroll"].firstMatch
        let window = app.windows.firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout: 5))
        for _ in 0..<10 {
            let bounds = viewport.frame.intersection(window.frame)
            XCTAssertFalse(bounds.isEmpty)
            if element.exists {
                let row = element.frame
                if element.isEnabled, element.isHittable,
                   bounds.insetBy(dx: -2, dy: -2).contains(row) {
                    assertInside(row, window: bounds, name: name)
                    element.tap()
                    return
                }
                if row.midY < bounds.midY {
                    viewport.swipeDown()
                } else {
                    viewport.swipeUp()
                }
            } else {
                viewport.swipeUp()
            }
        }
        XCTFail("Could not reach the complete original action: " + name)
    }

    private func waitUntilReachable(_ element: XCUIElement, named name: String,
                                    file: StaticString = #filePath, line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"), object: element)
        let result = XCTWaiter.wait(for: [ready], timeout: 15)
        guard result != .completed else { return }
        // An absent element cannot provide its identifier. Preserve the failure
        // at the call site and capture panel state before teardown restores focus.
        capture("Unreachable " + name)
        attachRawRuntime(name: "Runtime before teardown for " + name)
        let controls = ["hanlin-composer-general-menu", "composer-toolbar-close",
                        "hanlin-general-prompts-button", "hanlin-general-subpage-back"]
        let visible = controls.filter { app.buttons[$0].firstMatch.exists }
        XCTFail("Unreachable \(name) (\(result)), exists=\(element.exists), buttons=\(visible), keyboard=\(app.keyboards.firstMatch.exists)",
                file: file, line: line)
    }

    private func sameFrame(_ first: CGRect, _ second: CGRect) -> Bool {
        [first.minX - second.minX, first.minY - second.minY,
         first.width - second.width, first.height - second.height].allSatisfy { $0.isFinite && abs($0) <= 2 }
    }

    private func assertSameFrame(_ first: CGRect, _ second: CGRect, name: String) {
        XCTAssertTrue(sameFrame(first, second), name + ": \(first) versus \(second)")
    }

    private func assertInside(_ frame: CGRect, window: CGRect, name: String) {
        XCTAssertTrue([frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite), name)
        XCTAssertGreaterThan(frame.width, 0, name)
        XCTAssertGreaterThan(frame.height, 0, name)
        XCTAssertGreaterThanOrEqual(frame.minX, window.minX - 2, name)
        XCTAssertGreaterThanOrEqual(frame.minY, window.minY - 2, name)
        XCTAssertLessThanOrEqual(frame.maxX, window.maxX + 2, name)
        XCTAssertLessThanOrEqual(frame.maxY, window.maxY + 2, name)
    }

    private func attach(_ runtime: RuntimeReadback, name: String) {
        guard let data = try? JSONEncoder().encode(runtime),
              let text = String(data: data, encoding: .utf8) else {
            XCTFail("Actual runtime readback must be retained with the screenshots.")
            return
        }
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachRawRuntime(name: String) {
        let probe = app.descendants(matching: .any)["hanlin-dynamic-type-runtime"].firstMatch
        guard probe.exists, let value = probe.value as? String else { return }
        let attachment = XCTAttachment(string: value)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // XCTest may time out in another case before sealing its result bundle.
        // Keep the same text-free UIKit readback in the runner log.
        FileHandle.standardError.write(Data("HANLIN_DYNAMIC_TYPE_READBACK \(value)\n".utf8))
    }

    private func capture(_ name: String, isLandscape: Bool? = nil) {
        let screenshot = XCUIScreen.main.screenshot()
        if let isLandscape {
            let size = screenshot.image.size
            XCTAssertTrue(isLandscape ? size.width > size.height : size.height > size.width,
                          "The retained full-screen capture must match the observed scene orientation.")
        }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private struct Observed {
        let runtime: RuntimeReadback
        let editor: EditorReadback
    }
}

private struct RuntimeReadback: Codable {
    let schema: Int
    let status: String
    let swiftUICategory: String
    let interfaceOrientation: Int
    let windowCategory: String
    let windowFrame: FrameReadback
    let keyboardFrame: FrameReadback
    let navigationBars: [FrameReadback]
    let editors: [EditorReadback]
}

private struct EditorReadback: Codable {
    let identifier: String
    let identity: String
    let frame: FrameReadback
    let visibleFrame: FrameReadback
    let category: String
    let isAccessibilityCategory: Bool
    let adjustsFont: Bool
    let firstResponder: Bool
    let selectionLocation: Int
    let selectionLength: Int
    let textUTF16Length: Int
    let hasMarkedText: Bool
    let scrollEnabled: Bool
    let isPlaceholder: Bool
    let insetTop: Double
    let insetBottom: Double
    let fontPointSize: Double
    let fontLineHeight: Double
}

private struct FrameReadback: Codable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}
