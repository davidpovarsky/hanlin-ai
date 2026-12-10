#if canImport(SwiftUI) && canImport(WebKit) && canImport(UIKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Mounts the public original block and uses its actual WK reply transport.
/// Injecting the original navigation delegate's termination event retires the
/// native tuple without killing the page, so its reply can still be observed.
/// These cases do not claim a real WebKit crash or App navigation acceptance.
@Suite(.serialized)
@MainActor
struct OpenUIActionCompletionTests {
    @MainActor private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
        let scope = OpenUICommitScope()
    }

    enum Failure: CaseIterable, Equatable, Sendable { case rejected, cancelled }
    private enum HostError: Error, LocalizedError {
        case denied
        var errorDescription: String? { "Original Host denied continuation" }
    }

    @MainActor private final class Recorder {
        weak var web: WKWebView?
        var current: PresentationRendererGeneration?
        var actions: [PresentationAction] = []
        var completions: [(PresentationAction, PresentationRendererGeneration)] = []

        func lifecycle(_ event: PresentationRendererLifecycleEvent) {
            switch event {
            case .mounted(let generation): current = generation
            case .invalidated(let generation):
                if current == generation { current = nil }
            }
        }

        func retireDocument() {
            guard let web, let delegate = web.navigationDelegate else {
                Issue.record("The original mounted navigation delegate is missing")
                return
            }
            delegate.webViewWebContentProcessDidTerminate?(web)
        }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func continuationInsideOriginalPerformRetiresBeforeTheOriginalReply(_ target: OpenUIRenderTarget) async throws {
        let fixture = try fixture(target), recorder = Recorder()
        // Preserve this initializer reference as well as its old trailing-call
        // form. The baseline deliberately performs the transition too early.
        let originalInitializer = OpenUIBlock.init(part:state:configuration:commitScope:onRendererLifecycle:validateState:perform:)
        let block = originalInitializer(fixture.part, fixture.state, .bundled, fixture.scope, recorder.lifecycle,
            { snapshot in #expect(snapshot.identity == fixture.state.identity) }) { action in
                #expect(fixture.scope.hasHostActions)
                recorder.actions.append(action)
                recorder.retireDocument()
                return .object(["accepted": .bool(true)])
            }
        #expect(block.onActionCompleted == nil)
        try await withHost(block) { host in
            let web = try await readyWebView(in: host.view)
            recorder.web = web
            try await eventually { recorder.current != nil }
            let renderer = try #require(recorder.current)
            let response = try await postAction(in: web, renderer: renderer, scope: fixture.scope)
            #expect(response["ok"] as? Bool == false)
            #expect((response["error"] as? String)?.contains(OpenUICommitError.replaced.localizedDescription) == true,
                    "The existing post-callback generation guard must still reject this already-retired Host")
            #expect(recorder.actions.count == 1,
                    "The Host already performed once even though the original reply was rejected")
            #expect(recorder.completions.isEmpty)
            #expect(!fixture.scope.hasHostActions)
            try await eventually { recorder.current == nil }
        }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react])
    func completedContinuationFollowsSuccessfulReplyAndOriginalHostCleanup(_ target: OpenUIRenderTarget) async throws {
        let fixture = try fixture(target), recorder = Recorder()
        let block = OpenUIBlock(part: fixture.part, state: fixture.state, commitScope: fixture.scope,
            onRendererLifecycle: recorder.lifecycle, onActionCompleted: { action, renderer in
                #expect(!fixture.scope.hasHostActions,
                        "Continuation must not run while the original action still blocks input commits")
                #expect(!fixture.scope.isCommitting)
                #expect(recorder.actions == [action])
                #expect(recorder.current == renderer)
                recorder.completions.append((action, renderer))
                recorder.retireDocument()
            }, validateState: { snapshot in
                #expect(snapshot.identity == fixture.state.identity)
            }) { action in
                #expect(fixture.scope.hasHostActions)
                recorder.actions.append(action)
                return .object(["accepted": .bool(true)])
            }
        try await withHost(block) { host in
            let web = try await readyWebView(in: host.view)
            recorder.web = web
            try await eventually { recorder.current != nil }
            let renderer = try #require(recorder.current)
            let response = try await postAction(in: web, renderer: renderer, scope: fixture.scope)
            #expect(response["ok"] as? Bool == true,
                    "The actual WK promise must receive the successful original reply despite completion retiring the Host")
            #expect((response["value"] as? [String: Any])?["accepted"] as? Bool == true)
            #expect(recorder.actions.count == 1)
            #expect(recorder.completions.count == 1)
            #expect(recorder.completions.first?.0 == recorder.actions.first)
            #expect(recorder.completions.first?.1 == renderer)
            #expect(!fixture.scope.hasHostActions)
            try await eventually { recorder.current == nil }

            let rejected = try await postAction(in: web, renderer: renderer, scope: fixture.scope)
            #expect(rejected["ok"] as? Bool == false)
            #expect(recorder.actions.count == 1, "Retired wire input cannot send again")
            #expect(recorder.completions.count == 1, "Rejected wire input cannot repeat completion")
        }
    }

    @Test(arguments: [OpenUIRenderTarget.swiftui, .react], Failure.allCases)
    func hostFailureOrCancellationNeverReportsCompletion(_ target: OpenUIRenderTarget, _ failure: Failure) async throws {
        let fixture = try fixture(target), recorder = Recorder()
        let block = OpenUIBlock(part: fixture.part, state: fixture.state, commitScope: fixture.scope,
            onRendererLifecycle: recorder.lifecycle, onActionCompleted: { action, renderer in
                recorder.completions.append((action, renderer))
                Issue.record("A failed or cancelled original Host action reported successful completion")
            }, validateState: { snapshot in
                #expect(snapshot.identity == fixture.state.identity)
            }) { action in
                #expect(fixture.scope.hasHostActions)
                recorder.actions.append(action)
                switch failure {
                case .rejected: throw HostError.denied
                case .cancelled: throw CancellationError()
                }
            }
        try await withHost(block) { host in
            let web = try await readyWebView(in: host.view)
            recorder.web = web
            try await eventually { recorder.current != nil }
            let renderer = try #require(recorder.current)
            let response = try await postAction(in: web, renderer: renderer, scope: fixture.scope)
            #expect(response["ok"] as? Bool == false)
            let error = try #require(response["error"] as? String)
            let expected = failure == .rejected ? HostError.denied.localizedDescription : CancellationError().localizedDescription
            #expect(error.contains(expected), "Only the actual original Host error counts as the expected rejection")
            #expect(recorder.actions.count == 1)
            #expect(recorder.completions.isEmpty)
            #expect(!fixture.scope.hasHostActions)
            #expect(recorder.current == renderer)
        }
    }

    private func fixture(_ target: OpenUIRenderTarget) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "original-completion-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let part = MessageRichPart(id: "home-part", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: "root = TextContent(\"Original completion boundary\")", target: target), isComplete: true)
        return Fixture(part: part, state: state)
    }

    private func postAction(in web: WKWebView, renderer: PresentationRendererGeneration,
                            scope: OpenUICommitScope) async throws -> [String: Any] {
        #if DEBUG
        var diagnosticReplyError: String?
        recordInputDiagnostics("before-original-action", in: web, scope: scope, renderer: renderer)
        defer {
            recordInputDiagnostics("after-original-action", in: web, scope: scope,
                                   renderer: renderer, replyError: diagnosticReplyError)
        }
        #endif
        let value = try await web.callAsyncJavaScript("""
            try {
                const value = await window.webkit.messageHandlers.hanlinOpenUI.postMessage({
                    kind: 'action', name: 'continue', args: {prompt: 'Continue once'}, generation
                });
                return {ok: true, value};
            } catch (error) { return {ok: false, error: String(error)}; }
            """, arguments: ["generation": renderer.generation], in: nil, contentWorld: .page)
        #if DEBUG
        diagnosticReplyError = (value as? [String: Any])?["error"] as? String
        #endif
        return try #require(value as? [String: Any], "The actual original WK reply was not observed")
    }

    #if DEBUG
    private func recordInputDiagnostics(_ event: String, in web: WKWebView,
        scope: OpenUICommitScope, renderer: PresentationRendererGeneration, replyError: String? = nil) {
        struct Record: Encodable {
            let event: String
            let observedAt: TimeInterval
            let expectedGeneration: Int
            let replyError: String?
            let participants: [OpenUIInputDiagnosticSnapshot]
            let mountedRuntime: OpenUIRuntimeDiagnosticSnapshot?
        }
        let record = Record(event: event, observedAt: Date().timeIntervalSince1970,
            expectedGeneration: renderer.generation, replyError: replyError,
            participants: scope.inputDiagnosticSnapshot(),
            mountedRuntime: (web.navigationDelegate as? any OpenUIRuntimeDiagnosticProviding)?
                .openUIRuntimeDiagnosticSnapshot)
        if let data = try? JSONEncoder().encode(record), let text = String(data: data, encoding: .utf8) {
            print("HANLIN_INPUT_DIAGNOSTIC " + text)
        }
    }
    #endif

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            ready = try await web.callAsyncJavaScript("return typeof window.hanlinOpenUI?.update === 'function'",
                arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original bundled renderer did not become ready")
        return web
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func eventually(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(predicate(), "The original mounted action did not reach the expected state")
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
}
#endif
