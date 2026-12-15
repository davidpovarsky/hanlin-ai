#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import WebKit
import Observation
import HanlinLocalization
import HanlinPresentationKit

/// The React renderer and the native controls share the original local OpenUI
/// interpreter. Only the React target displays web content. SwiftUI receives the
/// evaluated tree and uses native controls, with no independent parser or AI.
public struct OpenUIBlock: View {
    public let part: MessageRichPart
    public let state: MessageOpenUIStateStore
    public let configuration: OpenUIRendererConfiguration
    public let onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?
    public let onActionCompleted: (@MainActor (PresentationAction, PresentationRendererGeneration) -> Void)?
    public let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    private let commitScope: OpenUICommitScope?
    private let validateState: (@MainActor (MessagePresentationSnapshot) throws -> Void)?
    @State private var runtime = OpenUIBridgeModel()
    @Environment(\.openURL) private var inheritedOpenURL
    @Environment(\.locale) private var editorialLocale
    @Environment(\.layoutDirection) private var editorialDirection

    private var editorialKey: HanlinEditorialProjectionKey? {
        guard commitScope == nil, validateState == nil,
              onRendererLifecycle == nil, onActionCompleted == nil else { return nil }
        return HanlinEditorialProjectionKey.admit(part: part, state: state,
            configuration: configuration, locale: editorialLocale.identifier,
            isRTL: editorialDirection == .rightToLeft)
    }

    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.init(part: part, state: state, configuration: configuration,
                  onRendererLifecycle: nil, perform: perform)
    }

    /// A mounted generation retains its original lifecycle recipient. Replacing
    /// the owner must replace its actual part/state generation, not only this closure.
    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.init(part: part, state: state, configuration: configuration,
                  onRendererLifecycle: onRendererLifecycle, onActionCompleted: nil, perform: perform)
    }

    /// Reports successful submission of the original reply, after Host action
    /// accounting is cleared. It is not a JavaScript receipt or paint event.
    /// The admitted action retains this recipient across its suspension; the
    /// recipient must check its actual host/renderer before changing screens.
    /// Rejected, cancelled or failed actions never report completion.
    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?,
                onActionCompleted: (@MainActor (PresentationAction, PresentationRendererGeneration) -> Void)?,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.part = part; self.state = state; self.configuration = configuration; self.perform = perform
        self.commitScope = nil; self.validateState = nil
        self.onRendererLifecycle = onRendererLifecycle
        self.onActionCompleted = onActionCompleted
    }
    package init(part: MessageRichPart, state: MessageOpenUIStateStore,
                 configuration: OpenUIRendererConfiguration = .bundled,
                 commitScope: OpenUICommitScope, validateState: @escaping @MainActor (MessagePresentationSnapshot) throws -> Void,
                 perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.init(part: part, state: state, configuration: configuration,
                  commitScope: commitScope, onRendererLifecycle: nil,
                  validateState: validateState, perform: perform)
    }

    /// Binds an existing state owner to the original input commit transport.
    /// The host retains this scope for the mounted part, commits it before an
    /// explicit Save, and persists that same state only after a successful ACK.
    /// No document session, state copy or Host execution authority is created.
    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                commitScope: OpenUICommitScope,
                onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?,
                validateState: @escaping @MainActor (MessagePresentationSnapshot) throws -> Void,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.init(part: part, state: state, configuration: configuration,
                  commitScope: commitScope, onRendererLifecycle: onRendererLifecycle,
                  onActionCompleted: nil, validateState: validateState, perform: perform)
    }

    /// Uses the same input ACK and original action completion boundary as the
    /// unscoped overload. A continuation may replace its host only after the
    /// successful reply is submitted and this action leaves the commit scope.
    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                commitScope: OpenUICommitScope,
                onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?,
                onActionCompleted: (@MainActor (PresentationAction, PresentationRendererGeneration) -> Void)?,
                validateState: @escaping @MainActor (MessagePresentationSnapshot) throws -> Void,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.part = part; self.state = state; self.configuration = configuration; self.perform = perform
        self.commitScope = commitScope; self.validateState = validateState
        self.onRendererLifecycle = onRendererLifecycle
        self.onActionCompleted = onActionCompleted
    }
    private var hasSettledProjection: Bool {
        guard let key = editorialKey else { return false }
        return runtime.editorialProjection?.key == key || HanlinEditorialProjectionCache.value(for: key) != nil
    }

    private func webRuntime(program: String, target: OpenUIRenderTarget) -> some View {
        OpenUIWebRuntime(part: part, program: program, target: target,
            state: state, revision: state.revision, runtime: runtime, configuration: configuration,
            commitScope: commitScope, validateState: validateState,
            onRendererLifecycle: onRendererLifecycle,
            onActionCompleted: onActionCompleted, perform: perform)
            .id(configuration.resourceDirectory?.standardizedFileURL)
            // A restrictive policy must never reuse a permissive loaded page.
            .id(configuration.mediaPolicy)
    }

    public var body: some View {
        if case .openUI(let program, let target) = part.payload,
           part.identity == state.identity, state.profile.renderTargets.contains(target),
           Set(part.catalogVersions).isSubset(of: Set(state.profile.catalogs.map(\.reference))) {
            if configuration.supports(target),
               configuration.policy == .live || (commitScope == nil && validateState == nil) {
                VStack(alignment: .leading, spacing: 8) {
                    let settled = editorialKey.flatMap { key in
                        runtime.editorialProjection?.key == key ? runtime.editorialProjection?.tree :
                            HanlinEditorialProjectionCache.value(for: key)
                    }
                    // Keep the same native view location when a completed
                    // read-only projection retires the invisible evaluator.
                    if target == .swiftui, let tree = settled ?? runtime.visibleTree(for: part, state: state, configuration: configuration) {
                        NativeOpenUINode(value: tree, runtime: runtime, configuration: configuration)
                            .environment(\.hanlinInspectionScope,
                                HanlinInspectionScope(state: state, part: part, policy: configuration.policy))
                            .onChange(of: settled, initial: true) { _, finalTree in
                                if let finalTree, HanlinEditorialProjectionCache.isInert(finalTree) {
                                    state.recordRenderedClipboardText(
                                        NativeOpenUINode.renderedClipboardText(finalTree), part: part)
                                }
                            }
                    }
                    if settled == nil && target == .react {
                        webRuntime(program: program, target: target)
                            .frame(height: max(1, runtime.height))
                    }
                    if settled == nil {
                    if let error = runtime.error {
                        Text(error).font(HanlinTypography.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        if runtime.hasDocumentFailure, let directory = configuration.resourceDirectory {
                            Button {
                                _ = runtime.reloadDocument(from: directory)
                            } label: {
                                Label(String(localized: "Refresh", bundle: HanlinLocalization.bundle),
                                      systemImage: "arrow.clockwise")
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("hanlin-openui-document-refresh")
                        }
                    }
                    }
                }
                .background(alignment: .topLeading) {
                    if target == .swiftui && !hasSettledProjection {
                        // Hidden evaluator must not contribute one point plus
                        // VStack spacing to transcript height on mount/retire.
                        webRuntime(program: program, target: target)
                            .frame(width: 1, height: 1).opacity(0)
                            .accessibilityHidden(true).allowsHitTesting(false)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hanlin-openui-\(target.rawValue)-\(part.streamOrder)")
                .environment(\.openURL, configuration.policy == .localPreview || configuration.mediaPolicy == .bundledOnly
                    ? OpenURLAction { _ in .discarded } : inheritedOpenURL)
            } else {
                Text(String(localized: "Preview unavailable", table: "AgentPresentation", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-openui-preview-unavailable")
            }
        }
    }
}

@MainActor @Observable
final class OpenUIBridgeModel: OpenUICommitParticipant {
    let commitID = UUID()
    var commitPart: OpenUICommitPart?
    var hostActionCount = 0
    var isReady = false { didSet { commitScope?.refresh() } }
    var hasDocumentFailure = false
    var tree: PresentationValue?
    var treePart: MessageRichPart?
    var treeOwner: ObjectIdentifier?
    var treePolicy: OpenUIRendererPolicy?
    var treeMediaPolicy: OpenUIMediaPolicy?
    var treeDirectory: URL?
    var treeAllowsPreviewAction = false
    func visibleTree(for part: MessageRichPart, state: MessageOpenUIStateStore,
                     configuration: OpenUIRendererConfiguration) -> PresentationValue? {
        guard let treePart, treeOwner == ObjectIdentifier(state),
              treePolicy == configuration.policy,
              treeMediaPolicy == configuration.mediaPolicy,
              treeDirectory == configuration.resourceDirectory?.standardizedFileURL,
              treeAllowsPreviewAction == configuration.allowsPreviewAction,
              OpenUIStreamContinuity.retainsRenderer(from: treePart, to: part) else { return nil }
        return tree
    }
    var editorialProjection: HanlinEditorialProjection?
    var height: CGFloat = 1
    var error: String? { didSet { commitScope?.refresh() } }
    var nativeInput = OpenUINativeInputState()
    @ObservationIgnored weak var webView: WKWebView?
    @ObservationIgnored var documentPageName = "index.html"
    @ObservationIgnored private var commandTail: Task<Void, Never>?
    @ObservationIgnored private var commandID: UUID?
    @ObservationIgnored private weak var commitScope: OpenUICommitScope?
    typealias LifecycleHandler = @MainActor (PresentationRendererLifecycleEvent) -> Void
    @ObservationIgnored var onRendererLifecycle: LifecycleHandler?
    @ObservationIgnored private var activeRenderer: (generation: PresentationRendererGeneration, handler: LifecycleHandler?)?
    @ObservationIgnored private var lifecycleTail: Task<Void, Never>?
    private struct CommitRequest {
        let continuation: CheckedContinuation<Void, any Error>
        let timeout: Task<Void, Never>
    }
    @ObservationIgnored private var commits: [UUID: CommitRequest] = [:]

    var hasPendingInput: Bool { nativeInput.latestEditSequence > nativeInput.acknowledgedEditSequence || error != nil }
    var commitGeneration: Int { nativeInput.generation }
    var isReadyForCommit: Bool { isReady && webView != nil }
    var commitReadinessError: String? { error }
    var rendererGeneration: PresentationRendererGeneration? { activeRenderer?.generation }
    func discardPendingInput() { beginGeneration() }

    func attach(_ scope: OpenUICommitScope?, part: MessageRichPart) {
        let nextPart = OpenUICommitPart(identity: part.identity, partID: part.id)
        if let commitPart, commitPart != nextPart {
            commitScope?.invalidatePendingReadiness(OpenUICommitError.replaced)
        }
        commitPart = nextPart
        guard commitScope !== scope else { return }
        commitScope?.detach(self)
        commitScope = scope
        scope?.attach(self)
    }

    func inputAcknowledged() { commitScope?.refresh() }

    func value(for field: String, fallback: PresentationValue?) -> PresentationValue? {
        nativeInput.value(for: field, fallback: fallback)
    }

    func beginGeneration(initialMount: Bool = false, rendererIsReady: Bool? = nil) {
        let canMount = rendererIsReady ?? isReady
        invalidateRendererGeneration()
        if !initialMount { commitScope?.invalidatePendingReadiness(OpenUICommitError.replaced) }
        failCommits(OpenUICommitError.replaced)
        nativeInput.beginGeneration()
        // The Coordinator may admit its genuine ready document before exposing
        // commit readiness. A local discard/reset cannot revive a failed page.
        if canMount, let part = commitPart, webView != nil {
            let generation = PresentationRendererGeneration(rendererID: commitID, identity: part.identity,
                partID: part.partID, generation: nativeInput.generation)
            activeRenderer = (generation, onRendererLifecycle)
            if let onRendererLifecycle { enqueueLifecycle(.mounted(generation), handler: onRendererLifecycle) }
        }
        tree = nil
        treePart = nil
        treeOwner = nil
        treePolicy = nil
        treeMediaPolicy = nil
        treeDirectory = nil
        treeAllowsPreviewAction = false
        editorialProjection = nil
        if canMount { hasDocumentFailure = false }
        if !hasDocumentFailure { error = nil }
        commitScope?.refresh()
    }

    func disconnect(_ view: WKWebView) {
        guard webView === view else { return }
        invalidateRendererGeneration()
        onRendererLifecycle = nil
        failCommits(OpenUICommitError.closed)
        commandTail?.cancel()
        webView = nil
        isReady = false
        hasDocumentFailure = false
        commitScope?.detach(self)
        commitScope = nil
    }

    private func invalidateRendererGeneration() {
        guard let previous = activeRenderer else { return }
        activeRenderer = nil
        if let handler = previous.handler { enqueueLifecycle(.invalidated(previous.generation), handler: handler) }
    }

    private func enqueueLifecycle(_ event: PresentationRendererLifecycleEvent, handler: @escaping LifecycleHandler) {
        let previous = lifecycleTail
        lifecycleTail = Task { @MainActor [weak self] in
            await previous?.value
            // A fast replacement may supersede a mount before its notification
            // runs. Invalidation still reaches the original recipient; an old
            // mount is never announced as the newly admissible generation.
            if case .mounted(let generation) = event, self?.rendererGeneration != generation { return }
            handler(event)
        }
    }

    func requireRendererGeneration(_ expected: PresentationRendererGeneration) async throws {
        await lifecycleTail?.value
        try Task.checkCancellation()
        guard rendererGeneration == expected, webView != nil else { throw OpenUICommitError.replaced }
    }

    func documentWillLoad() {
        let replacing = activeRenderer != nil
        invalidateRendererGeneration()
        if replacing { commitScope?.invalidatePendingReadiness(OpenUICommitError.replaced) }
        isReady = false
        hasDocumentFailure = false
        error = nil
        failCommits(OpenUICommitError.replaced)
    }

    func loadingFailed(_ failure: any Error) {
        invalidateRendererGeneration()
        isReady = false
        hasDocumentFailure = true
        error = failure.localizedDescription
        failCommits(failure)
    }

    /// Explicitly reloads the same local renderer; committed form state stays
    /// in its original owner. No tool or Mutation action is retried here.
    @discardableResult
    func reloadDocument(from directory: URL) -> Bool {
        guard hasDocumentFailure, let webView, directory.isFileURL else { return false }
        hasDocumentFailure = false
        guard OpenUIBundledResourceHandler.loadDocument(in: webView, from: directory, pageName: documentPageName) != nil else {
            hasDocumentFailure = true
            return false
        }
        return true
    }

    func field(_ id: String, value: PresentationValue) {
        let sequence = nativeInput.write(value, for: id)
        commitScope?.refresh()
        invoke("window.hanlinOpenUI.field(id, value, generation, editSequence)", arguments: [
            "id": id, "value": value.bridgeObject, "generation": nativeInput.generation, "editSequence": sequence,
        ])
    }
    func action(_ id: String) {
        invoke("window.hanlinOpenUI.action(id, generation)", arguments: ["id": id, "generation": nativeInput.generation])
    }
    func invoke(_ script: String, arguments: [String: Any],
                completion: (@MainActor (Result<Any, any Error>) -> Void)? = nil) {
        let previous = commandTail
        let generation = nativeInput.generation
        let renderer = rendererGeneration
        let id = UUID()
        commandID = id
        commandTail = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { completion?(.failure(OpenUICommitError.closed)); return }
            defer { if commandID == id { commandTail = nil; commandID = nil } }
            guard !Task.isCancelled, generation == nativeInput.generation,
                  let renderer, renderer == rendererGeneration, let webView else {
                completion?(.failure(OpenUICommitError.replaced)); return
            }
            do {
                let result = try await webView.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .page)
                guard renderer == rendererGeneration, self.webView === webView else { throw OpenUICommitError.replaced }
                completion?(.success(result ?? NSNull()))
            } catch {
                if generation == nativeInput.generation, renderer == rendererGeneration, self.webView === webView {
                    self.error = error.localizedDescription; commitScope?.refresh()
                }
                completion?(.failure(error))
            }
        }
    }

    func commitPendingInput(until deadline: ContinuousClock.Instant, validatingFormRules: Bool = false) async throws {
        guard isReadyForCommit else { throw OpenUICommitError.notReady }
        guard ContinuousClock().now < deadline else { throw OpenUICommitError.timedOut }
        guard hostActionCount == 0 else { throw OpenUICommitError.actionInProgress }
        let generation = nativeInput.generation
        let sequence = nativeInput.latestEditSequence
        let id = UUID()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let timeout = Task { @MainActor [weak self] in
                    do { try await ContinuousClock().sleep(until: deadline) }
                    catch { return }
                    self?.finishCommit(id, .failure(OpenUICommitError.timedOut))
                }
                commits[id] = .init(continuation: continuation, timeout: timeout)
                invoke("return await window.hanlinOpenUI.commit(generation, editSequence, validatingFormRules)",
                    arguments: ["generation": generation, "editSequence": sequence,
                                "validatingFormRules": validatingFormRules]) { [weak self] result in
                        guard let self else { return }
                        do {
                            let value = try result.get() as? [String: Any]
                            guard nativeInput.generation == generation,
                                  value?["generation"] as? Int == generation else { throw OpenUICommitError.replaced }
                            guard value?["editSequence"] as? Int == sequence,
                                  nativeInput.latestEditSequence == sequence,
                                  nativeInput.acknowledgedEditSequence >= sequence else { throw OpenUICommitError.changedDuringCommit }
                            if validatingFormRules {
                                guard let valid = value?["formsValid"] as? Bool else { throw OpenUICommitError.formValidationUnavailable }
                                guard valid else { throw OpenUICommitError.formValidationFailed }
                            }
                            // A rule rejection belongs to this commit completion,
                            // not invoke's transport error/readiness state.
                            finishCommit(id, .success(()))
                        } catch { finishCommit(id, .failure(error)) }
                    }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finishCommit(id, .failure(CancellationError())) }
        }
    }

    private func finishCommit(_ id: UUID, _ result: Result<Void, any Error>) {
        guard let request = commits.removeValue(forKey: id) else { return }
        request.timeout.cancel()
        request.continuation.resume(with: result)
    }

    private func failCommits(_ error: any Error) {
        for id in Array(commits.keys) { finishCommit(id, .failure(error)) }
    }
}

/// The restricted page has no file origin or filesystem read grant. Its custom
/// scheme serves only these original packaged resources, never a requested path.
@MainActor
private final class OpenUIBundledResourceHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "hanlin-openui-bundle"
    static let documentURL = URL(string: "hanlin-openui-bundle://resources/index-bundled-media.html")
    private static let resources: [String: (name: String, mime: String)] = [
        "/index-bundled-media.html": ("index-bundled-media.html", "text/html"),
        "/bridge.js": ("bridge.js", "text/javascript"),
        "/bridge.css": ("bridge.css", "text/css"),
        "/image-placeholder.svg": ("image-placeholder.svg", "image/svg+xml"),
    ]
    private let directory: URL

    init?(directory: URL) {
        guard directory.isFileURL, let bundled = OpenUICatalogs.resourceDirectory,
              directory.standardizedFileURL == bundled.standardizedFileURL else { return nil }
        self.directory = directory.resolvingSymlinksInPath().standardizedFileURL
        super.init()
    }

    /// Both first load and the original Refresh action retain the same policy.
    static func loadDocument(in view: WKWebView, from directory: URL, pageName: String) -> WKNavigation? {
        guard directory.isFileURL else { return nil }
        if let handler = view.configuration.urlSchemeHandler(forURLScheme: scheme) as? OpenUIBundledResourceHandler {
            guard pageName == "index-bundled-media.html",
                  directory.resolvingSymlinksInPath().standardizedFileURL == handler.directory,
                  let documentURL else { return nil }
            return view.load(URLRequest(url: documentURL))
        }
        // A missing handler must not turn a restricted page into a file load.
        guard pageName != "index-bundled-media.html" else { return nil }
        return view.loadFileURL(directory.appending(path: pageName), allowingReadAccessTo: directory)
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard (urlSchemeTask.request.httpMethod ?? "GET") == "GET",
              let url = urlSchemeTask.request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == Self.scheme, components.host == "resources",
              components.port == nil, components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              let resource = Self.resources[components.percentEncodedPath] else {
            urlSchemeTask.didFailWithError(URLError(.unsupportedURL))
            return
        }
        // The lookup supplies a fixed filename. Resolve even these trusted
        // entries so a substituted symlink cannot escape the original bundle.
        let file = directory.appending(path: resource.name).resolvingSymlinksInPath().standardizedFileURL
        guard file.deletingLastPathComponent() == directory else {
            urlSchemeTask.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }
        do {
            let data = try Data(contentsOf: file)
            urlSchemeTask.didReceive(URLResponse(url: url, mimeType: resource.mime,
                expectedContentLength: data.count, textEncodingName: "utf-8"))
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } catch {
            urlSchemeTask.didFailWithError(error)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        // Fixed local resources finish synchronously on the main actor; no
        // asynchronous task or callback remains to deliver after cancellation.
    }
}

@MainActor
private struct OpenUIWebRuntime {
    let part: MessageRichPart
    let program: String
    let target: OpenUIRenderTarget
    let state: MessageOpenUIStateStore
    let revision: UInt64
    let runtime: OpenUIBridgeModel
    let configuration: OpenUIRendererConfiguration
    let commitScope: OpenUICommitScope?
    let validateState: (@MainActor (MessagePresentationSnapshot) throws -> Void)?
    let onRendererLifecycle: (@MainActor (PresentationRendererLifecycleEvent) -> Void)?
    let onActionCompleted: (@MainActor (PresentationAction, PresentationRendererGeneration) -> Void)?
    let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeWebView(coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "hanlinOpenUI")
        if self.configuration.mediaPolicy == .bundledOnly,
           let directory = self.configuration.resourceDirectory,
           let handler = OpenUIBundledResourceHandler(directory: directory) {
            configuration.setURLSchemeHandler(handler, forURLScheme: OpenUIBundledResourceHandler.scheme)
        }
        let view = WKWebView(frame: .zero, configuration: configuration)
        #if canImport(UIKit)
        view.isOpaque = false; view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear; view.scrollView.isScrollEnabled = false
        #else
        view.underPageBackgroundColor = .clear
        #endif
        view.navigationDelegate = coordinator
        // Replacing the WK owner retires its prior tuple synchronously, before
        // any delegate or script message from the old document can return.
        runtime.documentWillLoad()
        runtime.webView = view
        runtime.documentPageName = self.configuration.documentPageName
        runtime.onRendererLifecycle = onRendererLifecycle
        runtime.attach(commitScope, part: part)
        if let directory = self.configuration.resourceDirectory {
            if OpenUIBundledResourceHandler.loadDocument(in: view, from: directory,
                pageName: self.configuration.documentPageName) == nil {
                runtime.loadingFailed(OpenUILocalPreviewError.unavailable)
            }
        } else { runtime.error = "OpenUI assets are unavailable." }
        return view
    }
    func updateWebView(_ view: WKWebView, coordinator: Coordinator) {
        guard !coordinator.invalidated, runtime.webView === view else { return }
        coordinator.parent = self
        runtime.onRendererLifecycle = onRendererLifecycle
        runtime.attach(commitScope, part: part)
        coordinator.update(view)
    }
    static func dismantleWebView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate(view)
        view.configuration.userContentController.removeScriptMessageHandler(forName: "hanlinOpenUI", contentWorld: .page)
        view.stopLoading(); view.navigationDelegate = nil
    }

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
        var parent: OpenUIWebRuntime
        var ready = false
        var invalidated = false
        var currentNavigation: WKNavigation?
        var hasCurrentNavigation = false
        var awaitingDocumentReady = false
        var lastInput: Data?
        var sourcePart: MessageRichPart?
        var sourceState: ObjectIdentifier?
        var sourcePolicy: OpenUIRendererPolicy?
        var sourceMediaPolicy: OpenUIMediaPolicy?
        var sourceAllowsPreviewAction: Bool?
        var updateSequence = 0
        private var streamFlush: Task<Void, Never>?
        private var streamUpdateInFlight = false
        private var streamNeedsFlush = false
        var pending: [UUID: Task<Void, Never>] = [:]
        @MainActor private final class ReadyReply {
            var reply: (@MainActor @Sendable (Any?, String?) -> Void)?
            var timeout: Task<Void, Never>?
            init(_ reply: @escaping @MainActor @Sendable (Any?, String?) -> Void) { self.reply = reply }
            func finish(_ value: Any?, error: String?) {
                guard let reply else { return }
                self.reply = nil
                timeout?.cancel(); timeout = nil
                reply(value, error)
            }
        }
        private var readyReplies: [UUID: ReadyReply] = [:]
        init(parent: OpenUIWebRuntime) { self.parent = parent }
        func invalidate(_ view: WKWebView) {
            cancelStreamFlush()
            cancelReadyReplies(OpenUICommitError.closed)
            for task in pending.values { task.cancel() }
            pending.removeAll()
            ready = false
            invalidated = true
            currentNavigation = nil
            hasCurrentNavigation = false
            awaitingDocumentReady = false
            parent.runtime.disconnect(view)
        }

        func update(_ view: WKWebView) {
            guard !invalidated, parent.runtime.webView === view, ready else { return }
            let policyChanged = sourcePolicy != parent.configuration.policy ||
                sourceMediaPolicy != parent.configuration.mediaPolicy ||
                sourceAllowsPreviewAction != parent.configuration.allowsPreviewAction
            let sameStream = sourcePart.map {
                OpenUIStreamContinuity.retainsRenderer(from: $0, to: parent.part)
            } ?? false
            let replace = !sameStream || sourceState != ObjectIdentifier(parent.state) ||
                policyChanged || parent.runtime.rendererGeneration == nil
            if replace {
                let initialMount = sourcePart == nil && sourceState == nil
                cancelStreamFlush()
                if !initialMount {
                    for task in pending.values { task.cancel() }
                }
                lastInput = nil
                updateSequence = 0
                parent.runtime.beginGeneration(initialMount: initialMount, rendererIsReady: ready)
            }
            sourcePart = parent.part
            sourceState = ObjectIdentifier(parent.state)
            sourcePolicy = parent.configuration.policy
            sourceMediaPolicy = parent.configuration.mediaPolicy
            sourceAllowsPreviewAction = parent.configuration.allowsPreviewAction
            // Only incomplete native chat blocks are coalesced. Explicit
            // commit surfaces, completed controls, initial mount and the
            // final frontier retain the original immediate command ordering.
            if !replace && parent.target == .swiftui && !parent.part.isComplete && parent.commitScope == nil {
                scheduleStreamFlush(view)
            } else {
                streamFlush?.cancel()
                streamFlush = nil
                streamNeedsFlush = false
                sendInput(streaming: parent.target == .swiftui && !parent.part.isComplete && parent.commitScope == nil)
            }
        }

        private func cancelStreamFlush() {
            streamFlush?.cancel()
            streamFlush = nil
            streamNeedsFlush = false
            streamUpdateInFlight = false
        }

        private func scheduleStreamFlush(_ view: WKWebView) {
            streamNeedsFlush = true
            guard streamFlush == nil, !streamUpdateInFlight else { return }
            streamFlush = Task { @MainActor [weak self, weak view] in
                do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
                guard let self, let view else { return }
                self.streamFlush = nil
                guard !self.invalidated, self.ready, self.parent.runtime.webView === view,
                      !self.parent.part.isComplete, self.streamNeedsFlush else { return }
                self.streamNeedsFlush = false
                self.sendInput(streaming: true)
            }
        }

        private func sendInput(streaming: Bool) {
            guard !invalidated, ready else { return }
            var input: [String: PresentationValue] = [
                "program": .string(parent.program), "complete": .bool(parent.part.isComplete),
                "target": .string(parent.target.rawValue), "state": .object(parent.state.values),
                "catalogID": .string(parent.part.catalogVersions.last?.key ?? "openui.original@1"),
                "direction": .string(parent.layoutDirection == .rightToLeft ? "rtl" : "ltr"),
                "locale": .string(parent.locale.identifier),
                "policy": .string(parent.configuration.policy.bridgeValue),
                "allowsPreviewAction": .bool(parent.configuration.allowsPreviewAction),
                "generation": .number(Double(parent.runtime.nativeInput.generation)),
                "acknowledgedEditSequence": .number(Double(parent.runtime.nativeInput.acknowledgedEditSequence)),
            ]
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(input), data != lastInput else { return }
            lastInput = data
            updateSequence += 1
            input["updateSequence"] = .number(Double(updateSequence))
            if streaming { streamUpdateInFlight = true }
            let sentGeneration = parent.runtime.nativeInput.generation
            parent.runtime.invoke("document.documentElement.dir = input.direction; document.documentElement.lang = input.locale; window.hanlinOpenUI.update(input)",
                arguments: ["input": PresentationValue.object(input).bridgeObject]) { [weak self] _ in
                    guard streaming, let self, sentGeneration == self.parent.runtime.nativeInput.generation else { return }
                    self.streamUpdateInFlight = false
                    if self.streamNeedsFlush, !self.parent.part.isComplete, let view = self.parent.runtime.webView {
                        self.scheduleStreamFlush(view)
                    }
                }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
            guard !invalidated, let view = message.webView, parent.runtime.webView === view else {
                replyHandler(nil, "Presentation closed"); return
            }
            guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any],
                  let kind = body["kind"] as? String else { replyHandler(nil, "Invalid bridge message"); return }
            guard ready || kind == "ready" else { replyHandler(nil, "Presentation closed"); return }
            do {
                switch kind {
                case "ready":
                    admitReadyDocument(in: view, replyHandler: replyHandler)
                    return
                case "height":
                    if let height = body["height"] as? Double, height.isFinite, height > 0,
                       abs(parent.runtime.height - height) > 0.5 { parent.runtime.height = height }
                case "tree":
                    let tree = try PresentationValue.bridgeValue(body["tree"] ?? NSNull())
                    guard let generation = body["generation"] as? Int,
                          let editSequence = body["editSequence"] as? Int,
                          let eventSequence = body["eventSequence"] as? Int,
                          parent.runtime.nativeInput.acceptTree(generation: generation,
                            editSequence: editSequence, eventSequence: eventSequence) else {
                        replyHandler(NSNull(), nil); return
                    }
                    // Upstream can temporarily lack a root while a statement
                    // is incomplete. Keep the last valid native tree until
                    // the final authoritative update, never across replacement.
                    if tree != .null || (parent.part.isComplete &&
                        body["updateSequence"] as? Int == updateSequence && body["complete"] as? Bool == true) {
                        let next: PresentationValue? = tree == .null ? nil : tree
                        let needsExactComparison = parent.runtime.tree == next
                        let treeChanged: Bool
                        if !needsExactComparison {
                            treeChanged = true
                        } else {
                            // Swift equates canonical Unicode spellings; original JS IDs do not.
                            let encoder = JSONEncoder()
                            encoder.outputFormatting = [.sortedKeys]
                            treeChanged = try encoder.encode(parent.runtime.tree) != encoder.encode(next)
                        }
                        if treeChanged {
                            if needsExactComparison {
                                // The existing Observable setter also uses Swift equality.
                                parent.runtime.withMutation(keyPath: \.tree) {
                                    parent.runtime.tree = next
                                }
                            } else {
                                parent.runtime.tree = next
                            }
                            parent.runtime.treePart = parent.part
                            parent.runtime.treeOwner = ObjectIdentifier(parent.state)
                            parent.runtime.treePolicy = parent.configuration.policy
                            parent.runtime.treeMediaPolicy = parent.configuration.mediaPolicy
                            parent.runtime.treeDirectory = parent.configuration.resourceDirectory?.standardizedFileURL
                            parent.runtime.treeAllowsPreviewAction = parent.configuration.allowsPreviewAction
                        } else if parent.runtime.treePart == nil, next != nil {
                            parent.runtime.treePart = parent.part
                            parent.runtime.treeOwner = ObjectIdentifier(parent.state)
                            parent.runtime.treePolicy = parent.configuration.policy
                            parent.runtime.treeMediaPolicy = parent.configuration.mediaPolicy
                            parent.runtime.treeDirectory = parent.configuration.resourceDirectory?.standardizedFileURL
                            parent.runtime.treeAllowsPreviewAction = parent.configuration.allowsPreviewAction
                        }
                    }
                    if parent.target == .swiftui, parent.part.isComplete,
                       sourcePart == parent.part, sourceState == ObjectIdentifier(parent.state),
                       body["updateSequence"] as? Int == updateSequence,
                       body["complete"] as? Bool == true, body["valid"] as? Bool == true,
                       body["readOnly"] as? Bool == true, HanlinEditorialProjectionCache.isInert(tree) {
                        parent.state.recordRenderedClipboardText(
                            NativeOpenUINode.renderedClipboardText(tree), part: parent.part)
                    }
                    // Capture only a current, completed, inert projection. Do
                    // not retain pending/interactive/failed/other-owner trees.
                    if sourcePart == parent.part,
                       sourceState == ObjectIdentifier(parent.state),
                       body["updateSequence"] as? Int == updateSequence,
                       body["complete"] as? Bool == true,
                       body["valid"] as? Bool == true,
                       body["readOnly"] as? Bool == true,
                       let key = HanlinEditorialProjectionKey.admit(part: parent.part, state: parent.state,
                            configuration: parent.configuration, locale: parent.locale.identifier,
                            isRTL: parent.layoutDirection == .rightToLeft),
                       parent.commitScope == nil, parent.validateState == nil,
                       parent.onRendererLifecycle == nil, parent.onActionCompleted == nil,
                       HanlinEditorialProjectionCache.isInert(tree) {
                        let projection = HanlinEditorialProjection(key: key, tree: tree)
                        parent.runtime.editorialProjection = projection
                        HanlinEditorialProjectionCache.store(projection)
                    }
                case "state":
                    if let generation = body["generation"] as? Int,
                       generation != parent.runtime.nativeInput.generation { replyHandler(NSNull(), nil); return }
                    let next = try PresentationValue.bridgeValue(body["state"] ?? [:]).object ?? [:]
                    let previous = try PresentationValue.bridgeValue(body["previous"] ?? [:]).object ?? [:]
                    var acceptedNativeInput: OpenUINativeInputState?
                    if parent.target == .swiftui {
                        var candidate = parent.runtime.nativeInput
                        guard let generation = body["generation"] as? Int,
                              let editSequence = body["editSequence"] as? Int,
                              let eventSequence = body["eventSequence"] as? Int,
                              candidate.acceptState(generation: generation,
                                editSequence: editSequence, eventSequence: eventSequence) else {
                            replyHandler(NSNull(), nil); return
                        }
                        acceptedNativeInput = candidate
                    }
                    if let validate = parent.validateState {
                        try parent.state.mergeRendererState(next, previous: previous, validating: validate)
                    } else {
                        parent.state.mergeRendererState(next, previous: previous)
                    }
                    if let acceptedNativeInput { parent.runtime.nativeInput = acceptedNativeInput }
                    parent.runtime.error = nil
                    parent.runtime.inputAcknowledged()
                    if parent.target == .swiftui, let view = parent.runtime.webView { update(view) }
                case "error":
                    if let generation = body["generation"] as? Int,
                       generation != parent.runtime.nativeInput.generation { replyHandler(NSNull(), nil); return }
                    parent.runtime.error = body["message"] as? String
                    parent.runtime.inputAcknowledged()
                case "tool", "action":
                    if (parent.target == .swiftui || body["generation"] != nil),
                       body["generation"] as? Int != parent.runtime.nativeInput.generation {
                        replyHandler(nil, "Presentation replaced"); return
                    }
                    guard let renderer = parent.runtime.rendererGeneration,
                          renderer.identity == parent.part.identity, renderer.partID == parent.part.id else {
                        replyHandler(nil, "Presentation replaced"); return
                    }
                    let parameters = try PresentationValue.bridgeValue(body).object ?? [:]
                    let toolInvocation: PresentationToolInvocationContext?
                    if let value = parameters["invocation"] {
                        guard kind == "tool" else { replyHandler(nil, "Unexpected tool invocation context"); return }
                        toolInvocation = try .init(bridge: value, renderer: renderer)
                    } else {
                        toolInvocation = nil
                    }
                    let action = PresentationAction(identity: parent.part.identity, partID: parent.part.id,
                        name: kind, parameters: parameters, toolInvocation: toolInvocation)
                    if parent.configuration.policy == .localPreview {
                        try parent.configuration.validatePreviewAction(action)
                    }
                    let id = UUID()
                    let generation = parent.runtime.nativeInput.generation
                    let onActionCompleted = parent.onActionCompleted
                    pending[id] = Task { @MainActor [weak self] in
                        guard let self else { replyHandler(nil, "Presentation closed"); return }
                        var performing = false
                        var repliedSuccessfully = false
                        defer {
                            pending.removeValue(forKey: id)
                            if performing { parent.runtime.hostActionCount -= 1 }
                            if repliedSuccessfully { onActionCompleted?(action, renderer) }
                        }
                        do {
                            try await parent.runtime.requireRendererGeneration(renderer)
                            // Flush sibling fields before entering a host action.
                            // The callback itself must never await this scope.
                            try await parent.commitScope?.commitPendingChanges()
                            try Task.checkCancellation()
                            guard !invalidated, generation == parent.runtime.nativeInput.generation,
                                  renderer == parent.runtime.rendererGeneration else { throw OpenUICommitError.replaced }
                            parent.runtime.hostActionCount += 1; performing = true
                            let result: PresentationValue
                            if parent.configuration.policy == .localPreview {
                                try parent.configuration.validatePreviewAction(action)
                                guard action.identity == parent.state.identity,
                                      let onPreviewAction = parent.configuration.onPreviewAction else {
                                    throw OpenUILocalPreviewError.unavailable
                                }
                                try await onPreviewAction(action)
                                result = .null
                            } else {
                                result = try await parent.perform(action)
                            }
                            try Task.checkCancellation()
                            guard !invalidated, generation == parent.runtime.nativeInput.generation,
                                  renderer == parent.runtime.rendererGeneration else { throw OpenUICommitError.replaced }
                            replyHandler(result.bridgeObject, nil)
                            repliedSuccessfully = true
                        } catch { replyHandler(nil, error.localizedDescription) }
                    }
                    return
                default: replyHandler(nil, "Unknown bridge message"); return
                }
                replyHandler(NSNull(), nil)
            } catch { replyHandler(nil, error.localizedDescription) }
        }

        private func admitReadyDocument(in view: WKWebView,
                                       replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
            guard let navigation = currentNavigation, isCurrentNavigation(navigation, in: view),
                  awaitingDocumentReady || ready else { replyHandler(nil, "Presentation is not ready"); return }
            // A duplicate from an already admitted document cannot remount it.
            if ready { replyHandler(NSNull(), nil); return }
            let id = UUID(), reply = ReadyReply(replyHandler)
            readyReplies[id] = reply
            reply.timeout = Task { @MainActor [weak self, weak view, weak reply] in
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard let reply else { return }
                guard let self, let view, readyReplies.removeValue(forKey: id) === reply else {
                    reply.finish(nil, error: OpenUICommitError.closed.localizedDescription); return
                }
                reply.finish(nil, error: OpenUICommitError.timedOut.localizedDescription)
                if isCurrentNavigation(navigation, in: view), awaitingDocumentReady {
                    failDocument(OpenUICommitError.timedOut, in: view)
                }
            }
            // Native didCommit identifies a navigation, but a delayed ready from
            // the previous document does not prove this page loaded its bridge.
            // Read only the current page; never run an action or consume its ready
            // slot until that original bridge is actually available.
            view.evaluateJavaScript("typeof window.hanlinOpenUI?.update === 'function'") { [weak self, weak view] value, error in
                guard let self, let view, readyReplies.removeValue(forKey: id) === reply else {
                    reply.finish(nil, error: OpenUICommitError.closed.localizedDescription); return
                }
                guard isCurrentNavigation(navigation, in: view), awaitingDocumentReady || ready else {
                    reply.finish(nil, error: OpenUICommitError.replaced.localizedDescription); return
                }
                if ready { reply.finish(NSNull(), error: nil); return }
                guard error == nil, value as? Bool == true else {
                    reply.finish(nil, error: "Presentation is not ready"); return
                }
                awaitingDocumentReady = false
                ready = true
                update(view)
                // Queue the first original program/generation before a waiting
                // Save may freeze its frontier and enqueue an ACK.
                parent.runtime.isReady = true
                reply.finish(NSNull(), error: nil)
            }
        }

        private func cancelReadyReplies(_ error: any Error) {
            let replies = Array(readyReplies.values)
            readyReplies.removeAll()
            for reply in replies { reply.finish(nil, error: error.localizedDescription) }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            guard !invalidated, parent.runtime.webView === webView else { return }
            cancelStreamFlush()
            cancelReadyReplies(OpenUICommitError.replaced)
            currentNavigation = navigation
            hasCurrentNavigation = true
            awaitingDocumentReady = false
            ready = false
            parent.runtime.documentWillLoad()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            guard isCurrentNavigation(navigation, in: webView) else { return }
            awaitingDocumentReady = true
        }

        private func isCurrentNavigation(_ navigation: WKNavigation?, in webView: WKWebView) -> Bool {
            !invalidated && parent.runtime.webView === webView && hasCurrentNavigation &&
                currentNavigation === navigation
        }

        private func failDocument(_ failure: any Error, in webView: WKWebView) {
            guard !invalidated, parent.runtime.webView === webView else { return }
            cancelReadyReplies(failure)
            ready = false
            awaitingDocumentReady = false
            hasCurrentNavigation = false
            currentNavigation = nil
            parent.runtime.loadingFailed(failure)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            guard isCurrentNavigation(navigation, in: webView) else { return }
            failDocument(error, in: webView)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            guard isCurrentNavigation(navigation, in: webView) else { return }
            failDocument(error, in: webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            failDocument(OpenUICommitError.closed, in: webView)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            guard !invalidated, parent.runtime.webView === webView else { decisionHandler(.cancel); return }
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                guard !invalidated, parent.configuration.policy == .live else {
                    decisionHandler(.cancel); return
                }
                let generation = parent.runtime.nativeInput.generation
                guard let renderer = parent.runtime.rendererGeneration else { decisionHandler(.cancel); return }
                let action = PresentationAction(identity: parent.part.identity, partID: parent.part.id,
                    name: "action", parameters: ["event": .object(["type": .string("open_url"), "params": .object(["url": .string(url.absoluteString)])])])
                Task { @MainActor in
                    guard !invalidated, generation == parent.runtime.nativeInput.generation,
                          parent.configuration.policy == .live else { return }
                    do {
                        try await parent.runtime.requireRendererGeneration(renderer)
                        guard !invalidated, renderer == parent.runtime.rendererGeneration,
                              parent.configuration.policy == .live else { return }
                        _ = try await parent.perform(action)
                        guard !invalidated, renderer == parent.runtime.rendererGeneration,
                              parent.configuration.policy == .live else { return }
                    }
                    catch {
                        if !invalidated, generation == parent.runtime.nativeInput.generation,
                           renderer == parent.runtime.rendererGeneration,
                           parent.configuration.policy == .live { parent.runtime.error = error.localizedDescription }
                    }
                }
                decisionHandler(.cancel)
            } else if parent.configuration.mediaPolicy == .bundledOnly {
                // Only the fixed custom-scheme document can own this page.
                // File navigation, including the permissive sibling, is denied.
                let expected = OpenUIBundledResourceHandler.documentURL
                let requested = navigationAction.request.url
                decisionHandler(navigationAction.targetFrame?.isMainFrame == true &&
                    requested != nil && requested == expected ? .allow : .cancel)
            } else { decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel) }
        }
    }
}

#if canImport(UIKit)
extension OpenUIWebRuntime: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeWebView(coordinator: context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) { updateWebView(view, coordinator: context.coordinator) }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        dismantleWebView(view, coordinator: coordinator)
    }
}
#elseif canImport(AppKit)
extension OpenUIWebRuntime: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeWebView(coordinator: context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) { updateWebView(view, coordinator: context.coordinator) }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        dismantleWebView(view, coordinator: coordinator)
    }
}
#endif

extension PresentationValue {
    var bridgeObject: Any {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .number(let value): value
        case .string(let value): value
        case .array(let values): values.map(\.bridgeObject)
        case .object(let values): values.mapValues(\.bridgeObject)
        }
    }
    static func bridgeValue(_ object: Any) throws -> PresentationValue {
        try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed]))
    }
}
#endif
