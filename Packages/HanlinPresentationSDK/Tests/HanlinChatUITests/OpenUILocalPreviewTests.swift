#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Synchronization
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Mounts the shipping public block and its actual WK bridge in the original
/// native test host. These cases require Apple execution; a Linux parse is not
/// evidence for callback, view lifetime, or resource acquisition behavior.
@Suite(.serialized)
@MainActor
struct OpenUILocalPreviewTests {
    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @MainActor
    private final class Recorder {
        var production: [PresentationAction] = []
        var preview: [PresentationAction] = []
        var appeared = false
        var customMappings = 0
        var validations = 0
    }

    @MainActor
    private final class Gate {
        var entered = false
        private var continuation: CheckedContinuation<Void, Never>?
        func pause() async {
            await withCheckedContinuation {
                continuation = $0
                entered = true
            }
        }
        func release() {
            continuation?.resume()
            continuation = nil
        }
    }

    private let promptProgram = """
    $value = "Supplied snapshot"
    result = Query("lookup", {value: $value}, {})
    root = Button("Continue", @ToAssistant("Local draft", {source:"home"}))
    """

    @Test func previewUsesOnlyDedicatedCanonicalCallbackAndDoesNotAcquireQueries() async throws {
        let fixture = try fixture(promptProgram), recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(policy: .localPreview, onPreviewAction: {
            recorder.preview.append($0)
        })
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            // Observe the actual shipping update path before changing the shared
            // local state; a fixed delay or same-generation ACK cannot prove
            // the asynchronous SwiftUI hydration has reached the interpreter.
            _ = try await web.callAsyncJavaScript("""
                const update = window.hanlinOpenUI.update;
                window.hanlinOpenUI.update = input => {
                  window.__hanlinPreviewInputValue = input.state?.['$value'];
                  return update(input);
                };
                """, arguments: [:], in: nil, contentWorld: .page)
            fixture.state.set(.string("Latest local snapshot"), for: "$value")
            host.view.layoutIfNeeded()
            try await eventuallyJavaScript(in: web,
                "return window.__hanlinPreviewInputValue === 'Latest local snapshot'")
            try await waitForGeneration(1, in: web)
            try await actRoot(in: web, generation: 1)
            try await eventually { recorder.preview.count == 1 }
            #expect(recorder.production.isEmpty)
            let action = try #require(recorder.preview.first)
            #expect(action.identity == fixture.state.identity)
            #expect(action.partID == fixture.part.id)
            #expect(action.name == "action")
            let event = try #require(action.parameters["event"]?.object)
            #expect(event["type"] == .string("continue_conversation"))
            #expect(event["humanFriendlyMessage"] == .string("Local draft"))
            #expect(event["params"]?.object?["context"]?.object?["source"] == .string("home"))
            #expect(event["formState"]?.object?["$value"] == .string("Latest local snapshot"))
        }
    }

    @Test func missingPreviewCallbackRejectsDirectToolURLCustomAndCanonicalMessages() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Local draft\"))"), recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(policy: .localPreview), recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            for type in ["continue_conversation", "open_url", "draft_message", "unregistered"] {
                let body: [String: Any] = ["kind": "action", "generation": 1,
                    "event": ["type": type, "humanFriendlyMessage": "Must not escape",
                              "params": ["url": "https://example.invalid/preview"]]]
                #expect(await rejects(body, in: web))
            }
            #expect(await rejects(["kind": "tool", "generation": 1, "name": "lookup",
                                   "arguments": ["query": "Must not execute"]], in: web))
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func liveDefaultKeepsOriginalProductionCallbackEvenWhenPreviewCallbackIsSupplied() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Live prompt\"))"), recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(onPreviewAction: { recorder.preview.append($0) })
        #expect(configuration.policy == .live)
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            try await actRoot(in: web, generation: 1)
            try await eventually { recorder.production.count == 1 }
            #expect(recorder.preview.isEmpty)
            #expect(recorder.production[0].parameters["event"]?.object?["humanFriendlyMessage"] == .string("Live prompt"))
        }
    }

    @Test func policyReplacementCancelsPendingLiveReplyAndRejectsOldGeneration() async throws {
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Prompt\"))")
        let recorder = Recorder(), gate = Gate()
        let perform: @MainActor (PresentationAction) async throws -> PresentationValue = { action in
            recorder.production.append(action)
            await gate.pause()
            return .null
        }
        let original = OpenUIBlock(part: fixture.part, state: fixture.state, perform: perform)
        try await withHost(original) { host in
            let web = try await readyWebView(in: host.view)
            let body: [String: Any] = ["kind": "action", "generation": 1,
                "event": ["type": "continue_conversation", "humanFriendlyMessage": "Started live", "params": [:]]]
            let pending = Task { @MainActor in await rejects(body, in: web) }
            do {
                try await eventually { gate.entered && recorder.production.count == 1 }
                host.rootView = OpenUIBlock(part: fixture.part, state: fixture.state,
                    configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
                    perform: perform)
                host.view.layoutIfNeeded()
                try await waitForGeneration(2, in: web)
                #expect(findWebView(in: host.view) === web, "Same assets retain the original WK owner")
                #expect(await rejects(body, in: web))
                gate.release()
                #expect(await pending.value, "A cancelled old callback cannot report success in preview")
                try await actRoot(in: web, generation: 2)
                try await eventually { recorder.preview.count == 1 }
                #expect(recorder.production.count == 1, "Only the already-started live action is permitted")
            } catch {
                gate.release()
                _ = await pending.value
                throw error
            }
        }
    }

    @Test func customLiveAssetsAreActuallyReplacedBeforeBundledPreview() async throws {
        let bundled = try #require(OpenUICatalogs.resourceDirectory)
        let custom = FileManager.default.temporaryDirectory.appending(path: "OpenUIPreviewAssets-" + UUID().uuidString)
        try FileManager.default.copyItem(at: bundled, to: custom)
        defer { try? FileManager.default.removeItem(at: custom) }
        let marker = """
        window.__hanlinCustomAssetMarker = true;
        window.__hanlinCustomSawPreview = false;
        const originalUpdate = window.hanlinOpenUI.update;
        window.hanlinOpenUI.update = input => {
          if (input.policy === 'localPreview') window.__hanlinCustomSawPreview = true;
          return originalUpdate(input);
        };
        """
        try marker.write(to: custom.appending(path: "preview-marker.js"), atomically: true, encoding: .utf8)
        let htmlURL = custom.appending(path: "index.html")
        let html = try String(contentsOf: htmlURL, encoding: .utf8)
        try html.replacingOccurrences(of: "</body>", with: "<script src=\"preview-marker.js\"></script></body>")
            .write(to: htmlURL, atomically: true, encoding: .utf8)
        let fixture = try fixture("root = Button(\"Continue\", @ToAssistant(\"Local draft\"))"), recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(resourceDirectory: custom), recorder: recorder)) { host in
            let oldWeb = try await readyWebView(in: host.view)
            #expect(normalized(oldWeb.url) == normalized(htmlURL))
            let marker = try await oldWeb.callAsyncJavaScript("return window.__hanlinCustomAssetMarker === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(marker == true, "The positive control must load the actual custom page")
            host.rootView = block(fixture,
                configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
                recorder: recorder)
            host.view.layoutIfNeeded()
            try await eventually { findWebView(in: host.view).map { $0 !== oldWeb } == true }
            let previewWeb = try #require(findWebView(in: host.view))
            try await waitForGeneration(2, in: previewWeb)
            #expect(normalized(previewWeb.url) == normalized(bundled.appending(path: "index.html")))
            let customMarker = try await previewWeb.callAsyncJavaScript("return window.__hanlinCustomAssetMarker === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(customMarker == false)
            let oldSawPreview = try await oldWeb.callAsyncJavaScript("return window.__hanlinCustomSawPreview === true",
                arguments: [:], in: nil, contentWorld: .page) as? Bool
            #expect(oldSawPreview == false, "The retired custom page must never receive preview input")
            #expect(await rejects(["kind": "action", "generation": 1,
                "event": ["type": "continue_conversation", "humanFriendlyMessage": "Old custom page"]], in: oldWeb))
            try await actRoot(in: previewWeb, generation: 2)
            try await eventually { recorder.preview.count == 1 }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["react", "custom-mapping", "custom-assets", "missing-assets"])
    func unsupportedPreviewDoesNotMountEvaluatorOrInvokeCustomMappings(_ reason: String) async throws {
        let target: OpenUIRenderTarget = reason == "react" ? .react : .swiftui
        let fixture = try fixture("root = TextContent(\"Preview\")", target: target), recorder = Recorder()
        let configuration: OpenUIRendererConfiguration
        switch reason {
        case "custom-mapping":
            configuration = .init(policy: .localPreview, nativeComponent: { _, _ in
                recorder.customMappings += 1
                return AnyView(Text("Must not appear"))
            })
        case "custom-assets":
            configuration = .init(resourceDirectory: FileManager.default.temporaryDirectory,
                                  policy: .localPreview)
        case "missing-assets":
            configuration = .init(resourceDirectory: nil, policy: .localPreview)
        default:
            configuration = .init(policy: .localPreview)
        }
        try await withHost(block(fixture, configuration: configuration, recorder: recorder)
            .onAppear { recorder.appeared = true }) { host in
            try await eventually { recorder.appeared }
            #expect(findWebView(in: host.view) == nil)
            #expect(recorder.customMappings == 0)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func persistentPackageHooksAreNotMountedOrInvokedInPreview() async throws {
        let fixture = try fixture(promptProgram), recorder = Recorder()
        let scope = OpenUICommitScope()
        let content = OpenUIBlock(part: fixture.part, state: fixture.state,
            configuration: .init(policy: .localPreview, onPreviewAction: { recorder.preview.append($0) }),
            commitScope: scope, validateState: { _ in recorder.validations += 1 }) {
                recorder.production.append($0)
                return .null
            }
            .onAppear { recorder.appeared = true }
        try await withHost(content) { host in
            try await eventually { recorder.appeared }
            #expect(findWebView(in: host.view) == nil)
            #expect(scope.registeredParts.isEmpty)
            #expect(recorder.validations == 0)
            #expect(recorder.production.isEmpty)
            #expect(recorder.preview.isEmpty)
        }
    }

    @Test func previewMarkdownRetainsContentFormattingAndWhitespaceWithoutURLAttributes() {
        let text = NativeOpenUINode.previewMarkdown("**Bold**  text\n[Preview source](https://example.invalid)\n![Supplied alt](file:///private/must-not-read.png)")
        #expect(String(text.characters).contains("Bold  text\nPreview source"))
        #expect(text.runs.contains { $0.inlinePresentationIntent != nil })
        #expect(text.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
    }

    @Test(arguments: ["Image", "ImageBlock", "ImageGallery", "ListBlock"])
    func originalNativeImageMappingsAcquireOnlyInLiveMode(_ type: String) async throws {
        try #require(URLProtocol.registerClass(OpenUIPreviewImageProtocol.self))
        defer { URLProtocol.unregisterClass(OpenUIPreviewImageProtocol.self) }
        let token = UUID().uuidString.lowercased()
        let liveURL = try #require(URL(string: "https://hanlin-preview-" + token + ".invalid/live.png"))
        let previewURL = try #require(URL(string: "https://hanlin-preview-" + token + ".invalid/preview.png"))
        OpenUIPreviewImageProtocol.observe(liveURL)
        OpenUIPreviewImageProtocol.observe(previewURL)
        defer {
            OpenUIPreviewImageProtocol.remove(liveURL)
            OpenUIPreviewImageProtocol.remove(previewURL)
        }
        try await withHost(NativeOpenUINode(value: imageTree(type, url: liveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { OpenUIPreviewImageProtocol.count(liveURL) > 0 }
        }
        let recorder = Recorder()
        try await withHost(NativeOpenUINode(value: imageTree(type, url: previewURL),
            runtime: OpenUIBridgeModel(), configuration: .init(policy: .localPreview))
            .onAppear { recorder.appeared = true }) { _ in
            try await eventually { recorder.appeared }
            try await Task.sleep(for: .milliseconds(300))
            #expect(OpenUIPreviewImageProtocol.count(previewURL) == 0)
        }
        // A passing live request is mandatory. If this platform's AsyncImage
        // pipeline cannot be observed by URLProtocol, this test fails; it never
        // treats lack of observability as a successful no-acquisition result.
    }

    private func fixture(_ program: String, target: OpenUIRenderTarget = .swiftui) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-preview-tests", capabilities: ["original-host-actions"])
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let part = MessageRichPart(id: "preview-part", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: target), isComplete: true)
        return .init(part: part, state: state)
    }

    private func block(_ fixture: Fixture, configuration: OpenUIRendererConfiguration, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0)
            return .null
        }
    }

    private func normalized(_ url: URL?) -> URL? { url?.resolvingSymlinksInPath().standardizedFileURL }

    private func imageTree(_ type: String, url: URL) -> PresentationValue {
        let image: [String: PresentationValue] = ["src": .string(url.absoluteString), "alt": .string("Original alt")]
        let props: [String: PresentationValue]
        switch type {
        case "ImageGallery": props = ["images": .array([.object(image)])]
        case "ListBlock":
            props = ["variant": .string("image"), "items": .array([
                .object(["id": .string("row"), "typeName": .string("ListItem"), "enabled": .bool(true),
                         "props": .object(["title": .string("Original row"), "image": .object(image)])])])]
        default: props = image
        }
        return .object(["id": .string("image-probe"), "typeName": .string(type),
                        "props": .object(props), "enabled": .bool(true)])
    }

    private func actRoot(in web: WKWebView, generation: Int) async throws {
        _ = try await web.callAsyncJavaScript("window.hanlinOpenUI.action('root/root', generation)",
            arguments: ["generation": generation], in: nil, contentWorld: .page)
    }

    private func rejects(_ message: [String: Any], in web: WKWebView) async -> Bool {
        do {
            _ = try await web.callAsyncJavaScript(
                "return await window.webkit.messageHandlers.hanlinOpenUI.postMessage(message)",
                arguments: ["message": message], in: nil, contentWorld: .page)
            return false
        } catch { return true }
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await waitForGeneration(1, in: web)
        return web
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
        try #require(ready, "The actual original WK runtime did not acknowledge the expected generation")
    }

    private func eventuallyJavaScript(in web: WKWebView, _ body: String) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var observed = false
        while !observed, clock.now < deadline {
            observed = try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
            if !observed { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(observed, "The actual WK page did not observe the expected source update")
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual mounted original renderer did not reach its expected state")
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews {
            if let web = findWebView(in: child) { return web }
        }
        return nil
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "The original native test host must supply a real scene")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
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
            previousKeyWindow?.makeKey()
        }
        try await operation(host)
    }
}

/// Same Foundation URLProtocol observation seam as the original app tests.
/// This final subclass adds no mutable instance state. All shared request counts
/// are protected by Mutex; Foundation owns the inherited protocol/client state.
private final class OpenUIPreviewImageProtocol: URLProtocol, @unchecked Sendable {
    private static let requests = Mutex<[String: Int]>([:])
    static func observe(_ url: URL) { requests.withLock { $0[url.absoluteString] = 0 } }
    static func count(_ url: URL) -> Int { requests.withLock { $0[url.absoluteString] ?? 0 } }
    static func remove(_ url: URL) { _ = requests.withLock { $0.removeValue(forKey: url.absoluteString) } }
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return requests.withLock { $0[url.absoluteString] != nil }
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        Self.requests.withLock { $0[url.absoluteString, default: 0] += 1 }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                            headerFields: ["Content-Type": "image/png"]),
              let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jQmcAAAAASUVORK5CYII=") else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotDecodeContentData)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: pixel)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
#endif
