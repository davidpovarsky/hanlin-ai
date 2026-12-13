#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import Foundation
import SwiftUI
import Testing
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The model case checks the original lifecycle ordering; the UIKit cases mount
/// the public original OpenUIBlock and its shipped native/React interpreter.
/// Neither these fixtures nor their callbacks claim live Host permission or App
/// acceptance on another source. No alternative evaluator or renderer is used.
@Suite(.serialized)
@MainActor
struct OpenUIToolInvocationWebKitTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @MainActor private final class Recorder {
        var isUpdating = false
        var events: [PresentationRendererLifecycleEvent] = []
        var current: PresentationRendererGeneration?
        var actions: [PresentationAction] = []

        func lifecycle(_ event: PresentationRendererLifecycleEvent) {
            events.append(event)
            switch event {
            case .mounted(let generation): current = generation
            case .invalidated(let generation):
                if current == generation { current = nil }
            }
        }
    }

    @Test func originalModelDefersCallbacksAndInvalidatesBeforeNextGenerationAdmission() async throws {
        #if canImport(AppKit) && !canImport(UIKit)
        _ = NSApplication.shared
        #endif
        let fixture = try fixture("root = TextContent(\"Lifecycle\")", target: .swiftui)
        // A defaulted extra argument alone would lose this original initializer
        // reference, even while ordinary trailing-closure call sites compile.
        let originalInitializer = OpenUIBlock.init(part:state:configuration:perform:)
        let originalBlock = originalInitializer(fixture.part, fixture.state, .bundled) { _ in .null }
        #expect(originalBlock.part == fixture.part)
        #expect(originalBlock.state === fixture.state)
        #expect(originalBlock.onRendererLifecycle == nil)
        let model = OpenUIBridgeModel(), web = WKWebView()
        model.webView = web
        model.attach(nil, part: fixture.part)
        let phase = Recorder()
        phase.isUpdating = true
        var events: [PresentationRendererLifecycleEvent] = []
        var oldRecipient: [PresentationRendererLifecycleEvent] = []
        var newRecipient: [PresentationRendererLifecycleEvent] = []
        model.onRendererLifecycle = { event in
            #expect(!phase.isUpdating, "A renderer lifecycle callback must not mutate a host during its SwiftUI update")
            oldRecipient.append(event)
            events.append(event)
        }
        defer { if let current = model.webView { model.disconnect(current) } }
        model.beginGeneration(initialMount: true, rendererIsReady: true)
        let first = try #require(model.rendererGeneration)
        #expect(first.rendererID == model.commitID)
        model.onRendererLifecycle = { event in
            #expect(!phase.isUpdating)
            newRecipient.append(event)
            events.append(event)
        }
        model.beginGeneration(rendererIsReady: true)
        let second = try #require(model.rendererGeneration)
        #expect(second.rendererID == first.rendererID)
        #expect(second.generation == first.generation + 1)
        #expect(second.identity == fixture.state.identity)
        #expect(second.partID == fixture.part.id)
        #expect(events.isEmpty)
        phase.isUpdating = false
        try await model.requireRendererGeneration(second)
        #expect(events == [.invalidated(first), .mounted(second)],
                "An already superseded mount must not be announced as current")
        #expect(oldRecipient == [.invalidated(first)], "Invalidation must reach the original captured recipient")
        #expect(newRecipient == [.mounted(second)])
        do {
            try await model.requireRendererGeneration(first)
            Issue.record("The old generation was admitted")
        } catch OpenUICommitError.replaced {} catch { Issue.record("Unexpected failure: \(error)") }
        let replacementWeb = WKWebView()
        model.webView = replacementWeb
        model.beginGeneration(rendererIsReady: true)
        let third = try #require(model.rendererGeneration)
        model.disconnect(web)
        #expect(model.rendererGeneration == third, "Late teardown of the old WK owner cannot invalidate its replacement")
        try await model.requireRendererGeneration(third)
        #expect(newRecipient == [.mounted(second), .invalidated(second), .mounted(third)])
        model.disconnect(replacementWeb)
        #expect(model.rendererGeneration == nil)
        do {
            try await model.requireRendererGeneration(third)
            Issue.record("A detached renderer was admitted")
        } catch OpenUICommitError.replaced {} catch { Issue.record("Unexpected failure: \(error)") }
        #expect(events == [.invalidated(first), .mounted(second), .invalidated(second), .mounted(third), .invalidated(third)])
        let another = OpenUIBridgeModel()
        #expect(another.commitID != first.rendererID)
    }

    @Test func originalModelFailureInvalidatesWithoutDiscardingCommittedStateOrRevivingOnReset() async throws {
        #if canImport(AppKit) && !canImport(UIKit)
        _ = NSApplication.shared
        #endif
        let fixture = try fixture("root = TextContent(\"Preserved state\")", target: .swiftui)
        let model = OpenUIBridgeModel(), web = WKWebView(), recorder = Recorder()
        fixture.state.set(.string("Committed form value"), for: "$draft")
        let committed = fixture.state.snapshot
        model.webView = web
        model.attach(nil, part: fixture.part)
        model.onRendererLifecycle = recorder.lifecycle
        defer { model.disconnect(web) }
        model.beginGeneration(initialMount: true, rendererIsReady: true)
        let old = try #require(model.rendererGeneration)
        try await model.requireRendererGeneration(old)
        model.isReady = true
        #expect(model.isReady)
        let failure = URLError(.networkConnectionLost)
        model.loadingFailed(failure)
        #expect(model.rendererGeneration == nil)
        #expect(!model.isReady)
        #expect(model.hasDocumentFailure)
        #expect(model.error == failure.localizedDescription)
        #expect(model.nativeInput.generation == old.generation)
        do {
            try await model.requireRendererGeneration(old)
            Issue.record("A failed document retained tool admission")
        } catch OpenUICommitError.replaced {} catch { Issue.record("Unexpected failure: \(error)") }
        #expect(recorder.events == [.mounted(old), .invalidated(old)])
        #expect(fixture.state.snapshot == committed)
        model.discardPendingInput()
        #expect(model.rendererGeneration == nil, "Resetting local input cannot manufacture a ready document")
        #expect(model.hasDocumentFailure)
        #expect(model.error == failure.localizedDescription)
        #expect(fixture.state.snapshot == committed)
        model.documentWillLoad()
        #expect(model.rendererGeneration == nil)
        // This model boundary is admitted only by Coordinator's real committed
        // document/ready handshake, exercised by the mounted cases below.
        model.beginGeneration(rendererIsReady: true)
        let next = try #require(model.rendererGeneration)
        #expect(next.rendererID == old.rendererID)
        #expect(next.generation > old.generation)
        try await model.requireRendererGeneration(next)
        #expect(fixture.state.snapshot == committed)
        #expect(recorder.events.last == .mounted(next))
    }

    @Test func explicitDocumentReloadRequiresFailureCurrentWebViewAndLocalAssets() throws {
        #if canImport(AppKit) && !canImport(UIKit)
        _ = NSApplication.shared
        #endif
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let fixture = try fixture("root = TextContent(\"Reload guards\")", target: .swiftui)
        fixture.state.set(.string("Keep committed value"), for: "$draft")
        let committed = fixture.state.snapshot
        let model = OpenUIBridgeModel(), web = WKWebView()
        defer { web.stopLoading(); model.disconnect(web) }
        model.attach(nil, part: fixture.part)
        #expect(!model.reloadDocument(from: directory))
        model.loadingFailed(URLError(.networkConnectionLost))
        #expect(!model.reloadDocument(from: directory), "A detached model cannot reload an absent document")
        #expect(model.hasDocumentFailure)
        model.webView = web
        let remote = try #require(URL(string: "https://example.invalid/renderer"))
        #expect(!model.reloadDocument(from: remote), "Recovery must use the original local renderer load route")
        #expect(model.hasDocumentFailure)
        #expect(model.reloadDocument(from: directory), "A failed current renderer can explicitly load its original assets")
        #expect(!model.hasDocumentFailure)
        #expect(!model.reloadDocument(from: directory), "Repeated refresh is not an automatic replay loop")
        #expect(model.rendererGeneration == nil, "Starting a load cannot manufacture document readiness")
        #expect(!model.isReady)
        #expect(fixture.state.snapshot == committed)
    }

    #if canImport(UIKit)
    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func mountedOriginalQueryAndMutationCarryOriginAndCurrentMount(_ target: OpenUIRenderTarget) async throws {
        let source = """
        $ready = true
        read = Query("same_tool", {value: 1}, {})
        save = Mutation("same_tool", {value: 1})
        root = Button("Save actual mutation", @Run(save))
        """
        let fixture = try fixture(source, target: target), recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await eventually { recorder.actions.count == 1 }
            let query = try #require(recorder.actions.first?.toolInvocation)
            #expect(query.purpose == .query)
            #expect(query.statementID == "read")
            #expect(query.identity == fixture.state.identity)
            #expect(query.partID == fixture.part.id)
            #expect(query.generation > 0)
            #expect(recorder.events == [.mounted(query.rendererGeneration)])
            #expect(recorder.actions[0].parameters["name"] == .string("same_tool"))
            #expect(recorder.actions[0].parameters["args"] == .object(["value": .number(1)]))
            if target == .react {
                try await eventuallyJavaScript(in: web, "return [...document.querySelectorAll('button')].some(button => button.textContent.trim() === 'Save actual mutation' && !button.disabled)")
                _ = try await web.callAsyncJavaScript("""
                    const button = [...document.querySelectorAll('button')].find(button => button.textContent.trim() === 'Save actual mutation');
                    if (!button || button.disabled) throw new Error('Original mutation button is unavailable');
                    button.click();
                    """, arguments: [:], in: nil, contentWorld: .page)
            } else {
                _ = try await web.callAsyncJavaScript("window.hanlinOpenUI.action('root/root', generation)",
                    arguments: ["generation": query.generation], in: nil, contentWorld: .page)
            }
            try await eventually { recorder.actions.count == 2 }
            let mutation = try #require(recorder.actions.last?.toolInvocation)
            #expect(mutation.purpose == .explicitAction)
            #expect(mutation.statementID == "save")
            #expect(mutation.rendererGeneration == query.rendererGeneration)
            #expect(mutation.invocationID != query.invocationID)
            #expect(recorder.actions[1].parameters["name"] == recorder.actions[0].parameters["name"])
            #expect(recorder.actions[1].parameters["args"] == recorder.actions[0].parameters["args"],
                    "Purpose must come from the actual invocation origin, not the identical tool name/arguments")
        }
        try await eventually { recorder.current == nil }
        let lastMount = try #require(recorder.actions.last?.toolInvocation?.rendererGeneration)
        #expect(recorder.events.last == .invalidated(lastMount))
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func mountedSourceReplacementInvalidatesBeforeAdmissionAndRejectsOldWire(_ target: OpenUIRenderTarget) async throws {
        func source(_ value: Int) -> String {
            "read = Query(\"same_tool\", {value: \(value)}, {})\nroot = TextContent(\"Original source\")"
        }
        let first = try fixture(source(1), target: target), recorder = Recorder()
        try await withHost(block(first, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await eventually { recorder.actions.count == 1 }
            let oldAction = try #require(recorder.actions.first)
            let old = try #require(oldAction.toolInvocation)
            let second = Fixture(part: part(source(2), state: first.state, target: target), state: first.state)
            host.rootView = block(second, recorder: recorder)
            host.view.layoutIfNeeded()
            try await eventually { recorder.actions.count == 2 }
            let next = try #require(recorder.actions.last?.toolInvocation)
            #expect(next.rendererID == old.rendererID)
            #expect(next.generation == old.generation + 1)
            #expect(next.invocationID != old.invocationID)
            #expect(recorder.events == [.mounted(old.rendererGeneration), .invalidated(old.rendererGeneration),
                                        .mounted(next.rendererGeneration)])
            let raw = String(decoding: try JSONEncoder().encode(oldAction.parameters), as: UTF8.self)
            // Negative boundary test: replay the exact previously observed wire
            // body after a real mounted source replacement. Positive origin
            // assertions above use the actual original Query/Mutation emitter.
            let rejected = try await web.callAsyncJavaScript("""
                try { await window.webkit.messageHandlers.hanlinOpenUI.postMessage(JSON.parse(raw)); return false; }
                catch { return true; }
                """, arguments: ["raw": raw], in: nil, contentWorld: .page)
            #expect(rejected as? Bool == true)
            #expect(recorder.actions.count == 2)
            #expect(recorder.current == next.rendererGeneration)
        }
        try await eventually { recorder.current == nil }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func actualFailedNavigationRejectsOldReadyAndReloadPreservesCommittedState(_ target: OpenUIRenderTarget) async throws {
        let source = """
        $draft = "Initial value"
        read = Query("same_tool", {value: 1}, {})
        root = TextContent($draft)
        """
        let fixture = try fixture(source, target: target), recorder = Recorder()
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        try await withHost(block(fixture, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await eventually { recorder.actions.count == 1 }
            let oldAction = try #require(recorder.actions.first)
            let old = try #require(oldAction.toolInvocation)
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                    window.__homeCommittedDraft = input.state?.['$draft'];
                    return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            fixture.state.set(.string("Committed Hebrew שלום value"), for: "$draft")
            host.view.layoutIfNeeded()
            try await eventuallyJavaScript(in: web,
                "return window.__homeCommittedDraft === 'Committed Hebrew שלום value'")
            let missing = directory.appending(path: "missing-home-\(UUID().uuidString).html")
            #expect(!FileManager.default.fileExists(atPath: missing.path))
            web.loadFileURL(missing, allowingReadAccessTo: directory)
            try await eventually { recorder.current == nil && !web.isLoading }
            let rejectedReady = try await web.callAsyncJavaScript("""
                try { await window.webkit.messageHandlers.hanlinOpenUI.postMessage({kind: 'ready'}); return 'accepted'; }
                catch (error) { return String(error); }
                """, arguments: [:], in: nil, contentWorld: .page)
            #expect((rejectedReady as? String)?.contains("Presentation is not ready") == true,
                    "Only the actual native ready guard rejection counts; unavailable JavaScript is not a pass")
            #expect(recorder.current == nil)
            #expect(recorder.actions.count == 1)
            #expect(fixture.state.values["$draft"] == .string("Committed Hebrew שלום value"))
            // Re-enter the shipping local-file load route with the same source,
            // state owner and WK view, requiring a genuine new navigation/ready.
            web.loadFileURL(directory.appending(path: "index.html"), allowingReadAccessTo: directory)
            try await eventually { recorder.actions.count == 2 }
            let next = try #require(recorder.actions.last?.toolInvocation)
            #expect(next.rendererID == old.rendererID)
            #expect(next.generation == old.generation + 1)
            #expect(next.invocationID != old.invocationID)
            #expect(recorder.events == [.mounted(old.rendererGeneration), .invalidated(old.rendererGeneration),
                                        .mounted(next.rendererGeneration)])
            #expect(fixture.state.values["$draft"] == .string("Committed Hebrew שלום value"))
            let raw = String(decoding: try JSONEncoder().encode(oldAction.parameters), as: UTF8.self)
            let rejected = try await web.callAsyncJavaScript("""
                try { await window.webkit.messageHandlers.hanlinOpenUI.postMessage(JSON.parse(raw)); return false; }
                catch { return true; }
                """, arguments: ["raw": raw], in: nil, contentWorld: .page)
            #expect(rejected as? Bool == true)
            #expect(recorder.actions.count == 2)
            #expect(recorder.current == next.rendererGeneration)
        }
        try await eventually { recorder.current == nil }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func prematureReadyDoesNotConsumeCurrentDocumentAdmission(_ target: OpenUIRenderTarget) async throws {
        let sourceDirectory = try #require(OpenUICatalogs.resourceDirectory)
        let directory = FileManager.default.temporaryDirectory.appending(path: "hanlin-openui-ready-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: sourceDirectory, to: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let index = directory.appending(path: "index.html")
        let html = try String(contentsOf: index, encoding: .utf8)
        let originalScript = "<script src=\"bridge.js\"></script>"
        try #require(html.components(separatedBy: originalScript).count == 2)
        // Keep the exact shipping assets and page, delaying only the original
        // script element so the committed page cannot yet prove bridge readiness.
        try html.replacingOccurrences(of: originalScript, with: "").write(to: index, atomically: true, encoding: .utf8)
        let fixture = try fixture("read = Query(\"same_tool\", {value: 1}, {})\nroot = TextContent(\"Actual original bridge\")", target: target)
        let recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder, configuration: .init(resourceDirectory: directory))) { host in
            try await eventually { findWebView(in: host.view) != nil }
            let web = try #require(findWebView(in: host.view))
            try await eventuallyJavaScript(in: web, "return document.readyState === 'complete' && location.protocol === 'file:'")
            let absent = try await web.evaluateJavaScript("typeof window.hanlinOpenUI?.update === 'undefined'")
            #expect(absent as? Bool == true)
            let premature = try await web.callAsyncJavaScript("""
                try { await window.webkit.messageHandlers.hanlinOpenUI.postMessage({kind: 'ready'}); return 'accepted'; }
                catch (error) { return String(error); }
                """, arguments: [:], in: nil, contentWorld: .page)
            #expect((premature as? String)?.contains("Presentation is not ready") == true)
            #expect(recorder.current == nil)
            #expect(recorder.events.isEmpty)
            #expect(recorder.actions.isEmpty)
            _ = try await web.callAsyncJavaScript("""
                await new Promise((resolve, reject) => {
                    const script = document.createElement('script');
                    script.onload = resolve; script.onerror = () => reject(new Error('Original bridge asset failed to load'));
                    script.src = 'bridge.js'; document.body.appendChild(script);
                });
                """, arguments: [:], in: nil, contentWorld: .page)
            try await eventually { recorder.actions.count == 1 }
            let current = try #require(recorder.actions.first?.toolInvocation?.rendererGeneration)
            #expect(recorder.events == [.mounted(current)])
            let duplicate = try await web.callAsyncJavaScript("""
                await window.webkit.messageHandlers.hanlinOpenUI.postMessage({kind: 'ready'}); return true;
                """, arguments: [:], in: nil, contentWorld: .page)
            #expect(duplicate as? Bool == true)
            #expect(recorder.current == current)
            #expect(recorder.events == [.mounted(current)], "A duplicate ready cannot replace the admitted generation")
            #expect(recorder.actions.count == 1)
        }
        try await eventually { recorder.current == nil }
    }
    #endif

    private func fixture(_ source: String, target: OpenUIRenderTarget) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "original-invocation-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        return .init(part: part(source, state: state, target: target), state: state)
    }

    private func part(_ source: String, state: MessageOpenUIStateStore, target: OpenUIRenderTarget) -> MessageRichPart {
        .init(id: "home-part", identity: state.identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: target), isComplete: true)
    }

    #if canImport(UIKit)
    private func block(_ fixture: Fixture, recorder: Recorder,
                       configuration: OpenUIRendererConfiguration = .bundled) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration, onRendererLifecycle: recorder.lifecycle) { action in
            let context = try #require(action.toolInvocation)
            #expect(recorder.current == context.rendererGeneration,
                    "The exact mount must be delivered before a Host callback is admitted")
            recorder.actions.append(action)
            return .object(["title": .string("Original Host result")])
        }
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript(in: web, "return typeof window.hanlinOpenUI?.update === 'function'")
        return web
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func eventuallyJavaScript(in web: WKWebView, _ body: String) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            ready = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The actual bundled renderer did not reach its expected state")
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(predicate(), "The original mounted callback did not reach its expected state")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded(); host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true; window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }
    #endif
}
#endif
