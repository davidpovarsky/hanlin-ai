#if canImport(SwiftUI) && canImport(UIKit)

import Observation
import SwiftUI
import UIKit
import HanlinPresentationKit

/// Host-owned native model presentation, independent of its tool drawer,
/// SwiftData, provider catalog, and inference runtime.
@MainActor
public protocol HanlinModelPopoverPresentation: AnyObject {
    var isModelPresented: Bool { get }
    var modelPresentationGeneration: Int { get }
    func modelDidDismiss(presentationID: Int)
}

/// Approved fixed model-picker geometry, responsive only to the viewport,
/// not to compact/catalog page changes.
public enum HanlinNativeModelPopoverGeometry {
    public static let preferredSize = CGSize(width:286,height:324)
    public static func size(in viewport: CGSize, preferred: CGSize = preferredSize) -> CGSize {
        guard viewport.width.isFinite, viewport.height.isFinite,
              viewport.width > 0, viewport.height > 0 else { return preferred }
        return CGSize(width:min(preferred.width,max(1,viewport.width-20)),
                      height:min(preferred.height,max(1,viewport.height-28)))
    }
}

/// Optional state for a standalone SDK consumer. The original app instead
/// conforms its existing coordinator; it never creates a parallel owner.
@MainActor @Observable
public final class HanlinNativeModelPopoverState: HanlinModelPopoverPresentation {
    public private(set) var isModelPresented = false
    public private(set) var modelPresentationGeneration = 0

    public init() {}
    public func present() {
        guard !isModelPresented else { return }
        modelPresentationGeneration &+= 1
        isModelPresented = true
    }
    public func dismiss() {
        guard isModelPresented else { return }
        modelPresentationGeneration &+= 1
        isModelPresented = false
    }
    public func toggle() {
        if isModelPresented { dismiss() } else { present() }
    }
    public func modelDidDismiss(presentationID: Int) {
        guard presentationID == modelPresentationGeneration else { return }
        dismiss()
    }
}

/// UIKit owns the system popover morph and its single size transition.
/// The source is a real bar item, as required by Apple's iOS 26 popover morph;
/// an arbitrary hosting view only supplies an anchor, not that transition.
@MainActor
public struct HanlinNativeModelPopover<Source: View, Content: View>: UIViewControllerRepresentable {
    let presentation: any HanlinModelPopoverPresentation
    let presentationID: Int
    let contentSize: CGSize
    let onResizeCompleted: @MainActor (Int, CGSize) -> Void
    let onPresentationChange: (@MainActor (UUID, Bool) -> Void)?
    let source: Source
    let content: Content

    public init(presentation: any HanlinModelPopoverPresentation, presentationID: Int, contentSize: CGSize = HanlinNativeModelPopoverGeometry.preferredSize,
         onResizeCompleted: @escaping @MainActor (Int, CGSize) -> Void,
         onPresentationChange: (@MainActor (UUID, Bool) -> Void)? = nil,
         @ViewBuilder source: () -> Source, @ViewBuilder content: () -> Content) {
        self.presentation = presentation
        self.presentationID = presentationID
        self.contentSize = contentSize
        self.onResizeCompleted = onResizeCompleted
        self.onPresentationChange = onPresentationChange
        self.source = source()
        self.content = content()
    }

    public func makeUIViewController(context: Context) -> HanlinModelPopoverController<Source, Content> {
        HanlinModelPopoverController(
            source: HanlinModelHostedView(content: source, environment: context.environment),
            content: HanlinModelHostedView(content: content, environment: context.environment),
            contentSize: contentSize,
            onPresentationChange: onPresentationChange
        )
    }

    public func updateUIViewController(_ controller: HanlinModelPopoverController<Source, Content>, context: Context) {
        controller.update(
            source: HanlinModelHostedView(content: source, environment: context.environment),
            content: HanlinModelHostedView(content: content, environment: context.environment),
            presentation: presentation, presentationID: presentationID, contentSize: contentSize,
            // Route replacement suppresses SwiftUI animations; UIKit still
            // owns the one popover size animation (except under Reduce Motion).
            animatedResize: !context.environment.accessibilityReduceMotion,
            onResizeCompleted: onResizeCompleted,
            onPresentationChange: onPresentationChange
        )
    }

    public func sizeThatFits(_ proposal: ProposedViewSize,
                     uiViewController: HanlinModelPopoverController<Source, Content>, context: Context) -> CGSize? {
        uiViewController.sourceSize(in: CGSize(width: proposal.width ?? 10_000, height: proposal.height ?? 10_000))
    }

    public static func dismantleUIViewController(_ controller: HanlinModelPopoverController<Source, Content>, coordinator: ()) {
        controller.shutdown()
    }
}

/// Carry the existing catalog context and user choices across the hosting boundary.
struct HanlinModelHostedView<Content: View>: View {
    let content: Content
    let environment: EnvironmentValues

    var body: some View {
        content
            .environment(\.locale, environment.locale)
            .environment(\.layoutDirection, environment.layoutDirection)
            .environment(\.dynamicTypeSize, environment.dynamicTypeSize)
            .environment(\.colorScheme, environment.colorScheme)
            .environment(\.hanlinHostSurface, environment.hanlinHostSurface)
            .environment(\.hanlinChatAppearance, environment.hanlinChatAppearance)
    }
}

/// A single native size authority. SwiftUI fills these bounds instead of
/// animating a second fixed frame against the popover's presentation mask.
@MainActor
final class HanlinModelSizingHost<Content: View>: UIHostingController<HanlinModelHostedView<Content>> {
    var onVisible: (() -> Void)?
    var onDismissed: (() -> Void)?
    var onEscape: (() -> Void)?

    override func accessibilityPerformEscape() -> Bool {
        guard let onEscape else { return super.accessibilityPerformEscape() }
        onEscape()
        return true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // A cancelled interactive dismissal can leave a pending close request.
        onVisible?()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // A covering sheet can hide the picker without dismissing it.
        guard isBeingDismissed || presentingViewController == nil else { return }
        // Let UIKit detach the old presenter before reconciling a rapid reopen.
        Task { @MainActor [weak self] in self?.onDismissed?() }
    }

    private var resizeGeneration = 0
    private var isResizing = false
    private var observedNativeTransition = false
    private var resizeCompletion: (@MainActor () -> Void)?

    init(content: HanlinModelHostedView<Content>) {
        super.init(rootView: content)
        sizingOptions = []
        // UIPopoverPresentationController already keeps its viewport above the
        // keyboard. Applying the keyboard region again inside this small host
        // can reduce the catalog's usable height to zero.
        safeAreaRegions = .container
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(content:)") }

    func resize(to size: CGSize, animated: Bool, completion: @escaping @MainActor () -> Void) {
        resizeCompletion = completion
        guard size != preferredContentSize else {
            if !isResizing { finishResize(resizeGeneration) }
            return
        }
        resizeGeneration &+= 1
        let generation = resizeGeneration
        isResizing = true
        observedNativeTransition = false
        if animated, isViewLoaded, view.window != nil {
            // UIKit animates preferredContentSize changes in a live popover.
            preferredContentSize = size
            presentationController?.containerView?.layoutIfNeeded()
            view.layoutIfNeeded()
            if !observedNativeTransition {
                if let transitionCoordinator {
                    observeResize(transitionCoordinator, generation: generation)
                } else {
                    // An already-clamped size needs no visible transition.
                    finishResize(generation)
                }
            }
        } else {
            UIView.performWithoutAnimation {
                preferredContentSize = size
                viewIfLoaded?.layoutIfNeeded()
            }
            finishResize(generation)
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        if isResizing { observeResize(coordinator, generation: resizeGeneration) }
    }

    private func observeResize(_ coordinator: any UIViewControllerTransitionCoordinator, generation: Int) {
        observedNativeTransition = true
        let registered = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            // Cancellation also settles this resize. Leaving the coordinator
            // waiting would disable All Models until another layout update.
            Task { @MainActor in self?.finishResize(generation) }
        }
        if !registered { finishResize(generation) }
    }

    private func finishResize(_ generation: Int) {
        guard generation == resizeGeneration else { return }
        isResizing = false
        let completion = resizeCompletion
        resizeCompletion = nil
        if let completion {
            // An unchanged/clamped size can finish inside updateUIViewController.
            // Deliver the model mutation after that SwiftUI update, and reject a
            // newer resize that supersedes this queued delivery.
            Task { @MainActor [weak self] in
                guard let self, generation == self.resizeGeneration, !self.isResizing else { return }
                completion()
            }
        }
    }
}

/// The system dismissal region can receive an edge tap without dismissing
/// the bar-item morph. Observe just the presented backdrop, alongside UIKit.
/// Never install a hit-test overlay or forward the event to the composer.
@MainActor
private final class HanlinModelBackdropTap: NSObject, UIGestureRecognizerDelegate {
    private weak var host: UIViewController?
    private let close: () -> Void
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped))

    init(host: UIViewController, container: UIView, close: @escaping () -> Void) {
        self.host = host
        self.close = close
        super.init()
        tap.delegate = self
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        container.addGestureRecognizer(tap)
    }

    func detach() {
        tap.view?.removeGestureRecognizer(tap)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let host, host.presentedViewController == nil, !host.isBeingDismissed,
              let content = host.viewIfLoaded, content.window === touch.window else { return false }
        return !content.bounds.contains(touch.location(in: content))
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    @objc private func tapped() {
        guard let host, !host.isBeingDismissed, host.presentedViewController == nil else { return }
        close()
    }
}

@MainActor
public final class HanlinModelPopoverController<Source: View, Content: View>: UIViewController,
    UIPopoverPresentationControllerDelegate {
    private let sourceHost: UIHostingController<HanlinModelHostedView<Source>>
    private let sourceToolbar = UIToolbar()
    private lazy var sourceItem = UIBarButtonItem(customView: sourceHost.view)
    private lazy var sourceWidthConstraint = sourceHost.view.widthAnchor.constraint(equalToConstant: 28)
    private var content: HanlinModelHostedView<Content>
    private var contentSize: CGSize
    private var popupHost: HanlinModelSizingHost<Content>?
    private var backdropTap: HanlinModelBackdropTap?
    private var onResizeCompleted: (@MainActor (Int, CGSize) -> Void)?
    private let keyboardOwnershipID = UUID()
    private var onPresentationChange: (@MainActor (UUID, Bool) -> Void)?
    private var presentation: (any HanlinModelPopoverPresentation)?
    private var presentedOwner: (any HanlinModelPopoverPresentation)?
    private var requested: Bool {
        guard let presentation else { return false }
        return presentation.isModelPresented && presentation.modelPresentationGeneration == requestID
    }
    private var requestID = 0
    private var presentedID = 0
    // UIKit can call layout/viewDidAppear while unwinding a nested popover.
    // A previously presented generation must never be presented a second time.
    private weak var lastPresentedOwner: (any HanlinModelPopoverPresentation)?
    private var lastPresentedGeneration: Int?
    private var dismissalInFlight = false

    init(source: HanlinModelHostedView<Source>, content: HanlinModelHostedView<Content>, contentSize: CGSize,
         onPresentationChange: (@MainActor (UUID, Bool) -> Void)?) {
        sourceHost = UIHostingController(rootView: source)
        self.content = content
        self.contentSize = contentSize
        self.onPresentationChange = onPresentationChange
        super.init(nibName: nil, bundle: nil)
        // The toolbar custom view receives explicit bounds below. Allowing its
        // intrinsic size to compete with SwiftUI's row proposal leaves stale
        // source-item geometry after narrow-window or keyboard transitions.
        sourceHost.sizingOptions = []
        // This host embeds a toolbar button, not a window root. Its enclosing
        // SwiftUI composer already handles the keyboard and container insets.
        // Applying those regions again made the source hundreds of points tall.
        sourceHost.safeAreaRegions = []
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("Use init(source:content:)") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        addChild(sourceHost)
        sourceHost.view.backgroundColor = .clear
        sourceHost.view.translatesAutoresizingMaskIntoConstraints = false
        sourceHost.view.setContentHuggingPriority(.required, for: .horizontal)
        sourceHost.view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            sourceWidthConstraint,
            sourceHost.view.heightAnchor.constraint(equalToConstant: HanlinMorphStyle.inputControlHitSize)
        ])

        // The shared Hanlin label already draws its own capsule. Suppress
        // the extra native toolbar-item background, but keep the real item
        // as UIKit's popover morph source. No proxy or second zoom.
        sourceItem.sharesBackground = false
        sourceItem.hidesSharedBackground = true
        sourceToolbar.items = [sourceItem]
        sourceToolbar.directionalLayoutMargins = .zero
        sourceToolbar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sourceToolbar)
        NSLayoutConstraint.activate([
            sourceToolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sourceToolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sourceToolbar.topAnchor.constraint(equalTo: view.topAnchor),
            sourceToolbar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        sourceHost.didMove(toParent: self)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        reconcilePresentation()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = max(1, view.bounds.width - HanlinMorphStyle.modelSourceHorizontalInset)
        if abs(sourceWidthConstraint.constant - width) > 0.5 {
            sourceWidthConstraint.constant = width
            sourceToolbar.setNeedsLayout()
        }
        // A request may arrive before the source has its first nonzero bounds.
        if requested, popupHost == nil { reconcilePresentation() }
    }

    func sourceSize(in proposal: CGSize) -> CGSize {
        if proposal.width.isFinite && proposal.width <= 0 {
            return CGSize(width: 0, height: HanlinMorphStyle.inputControlHitSize)
        }
        let horizontalInset = HanlinMorphStyle.modelSourceHorizontalInset
        let width = proposal.width.isFinite && proposal.width > 0 ? proposal.width : 10_000
        let label = sourceHost.sizeThatFits(in: CGSize(
            width: max(1, width - horizontalInset), height: 10_000))
        // Reserve the system bar's hit target inside the composer. Measuring
        // just the 28pt label clips the native glass and its source geometry.
        let labelWidth = label.width.isFinite ? max(0, label.width) : 0
        return CGSize(width: min(width, max(44, labelWidth + horizontalInset)),
                      height: HanlinMorphStyle.inputControlHitSize)
    }

    func update(source: HanlinModelHostedView<Source>, content: HanlinModelHostedView<Content>,
                presentation: any HanlinModelPopoverPresentation, presentationID: Int, contentSize: CGSize,
                animatedResize: Bool, onResizeCompleted: @escaping @MainActor (Int, CGSize) -> Void,
                onPresentationChange: (@MainActor (UUID, Bool) -> Void)?) {
        sourceHost.rootView = source
        sourceHost.view.setNeedsLayout()
        self.content = content
        self.contentSize = contentSize
        self.onResizeCompleted = onResizeCompleted
        self.onPresentationChange = onPresentationChange
        self.presentation = presentation
        // Bind the real source after every SwiftUI hosting handoff. A background
        // probe can still belong to the compact editor during modal presentation.
        if let thinking = presentation as? HanlinThinkingOverlayController {
            thinking.sourceItemView = sourceHost.view
            thinking.activePresenter = self
        }
        requestID = presentationID
        if requested, presentedOwner === presentation, presentedID == requestID {
            if let host = popupHost, !dismissalInFlight, !host.isBeingDismissed {
                host.rootView = content
                let generation = presentedID
                host.resize(to: contentSize, animated: animatedResize) { [weak self, weak host] in
                    guard let self, let host, self.popupHost === host,
                          self.requested, self.requestID == generation else { return }
                    self.onResizeCompleted?(generation, contentSize)
                }
            }
        }
        reconcilePresentation()
    }

    private func reconcilePresentation() {
        if let popupHost {
            guard !requested || presentedOwner !== presentation || requestID != presentedID else { return }
            guard !dismissalInFlight, !popupHost.isBeingPresented, !popupHost.isBeingDismissed else { return }
            dismissalInFlight = true
            popupHost.dismiss(animated: true) { [weak self, weak popupHost] in
                guard let self, let popupHost else { return }
                self.didDismiss(popupHost)
            }
            return
        }
        guard requested, !dismissalInFlight,
              lastPresentedOwner !== presentation || lastPresentedGeneration != requestID,
              isViewLoaded, view.window != nil,
              sourceHost.view.window != nil,
              sourceToolbar.bounds.width.isFinite, sourceToolbar.bounds.height.isFinite,
              sourceToolbar.bounds.width > 0, sourceToolbar.bounds.height > 0,
              presentedViewController == nil else { return }
        #if targetEnvironment(simulator)
        hanlinThinkingTrace("present \(String(describing: type(of: presentation))) \(requestID) anchor \(sourceHost.view.convert(sourceHost.view.bounds, to: view.window)) controller \(ObjectIdentifier(self))")
        #endif
        let host = HanlinModelSizingHost(content: content)
        host.modalPresentationStyle = .popover
        host.view.backgroundColor = .clear
        host.view.clipsToBounds = true
        host.resize(to: contentSize, animated: false) {}
        guard let presentation, let popover = host.popoverPresentationController else { return }
        // Apple's documented popover morph is sourceItem = barButtonItem.
        // navigationTransition(.zoom) is for stacks/sheets, not this popover.
        popover.sourceItem = sourceItem
        popover.permittedArrowDirections = .down
        // Let UIKit consume outside taps, including taps over the source. Passing
        // that tap through could toggle a freshly dismissed picker open again.
        popover.passthroughViews = []
        popover.delegate = self
        #if targetEnvironment(simulator)
        NSLog("HanlinPopover present owner=%@ generation=%d", String(describing: type(of: presentation)), requestID)
        #endif
        lastPresentedOwner = presentation
        lastPresentedGeneration = requestID
        presentedOwner = presentation
        presentedID = requestID
        popupHost = host
        let generation = presentedID
        host.onEscape = { [weak presentation] in presentation?.modelDidDismiss(presentationID: generation) }
        host.onVisible = { [weak self] in self?.reconcilePresentation() }
        host.onDismissed = { [weak self, weak host] in
            guard let self, let host else { return }
            self.didDismiss(host)
        }
        // A hosted button may close the coordinator while SwiftUI is resizing
        // or replacing the source. Observe this generation directly so dismissal
        // never depends on another representable update or resize completion.
        _ = withObservationTracking {
            presentation.modelPresentationGeneration
        } onChange: { [weak self] in
            Task { @MainActor in self?.reconcilePresentation() }
        }
        // Keep the source workspace keyboard-adjusted when focus moves from
        // its editor into this popover's native search. This ends after the
        // native dismissal, not when a SwiftUI request first changes to false.
        onPresentationChange?(keyboardOwnershipID, true)
        present(host, animated: true) { [weak self, weak host] in
            guard let host else { return }
            #if targetEnvironment(simulator)
            hanlinThinkingTrace("didPresent \(generation) \(host.view.convert(host.view.bounds, to: host.view.window))")
            #endif
            // The source can be dismantled while UIKit is still presenting.
            guard let self, self.popupHost === host else {
                if !host.isBeingDismissed { host.dismiss(animated: false) }
                return
            }
            if let container = host.presentationController?.containerView {
                self.backdropTap = HanlinModelBackdropTap(host: host, container: container) { [weak presentation] in
                    presentation?.modelDidDismiss(presentationID: generation)
                }
            }
            self.reconcilePresentation()
        }
    }

    public func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle { .none }

    public func presentationControllerWillDismiss(_ presentationController: UIPresentationController) {
        guard let host = popupHost, presentationController.presentedViewController === host else { return }
        dismissalInFlight = true
        host.transitionCoordinator?.notifyWhenInteractionChanges { [weak self, weak host] context in
            guard context.isCancelled, let self, let host, self.popupHost === host else { return }
            self.dismissalInFlight = false
        }
    }

    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard let host = popupHost, presentationController.presentedViewController === host else { return }
        didDismiss(host)
    }

    private func didDismiss(_ host: HanlinModelSizingHost<Content>) {
        guard popupHost === host else { return }
        backdropTap?.detach()
        backdropTap = nil
        let owner = presentedOwner
        let generation = presentedID
        #if targetEnvironment(simulator)
        hanlinThinkingTrace("didDismiss \(generation) \(ObjectIdentifier(self))")
        #endif
        dismissalInFlight = true
        owner?.modelDidDismiss(presentationID: generation)
        popupHost = nil
        presentedOwner = nil
        dismissalInFlight = false
        onPresentationChange?(keyboardOwnershipID, false)
        reconcilePresentation()
    }

    func shutdown() {
        #if targetEnvironment(simulator)
        hanlinThinkingTrace("shutdown \(ObjectIdentifier(self)) open \(popupHost != nil)")
        #endif
        if let owner = presentation as? HanlinThinkingOverlayController, owner.activePresenter === self {
            owner.activePresenter = nil
            owner.sourceItemView = nil
            owner.dismiss(reduceMotion: true)
        }
        backdropTap?.detach()
        backdropTap = nil
        presentation = nil
        presentedOwner = nil
        onPresentationChange?(keyboardOwnershipID, false)
        onPresentationChange = nil
        popupHost?.dismiss(animated: false)
        popupHost = nil
    }
}


extension HanlinModelPopoverController: HanlinThinkingPresenter {
    // The expanded editor hosts the toolbar out-of-tree. The active source
    // handles the tap directly, without waiting for a chat-host body update.
    func updateThinkingPresentation(_ owner: HanlinThinkingOverlayController) {
        guard presentation === owner, owner.activePresenter === self else { return }
        requestID = owner.modelPresentationGeneration
        #if targetEnvironment(simulator)
        hanlinThinkingTrace("active \(ObjectIdentifier(self)) loaded \(isViewLoaded) window \(view.window != nil) source \(sourceHost.view.window != nil) bounds \(sourceToolbar.bounds) busy \(dismissalInFlight) covering \(presentedViewController != nil)")
        #endif
        reconcilePresentation()
    }
}
#endif
