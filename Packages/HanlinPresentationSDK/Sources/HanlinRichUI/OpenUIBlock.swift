#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import HanlinPlatformContracts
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
    public let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    private let commitScope: OpenUICommitScope?
    private let validateState: (@MainActor (MessagePresentationSnapshot) throws -> Void)?
    @State private var runtime = OpenUIBridgeModel()
    @Environment(\.openURL) private var inheritedOpenURL

    public init(part: MessageRichPart, state: MessageOpenUIStateStore,
                configuration: OpenUIRendererConfiguration = .bundled,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.part = part; self.state = state; self.configuration = configuration; self.perform = perform
        self.commitScope = nil; self.validateState = nil
    }
    package init(part: MessageRichPart, state: MessageOpenUIStateStore,
                 configuration: OpenUIRendererConfiguration = .bundled,
                 commitScope: OpenUICommitScope, validateState: @escaping @MainActor (MessagePresentationSnapshot) throws -> Void,
                 perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.part = part; self.state = state; self.configuration = configuration; self.perform = perform
        self.commitScope = commitScope; self.validateState = validateState
    }
    public var body: some View {
        if case .openUI(let program, let target) = part.payload,
           part.identity == state.identity, state.profile.renderTargets.contains(target),
           Set(part.catalogVersions).isSubset(of: Set(state.profile.catalogs.map(\.reference))) {
            if configuration.supports(target),
               configuration.policy == .live || (commitScope == nil && validateState == nil) {
                VStack(alignment: .leading, spacing: 8) {
                    if target == .swiftui, let tree = runtime.tree {
                        NativeOpenUINode(value: tree, runtime: runtime, configuration: configuration)
                    }
                    OpenUIWebRuntime(part: part, program: program, target: target,
                        state: state, revision: state.revision, runtime: runtime, configuration: configuration,
                        commitScope: commitScope, validateState: validateState, perform: perform)
                        .id(configuration.resourceDirectory?.standardizedFileURL)
                        .frame(height: target == .react ? max(1, runtime.height) : 1)
                        .opacity(target == .react ? 1 : 0)
                        .accessibilityHidden(target == .swiftui)
                        .allowsHitTesting(target == .react)
                    if let error = runtime.error {
                        Text(error).font(HanlinTypography.caption).hanlinSecondaryForeground().textSelection(.enabled)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hanlin-openui-\(target.rawValue)-\(part.streamOrder)")
                .environment(\.openURL, configuration.policy == .localPreview
                    ? OpenURLAction { _ in .discarded } : inheritedOpenURL)
            } else {
                Text(String(localized: "Preview unavailable", table: "AgentPresentation", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption).hanlinSecondaryForeground().textSelection(.enabled)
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
    var tree: PresentationValue?
    var height: CGFloat = 1
    var error: String? { didSet { commitScope?.refresh() } }
    var nativeInput = OpenUINativeInputState()
    @ObservationIgnored weak var webView: WKWebView?
    @ObservationIgnored private var commandTail: Task<Void, Never>?
    @ObservationIgnored private var commandID: UUID?
    @ObservationIgnored private weak var commitScope: OpenUICommitScope?
    private struct CommitRequest {
        let continuation: CheckedContinuation<Void, any Error>
        let timeout: Task<Void, Never>
    }
    @ObservationIgnored private var commits: [UUID: CommitRequest] = [:]

    var hasPendingInput: Bool { nativeInput.latestEditSequence > nativeInput.acknowledgedEditSequence || error != nil }
    var commitGeneration: Int { nativeInput.generation }
    var isReadyForCommit: Bool { isReady && webView != nil }
    var commitReadinessError: String? { error }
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

    func beginGeneration(initialMount: Bool = false) {
        if !initialMount { commitScope?.invalidatePendingReadiness(OpenUICommitError.replaced) }
        failCommits(OpenUICommitError.replaced)
        nativeInput.beginGeneration()
        tree = nil
        error = nil
        commitScope?.refresh()
    }

    func disconnect(_ view: WKWebView) {
        guard webView === view else { return }
        failCommits(OpenUICommitError.closed)
        commandTail?.cancel()
        webView = nil
        isReady = false
        commitScope?.detach(self)
        commitScope = nil
    }

    func loadingFailed(_ failure: any Error) {
        isReady = false
        error = failure.localizedDescription
        failCommits(failure)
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
        let id = UUID()
        commandID = id
        commandTail = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { completion?(.failure(OpenUICommitError.closed)); return }
            defer { if commandID == id { commandTail = nil; commandID = nil } }
            guard !Task.isCancelled, generation == nativeInput.generation, let webView else {
                completion?(.failure(OpenUICommitError.replaced)); return
            }
            do {
                let result = try await webView.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .page)
                completion?(.success(result ?? NSNull()))
            } catch {
                if generation == nativeInput.generation {
                    self.error = error.localizedDescription; commitScope?.refresh()
                }
                completion?(.failure(error))
            }
        }
    }

    func commitPendingInput(until deadline: ContinuousClock.Instant) async throws {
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
                invoke("return await window.hanlinOpenUI.commit(generation, editSequence)",
                    arguments: ["generation": generation, "editSequence": sequence]) { [weak self] result in
                        guard let self else { return }
                        do {
                            let value = try result.get() as? [String: Any]
                            guard nativeInput.generation == generation,
                                  value?["generation"] as? Int == generation else { throw OpenUICommitError.replaced }
                            guard value?["editSequence"] as? Int == sequence,
                                  nativeInput.latestEditSequence == sequence,
                                  nativeInput.acknowledgedEditSequence >= sequence else { throw OpenUICommitError.changedDuringCommit }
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
    let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeWebView(coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "hanlinOpenUI")
        let view = WKWebView(frame: .zero, configuration: configuration)
        #if canImport(UIKit)
        view.isOpaque = false; view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear; view.scrollView.isScrollEnabled = false
        #else
        view.underPageBackgroundColor = .clear
        #endif
        view.navigationDelegate = coordinator
        runtime.webView = view
        runtime.attach(commitScope, part: part)
        if let directory = self.configuration.resourceDirectory {
            view.loadFileURL(directory.appending(path: "index.html"), allowingReadAccessTo: directory)
        } else { runtime.error = "OpenUI assets are unavailable." }
        return view
    }
    func updateWebView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.parent = self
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
        var lastInput: Data?
        var sourcePart: MessageRichPart?
        var sourceState: ObjectIdentifier?
        var sourcePolicy: OpenUIRendererPolicy?
        var sourceAllowsPreviewAction: Bool?
        var updateSequence = 0
        var pending: [UUID: Task<Void, Never>] = [:]
        init(parent: OpenUIWebRuntime) { self.parent = parent }
        func invalidate(_ view: WKWebView) {
            for task in pending.values { task.cancel() }
            pending.removeAll()
            ready = false
            invalidated = true
            parent.runtime.disconnect(view)
        }

        func update(_ view: WKWebView) {
            guard ready else { return }
            let policyChanged = sourcePolicy != parent.configuration.policy ||
                sourceAllowsPreviewAction != parent.configuration.allowsPreviewAction
            if sourcePart != parent.part || sourceState != ObjectIdentifier(parent.state) || policyChanged {
                let initialMount = sourcePart == nil && sourceState == nil
                if !initialMount && policyChanged {
                    for task in pending.values { task.cancel() }
                }
                sourcePart = parent.part
                sourceState = ObjectIdentifier(parent.state)
                sourcePolicy = parent.configuration.policy
                sourceAllowsPreviewAction = parent.configuration.allowsPreviewAction
                lastInput = nil
                updateSequence = 0
                parent.runtime.beginGeneration(initialMount: initialMount)
            }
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
            parent.runtime.invoke("document.documentElement.dir = input.direction; document.documentElement.lang = input.locale; window.hanlinOpenUI.update(input)",
                arguments: ["input": PresentationValue.object(input).bridgeObject])
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
            guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any],
                  let kind = body["kind"] as? String else { replyHandler(nil, "Invalid bridge message"); return }
            guard !invalidated, ready || kind == "ready" else { replyHandler(nil, "Presentation closed"); return }
            do {
                switch kind {
                case "ready":
                    ready = true
                    if let view = parent.runtime.webView { update(view) }
                    // Queue the first original program/generation before a
                    // waiting Save may freeze its frontier and enqueue an ACK.
                    parent.runtime.isReady = true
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
                    parent.runtime.tree = tree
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
                    let parameters = try PresentationValue.bridgeValue(body).object ?? [:]
                    let action = PresentationAction(identity: parent.part.identity, partID: parent.part.id,
                        name: kind, parameters: parameters)
                    if parent.configuration.policy == .localPreview {
                        try parent.configuration.validatePreviewAction(action)
                    }
                    let id = UUID()
                    let generation = parent.runtime.nativeInput.generation
                    pending[id] = Task { @MainActor [weak self] in
                        guard let self else { replyHandler(nil, "Presentation closed"); return }
                        var performing = false
                        defer {
                            pending.removeValue(forKey: id)
                            if performing { parent.runtime.hostActionCount -= 1 }
                        }
                        do {
                            // Flush sibling fields before entering a host action.
                            // The callback itself must never await this scope.
                            try await parent.commitScope?.commitPendingChanges()
                            try Task.checkCancellation()
                            guard !invalidated, generation == parent.runtime.nativeInput.generation else { throw OpenUICommitError.replaced }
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
                            guard !invalidated, generation == parent.runtime.nativeInput.generation else { throw OpenUICommitError.replaced }
                            replyHandler(result.bridgeObject, nil)
                        } catch { replyHandler(nil, error.localizedDescription) }
                    }
                    return
                default: replyHandler(nil, "Unknown bridge message"); return
                }
                replyHandler(NSNull(), nil)
            } catch { replyHandler(nil, error.localizedDescription) }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            guard !invalidated else { return }
            parent.runtime.loadingFailed(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            guard !invalidated else { return }
            parent.runtime.loadingFailed(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard !invalidated else { return }
            parent.runtime.loadingFailed(OpenUICommitError.closed)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                guard !invalidated, parent.configuration.policy == .live else {
                    decisionHandler(.cancel); return
                }
                let generation = parent.runtime.nativeInput.generation
                let action = PresentationAction(identity: parent.part.identity, partID: parent.part.id,
                    name: "action", parameters: ["event": .object(["type": .string("open_url"), "params": .object(["url": .string(url.absoluteString)])])])
                Task { @MainActor in
                    guard !invalidated, generation == parent.runtime.nativeInput.generation,
                          parent.configuration.policy == .live else { return }
                    do { _ = try await parent.perform(action) }
                    catch {
                        if !invalidated, generation == parent.runtime.nativeInput.generation,
                           parent.configuration.policy == .live { parent.runtime.error = error.localizedDescription }
                    }
                }
                decisionHandler(.cancel)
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
