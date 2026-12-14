#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
import HanlinRichUI

/// The shipping OpenUIBlock, bundled original evaluator and actual segmented
/// picker share one foreground host. Public UIKit event delivery is exercised;
/// this is not a physical-touch, VoiceOver or whole-App acceptance test.
@Suite(.serialized)
@MainActor
struct OpenUINativeTabsTests {
    @MainActor private final class Recorder {
        var actions: [PresentationAction] = []
        var appearances = 0
        var disappearances = 0
    }

    private let program = """
    $first = "First א🌱"
    $second = "Second ב🌿"
    first = TabItem("first", "First", [TextContent($first)])
    second = TabItem("second", "Second", [TextContent($second)])
    root = Tabs([first, second])
    """

    @Test(arguments: [false, true])
    func originalTabsFollowContentGrowthUntilUserChoiceAndResetAtRendererReplacement(isComplete: Bool) async throws {
        let catalogHost = try OpenUICatalogs.host(appID: "openui-tabs-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: catalogHost.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: catalogHost, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: catalogHost.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        state.set(.string("First א🌱"), for: "$first")
        state.set(.string("Second ב🌿"), for: "$second")
        let original = part(program, isComplete: isComplete, state: state)
        let recorder = Recorder()
        try await withHost(TabsParent(block: block(original, state: state, recorder: recorder), recorder: recorder)) { host in
            try await eventually { findWebView(in: host.view) != nil }
            let web = try #require(findWebView(in: host.view))
            try await waitForGeneration(1, in: web)
            // Both original content sizes grow from zero: the last declared tab
            // wins, even when the original stream is still incomplete.
            try await waitForSelection(1, text: "Second ב🌿", in: host)
            let initialPicker = try #require(findPicker(in: host.view))
            #expect(initialPicker.titleForSegment(at: 0) == "First")
            #expect(initialPicker.titleForSegment(at: 1) == "Second")
            #expect(initialPicker.isEnabled)
            let hydrated = state.values
            let initialRevision = state.revision
            #expect(hydrated == ["$first": .string("First א🌱"), "$second": .string("Second ב🌿")])

            // This observes the actual update path; it does not supply a tree or
            // another evaluator. A native content witness is required as well.
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinTabsInput = { generation: input.generation, state: input.state };
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)

            // An emoji and two ASCII letters have the same JS UTF-16 length.
            // A native String.count approximation would incorrectly follow first.
            state.set(.string("First אAB"), for: "$first")
            state.set(.string("Second ג🌿"), for: "$second")
            try await requireObservedInput("$first", value: "First אAB", generation: 1, in: web)
            try await waitForSelection(1, text: "Second ג🌿", in: host)
            #expect(state.revision == initialRevision + 2)

            let firstGrowth = "First א🌱 content grew while the original renderer stayed mounted"
            state.set(.string(firstGrowth), for: "$first")
            try await waitForSelection(0, text: firstGrowth, in: host)
            #expect(findPicker(in: host.view) === initialPicker)
            try await requireObservedInput("$first", value: firstGrowth, generation: 1, in: web)
            #expect(state.revision == initialRevision + 3, "Only the explicit data updates change shared state")

            let secondGrowth = "Second ב🌿 content now grows after the first tab"
            state.set(.string(secondGrowth), for: "$second")
            try await waitForSelection(1, text: secondGrowth, in: host)
            try await requireObservedInput("$second", value: secondGrowth, generation: 1, in: web)

            // A real event from the installed UIKit control chooses the first
            // tab. The renderer must not manufacture a Host action/state write.
            let picker = try #require(findPicker(in: host.view))
            let beforeChoice = state.values, beforeChoiceRevision = state.revision
            picker.selectedSegmentIndex = 0
            picker.sendActions(for: .valueChanged)
            try await waitForSelection(0, text: firstGrowth, in: host)
            try await waitForGeneration(1, in: web)
            #expect(state.values == beforeChoice)
            #expect(state.revision == beforeChoiceRevision)
            #expect(recorder.actions.isEmpty)

            // Both contents now grow, with second still last in declaration
            // order. Seeing the NEW first content proves hydration reached the
            // original native view without overriding the explicit user choice.
            let chosenGrowth = firstGrowth + " — user's chosen content continues"
            let unchosenGrowth = secondGrowth + " — this later growth must not take focus"
            state.set(.string(chosenGrowth), for: "$first")
            state.set(.string(unchosenGrowth), for: "$second")
            try await requireObservedInput("$second", value: unchosenGrowth, generation: 1, in: web)
            try await waitForSelection(0, text: chosenGrowth, in: host)
            await Task.yield()
            host.view.layoutIfNeeded()
            #expect(findPicker(in: host.view)?.selectedSegmentIndex == 0)
            #expect(findAccessibleText(chosenGrowth, in: host.view))
            #expect(!findAccessibleText(unchosenGrowth, in: host.view))
            #expect(state.values == ["$first": .string(chosenGrowth), "$second": .string(unchosenGrowth)])
            #expect(state.revision == beforeChoiceRevision + 2)
            #expect(recorder.actions.isEmpty)

            // A genuine full-screen cover makes the original SwiftUI parent
            // disappear while retaining its actual runtime, node and generation.
            // Mere disappearance must not discard the user's local choice.
            let window = try #require(host.view.window)
            let appearances = recorder.appearances, disappearances = recorder.disappearances
            let cover = UIViewController()
            cover.view.backgroundColor = .systemBackground
            cover.modalPresentationStyle = .fullScreen
            host.present(cover, animated: false)
            defer { if host.presentedViewController === cover { cover.dismiss(animated: false) } }
            try await eventually {
                recorder.disappearances > disappearances &&
                host.presentedViewController === cover && cover.view.window === window
            }
            try await waitForGeneration(1, in: web)
            cover.dismiss(animated: false)
            try await eventually {
                recorder.appearances > appearances && host.presentedViewController == nil &&
                host.view.window === window
            }
            #expect(findWebView(in: host.view) === web)
            #expect(findPicker(in: host.view) === picker)
            let returnedChoice = chosenGrowth + " — retained after actual reappearance"
            let laterUnchosen = unchosenGrowth + " — still later after the cover"
            state.set(.string(returnedChoice), for: "$first")
            state.set(.string(laterUnchosen), for: "$second")
            try await requireObservedInput("$second", value: laterUnchosen, generation: 1, in: web)
            try await waitForSelection(0, text: returnedChoice, in: host)
            #expect(!findAccessibleText(laterUnchosen, in: host.view))
            #expect(state.values == ["$first": .string(returnedChoice), "$second": .string(laterUnchosen)])
            #expect(state.revision == beforeChoiceRevision + 4)
            #expect(recorder.actions.isEmpty)

            // Original Coordinator replaces the generation for a new source;
            // original React Renderer is keyed by this same generation. Local
            // native choice must reset while the actual WK owner is retained.
            let replacement = """
            left = TabItem("left", "Left", [TextContent("Replacement left")])
            right = TabItem("right", "Right", [TextContent("Replacement right 🌳")])
            root = Tabs([left, right])
            """
            host.rootView = TabsParent(block: block(part(replacement, isComplete: isComplete, state: state),
                                  state: state, recorder: recorder), recorder: recorder)
            host.view.layoutIfNeeded()
            try await waitForGeneration(2, in: web)
            try await waitForSelection(1, text: "Replacement right 🌳", in: host)
            #expect(findWebView(in: host.view) === web)
            let replacedPicker = try #require(findPicker(in: host.view))
            #expect(replacedPicker.titleForSegment(at: 0) == "Left")
            #expect(replacedPicker.titleForSegment(at: 1) == "Right")
            #expect(!findAccessibleText(chosenGrowth, in: host.view))
            #expect(recorder.actions.isEmpty)
        }
    }

    @Test(arguments: [false, true])
    func originalTabsKeepDistinctJavaScriptValuesThroughGrowthAndUserChoice(isComplete: Bool) async throws {
        let firstInitial = "First " + String(repeating: "A", count: 80)
        let firstShrunk = "First " + String(repeating: "B", count: 40)
        let firstGrowth = "First " + String(repeating: "C", count: 100)
        let secondInitial = "Second A", secondReplacement = "Second B"
        let source = """
        $choiceVariant = "original"
        $first = "\(firstInitial)"
        $second = "\(secondInitial)"
        first = TabItem($choiceVariant == "swapped" ? "e\u{0301}" : "\u{00e9}", "First", [TextContent($first)])
        second = TabItem($choiceVariant == "swapped" ? "\u{00e9}" : "e\u{0301}", "Second", [TextContent($second)])
        root = Tabs([first, second])
        """
        let catalogHost = try OpenUICatalogs.host(appID: "openui-tabs-exact-values", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: catalogHost.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: catalogHost, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: catalogHost.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        state.set(.string("original"), for: "$choiceVariant")
        state.set(.string(firstInitial), for: "$first")
        state.set(.string(secondInitial), for: "$second")
        let recorder = Recorder()
        try await withHost(TabsParent(block: block(part(source, isComplete: isComplete, state: state),
            state: state, recorder: recorder), recorder: recorder)) { host in
            try await eventually { findWebView(in: host.view) != nil }
            let web = try #require(findWebView(in: host.view))
            try await waitForGeneration(1, in: web)
            // Both contents initially grow. The last exact JS value must show
            // its own body, even though Swift considers the two IDs equivalent.
            try await waitForSelection(1, text: secondInitial, in: host)
            #expect(!findAccessibleText(firstInitial, in: host.view))
            let picker = try #require(findPicker(in: host.view))
            let initialRevision = state.revision
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinTabsInput = { generation: input.generation, state: input.state };
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)

            // First shrinks but remains larger than second. Separate exact
            // history keys must not mistake its size for growth over second.
            // A changed, equal-length visible second body proves rehydration.
            #expect(secondInitial.utf16.count == secondReplacement.utf16.count)
            #expect(firstShrunk.utf16.count > secondReplacement.utf16.count)
            state.set(.string(firstShrunk), for: "$first")
            state.set(.string(secondReplacement), for: "$second")
            try await requireObservedInput("$second", value: secondReplacement, generation: 1, in: web)
            try await waitForSelection(1, text: secondReplacement, in: host)
            #expect(!findAccessibleText(firstShrunk, in: host.view))
            #expect(state.revision == initialRevision + 2)
            state.set(.string(firstGrowth), for: "$first")
            try await requireObservedInput("$first", value: firstGrowth, generation: 1, in: web)
            try await waitForSelection(0, text: firstGrowth, in: host)
            #expect(findPicker(in: host.view) === picker)

            let beforeChoice = state.values, beforeChoiceRevision = state.revision
            picker.selectedSegmentIndex = 1
            picker.sendActions(for: .valueChanged)
            try await waitForSelection(1, text: secondReplacement, in: host)
            #expect(state.values == beforeChoice && state.revision == beforeChoiceRevision)
            #expect(recorder.actions.isEmpty)

            // Only the value encodings swap in the same renderer. The selected
            // exact value moves to the first item; the current control must then
            // accept the other value without a Host action or shared-state write.
            state.set(.string("swapped"), for: "$choiceVariant")
            try await requireObservedInput("$choiceVariant", value: "swapped", generation: 1, in: web)
            try await waitForSelection(0, text: firstGrowth, in: host)
            #expect(!findAccessibleText(secondReplacement, in: host.view))
            #expect(findPicker(in: host.view) === picker)
            let swappedState = state.values, swappedRevision = state.revision
            picker.selectedSegmentIndex = 1
            picker.sendActions(for: .valueChanged)
            try await waitForSelection(1, text: secondReplacement, in: host)
            #expect(!findAccessibleText(firstGrowth, in: host.view))
            #expect(state.values == swappedState && state.revision == swappedRevision)
            #expect(recorder.actions.isEmpty)
            #expect(findWebView(in: host.view) === web)
        }
    }

    private struct TabsParent: View {
        let block: OpenUIBlock
        let recorder: Recorder
        var body: some View {
            block.onAppear { recorder.appearances += 1 }
                .onDisappear { recorder.disappearances += 1 }
        }
    }

    private func part(_ source: String, isComplete: Bool, state: MessageOpenUIStateStore) -> MessageRichPart {
        .init(id: "tabs-part", identity: state.identity, streamOrder: 0,
              catalogVersions: state.profile.catalogs.map(\.reference),
              payload: .openUI(program: source, target: .swiftui), isComplete: isComplete)
    }

    private func block(_ part: MessageRichPart, state: MessageOpenUIStateStore, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: part, state: state) {
            recorder.actions.append($0)
            return .null
        }
    }

    private func waitForSelection<Content: View>(_ index: Int, text: String,
                                                in host: UIHostingController<Content>) async throws {
        try await eventually {
            host.view.layoutIfNeeded()
            guard let picker = findPicker(in: host.view), picker.numberOfSegments == 2,
                  picker.window === host.view.window, picker.isEnabled else { return false }
            return picker.selectedSegmentIndex == index && findAccessibleText(text, in: host.view)
        }
    }

    private func requireObservedInput(_ key: String, value: String, generation: Int, in web: WKWebView) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript("""
                return window.__hanlinTabsInput?.generation === generation &&
                  window.__hanlinTabsInput?.state?.[key] === value;
                """, arguments: ["key": key, "value": value, "generation": generation],
                in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The shipping WK update must receive the actual current state in the same generation")
    }

    private func waitForGeneration(_ generation: Int, in web: WKWebView) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, clock.now < deadline {
            do {
                ready = try await web.callAsyncJavaScript(
                    "if (!window.hanlinOpenUI) return false; await window.hanlinOpenUI.commit(generation, 0); return true",
                    arguments: ["generation": generation], in: nil, contentWorld: .page) as? Bool == true
            } catch { ready = false }
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original bridge must acknowledge its actual expected generation")
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual foreground Tabs view did not reach the expected selection/content")
    }

    private func findPicker(in view: UIView) -> UISegmentedControl? {
        if let picker = view as? UISegmentedControl { return picker }
        for child in view.subviews { if let picker = findPicker(in: child) { return picker } }
        return nil
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    /// Same public native AX traversal as the original OpenUI fixture, without
    /// introspection into SwiftUI storage or a substituted rendering surface.
    private func findAccessibleText(_ text: String, in view: UIView) -> Bool {
        var visited: Set<ObjectIdentifier> = []
        func contains(_ object: NSObject) -> Bool {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return false }
            if object.accessibilityLabel == text { return true }
            if let view = object as? UIView, view.subviews.contains(where: { contains($0) }) { return true }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject, contains(child) { return true }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject, contains(child) { return true }
                }
            }
            return false
        }
        return contains(view)
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }, "The original native test host must be foreground active")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await eventually { window.isKeyWindow && !window.isHidden && host.view.window === window }
        try await operation(host)
    }
}
#endif
