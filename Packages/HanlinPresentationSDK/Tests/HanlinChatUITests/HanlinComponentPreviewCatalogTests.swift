#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
import HanlinRichUI
@testable import HanlinChatUI

/// New catalogue integration cases. The native cases mount the shipping block
/// and bundled WK interpreter. Its entry points are programmatic; these are not
/// touch, VoiceOver, cross-host, or complete variant-gallery acceptance.
@Suite(.serialized)
@MainActor
struct HanlinComponentPreviewCatalogTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    @Test func canonicallyEquivalentEditsPreserveDistinctSourceBytes() throws {
        let catalog = try OpenUICatalogs.original()
        for (originalText, editedText) in [
            ("caf\u{00E9}", "cafe\u{0301}"),
            ("\u{05E9}\u{05B8}\u{05C1}", "\u{05E9}\u{05C1}\u{05B8}")
        ] {
            let originalProgram = "root = TextContent(\"\(originalText)\")"
            let editedProgram = "root = TextContent(\"\(editedText)\")"
            // This control proves the old String comparison hides the edit.
            #expect(originalProgram == editedProgram)
            let original = try HanlinComponentPreviewSession(catalog: catalog, program: originalProgram)
            #expect(original.hasSameSourceBytes(as: originalProgram))
            #expect(!original.hasSameSourceBytes(as: editedProgram))

            let replacement = try HanlinComponentPreviewSession(catalog: catalog, program: editedProgram)
            guard case let .openUI(deliveredProgram, target) = replacement.part.payload else {
                Issue.record("Expected the original OpenUI preview payload")
                return
            }
            #expect(Array(deliveredProgram.utf8) == Array(editedProgram.utf8))
            #expect(target == .swiftui)
            #expect(replacement.state.identity != original.state.identity)
            #expect(replacement.hasSameSourceBytes(as: editedProgram))
            #expect(!replacement.hasSameSourceBytes(as: originalProgram))
            #expect(Array(original.program.utf8) == Array(originalProgram.utf8))
        }
    }

    @Test func replacingLocalSourceSeparatesStateAndRejectsRetiredMessageActions() async throws {
        let catalog = try OpenUICatalogs.original()
        let example = try #require(HanlinComponentPreviewExample.example(for: "Input"))
        let original = try HanlinComponentPreviewSession(catalog: catalog, program: example.program)
        original.state.set(.string("Unsubmitted draft · טיוטה"), for: "$name")
        let retiredAction = action(for: original)
        let originalCallback = try #require(original.configuration.onPreviewAction)
        try await originalCallback(retiredAction)

        let replacement = try HanlinComponentPreviewSession(catalog: catalog, program: example.program)
        #expect(replacement.state.identity != original.state.identity)
        #expect(replacement.state.values.isEmpty)
        #expect(replacement.lastAction == nil)
        #expect(original.state.values["$name"] == .string("Unsubmitted draft · טיוטה"))
        #expect(original.lastAction == retiredAction)
        let replacementCallback = try #require(replacement.configuration.onPreviewAction)
        await #expect(throws: HanlinComponentPreviewError.self) {
            try await replacementCallback(retiredAction)
        }
        #expect(replacement.lastAction == nil)

        let currentAction = action(for: replacement)
        try await replacementCallback(currentAction)
        #expect(replacement.lastAction == currentAction)
        #expect(original.lastAction == retiredAction)
    }

    @Test func releasedPreviewRejectsItsOutstandingCallback() async throws {
        let current = try HanlinComponentPreviewSession(catalog: OpenUICatalogs.original(),
            program: "root = Button(\"Local\", @ToAssistant(\"Local\"))")
        let callback = try #require(current.configuration.onPreviewAction)
        let pending = action(for: current)
        // The helper owns its separate session only until it returns the callback.
        // A callback must not retain that retired preview session.
        let released = try detachedCallback(catalog: OpenUICatalogs.original())
        await #expect(throws: HanlinComponentPreviewError.self) {
            try await released.callback(released.action)
        }
        // A still-owned sibling callback remains usable.
        try await callback(pending)
        #expect(current.lastAction == pending)
    }

    private func detachedCallback(catalog: ComponentCatalogDescriptor) throws
        -> (callback: @MainActor (PresentationAction) async throws -> Void, action: PresentationAction) {
        let session = try HanlinComponentPreviewSession(catalog: catalog,
            program: "root = Button(\"Local\", @ToAssistant(\"Local\"))")
        return (try #require(session.configuration.onPreviewAction), action(for: session))
    }

    @Test(arguments: [false, true], HanlinComponentPreviewExample.all)
    func bundledExamplesKeepOriginalBindingsAndCanonicalLocalActions(
        _ research: Bool, _ example: HanlinComponentPreviewExample
    ) async throws {
        let catalog = research ? try OpenUICatalogs.torah() : try OpenUICatalogs.original()
        let session = try HanlinComponentPreviewSession(catalog: catalog, program: example.program)
        let recorder = Recorder()
        #expect(session.configuration.policy == .localPreview)
        #expect(session.lastAction == nil)
        #expect(example.components.isSubset(of: Set(catalog.componentNames)))
        let block = OpenUIBlock(part: session.part, state: session.state,
            configuration: session.configuration) { action in
                recorder.production.append(action)
                return .null
            }
        try await withHost(block) { host in
            let web = try await readyWebView(in: host.view)
            #expect(session.lastAction == nil)
            // Observe the shipping caller echo before changing its original
            // message state. Raw JS field edits would skip Swift's input
            // sequence owner and are not a valid native-control simulation.
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinCatalogInput = input;
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            // Action IDs were independently observed from these exact examples
            // through the shipping bundled evaluator, not inferred from labels.
            let actionID: String
            switch example.id {
            case "form":
                session.state.set(.string("מרים / Miriam"), for: "$name")
                host.view.layoutIfNeeded()
                try await eventuallyJavaScript(in: web,
                    "return window.__hanlinCatalogInput?.state?.['$name'] === 'מרים / Miriam'")
                actionID = "root/root/buttons/buttons/0/submit"
            case "selections":
                session.state.set(.object([
                    "choices": .object(["value": .array([.string("red")]), "componentType": .string("Chips")]),
                    "cards": .object(["value": .string("first"), "componentType": .string("OptionCards")])
                ]), for: "catalogChoices")
                host.view.layoutIfNeeded()
                try await eventuallyJavaScript(in: web,
                    "return window.__hanlinCatalogInput?.state?.catalogChoices?.cards?.value === 'first'")
                actionID = "root/root/buttons/buttons/0/submit"
            case "booleans":
                session.state.set(.object(["first": .bool(false), "second": .bool(true)]), for: "$checks")
                host.view.layoutIfNeeded()
                try await eventuallyJavaScript(in: web, """
                    return window.__hanlinCatalogInput?.state?.['$checks']?.first === false
                      && window.__hanlinCatalogInput?.state?.['$checks']?.second === true
                    """)
                actionID = "root/root/children/2/buttons/0/submit"
            case "charts":
                actionID = "root/root/children/1/buttons/0/submit"
            case "collections":
                actionID = "root/root/children/2/buttons/0/submit"
            default:
                Issue.record("New catalogue examples require a qualified original action/field boundary")
                return
            }
            _ = try await web.callAsyncJavaScript("window.hanlinOpenUI.action(id, 1)",
                arguments: ["id": actionID], in: nil, contentWorld: .page)
            try await eventually { session.lastAction != nil }
            #expect(recorder.production.isEmpty)
            let received = try #require(session.lastAction)
            #expect(received.identity == session.state.identity)
            #expect(received.partID == session.part.id)
            let event = try #require(received.parameters["event"]?.object)
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["params"]?.object?["context"]?.object?["example"] == .string(example.id))
            let values = try #require(event["formState"]?.object)
            switch example.id {
            case "form":
                #expect(values["$name"] == .string("מרים / Miriam"))
                #expect(session.state.values["$name"] == .string("מרים / Miriam"))
            case "selections":
                #expect(values["catalogChoices"]?.object?["cards"]?.object?["value"] == .string("first"))
            case "booleans":
                #expect(values["$checks"] == .object(["first": .bool(false), "second": .bool(true)]))
            default: break
            }
        }
    }

    private func action(for session: HanlinComponentPreviewSession) -> PresentationAction {
        .init(identity: session.state.identity, partID: session.part.id, name: "action",
            parameters: ["event": .object(["type": .string("continue_conversation")])])
    }

    private func eventuallyJavaScript(in web: WKWebView, _ script: String) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript(script, arguments: [:],
                in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The shipping WK runtime did not receive the current original state")
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, clock.now < deadline {
            do {
                ready = try await web.callAsyncJavaScript(
                    "if (!window.hanlinOpenUI) return false; await window.hanlinOpenUI.commit(1, 0); return true",
                    arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            } catch { ready = false }
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The shipping bundled evaluator did not acknowledge its actual generation")
        return web
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual original block did not reach the expected local state")
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        return view.subviews.lazy.compactMap { findWebView(in: $0) }.first
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "This native suite requires an actual foreground test-host scene")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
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
        try await operation(host)
    }
}
#endif
