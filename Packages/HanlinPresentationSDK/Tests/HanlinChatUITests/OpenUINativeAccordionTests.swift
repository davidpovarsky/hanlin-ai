#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
import HanlinRichUI

/// The original OpenUIBlock, bundled evaluator and native DisclosureGroup
/// controls share one foreground host. Public native AX activation must really
/// change visible content. This does not claim physical touch or VoiceOver.
@Suite(.serialized)
@MainActor
struct OpenUINativeAccordionTests {
    @MainActor private final class Recorder {
        var actions: [PresentationAction] = []
        var appearances = 0
        var disappearances = 0
    }

    // Only original language expressions change the array. The same program,
    // original WK owner and renderer generation survive every $mode update.
    private let program = """
    $mode = 7
    $first = "First body א🌱"
    $second = "Second body ב🌿"
    first = AccordionItem("first", "First", [TextContent($first)])
    second = AccordionItem("second", "Second", [TextContent($second)])
    third = AccordionItem("third", "Third", [TextContent("Third body ג🌳")])
    fourth = AccordionItem("fourth", "Fourth", [TextContent("Fourth body ד🌴")])
    empty = AccordionItem("", "Empty", [TextContent("Empty body must stay closed")])
    root = Accordion($mode == 7 ? [empty] : $mode == 0 ? [first, second] : $mode == 1 ? [second, first] : $mode == 2 ? [first] : $mode == 3 ? [first, second, third] : $mode == 4 ? [] : $mode == 5 ? [first, second, fourth] : [first, second, third, fourth])
    """

    @Test(arguments: [false, true])
    func originalAccordionFollowsCountUntilValueChangeAndRetainsChoiceAcrossCover(isComplete: Bool) async throws {
        let catalogHost = try OpenUICatalogs.host(appID: "openui-accordion-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: catalogHost.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: catalogHost, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: catalogHost.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        state.set(.number(7), for: "$mode")
        state.set(.string("First body א🌱"), for: "$first")
        state.set(.string("Second body ב🌿"), for: "$second")
        let recorder = Recorder()
        let original = part(program, isComplete: isComplete, state: state)
        try await withHost(AccordionParent(block: block(original, state: state, recorder: recorder), recorder: recorder)) { host in
            try await eventually("original WK attachment") { findWebView(in: host.view) != nil }
            let web = try #require(findWebView(in: host.view))
            try await waitForGeneration(1, in: web)
            try await waitForSections(["Empty"], visible: [], in: host)
            // Radix single/collapsible treats an empty item value as closed.
            // Tapping it while the controlled value is already empty does not
            // call onValueChange, so it must not disable later auto-follow.
            let initialState = state.values, initialRevision = state.revision
            try activate("Empty", in: host.view)
            try await waitForSections(["Empty"], visible: [], in: host)
            #expect(state.values == initialState && state.revision == initialRevision)
            #expect(recorder.actions.isEmpty)

            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinAccordionInput = { generation: input.generation, state: input.state };
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            try await setMode(0, state: state, web: web)
            try await waitForSections(["First", "Second"], visible: ["Second body ב🌿"], in: host)

            // Equal count and reordered indices preserve the selected VALUE.
            try await setMode(1, state: state, web: web)
            try await waitForSections(["First", "Second"], visible: ["Second body ב🌿"], in: host)
            // Removing that value collapses everything; no first-item fallback.
            try await setMode(2, state: state, web: web)
            try await waitForSections(["First"], visible: [], in: host)
            // Growth is relative to the immediately prior count, including a
            // preceding shrink. Its last declared item becomes the sole open one.
            try await setMode(3, state: state, web: web)
            try await waitForSections(["First", "Second", "Third"], visible: ["Third body ג🌳"], in: host)
            // Equal-count replacement does not follow a new value. The old
            // selected value reopens when returned at that same count.
            try await setMode(5, state: state, web: web)
            try await waitForSections(["First", "Second", "Fourth"], visible: [], in: host)
            try await setMode(3, state: state, web: web)
            try await waitForSections(["First", "Second", "Third"], visible: ["Third body ג🌳"], in: host)

            let firstGrowth = "First body א🌱 — longer content without count growth"
            state.set(.string(firstGrowth), for: "$first")
            try await requireObservedInput("$first", value: firstGrowth, generation: 1, in: web)
            try await waitForSections(["First", "Second", "Third"], visible: ["Third body ג🌳"],
                                      extraBodies: [firstGrowth], in: host)
            // Empty input retains this same original component. A subsequent
            // growth still follows the last item until a real value change.
            try await setMode(4, state: state, web: web)
            try await waitForSections([], visible: [], extraBodies: [firstGrowth], in: host)
            try await setMode(0, state: state, web: web)
            try await waitForSections(["First", "Second"], visible: ["Second body ב🌿"], extraBodies: [firstGrowth], in: host)

            let beforeChoice = state.values, beforeChoiceRevision = state.revision
            try activate("First", in: host.view)
            try await waitForSections(["First", "Second"], visible: [firstGrowth], extraBodies: [firstGrowth], in: host)
            try activate("First", in: host.view)
            try await waitForSections(["First", "Second"], visible: [], extraBodies: [firstGrowth], in: host)
            #expect(state.values == beforeChoice && state.revision == beforeChoiceRevision)
            #expect(recorder.actions.isEmpty, "Local disclosure choice must not dispatch a Host action")
            try await setMode(3, state: state, web: web)
            try await waitForSections(["First", "Second", "Third"], visible: [], extraBodies: [firstGrowth], in: host)
            try activate("First", in: host.view)
            try await waitForSections(["First", "Second", "Third"], visible: [firstGrowth], extraBodies: [firstGrowth], in: host)
            let choiceRevision = state.revision

            // Actual full-screen UIKit presentation causes disappear/reappear
            // without replacing this OpenUI renderer generation or WK owner.
            let window = try #require(host.view.window)
            let appearances = recorder.appearances, disappearances = recorder.disappearances
            let cover = UIViewController()
            cover.view.backgroundColor = .systemBackground
            cover.modalPresentationStyle = .fullScreen
            host.present(cover, animated: false)
            defer { if host.presentedViewController === cover { cover.dismiss(animated: false) } }
            try await eventually("actual covered parent disappearance") {
                recorder.disappearances > disappearances &&
                host.presentedViewController === cover && cover.view.window === window
            }
            try await waitForGeneration(1, in: web)
            cover.dismiss(animated: false)
            try await eventually("same parent reappearance") {
                recorder.appearances > appearances && host.presentedViewController == nil &&
                host.view.window === window
            }
            #expect(findWebView(in: host.view) === web)
            let returnedChoice = firstGrowth + " — choice after return"
            state.set(.string(returnedChoice), for: "$first")
            try await requireObservedInput("$first", value: returnedChoice, generation: 1, in: web)
            try await setMode(6, state: state, web: web)
            try await waitForSections(["First", "Second", "Third", "Fourth"], visible: [returnedChoice],
                                      extraBodies: [firstGrowth, returnedChoice], in: host)
            #expect(state.revision == choiceRevision + 2)
            #expect(recorder.actions.isEmpty)

            // The existing coordinator really retires the generation for a new
            // program. Local manual choice must reset at that boundary.
            let replacement = """
            $choiceVariant = "original"
            left = AccordionItem($choiceVariant == "swapped" ? "é" : "é", "Left", [TextContent("Replacement left")])
            right = AccordionItem($choiceVariant == "swapped" ? "é" : "é", "Right", [TextContent("Replacement right 🌳")])
            root = Accordion([left, right])
            """
            host.rootView = AccordionParent(block: block(part(replacement, isComplete: isComplete, state: state),
                state: state, recorder: recorder), recorder: recorder)
            host.view.layoutIfNeeded()
            try await waitForGeneration(2, in: web)
            try await waitForSections(["Left", "Right"], visible: ["Replacement right 🌳"],
                                      extraBodies: [firstGrowth, returnedChoice, "Replacement left", "Replacement right 🌳"], in: host)
            #expect(findWebView(in: host.view) === web)
            // These supplied values are canonically equivalent in Swift but
            // distinct in original JS. Exactly one native section may open,
            // and choosing the other must be an actual local value change.
            let replacementState = state.values, replacementRevision = state.revision
            try activate("Left", in: host.view)
            try await waitForSections(["Left", "Right"], visible: ["Replacement left"],
                                      extraBodies: ["Replacement left", "Replacement right 🌳"], in: host)
            #expect(state.values == replacementState && state.revision == replacementRevision)
            #expect(recorder.actions.isEmpty)

            // Change only the two supplied value encodings in this generation.
            // The same selected value follows its new section, then the current
            // native control must still accept a distinct local value change.
            state.set(.string("swapped"), for: "$choiceVariant")
            try await requireObservedInput("$choiceVariant", value: "swapped", generation: 2, in: web)
            try await waitForSections(["Left", "Right"], visible: ["Replacement right 🌳"],
                                      extraBodies: ["Replacement left", "Replacement right 🌳"], in: host)
            let swappedState = state.values, swappedRevision = state.revision
            try activate("Left", in: host.view)
            try await waitForSections(["Left", "Right"], visible: ["Replacement left"],
                                      extraBodies: ["Replacement left", "Replacement right 🌳"], in: host)
            #expect(state.values == swappedState && state.revision == swappedRevision)
            #expect(recorder.actions.isEmpty)
        }
    }

    private struct AccordionParent: View {
        let block: OpenUIBlock
        let recorder: Recorder
        var body: some View {
            block.onAppear { recorder.appearances += 1 }
                .onDisappear { recorder.disappearances += 1 }
        }
    }

    private func part(_ source: String, isComplete: Bool, state: MessageOpenUIStateStore) -> MessageRichPart {
        .init(id: "accordion-part", identity: state.identity, streamOrder: 0,
              catalogVersions: state.profile.catalogs.map(\.reference),
              payload: .openUI(program: source, target: .swiftui), isComplete: isComplete)
    }

    private func block(_ part: MessageRichPart, state: MessageOpenUIStateStore, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: part, state: state) { recorder.actions.append($0); return .null }
    }

    private func setMode(_ mode: Int, state: MessageOpenUIStateStore, web: WKWebView) async throws {
        state.set(.number(Double(mode)), for: "$mode")
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript("""
                return window.__hanlinAccordionInput?.generation === 1 &&
                  window.__hanlinAccordionInput?.state?.$mode === mode;
                """, arguments: ["mode": mode], in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The original evaluator must receive the current mode in generation one")
    }

    private func requireObservedInput(_ key: String, value: String, generation: Int, in web: WKWebView) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript("""
                return window.__hanlinAccordionInput?.generation === generation &&
                  window.__hanlinAccordionInput?.state?.[key] === value;
                """, arguments: ["key": key, "value": value, "generation": generation],
                in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The original evaluator must receive the actual current text")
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
        try #require(ready, "The original bridge must acknowledge the expected renderer generation")
    }

    private func waitForSections<Content: View>(_ titles: Set<String>, visible: Set<String>,
        extraBodies: Set<String> = [], in host: UIHostingController<Content>) async throws {
        let allTitles: Set<String> = ["First", "Second", "Third", "Fourth", "Empty", "Left", "Right"]
        let allBodies: Set<String> = ["First body א🌱", "Second body ב🌿", "Third body ג🌳", "Fourth body ד🌴",
                                      "Empty body must stay closed"]
        try await eventually("sections \(titles.sorted()) / visible \(visible.sorted())") {
            host.view.layoutIfNeeded()
            let objects = accessibleObjects(in: host.view)
            let actualTitles = Set(objects.filter { $0.accessibilityTraits.contains(.button) }
                .compactMap(\.accessibilityLabel).filter { allTitles.contains($0) })
            let labels = Set(objects.compactMap(\.accessibilityLabel))
            return actualTitles == titles && labels.intersection(allBodies.union(extraBodies)) == visible
        }
    }

    private func activate(_ title: String, in view: UIView) throws {
        let matches = accessibleObjects(in: view).filter {
            $0.accessibilityLabel == title && $0.accessibilityTraits.contains(.button)
        }
        try #require(matches.count == 1, "Require the unique original DisclosureGroup control for \(title)")
        let control = try #require(matches.first)
        try #require(control.accessibilityActivate(), "The actual native control must deliver activation")
    }

    private func accessibleObjects(in view: UIView) -> [NSObject] {
        var visited: Set<ObjectIdentifier> = [], result: [NSObject] = []
        func visit(_ object: NSObject) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            result.append(object)
            if let view = object as? UIView { view.subviews.forEach { visit($0) } }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject { visit(child) }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject { visit(child) }
                }
            }
        }
        visit(view)
        return result
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func eventually(_ phase: String, _ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Accordion did not reach phase: \(phase)")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }, "Require the original foreground native host")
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
        try await eventually("foreground host attachment") {
            window.isKeyWindow && !window.isHidden && host.view.window === window
        }
        try await operation(host)
    }
}
#endif
