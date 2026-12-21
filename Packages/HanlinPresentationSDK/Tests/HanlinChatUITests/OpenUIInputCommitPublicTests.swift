#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import Foundation
import SwiftUI
import Testing
import WebKit
import HanlinPresentationKit
import HanlinRichUI
#if canImport(UIKit)
import UIKit
#endif

/// Exercises the public direct-block seam against the original scope/renderer.
/// It creates no RichDocumentSession or second MessageOpenUIStateStore. These
/// component cases do not claim App, physical keyboard or live Host acceptance.
@Suite(.serialized)
@MainActor
struct OpenUIInputCommitPublicTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }
    private enum HostCheckError: Error { case revoked }
    @MainActor private final class Host {
        var current: PresentationRendererGeneration?
        var isCurrent = true
        var persisted: MessagePresentationSnapshot?
        var calls = 0

        func lifecycle(_ event: PresentationRendererLifecycleEvent) {
            switch event {
            case .mounted(let generation): current = generation
            case .invalidated(let generation):
                if current == generation { current = nil }
            }
        }
        func validate(_ expected: PresentationRendererGeneration) throws {
            guard isCurrent, current == expected else { throw HostCheckError.revoked }
        }
    }

    @Test func publicCommitCannotPersistAnExpectedPartBeforeItsOriginalMount() async throws {
        let fixture = try fixture(target: .swiftui), scope = OpenUICommitScope(), host = Host()
        let original = fixture.state.snapshot
        let save = Task { @MainActor in
            try await scope.commitPendingChanges(for: [fixture.part]) {
                guard host.isCurrent else { throw HostCheckError.revoked }
            }
            host.persisted = fixture.state.snapshot
        }
        defer { save.cancel() }
        try await eventually { scope.isCommitting }
        #expect(host.persisted == nil, "An empty scope must not acknowledge a required, not-yet-mounted part")
        save.cancel()
        do {
            try await save.value
            Issue.record("An unmounted original part was reported committed")
        } catch is CancellationError {}
        #expect(host.persisted == nil)
        #expect(fixture.state.snapshot == original)
        #expect(!scope.isCommitting)
    }

    #if canImport(UIKit)
    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func publicCommitPersistsOnlyAcknowledgedOriginalInput(_ target: OpenUIRenderTarget) async throws {
        let fixture = try fixture(target: target), scope = OpenUICommitScope(), host = Host()
        try await withHost(block(fixture, scope: scope, host: host)) { controller in
            let web = try await readyWebView(in: controller.view)
            try await eventually { host.current != nil }
            let expected = try #require(host.current)
            let value = "Latest Hebrew שלום and English draft"
            try await editOriginalInput(value, target: target, in: controller.view, web: web)
            // The explicit App Save completes marked text before entering the
            // shared transport, just as the original RichDocument controller does.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            try await scope.commitPendingChanges(for: [fixture.part]) { try host.validate(expected) }
            host.persisted = fixture.state.snapshot
            #expect(host.persisted?.values["$draft"] == .string(value))
            #expect(fixture.state.values["$draft"] == .string(value))
            #expect(host.current == expected)
            #expect(!scope.isCommitting)
            #expect(!scope.hasPendingChanges)
            #expect(host.calls == 0, "Saving input must not invoke a Host action")
        }
        try await eventually { host.current == nil }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func publicValidationAfterOriginalACKPreventsStalePersistenceWithoutDiscardingInput(_ target: OpenUIRenderTarget) async throws {
        let fixture = try fixture(target: target), scope = OpenUICommitScope(), host = Host()
        try await withHost(block(fixture, scope: scope, host: host)) { controller in
            let web = try await readyWebView(in: controller.view)
            try await eventually { host.current != nil }
            let expected = try #require(host.current)
            let value = "Unsaved after revocation טיוטה"
            try await editOriginalInput(value, target: target, in: controller.view, web: web)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            _ = try await web.callAsyncJavaScript("""
                const original = window.hanlinOpenUI.commit;
                window.hanlinOpenUI.commit = async (...args) => {
                    const actual = await original(...args);
                    window.__homeOriginalACKReached = true;
                    await new Promise(resolve => { window.__homeReleaseOriginalACK = resolve; });
                    return actual;
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            let save = Task { @MainActor in
                try await scope.commitPendingChanges(for: [fixture.part]) { try host.validate(expected) }
                host.persisted = fixture.state.snapshot
            }
            defer { save.cancel() }
            try await eventuallyJavaScript(in: web, "return window.__homeOriginalACKReached === true")
            #expect(scope.isCommitting)
            #expect(host.persisted == nil)
            #expect(fixture.state.values["$draft"] == .string(value),
                    "The original interpreter must deliver the actual field before this test releases its ACK")
            host.isCurrent = false
            _ = try await web.callAsyncJavaScript("window.__homeReleaseOriginalACK(); return true;",
                arguments: [:], in: nil, contentWorld: .page)
            do {
                try await save.value
                Issue.record("A retired host persisted after the original acknowledgement")
            } catch HostCheckError.revoked {}
            #expect(host.persisted == nil)
            #expect(fixture.state.values["$draft"] == .string(value))
            #expect(!scope.isCommitting)
            #expect(host.calls == 0)
        }
        try await eventually { host.current == nil }
    }

    @Test(arguments: ["text", "email", "number", "url", "password"])
    func publicNativeInputKeepsDeclaredKeyboardAndAcknowledgedValue(_ inputType: String) async throws {
        let original = try self.fixture(target: .swiftui)
        let source = """
        $draft = "Initial draft"
        root = Input("homeDraft", "Home draft", "\(inputType)", null, $draft)
        """
        let fixture = Fixture(part: .init(
            id: original.part.id, identity: original.part.identity,
            streamOrder: original.part.streamOrder, catalogVersions: original.part.catalogVersions,
            payload: .openUI(program: source, target: .swiftui), isComplete: original.part.isComplete),
            state: original.state)
        let scope = OpenUICommitScope(), host = Host()
        try await withHost(block(fixture, scope: scope, host: host)) { controller in
            let web = try await readyWebView(in: controller.view)
            try await eventually { host.current != nil && findTextField(in: controller.view) != nil }
            let expected = try #require(host.current)
            let field = try #require(findTextField(in: controller.view))
            #expect(field.isSecureTextEntry == (inputType == "password"))
            let value: String
            switch inputType {
            case "url":
                #expect(field.keyboardType == .URL)
                value = "https://example.invalid/path?query=hello"
            case "email":
                #expect(field.keyboardType == .emailAddress)
                value = "example@example.invalid"
            case "number":
                #expect(field.keyboardType == .decimalPad)
                value = "42.5"
            case "password":
                value = "Private draft שלום 42"
            default:
                #expect(field.keyboardType == .default)
                value = "Latest Hebrew שלום and English draft"
            }
            try await editOriginalInput(value, target: .swiftui, in: controller.view, web: web)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            try await scope.commitPendingChanges(for: [fixture.part]) { try host.validate(expected) }
            host.persisted = fixture.state.snapshot
            #expect(host.persisted?.values["$draft"] == .string(value))
            #expect(fixture.state.values["$draft"] == .string(value))
            #expect(host.current == expected)
            #expect(!scope.isCommitting && !scope.hasPendingChanges)
            #expect(host.calls == 0, "A keyboard trait must not create a Host action")
        }
        try await eventually { host.current == nil }
    }

    private func block(_ fixture: Fixture, scope: OpenUICommitScope, host: Host) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, commitScope: scope,
            onRendererLifecycle: host.lifecycle, validateState: { snapshot in
                guard snapshot.identity == fixture.state.identity,
                      snapshot.profile == fixture.state.profile else { throw HostCheckError.revoked }
            }) { _ in
                host.calls += 1
                Issue.record("An input commit unexpectedly dispatched a Host action")
                return .null
            }
    }

    private func editOriginalInput(_ value: String, target: OpenUIRenderTarget, in view: UIView, web: WKWebView) async throws {
        if target == .react {
            try await eventuallyJavaScript(in: web, "return document.querySelector('input[name=homeDraft]') !== null")
            let observed = try await web.callAsyncJavaScript("""
                const field = document.querySelector('input[name=homeDraft]');
                if (!field) throw new Error('Original Input is unavailable');
                field.focus();
                const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
                setter.call(field, value);
                field.dispatchEvent(new Event('input', {bubbles: true}));
                field.dispatchEvent(new Event('change', {bubbles: true}));
                field.blur();
                return field.value;
                """, arguments: ["value": value], in: nil, contentWorld: .page)
            #expect(observed as? String == value)
        } else {
            try await eventually { findTextField(in: view) != nil }
            let field = try #require(findTextField(in: view))
            #expect(field.becomeFirstResponder())
            field.selectAll(nil)
            field.insertText(value)
            #expect(field.text == value, "The actual native Input must receive the edited value")
        }
    }

    private func findTextField(in view: UIView) -> UITextField? {
        if let field = view as? UITextField { return field }
        for child in view.subviews { if let field = findTextField(in: child) { return field } }
        return nil
    }
    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }
    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript(in: web, "return typeof window.hanlinOpenUI?.commit === 'function'")
        return web
    }
    private func eventuallyJavaScript(in web: WKWebView, _ body: String) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            ready = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original bundled renderer did not reach its expected state")
    }
    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), controller = UIHostingController(rootView: content)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded(); controller.view.layoutIfNeeded()
        defer {
            controller.view.endEditing(true)
            window.isHidden = true; window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(controller)
    }
    #endif

    private func fixture(target: OpenUIRenderTarget) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "direct-input-commit", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let source = """
        $draft = "Initial draft"
        root = Input("homeDraft", "Home draft", "text", null, $draft)
        """
        let part = MessageRichPart(id: "home-input", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference), payload: .openUI(program: source, target: target), isComplete: true)
        return .init(part: part, state: state)
    }
    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(predicate(), "The original input-commit boundary did not reach its expected state")
    }
}
#endif
