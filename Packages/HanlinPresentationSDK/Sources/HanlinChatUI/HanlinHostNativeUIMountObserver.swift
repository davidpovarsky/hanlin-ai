import SwiftUI
import HanlinHostContracts

#if canImport(UIKit)
import UIKit
public typealias HanlinHostNativeUIWindow = UIWindow
#elseif canImport(AppKit)
import AppKit
public typealias HanlinHostNativeUIWindow = NSWindow
#endif

/// Observes the ORIGINAL host view's actual window attachment. Place it in that
/// view's background; it renders no substitute UI and starts no tool call.
/// The host supplies its live authority and exact scene-to-window association.
/// This observation is not proof of consent, visible content or a committed effect.
@MainActor
public struct HanlinHostNativeUIMountObserver: View {
    @Environment(\.scenePhase) private var scenePhase
    private let configuration: HanlinHostNativeUIMountConfiguration

    public init(
        request: HanlinHostNativeUIRequest,
        currentContext: @escaping @MainActor () -> HanlinHostContext,
        isExpectedWindow: @escaping @MainActor (HanlinHostNativeUIWindow) -> Bool,
        validateLiveAuthority: @escaping @MainActor (HanlinHostNativeUIRequest) throws -> Void,
        onMounted: @escaping @MainActor (HanlinHostNativeUIMount) -> Void,
        onUnmounted: @escaping @MainActor (HanlinHostNativeUIRequest) -> Void,
        onRejected: @escaping @MainActor (HanlinHostNativeUIRequest, HanlinHostError) -> Void
    ) {
        configuration = .init(request: request, currentContext: currentContext,
            isExpectedWindow: isExpectedWindow, validateLiveAuthority: validateLiveAuthority,
            onMounted: onMounted, onUnmounted: onUnmounted, onRejected: onRejected)
    }

    public var body: some View {
        HanlinHostNativeUIWindowProbe(configuration: configuration, phase: scenePhase)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

@MainActor
struct HanlinHostNativeUIMountConfiguration {
    let request: HanlinHostNativeUIRequest
    let currentContext: @MainActor () -> HanlinHostContext
    let isExpectedWindow: @MainActor (HanlinHostNativeUIWindow) -> Bool
    let validateLiveAuthority: @MainActor (HanlinHostNativeUIRequest) throws -> Void
    let onMounted: @MainActor (HanlinHostNativeUIMount) -> Void
    let onUnmounted: @MainActor (HanlinHostNativeUIRequest) -> Void
    let onRejected: @MainActor (HanlinHostNativeUIRequest, HanlinHostError) -> Void
}

/// Window-observation bookkeeping only. The original host owns presentation,
/// cancellation, once-only result delivery and every business/credential effect.
@MainActor
final class HanlinHostNativeUIMountTracker {
    private var pending: Task<Void, Never>?
    private var generation = 0
    private var dismantled = false
    private var mounted: (configuration: HanlinHostNativeUIMountConfiguration, window: ObjectIdentifier)?
    private var rejected: (resultID: UUID, error: HanlinHostError)?

    func update(_ configuration: HanlinHostNativeUIMountConfiguration, window: HanlinHostNativeUIWindow?) {
        guard !dismantled else { return }
        pending?.cancel()
        generation &+= 1
        let expectedGeneration = generation
        pending = Task { @MainActor [weak self, weak window] in
            guard let self, !self.dismantled, !Task.isCancelled, self.generation == expectedGeneration else { return }
            self.reconcile(configuration, window: window, generation: expectedGeneration)
        }
    }

    private func reconcile(_ configuration: HanlinHostNativeUIMountConfiguration,
                           window: HanlinHostNativeUIWindow?, generation expectedGeneration: Int) {
        let resultID = configuration.request.invocation.resultID
        let identity = window.map(ObjectIdentifier.init)
        if let mounted, mounted.window != identity || !mounted.configuration.request.matches(configuration.request) {
            self.mounted = nil
            mounted.configuration.onUnmounted(mounted.configuration.request)
        }
        guard !dismantled, !Task.isCancelled, generation == expectedGeneration else { return }
        guard let window else { rejected = nil; return }
        guard Self.isPresented(window) else { unmount(); return }
        do {
            guard configuration.isExpectedWindow(window) else { throw HanlinHostError.staleContext }
            try configuration.request.validate(currentContext: configuration.currentContext())
            try configuration.validateLiveAuthority(configuration.request)
            // The host callback above may synchronously revoke/change scope.
            guard !Task.isCancelled, generation == expectedGeneration else { return }
            guard Self.isPresented(window), configuration.isExpectedWindow(window) else {
                throw HanlinHostError.staleContext
            }
            let receipt = try HanlinHostNativeUIMount(presented: configuration.request,
                                                      currentContext: configuration.currentContext())
            guard !dismantled, !Task.isCancelled, generation == expectedGeneration else { return }
            rejected = nil
            guard mounted == nil else { return }
            mounted = (configuration, ObjectIdentifier(window))
            configuration.onMounted(receipt)
        } catch {
            guard !dismantled, !Task.isCancelled, generation == expectedGeneration else { return }
            if let mounted {
                self.mounted = nil
                mounted.configuration.onUnmounted(mounted.configuration.request)
            }
            guard !dismantled, !Task.isCancelled, generation == expectedGeneration else { return }
            // Do not forward host error descriptions, which may contain sensitive context.
            let reason = (error as? HanlinHostError) ?? .denied
            guard rejected?.resultID != resultID || rejected?.error != reason else { return }
            rejected = (resultID, reason)
            configuration.onRejected(configuration.request, reason)
        }
    }

    private static func isPresented(_ window: HanlinHostNativeUIWindow) -> Bool {
        #if canImport(UIKit)
        !window.isHidden && window.windowScene?.activationState == .foregroundActive
        #elseif canImport(AppKit)
        window.isVisible
        #endif
    }

    private func unmount() {
        guard let mounted else { return }
        self.mounted = nil
        mounted.configuration.onUnmounted(mounted.configuration.request)
    }

    /// SwiftUI removes the representable before destroying its native probe.
    func dismantle() {
        guard !dismantled else { return }
        dismantled = true
        pending?.cancel()
        generation &+= 1
        guard let mounted else { return }
        self.mounted = nil
        Task { @MainActor in mounted.configuration.onUnmounted(mounted.configuration.request) }
    }
}

#if canImport(UIKit)
@MainActor
private struct HanlinHostNativeUIWindowProbe: UIViewRepresentable {
    let configuration: HanlinHostNativeUIMountConfiguration
    let phase: ScenePhase
    func makeUIView(context: Context) -> HanlinHostNativeUIProbeView { .init(configuration: configuration) }
    func updateUIView(_ view: HanlinHostNativeUIProbeView, context: Context) { view.configure(configuration) }
    static func dismantleUIView(_ view: HanlinHostNativeUIProbeView, coordinator: ()) { view.tracker.dismantle() }
}

@MainActor
final class HanlinHostNativeUIProbeView: UIView {
    let tracker = HanlinHostNativeUIMountTracker()
    private var configuration: HanlinHostNativeUIMountConfiguration
    init(configuration: HanlinHostNativeUIMountConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        NotificationCenter.default.addObserver(self, selector: #selector(windowChanged),
            name: UIWindow.didBecomeVisibleNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowChanged),
            name: UIWindow.didBecomeHiddenNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowChanged),
            name: UIScene.didActivateNotification, object: nil)
    }
    required init?(coder: NSCoder) { return nil }
    deinit { NotificationCenter.default.removeObserver(self) }
    func configure(_ configuration: HanlinHostNativeUIMountConfiguration) {
        self.configuration = configuration
        tracker.update(configuration, window: window)
    }
    override func didMoveToWindow() { super.didMoveToWindow(); windowChanged() }
    @objc private func windowChanged() { tracker.update(configuration, window: window) }
}
#elseif canImport(AppKit)
@MainActor
private struct HanlinHostNativeUIWindowProbe: NSViewRepresentable {
    let configuration: HanlinHostNativeUIMountConfiguration
    let phase: ScenePhase
    func makeNSView(context: Context) -> HanlinHostNativeUIProbeView { .init(configuration: configuration) }
    func updateNSView(_ view: HanlinHostNativeUIProbeView, context: Context) { view.configure(configuration) }
    static func dismantleNSView(_ view: HanlinHostNativeUIProbeView, coordinator: ()) { view.tracker.dismantle() }
}

@MainActor
final class HanlinHostNativeUIProbeView: NSView {
    let tracker = HanlinHostNativeUIMountTracker()
    private var configuration: HanlinHostNativeUIMountConfiguration
    init(configuration: HanlinHostNativeUIMountConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        NotificationCenter.default.addObserver(self, selector: #selector(windowChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    }
    required init?(coder: NSCoder) { return nil }
    deinit { NotificationCenter.default.removeObserver(self) }
    func configure(_ configuration: HanlinHostNativeUIMountConfiguration) {
        self.configuration = configuration
        tracker.update(configuration, window: window)
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); windowChanged() }
    @objc private func windowChanged() { tracker.update(configuration, window: window) }
}
#endif
