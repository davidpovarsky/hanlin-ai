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
    private var systemMotionBaseline: SystemAccessibilityReadback?
    private var settingsWasNotRunning: Bool?

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        savedArguments = app.launchArguments
        savedEnvironment = app.launchEnvironment
    }

    @MainActor
    override func tearDown() async throws {
        // Restore the real OS preference even when a configure/layout assertion
        // failed. A failed restoration remains a failed test after app cleanup.
        var restorationError: Error?
        if let baseline = systemMotionBaseline {
            do {
                try setSystemReduceMotion(baseline.systemReduceMotion)
                let restored = try observedSystemMotion(baseline.systemReduceMotion, preserving: baseline)
                attach(restored, name: "Restored actual system accessibility and appearance")
            } catch {
                restorationError = error
                attachRawRuntime(name: "Failed system accessibility restoration")
            }
            if settingsWasNotRunning == true {
                XCUIApplication(bundleIdentifier: "com.apple.Preferences").terminate()
            }
        }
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
        if let restorationError { throw restorationError }
    }

    func testEnglishObservedLargeTextKeyboardAndRotationPreserveDraft() throws {
        try exercise(language: "en", locale: "en_US")
    }

    func testHebrewObservedLargeTextKeyboardAndRotationPreserveDraft() throws {
        try exercise(language: "he", locale: "he_IL")
    }

    func testEnglishObservedSystemReduceMotionPreservesOriginalComposer() throws {
        try exerciseSystemReduceMotion(language: "en", locale: "en_US")
    }

    func testHebrewObservedSystemReduceMotionPreservesOriginalComposer() throws {
        try exerciseSystemReduceMotion(language: "he", locale: "he_IL")
    }

    private func exerciseSystemReduceMotion(language: String, locale: String) throws {
        let cohort = try XCTUnwrap(ProcessInfo.processInfo.environment["HANLIN_SIM_ACCEPTANCE_LOCALE"])
        try XCTSkipIf(cohort != language, "This fixed-language scenario requires the \(language) cohort.")
        app.launchArguments = argumentsWithoutOwnedPreferences() + ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launchEnvironment = savedEnvironment
        app.launchEnvironment["HANLIN_UNIT_TEST_HOST"] = "0"
        app.launchEnvironment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] = "1"
        app.launchEnvironment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] = "1"
        app.launchEnvironment["HANLIN_LIVE_GEMINI_ACCEPTANCE"] = "0"
        app.launchEnvironment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] = "1"
        app.launchEnvironment["HANLIN_PHASE2_STORE_ID"] = UUID().uuidString
        app.launch()

        let input = HanlinSidebarAcceptanceNavigation(app: app).openSeededConversation()
        let initial = try observedSystemMotion(nil)
        let initialEditor = try XCTUnwrap(correlatedEditor(in: initial, input: input))
        systemMotionBaseline = initial.accessibility
        let originalDraft = initialEditor.isPlaceholder ? "" : try XCTUnwrap(input.value as? String)
        draftToRestore = originalDraft
        let draft = "Actual system motion — שלום \(UUID().uuidString)"
        try replaceDraft(draft, in: input)
        attach(initial, name: "\(language)-original-system-accessibility-and-appearance")

        // Exercise both actual states and the live return to ordinary motion.
        // No accessibility preference/environment is supplied to the app.
        // Shimmer pixels and spoken VoiceOver remain separate acceptance gates.
        for (index, enabled) in [false, true, false].enumerated() {
            try setSystemReduceMotion(enabled)
            let observed = try observedSystemMotion(enabled, preserving: initial.accessibility)
            let editor = try XCTUnwrap(correlatedEditor(in: observed, input: input))
            XCTAssertEqual(editor.identity, initialEditor.identity, "The original native editor must stay mounted.")
            XCTAssertEqual(editor.category, initialEditor.category)
            XCTAssertEqual(editor.fontPointSize, initialEditor.fontPointSize)
            XCTAssertEqual(input.value as? String, draft)

            let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
            waitUntilReachable(launcher)
            launcher.tap()
            let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
            waitUntilReachable(panel)
            let panelRuntime = try observedSystemMotion(enabled, preserving: initial.accessibility)
            assertInside(panel.frame, window: panelRuntime.windowFrame.rect, name: "Original system-motion panel")
            XCTAssertEqual(input.value as? String, draft)
            attach(panelRuntime, name: "\(language)-system-motion-\(index)-\(enabled)-panel-runtime")
            capture("\(language)-system-motion-\(index)-\(enabled)-original-panel")

            let close = app.buttons["composer-toolbar-close"].firstMatch
            waitUntilReachable(close)
            close.tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 10))
            let closed = try observedSystemMotion(enabled, preserving: initial.accessibility)
            XCTAssertEqual(try XCTUnwrap(correlatedEditor(in: closed, input: input)).identity, initialEditor.identity)
            XCTAssertEqual(input.value as? String, draft)
            capture("\(language)-system-motion-\(index)-\(enabled)-original-composer")
        }
        try replaceDraft(originalDraft, in: input)
        draftToRestore = nil
        // tearDown always configures and verifies the actual initial OS state,
        // including when that state was already Reduce Motion enabled.
    }

    private func observedSystemMotion(_ enabled: Bool?, preserving baseline: SystemAccessibilityReadback? = nil) throws -> RuntimeReadback {
        var result: RuntimeReadback?
        let observed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let runtime = self.runtime(), runtime.status == "ready" else { return false }
            let state = runtime.accessibility
            guard state.systemReduceMotion == state.swiftUIReduceMotion,
                  state.systemReduceTransparency == state.swiftUIReduceTransparency,
                  state.systemVoiceOver == state.swiftUIVoiceOver,
                  state.systemReduceMotion == UIAccessibility.isReduceMotionEnabled,
                  state.systemReduceTransparency == UIAccessibility.isReduceTransparencyEnabled,
                  state.systemVoiceOver == UIAccessibility.isVoiceOverRunning,
                  ["light", "dark"].contains(state.windowColorScheme),
                  state.swiftUIColorScheme == state.windowColorScheme else { return false }
            if let enabled, state.systemReduceMotion != enabled { return false }
            if let baseline {
                guard state.systemReduceTransparency == baseline.systemReduceTransparency,
                      state.systemVoiceOver == baseline.systemVoiceOver,
                      state.swiftUIColorScheme == baseline.swiftUIColorScheme,
                      state.windowColorScheme == baseline.windowColorScheme else { return false }
            }
            result = runtime
            return true
        }, object: app)
        guard XCTWaiter.wait(for: [observed], timeout: 15) == .completed, let result else {
            attachRawRuntime(name: "Unmatched actual system accessibility and appearance")
            throw systemMotionFailure("Actual UIKit, mounted SwiftUI and unchanged host appearance did not agree.")
        }
        return result
    }

    private func setSystemReduceMotion(_ enabled: Bool) throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        if settingsWasNotRunning == nil { settingsWasNotRunning = settings.state == .notRunning }
        settings.activate()
        defer { app.activate() }
        // Original observed Settings identifiers from FINAL01 OSSETUP02/03;
        // the English labels are the original MotionUI helper's fallback.
        let switchMatch = NSPredicate(format: "identifier == %@ OR label == %@", "REDUCE_MOTION", "Reduce Motion")
        let toggle = settings.switches.matching(switchMatch).firstMatch
        if !toggle.waitForExistence(timeout: 2) {
            let identified = settings.buttons["com.apple.settings.accessibility"].firstMatch
            let labeled = settings.staticTexts["Accessibility"].firstMatch
            for _ in 0..<6 {
                if (identified.exists && identified.isHittable) || (labeled.exists && labeled.isHittable) { break }
                if settings.tables.firstMatch.exists { settings.tables.firstMatch.swipeUp() }
                else { settings.swipeUp() }
            }
            let accessibility = identified.exists && identified.isHittable ? identified : labeled
            guard accessibility.exists && accessibility.isHittable else {
                attachSystemSettings(settings, name: "Missing original Accessibility control")
                throw systemMotionFailure("The original Settings Accessibility control was not reachable.")
            }
            accessibility.tap()
            let identifiedMotion = settings.buttons["MOTION_TITLE"].firstMatch
            let labeledMotion = settings.staticTexts["Motion"].firstMatch
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (identifiedMotion.exists && identifiedMotion.isHittable) || (labeledMotion.exists && labeledMotion.isHittable)
            }, object: settings)
            guard XCTWaiter.wait(for: [ready], timeout: 5) == .completed else {
                throw systemMotionFailure("The original Settings Motion subsection was not reachable.")
            }
            (identifiedMotion.exists && identifiedMotion.isHittable ? identifiedMotion : labeledMotion).tap()
        }
        guard toggle.waitForExistence(timeout: 5), let initial = toggle.value as? String,
              initial == "0" || initial == "1" else {
            attachSystemSettings(settings, name: "Missing original Reduce Motion switch")
            throw systemMotionFailure("Reduce Motion did not expose its real native 0/1 value.")
        }
        let expected = enabled ? "1" : "0"
        attachSystemSettings(settings, name: "Actual Reduce Motion before request \(expected)")
        if initial != expected {
            let frame = toggle.frame
            guard toggle.isHittable, frame.width.isFinite, frame.height.isFinite,
                  frame.width > 0, frame.height > 0 else {
                throw systemMotionFailure("The original Reduce Motion switch has no hittable frame.")
            }
            // The accepted original MotionUI route targets the trailing control,
            // not the center of Settings' accessibility row. One tap only; the
            // earlier FINAL01 unchanged-value failures must never become PASS.
            let inset = min(frame.height, frame.width / 2)
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -inset, dy: 0)).tap()
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            toggle.value as? String == expected && UIAccessibility.isReduceMotionEnabled == enabled
        }, object: toggle)
        let outcome = XCTWaiter.wait(for: [changed], timeout: 10)
        attachSystemSettings(settings, name: "Actual Reduce Motion after request \(expected)")
        guard outcome == .completed else {
            throw systemMotionFailure("Settings did not reach \(expected); actual value \(String(describing: toggle.value)), actual UIKit \(UIAccessibility.isReduceMotionEnabled).")
        }
    }

    private func attachSystemSettings(_ settings: XCUIApplication, name: String) {
        let hierarchy = XCTAttachment(string: settings.debugDescription)
        hierarchy.name = name + " hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        let screenshot = XCTAttachment(screenshot: settings.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func systemMotionFailure(_ message: String) -> NSError {
        NSError(domain: "HanlinSystemMotionAcceptance", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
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
        let originalDraft = initial.editor.isPlaceholder ? "" : try XCTUnwrap(input.value as? String)
        draftToRestore = originalDraft
        try replaceDraft(draft, in: input)

        let portrait = try assertKeyboardLayout(input, draft: draft, category: category,
                                                swiftUICategory: swiftUICategory, isLandscape: false,
                                                name: "\(language)-\(swiftUICategory)-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: true,
                                     name: "\(language)-\(swiftUICategory)-landscape")
        XCUIDevice.shared.orientation = .portrait
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: false,
                                     name: "\(language)-\(swiftUICategory)-portrait-return")

        let launcher = app.buttons["hanlin-composer-general-menu"].firstMatch
        waitUntilReachable(launcher)
        launcher.tap()
        let panel = app.descendants(matching: .any)["morphing-action-panel"].firstMatch
        waitUntilReachable(panel)
        let panelReadback = try observed(input, category: category, swiftUICategory: swiftUICategory)
        assertInside(panel.frame, window: panelReadback.runtime.windowFrame.rect, name: "Original Morph panel")
        XCTAssertEqual(input.value as? String, draft)
        attach(panelReadback.runtime, name: "\(language)-\(swiftUICategory)-panel-runtime")
        capture("\(language)-\(swiftUICategory)-original-Morph-panel")

        let close = app.buttons["composer-toolbar-close"].firstMatch
        waitUntilReachable(close)
        close.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, draft, "The exact long draft must survive the original panel.")
        input.tap()
        _ = try assertKeyboardLayout(input, draft: draft, category: category,
                                     swiftUICategory: swiftUICategory, isLandscape: false,
                                     name: "\(language)-\(swiftUICategory)-keyboard-after-panel")
        try replaceDraft(originalDraft, in: input)
        let restored = try observed(input, category: category, swiftUICategory: swiftUICategory)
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
                                      isLandscape: Bool, name: String) throws -> Observed {
        let keyboard = app.keyboards.firstMatch
        let orientation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let runtime = self.runtime(), runtime.status == "ready" else { return false }
            let frame = runtime.windowFrame.rect
            return isLandscape ? frame.width > frame.height : frame.height > frame.width
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [orientation], timeout: 15), .completed,
                       "The original app window must actually complete the requested rotation.")
        waitForSoftwareKeyboard()
        let value = try observed(input, category: category, swiftUICategory: swiftUICategory)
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
        waitUntilReachable(launcher)
        assertInside(launcher.frame, window: value.runtime.windowFrame.rect, name: "Original action launcher")
        let keyboardTop = min(keyboard.frame.minY, value.runtime.keyboardFrame.rect.minY)
        XCTAssertLessThanOrEqual(input.frame.maxY, keyboardTop + 2,
                                 "The actual keyboard must not cover the original editor.")
        XCTAssertLessThanOrEqual(launcher.frame.maxY, keyboardTop + 2,
                                 "The actual keyboard must not cover the original launcher.")
        attach(value.runtime, name: name + "-runtime")
        capture(name)
        return value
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
        waitUntilReachable(input)
        input.tap()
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
        if current == draft { return }
        if !current.isEmpty {
            // A second tap can open the native edit menu. At accessibility5,
            // Select All can be on a later page while Paste fills the first.
            // Use that menu before sending a shortcut which it can intercept.
            if !tapNativeSelectAll() {
                input.typeKey("a", modifierFlags: .command)
                if let current = runtime(), correlatedEditor(in: current, input: input)?.allSelected == false {
                    _ = tapNativeSelectAll()
                }
            }
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let runtime = self.runtime(),
                      let editor = self.correlatedEditor(in: runtime, input: input) else { return false }
                return editor.firstResponder && editor.allSelected
            }, object: input)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed,
                           "UIKit must select the entire original draft before replacement.")
        }
        input.typeText(draft.isEmpty ? XCUIKeyboardKey.delete.rawValue : draft)
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            // Keep identity and geometry in one snapshot, but request the full value.
            // XCTest can populate a snapshot with its truncated accessibility value.
            guard let runtime = self.runtime(), let snapshot = try? input.snapshot(),
                  let editor = self.correlatedEditor(in: runtime, snapshot: snapshot) else { return false }
            let value = input.value as? String
            return draft.isEmpty ? (editor.isPlaceholder || value == "") : value == draft
        }, object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 10), .completed,
                       "Native editing must produce the exact requested draft.")
    }

    private func tapNativeSelectAll() -> Bool {
        let labels = NSPredicate(format: "label IN %@", ["Select All", "בחר הכל", "בחר הכול", "בחירת הכול"])
        let actions = [app.menuItems.matching(labels).firstMatch, app.buttons.matching(labels).firstMatch]
        // UIKit's own localized pagination action; no coordinate or generic
        // Next/More button can accidentally activate a composer control.
        let moreLabels = NSPredicate(format: "label IN %@", ["Show more items", "הצגת פריטים נוספים"])
        let nextPages = [app.menuItems.matching(moreLabels).firstMatch, app.buttons.matching(moreLabels).firstMatch]
        for _ in 0..<4 {
            if let action = actions.first(where: { $0.exists && $0.isHittable }) {
                action.tap()
                return true
            }
            guard let next = nextPages.first(where: { $0.exists && $0.isHittable }) else { return false }
            next.tap()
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

    private func waitUntilReachable(_ element: XCUIElement) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed,
                       "Original control must be reachable: " + element.identifier)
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
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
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
    let accessibility: SystemAccessibilityReadback
    let windowFrame: FrameReadback
    let keyboardFrame: FrameReadback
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
    let allSelected: Bool
    let scrollEnabled: Bool
    let isPlaceholder: Bool
    let insetTop: Double
    let insetBottom: Double
    let fontPointSize: Double
    let fontLineHeight: Double
}

private struct SystemAccessibilityReadback: Codable {
    let systemReduceMotion: Bool
    let systemReduceTransparency: Bool
    let systemVoiceOver: Bool
    let swiftUIReduceMotion: Bool
    let swiftUIReduceTransparency: Bool
    let swiftUIVoiceOver: Bool
    let swiftUIColorScheme: String
    let windowColorScheme: String
}

private struct FrameReadback: Codable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}
