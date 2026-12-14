#if canImport(UIKit) && canImport(WebKit)
import UIKit
import Foundation
import SwiftUI
import Testing
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original UIKit native test host/AX fixture and shipped public block.
/// The archived Mac experiment is separate and has two unresolved AX failures.
/// This suite retains every commit/recovery assertion. The test holds the
/// original bridge reply; it supplies neither a replacement interpreter nor a
/// successful synthetic ACK. A delegate failure is an explicit component seam,
/// not reproduction of the original iPhone WebProcess crash.
@Suite(.serialized)
@MainActor
struct OpenUIDocumentRecoveryUIKitTests {
    enum HeldBoundary: String, CaseIterable, Sendable {
        case acknowledgedCommit
        case unacknowledgedState
    }

    @MainActor private final class HostState {
        var current: PresentationRendererGeneration?
        var lifecycle: [PresentationRendererLifecycleEvent] = []
        var persisted: MessagePresentationSnapshot?
        var actionCount = 0

        func receive(_ event: PresentationRendererLifecycleEvent) {
            lifecycle.append(event)
            switch event {
            case .mounted(let generation): current = generation
            case .invalidated(let generation):
                if current == generation { current = nil }
            }
        }
    }

    @Test(arguments: HeldBoundary.allCases)
    func explicitRefreshCannotCompleteAnOldSaveOrAdmitAnOldState(_ boundary: HeldBoundary) async throws {
        let profileHost = try OpenUICatalogs.host(appID: "original-recovery-tests", capabilities: [])
        let identity = PresentationMessageIdentity(appID: profileHost.appID,
            conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: profileHost, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: profileHost.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
        let original = "Confirmed draft שלום"
        let edited = "Pending original input טיוטה"
        state.set(.string(original), for: "$draft")
        let program = """
        $draft = "Initial default"
        root = Input("recoveryDraft", "Recovery draft", "text", null, $draft)
        """
        let part = MessageRichPart(id: "recovery-input", identity: identity, streamOrder: 0,
            catalogVersions: profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .react), isComplete: true)
        let scope = OpenUICommitScope(), hostState = HostState()
        let block = OpenUIBlock(part: part, state: state, commitScope: scope,
            onRendererLifecycle: hostState.receive, validateState: { snapshot in
                #expect(snapshot.identity == identity)
            }) { _ in
                hostState.actionCount += 1
                Issue.record("Document recovery must not replay a Host action")
                return .null
            }

        try await withHost(block) { host in
            let web = try await readyWebView(in: host.view)
            try await eventually("initial renderer generation") { hostState.current != nil }
            let oldGeneration = try #require(hostState.current)
            try await eventuallyJavaScript("initial confirmed Input value", in: web,
                "return document.querySelector('input[name=recoveryDraft]')?.value === expected",
                arguments: ["expected": original])

            // Capture the actual emitted state body, and hold either its original
            // native acceptance or the original commit's final reply.
            _ = try await web.callAsyncJavaScript("""
                const handler = window.webkit.messageHandlers.hanlinOpenUI;
                const post = handler.postMessage.bind(handler);
                window.__recoveryHeldStates = [];
                handler.postMessage = body => {
                    if (body.kind === 'state' && body.state?.['$draft'] === edited) {
                        window.__recoveryOldState = JSON.stringify(body);
                        if (holdState) {
                            window.__recoveryStateHeld = true;
                            return new Promise((resolve, reject) => {
                                window.__recoveryHeldStates.push(() =>
                                    post(body).then(resolve, reject));
                            });
                        }
                    }
                    return post(body);
                };
                const commit = window.hanlinOpenUI.commit;
                window.hanlinOpenUI.commit = async (...args) => {
                    window.__recoveryCommitEntered = true;
                    const actual = await commit(...args);
                    window.__recoveryOriginalACK = actual;
                    if (!holdState) {
                        window.__recoveryACKHeld = true;
                        await new Promise(resolve => { window.__recoveryReleaseACK = resolve; });
                    }
                    return actual;
                };
                """, arguments: ["edited": edited, "holdState": boundary == .unacknowledgedState],
                in: nil, contentWorld: .page)

            _ = try await web.callAsyncJavaScript("""
                const field = document.querySelector('input[name=recoveryDraft]');
                if (!field) throw new Error('Original Input is unavailable');
                field.focus();
                Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(field, edited);
                field.dispatchEvent(new Event('input', {bubbles: true}));
                field.dispatchEvent(new Event('change', {bubbles: true}));
                field.blur();
                return field.value;
                """, arguments: ["edited": edited], in: nil, contentWorld: .page)
            try await eventuallyJavaScript("actual edited state message captured", in: web, boundary == .unacknowledgedState
                ? "return window.__recoveryStateHeld === true"
                : "return typeof window.__recoveryOldState === 'string'")
            if boundary == .unacknowledgedState {
                #expect(state.values["$draft"] == .string(original),
                    "Held input must really be absent from the original native state owner")
            } else {
                try await eventually("edited state accepted by original native owner") { state.values["$draft"] == .string(edited) }
            }

            let save = Task { @MainActor in
                try await scope.commitPendingChanges(for: [part]) {
                    guard hostState.current == oldGeneration else { throw OpenUICommitError.replaced }
                }
                hostState.persisted = state.snapshot
            }
            defer { save.cancel() }
            try await eventuallyJavaScript("original commit reaches the held boundary", in: web, boundary == .unacknowledgedState
                ? "return window.__recoveryCommitEntered === true"
                : "return window.__recoveryACKHeld === true")
            #expect(scope.isCommitting)
            #expect(hostState.persisted == nil)
            let oldState = try #require(try await web.callAsyncJavaScript(
                "return window.__recoveryOldState", arguments: [:], in: nil, contentWorld: .page) as? String)

            let delegate = try #require(web.navigationDelegate)
            delegate.webViewWebContentProcessDidTerminate?(web)
            try await eventually("failure invalidates generation and finishes old commit") { hostState.current == nil && !scope.isCommitting }
            do {
                try await save.value
                Issue.record("A failed document completed its old Save")
            } catch OpenUICommitError.closed {
                // Original failDocument -> loadingFailed -> failCommits route.
            }
            #expect(hostState.persisted == nil)

            // The synthetic delegate boundary leaves this document alive so a
            // real late callback can be delivered before its explicit reload.
            if boundary == .unacknowledgedState {
                _ = try await web.callAsyncJavaScript("""
                    await Promise.allSettled(window.__recoveryHeldStates.splice(0).map(deliver => deliver()));
                    return true;
                    """, arguments: [:], in: nil, contentWorld: .page)
            } else {
                _ = try await web.callAsyncJavaScript(
                    "window.__recoveryReleaseACK(); return true", arguments: [:], in: nil, contentWorld: .page)
            }
            let confirmed = boundary == .unacknowledgedState ? original : edited
            #expect(state.values["$draft"] == .string(confirmed))
            #expect(hostState.current == nil)
            #expect(hostState.persisted == nil)
            #expect(scope.hasPendingChanges, "Failure must remain visible until explicit recovery")

            try await eventually("explicit native Refresh button is available") {
                findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view) != nil
            }
            let refresh = try #require(findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view))
            #expect(refresh.accessibilityActivate())
            try await eventually("explicit Refresh mounts a new generation") { hostState.current != nil && hostState.current != oldGeneration }
            let newGeneration = try #require(hostState.current)
            #expect(newGeneration.rendererID == oldGeneration.rendererID)
            #expect(newGeneration.generation > oldGeneration.generation)
            try await eventuallyJavaScript("Refresh restores only confirmed input", in: web,
                "return document.querySelector('input[name=recoveryDraft]')?.value === expected",
                arguments: ["expected": confirmed])
            #expect(state.values["$draft"] == .string(confirmed))
            #expect(hostState.persisted == nil, "Refresh is not a successful Save")
            #expect(hostState.actionCount == 0)

            // Deliver the exact state body emitted by the old original page
            // after a genuine reload/ready handshake. A new approved value makes
            // accidental acceptance observable even when the old body matched.
            let afterReload = "Confirmed after recovery אחרי"
            state.set(.string(afterReload), for: "$draft")
            try await eventuallyJavaScript("new confirmed input after Refresh", in: web,
                "return document.querySelector('input[name=recoveryDraft]')?.value === expected",
                arguments: ["expected": afterReload])
            _ = try await web.callAsyncJavaScript("""
                await window.webkit.messageHandlers.hanlinOpenUI.postMessage(JSON.parse(raw));
                return true;
                """, arguments: ["raw": oldState], in: nil, contentWorld: .page)
            #expect(state.values["$draft"] == .string(afterReload))
            #expect(hostState.current == newGeneration)
            #expect(hostState.persisted == nil)
            #expect(hostState.actionCount == 0)
        }
        try await eventually("host teardown invalidates generation") { hostState.current == nil }
    }

    @Test func failureKeepsUnacknowledgedNativeInputUntilAnExplicitNewGeneration() throws {
        let model = OpenUIBridgeModel(), web = WKWebView()
        model.webView = web
        defer { web.stopLoading(); model.disconnect(web) }
        model.nativeInput.beginGeneration()
        model.isReady = true
        let oldGeneration = model.nativeInput.generation
        let pending = PresentationValue.string("Native pending טיוטה")
        let sequence = model.nativeInput.write(pending, for: "draft")
        #expect(sequence > model.nativeInput.acknowledgedEditSequence)
        model.loadingFailed(OpenUICommitError.closed)
        #expect(model.value(for: "draft", fallback: .string("Confirmed")) == pending)
        #expect(model.hasPendingInput)
        #expect(model.hasDocumentFailure)
        #expect(!model.isReadyForCommit)

        let directory = try #require(OpenUICatalogs.resourceDirectory)
        #expect(model.reloadDocument(from: directory))
        #expect(model.nativeInput.generation == oldGeneration,
            "Starting an explicit load must not itself manufacture a ready generation")
        #expect(model.value(for: "draft", fallback: .string("Confirmed")) == pending)
        #expect(!model.isReadyForCommit)

        // The mounted test above proves the genuine navigation/ready route;
        // this unit boundary checks its original native-input generation reset.
        model.beginGeneration(rendererIsReady: true)
        #expect(model.nativeInput.generation > oldGeneration)
        #expect(model.value(for: "draft", fallback: .string("Confirmed")) == .string("Confirmed"))
        let oldStateAccepted = model.nativeInput.acceptState(
            generation: oldGeneration, editSequence: sequence, eventSequence: 999)
        let oldTreeAccepted = model.nativeInput.acceptTree(
            generation: oldGeneration, editSequence: sequence, eventSequence: 1000)
        #expect(!oldStateAccepted)
        #expect(!oldTreeAccepted)
        #expect(model.nativeInput.acknowledgedEditSequence == 0)
    }

    private func readyWebView(in view: UIView) async throws -> WKWebView {
        try await eventually("public block mounts its original WKWebView") { findWebView(in: view) != nil }
        let web = try #require(findWebView(in: view))
        try await eventuallyJavaScript("original commit entry point is ready", in: web, "return typeof window.hanlinOpenUI?.commit === 'function'")
        return web
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        for child in view.subviews { if let web = findWebView(in: child) { return web } }
        return nil
    }

    private func accessibilityIdentifier(of object: NSObject) -> String? {
        if let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier {
            return identifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        if object.responds(to: getter),
           let identifier = object.perform(getter)?.takeUnretainedValue() as? String {
            return identifier
        }
        guard object.responds(to: NSSelectorFromString("accessibilityIdentifierBlock")) else { return nil }
        return object.accessibilityIdentifierBlock?()
    }

    /// Original App native-fixture public AX traversal, with cycle protection.
    /// This activates the shipping SwiftUI control rather than a test callback.
    private func findGalleryElement(identifier: String? = nil, label: String? = nil,
                                    button: Bool = false, in view: UIView) -> NSObject? {
        // Retain each AX object while its ObjectIdentifier remains in the visited map.
        var visited: [ObjectIdentifier: NSObject] = [:]
        func find(_ object: NSObject) -> NSObject? {
            let identity = ObjectIdentifier(object)
            guard visited[identity] == nil else { return nil }
            visited[identity] = object
            let matchesID = identifier != nil &&
                accessibilityIdentifier(of: object) == identifier
            let matchesLabel = label != nil && object.accessibilityLabel == label
            if (matchesID || matchesLabel), !button || object.accessibilityTraits.contains(.button) { return object }
            let accessibilityChildren = object.accessibilityElements
                ?? (object.responds(to: NSSelectorFromString("accessibilityElementsBlock"))
                    ? object.accessibilityElementsBlock?() : nil) ?? []
            let automationChildren = object.automationElements
                ?? (object.responds(to: NSSelectorFromString("automationElementsBlock"))
                    ? object.automationElementsBlock?() : nil) ?? []
            for child in accessibilityChildren + automationChildren {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let found = find(child) { return found }
                }
            }
            if let view = object as? UIView {
                for child in view.subviews { if let found = find(child) { return found } }
            }
            return nil
        }
        return find(view)
    }

    // Original live media-boundary regression cases. The renderer, interpreter,
    // controller, input ACK and network acquisition paths are the shipping ones.
    @Test(arguments: ["Image", "ImageBlock", "ImageGallery", "ListBlock"])
    func bundledLiveNativeImagesDoNotAcquireUnlistedURLs(_ type: String) async throws {
        let images = try OpenUIPreviewImageServer()
        defer {
            #expect(images.stop())
            #expect(images.failures.isEmpty)
        }
        let liveURL = try images.observe("positive.png"), deniedURL = try images.observe("denied.png")
        try await withHost(NativeOpenUINode(value: imageTree(type, url: liveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { images.count(liveURL) > 0 }
        }
        let baseline = images.connections, recorder = Recorder()
        // Reviewed Main has no legacy image-resolver callback. Its restricted
        // default has only an empty exact-value image map, never a URL resolver.
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        #expect(configuration.bundledImages.isEmpty)
        #expect(configuration.policy == .live)
        try await withHost(NativeOpenUINode(value: imageTree(type, url: deniedURL),
            runtime: OpenUIBridgeModel(), configuration: configuration)
            .onAppear { recorder.appeared = true }) { _ in
            try await eventually { recorder.appeared }
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.count(deniedURL) == 0 && images.connections == baseline)
        }
    }

    @MainActor private final class MediaDocumentOutput {
        var document: HanlinRichDocument
        var changes = 0
        var actions = 0
        init(_ document: HanlinRichDocument) { self.document = document }
    }

    @Test(arguments: [false, true])
    func bundledOriginalDocumentAndEditorKeepNativeInputACK(_ useEditor: Bool) async throws {
        let images = try OpenUIPreviewImageServer()
        defer { #expect(images.stop()); #expect(images.failures.isEmpty) }
        let deniedURL = try images.observe("document.png")
        let fence = String(repeating: "\u{60}", count: 3)
        let input = """
        $draft = "Initial"
        root = Input("documentDraft", "Draft", "text", null, $draft)
        """
        let source = fence + "openui-lang renderTarget=swiftui\n" + input + "\n" + fence + "\n\n" +
            fence + "openui-lang renderTarget=swiftui\n" +
            (try galleryProgram([(deniedURL, "Denied automatic media")])) + "\n" + fence
        let document = try OpenUICatalogs.richDocument(appID: "original-media-policy-tests",
            containerID: UUID(), documentID: UUID(), source: source, plainText: "Original input and media")
        let controller = HanlinRichDocumentController(), output = MediaDocumentOutput(document)
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        let perform: @MainActor (PresentationAction) async throws -> PresentationValue = { _ in
            output.actions += 1
            Issue.record("Input commit must not perform a host action")
            return .null
        }
        let content: AnyView
        if useEditor {
            content = AnyView(HanlinRichDocumentEditor(
                document: Binding(get: { output.document }, set: { output.document = $0; output.changes += 1 }),
                controller: controller, configuration: configuration, perform: perform))
        } else {
            content = AnyView(HanlinRichDocumentView(document: document, controller: controller,
                configuration: configuration, onChange: { output.document = $0; output.changes += 1 },
                perform: perform))
        }
        try await withHost(content) { host in
            try await eventually { mediaWebViews(in: host.view).count == 2 && mediaTextField(in: host.view) != nil }
            for web in mediaWebViews(in: host.view) {
                try await waitForGeneration(1, in: web)
                #expect(web.url?.lastPathComponent == "index-bundled-media.html")
            }
            let field = try #require(mediaTextField(in: host.view))
            try #require(field.becomeFirstResponder())
            field.selectAll(nil)
            let text = "Original live input שלום"
            field.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            try #require(field.isFirstResponder && field.markedTextRange != nil && field.text == text)
            try await controller.commitPendingChanges()
            #expect(output.document.snapshot.values["$draft"] == .string(text))
            #expect(!field.isFirstResponder && field.markedTextRange == nil)
            #expect(output.changes > 0 && output.actions == 0 && !controller.hasPendingChanges)
            try recordMediaSurface(useEditor ? "original-editor-input" : "original-view-input", in: host.view)
            try await Task.sleep(for: .milliseconds(300))
            #expect(images.count(deniedURL) == 0 && images.connections == 0)
        }
    }

    @Test func bundledReactPageLoadsRealBundledMediaAndRejectsRemoteAndForeignFilesAcrossRefresh() async throws {
        let images = try OpenUIPreviewImageServer()
        defer { #expect(images.stop()); #expect(images.failures.isEmpty) }
        let positiveURL = try images.observe("positive.png")
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: positiveURL),
            runtime: OpenUIBridgeModel(), configuration: .bundled)) { _ in
            try await eventually { images.count(positiveURL) > 0 }
        }
        let baseline = images.connections
        let httpProbe = try images.observe("denied-tls.png")
        var remote = try #require(URLComponents(url: httpProbe, resolvingAgainstBaseURL: false))
        remote.scheme = "https"
        let deniedURL = try #require(remote.url)
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let bundled = directory.appending(path: "image-placeholder.svg")
        try #require(try Data(contentsOf: bundled).count > 0, "The positive asset must exist in the original shipped bundle")
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let foreignFile = temporary.appending(path: "foreign.svg")
        try Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"72\" height=\"72\"><rect width=\"72\" height=\"72\" fill=\"red\"/></svg>".utf8).write(to: foreignFile)
        let fixture = try fixture("""
        $photo = "image-placeholder.svg"
        root = ImageGallery([{src: $photo, alt: "Original bundled image"}])
        """, target: .react)
        let recorder = Recorder()
        try await withHost(block(fixture, configuration: .init(mediaPolicy: .bundledOnly), recorder: recorder)) { host in
            let web = try await readyWebView(in: host.view)
            #expect(web.url?.lastPathComponent == "index-bundled-media.html")
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return image && image.complete && image.naturalWidth === 32;
                """)
            try recordMediaSurface("original-react-bundled-image", in: host.view)
            _ = try await web.callAsyncJavaScript("""
                window.__mediaViolations = [];
                document.addEventListener('securitypolicyviolation', e => {
                    window.__mediaViolations.push({directive:e.effectiveDirective, uri:e.blockedURI});
                });
                """, arguments: [:], in: nil, contentWorld: .page)
            fixture.state.set(.string(deniedURL.absoluteString), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                return window.__mediaViolations.some(v =>
                    v.directive === 'img-src' && v.uri.startsWith('https://localhost:'));
                """)
            #expect(images.connections == baseline,
                "Even a failed TLS acquisition is forbidden; count actual accepted sockets, not only valid HTTP requests")
            fixture.state.set(.string(foreignFile.absoluteString), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                const image = Array.from(document.images).find(i => i.getAttribute('src') === \(String(reflecting: foreignFile.absoluteString)));
                return image && image.complete && image.naturalWidth === 0;
                """)
            fixture.state.set(.string("image-placeholder.svg"), for: "$photo")
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return image && image.complete && image.naturalWidth === 32;
                """)
            // The original Refresh button must retain the restricted entry point.
            let delegate = try #require(web.navigationDelegate)
            delegate.webViewWebContentProcessDidTerminate?(web)
            try await eventually {
                findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view) != nil
            }
            let refresh = try #require(findGalleryElement(identifier: "hanlin-openui-document-refresh", button: true, in: host.view))
            try #require(refresh.accessibilityActivate())
            try await eventuallyJavaScript(in: web, """
                const image = document.querySelector('img[src="image-placeholder.svg"]');
                return location.pathname.endsWith('/index-bundled-media.html') &&
                    image && image.complete && image.naturalWidth === 32;
                """)
            _ = web.loadFileURL(directory.appending(path: "index.html"), allowingReadAccessTo: directory)
            try await Task.sleep(for: .milliseconds(300))
            #expect(web.url?.lastPathComponent == "index-bundled-media.html",
                "A file navigation may not downgrade the original media policy")
            #expect(images.connections == baseline && recorder.production.isEmpty)
        }
    }

    @Test func bundledNativeImageUsesOnlyExplicitTrustedValue() async throws {
        let trusted = try #require(UIImage(data: galleryPNG(.blue)))
        let key = try #require(URL(string: "asset://trusted"))
        let recorder = Recorder()
        let configuration = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly,
            bundledImages: [key.absoluteString: Image(uiImage: trusted)])
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: key),
            runtime: OpenUIBridgeModel(), configuration: configuration)
            .onAppear { recorder.appeared = true }) { host in
            try await eventually { recorder.appeared }
            let rendered = try #require(findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view))
            #expect(rendered.accessibilityTraits.contains(.image))
        }
        // A URL-shaped key confers no file permission when absent from the exact map.
        let denied = URL(fileURLWithPath: "/private/unlisted-native-image.png")
        try await withHost(NativeOpenUINode(value: imageTree("Image", url: denied),
            runtime: OpenUIBridgeModel(), configuration: configuration)) { host in
            try await Task.sleep(for: .milliseconds(150))
            #expect(findGalleryElement(identifier: "hanlin-editorial-photo", in: host.view) == nil)
        }
    }

    @Test func bundledMediaCannotUseCustomRuntimeAssetsOrNativeMappings() {
        let foreign = OpenUIRendererConfiguration(resourceDirectory: URL(fileURLWithPath: "/tmp/unapproved-openui"),
            mediaPolicy: .bundledOnly)
        #expect(!foreign.supports(.swiftui) && !foreign.supports(.react))
        let custom = OpenUIRendererConfiguration(nativeComponent: { _, _ in AnyView(Text("Unapproved mapping")) },
            mediaPolicy: .bundledOnly)
        #expect(!custom.supports(.swiftui) && !custom.supports(.react))
        let original = OpenUIRendererConfiguration(mediaPolicy: .bundledOnly)
        #expect(original.supports(.swiftui) && original.supports(.react) && original.policy == .live)
    }

    @Test func restrictedMarkdownRetainsOriginalBundledResolversButRemovesRemoteGrants() {
        let requested = ImageConfig(enabled: true,
            allowedImageTypes: [.remote(allowedDomains: []), .assetCatalog, .bundledResource],
            fullscreenViewerEnabled: false)
        #expect(HanlinMarkdownView.permittedImageConfiguration(requested, policy: .inherited) == requested)
        let bounded = HanlinMarkdownView.permittedImageConfiguration(requested, policy: .bundledOnly)
        #expect(bounded.enabled && !bounded.fullscreenViewerEnabled)
        #expect(bounded.allowedImageTypes == [.assetCatalog, .bundledResource])
        #expect(HanlinMarkdownView.permittedImageConfiguration(.disabled, policy: .bundledOnly) == .disabled)
    }

    private func eventuallyJavaScript(_ stage: String, in web: WKWebView, _ body: String,
        arguments: [String: Any] = [:]) async throws {
        traceBoundary("begin JS: " + stage)
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            ready = try await web.callAsyncJavaScript(body, arguments: arguments, in: nil, contentWorld: .page) as? Bool == true
            if !ready { try await Task.sleep(for: .milliseconds(20)) }
        }
        try #require(ready, "The original bundled renderer did not reach the required recovery boundary: \(stage)")
        traceBoundary("settled JS: " + stage)
    }

    private func eventually(_ stage: String, _ predicate: @MainActor () -> Bool) async throws {
        traceBoundary("begin native: " + stage)
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(predicate(), "The original document recovery boundary did not settle: \(stage)")
        traceBoundary("settled native: " + stage)
    }

    /// Only fixed stage names are written; never state, input or document content.
    private func traceBoundary(_ stage: String) {
        FileHandle.standardError.write(Data(("[OpenUIRecoveryTest] " + stage + "\n").utf8))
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
#endif
