import HanlinLocalization
import SwiftUI
import UIKit

extension EnvironmentValues {
    @Entry var hanlinSidebarProgress: CGFloat = 0
}

private enum HanlinSidebarRevealTransactionKey: TransactionKey {
    static let defaultValue = false

    static func removeRevealAnimation(_ transaction: inout Transaction) {
        if transaction[Self.self] {
            transaction.animation = nil
        }
    }
}

/// The approved sidebar reference contributes motion only. The caller keeps
/// ownership of Hanlin's real history, navigation stack, and persistent composer.
@MainActor
struct HanlinSidebarReveal<Sidebar: View, Content: View>: View {
    @Binding var isPresented: Bool
    let reservesBackGesture: Bool
    let aboveDockedKeyboard: Bool
    let onPrimaryBack: (() -> Void)?
    let isEnabled: Binding<Bool>
    private var enabled: Bool { isEnabled.wrappedValue }
    let sidebar: (CGFloat) -> Sidebar
    let content: (EdgeInsets) -> Content

    init(isPresented: Binding<Bool>, reservesBackGesture: Bool, aboveDockedKeyboard: Bool = false,
         onPrimaryBack: (() -> Void)? = nil, isEnabled: Binding<Bool> = .constant(true),
         @ViewBuilder sidebar: @escaping (CGFloat) -> Sidebar,
         @ViewBuilder content: @escaping (EdgeInsets) -> Content) {
        _isPresented = isPresented
        self.reservesBackGesture = reservesBackGesture
        self.aboveDockedKeyboard = aboveDockedKeyboard
        self.onPrimaryBack = onPrimaryBack
        self.isEnabled = isEnabled
        self.sidebar = sidebar
        self.content = content
    }

    @Environment(\.layoutDirection) private var contentDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var translation: CGFloat = 0

    private var settlingAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)
    }

    var body: some View {
        // Measure before extending the painted layers under the system bars.
        // The foreground composer is a sibling of the navigation controller
        // and cannot rely on that controller to protect its bottom controls.
        GeometryReader { viewport in
            // The workspace has already removed the docked keyboard overlap.
            // Its lower edge is then above both keyboard and home indicator.
            // Reapplying the reported bottom inset can collapse the navigation
            // hit region to a few points while the editor has focus.
            surface(insets: viewport.safeAreaInsets,
                    bottomInset: aboveDockedKeyboard ? 0 : viewport.safeAreaInsets.bottom)
                .ignoresSafeArea(.container, edges: aboveDockedKeyboard ? [.top, .horizontal] : .all)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(enabled ? "hanlin-sidebar-reveal" : "hanlin-wide-workspace-surface")
        #if targetEnvironment(simulator)
        .onAppear {
            if enabled && HanlinHistoryRevealReadback.isEnabled {
                HanlinHistoryRevealReadback.recordArmed(isPresented: isPresented)
            }
        }
        #endif
    }

    private func surface(insets: EdgeInsets, bottomInset: CGFloat) -> some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let sidebarWidth = min(310, width * 0.78)
            let direction = HanlinSidebarDragPolicy.openingSign(for: contentDirection)
            let physicalLeading: Alignment = direction > 0 ? .leading : .trailing
            let presented = enabled && isPresented
            let progress = enabled ? HanlinSidebarDragPolicy.progress(
                isPresented: presented, translation: translation, width: sidebarWidth) : 0
            #if targetEnvironment(simulator)
            let readbackEnabled = enabled && HanlinHistoryRevealReadback.isEnabled
            let viewportMinX = readbackEnabled ? geometry.frame(in: .global).minX : 0
            #endif

            ZStack(alignment: physicalLeading) {
                // Keep the conversation mounted, but detach the inactive native
                // sidebar. A retained NavigationStack can leave its UIKit bar in
                // front of live chat controls even when its SwiftUI subtree is
                // disabled. The removal transition completes the closing motion.
                if presented || progress > 0 {
                    // Build the native stack only while History participates in the reveal.
                    sidebar(bottomInset)
                        .environment(\.hanlinSidebarProgress, progress)
                        .transaction(HanlinSidebarRevealTransactionKey.removeRevealAnimation)
                        .environment(\.layoutDirection, contentDirection)
                        .frame(width: sidebarWidth, height: geometry.size.height)
                        .accessibilityElement(children: .contain)
                        .contentShape(Rectangle())
                        .scaleEffect(reduceMotion ? 1 : 0.86 + 0.14 * progress,
                                     anchor: UnitPoint(x: direction > 0 ? 1 : 0, y: 0.5))
                        .offset(x: reduceMotion ? 0 : direction * 22 * (1 - progress))
                        .opacity(reduceMotion ? 1 : 0.72 + 0.28 * progress)
                        .disabled(!presented)
                        .allowsHitTesting(presented)
                        .accessibilityHidden(!presented)
                        .zIndex(0)
                        .transition(reduceMotion ? .identity : .opacity)
                }

                ZStack {
                    foregroundContent(insets: insets, bottomInset: bottomInset,
                                      accessibilityHidden: presented)
                        .environment(\.hanlinSidebarProgress, progress)
                        .transaction(HanlinSidebarRevealTransactionKey.removeRevealAnimation)
                }
                .frame(width: width, height: geometry.size.height)
                .background(Color(uiColor: .systemBackground))
                // Native navigation controls behind the retained workspace must
                // share its explicit front-to-back interaction boundary.
                .accessibilityElement(children: .contain)
                // Hide the retained foreground container with its content
                // while the sidebar owns accessibility.
                .accessibilityHidden(presented)
                .contentShape(Rectangle())
                .clipShape(RoundedRectangle(cornerRadius: 20 * progress, style: .continuous))
                .shadow(color: .black.opacity(reduceMotion ? 0 : 0.13 * progress),
                        radius: 18, x: -4 * direction)
                #if targetEnvironment(simulator)
                .modifier(HanlinHistoryRevealEdgeReadback(enabled: readbackEnabled, presented: presented,
                    viewportMinX: viewportMinX, sidebarWidth: sidebarWidth, direction: direction))
                #endif
                .offset(x: direction * sidebarWidth * progress)
                .zIndex(1)
                // History owns interaction while the retained chat is shifted.
                // Disable its complete native hosting surface, not only its
                // SwiftUI content; dismiss through the exposed strip below.
                .allowsHitTesting(!presented)

                if presented {
                    Color.clear
                        .frame(width: max(0, width - sidebarWidth * progress), height: geometry.size.height)
                        .contentShape(Rectangle())
                        .onTapGesture { settle(presented: false) }
                        .offset(x: direction * sidebarWidth * progress)
                        .zIndex(2)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: width, height: geometry.size.height, alignment: physicalLeading)
            .contentShape(Rectangle())
            .clipped()
            // Resolve physical offsets exactly once. The physical leading edge
            // above follows the language; product subtrees keep native RTL/LTR.
            .gesture(HanlinSidebarPan(
                configuration: .init(
                    isEnabled: enabled && scenePhase == .active,
                    isPresented: presented,
                    reservesBackGesture: reservesBackGesture,
                    contentDirection: contentDirection,
                    size: CGSize(width: width, height: geometry.size.height),
                    sidebarWidth: sidebarWidth,
                    hasPrimaryBack: enabled && onPrimaryBack != nil),
                onPrimaryBack: onPrimaryBack,
                onChanged: { delta in
                    guard enabled else { return }
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { translation = delta }
                },
                onEnded: { delta, velocity, cancelled in
                    guard enabled else { return }
                    settle(presented: HanlinSidebarDragPolicy.destination(
                        isPresented: isPresented, translation: delta,
                        velocity: velocity, width: sidebarWidth, cancelled: cancelled))
                }))
            .environment(\.layoutDirection, .leftToRight)
            // Mark the show/hide transaction on the retained container, so the
            // newly mounted History content can also drop the inherited spring.
            .transaction(value: presented) { transaction in
                transaction[HanlinSidebarRevealTransactionKey.self] = true
                #if targetEnvironment(simulator)
                if readbackEnabled && presented && HanlinHistoryRevealReadback.claimCompletion() {
                    transaction.addAnimationCompletion(criteria: .removed) {
                        Task { @MainActor in HanlinHistoryRevealReadback.recordCompletion() }
                    }
                }
                #endif
            }
            .animation(settlingAnimation, value: isPresented)
            .onChange(of: geometry.size.width) { _, _ in resetTranslation() }
            .onChange(of: contentDirection) { _, _ in resetTranslation() }
            .onChange(of: enabled) { _, _ in resetTranslation() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { resetTranslation() }
            }
            .onChange(of: isPresented) { _, open in
                #if targetEnvironment(simulator)
                if readbackEnabled { HanlinHistoryRevealReadback.recordBinding(open) }
                #endif
                translation = 0
            }
        }
        // The window owns the backdrop. Neither list scrolling nor the sidebar's
        // scale, translation and fade can uncover a different color at a corner.
        .background(Color.hanlinHLSidebarBackground.ignoresSafeArea(.container))
    }

    @ViewBuilder
    private func foregroundContent(insets: EdgeInsets, bottomInset: CGFloat,
                                   accessibilityHidden: Bool) -> some View {
        let original = content(insets)
            .padding(.bottom, bottomInset)
            .environment(\.layoutDirection, contentDirection)
            .disabled(accessibilityHidden)
            .allowsHitTesting(!accessibilityHidden)
            .accessibilityHidden(accessibilityHidden)
        if UIDevice.current.userInterfaceIdiom == .pad {
            // This host remains the same in wide and compact layouts, including
            // while History is closed. Opening History never recreates the
            // navigation stack, native editor, or their original state owners.
            HanlinSidebarForegroundHost(accessibilityHidden: accessibilityHidden) {
                original
            }
        } else {
            original
        }
    }

    private func settle(presented: Bool) {
        withAnimation(settlingAnimation) {
            translation = 0
            isPresented = presented
        }
    }

    private func resetTranslation() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { translation = 0 }
    }
}

#if targetEnvironment(simulator)
private struct HanlinHistoryRevealEdgeReadback: ViewModifier {
    let enabled: Bool
    let presented: Bool
    let viewportMinX: CGFloat
    let sidebarWidth: CGFloat
    let direction: CGFloat

    func body(content: Content) -> some View {
        if enabled {
            // The observer sits inside the animated offset to include it in the conversion.
            content.onGeometryChange(for: CGFloat.self) { foreground in
                direction * (foreground.frame(in: .global).minX - viewportMinX) / sidebarWidth
            } action: { measuredProgress in
                if presented { HanlinHistoryRevealReadback.recordProgress(measuredProgress) }
            }
        } else {
            content
        }
    }
}

/// One bounded readback per AX5 iPhone fixture launch.
@MainActor
enum HanlinHistoryRevealReadback {
    static let isEnabled = {
        let process = ProcessInfo.processInfo
        return UIDevice.current.userInterfaceIdiom == .phone
            && process.environment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] == "1"
            && zip(process.arguments, process.arguments.dropFirst()).contains { argument, value in
                argument == "-UIPreferredContentSizeCategoryName"
                    && value == "UICTContentSizeCategoryAccessibilityXXXL"
            }
    }()

    private static var emitted: Set<String> = []
    private static var completionClaimed = false
    private static var latestProgress: CGFloat?

    static func recordArmed(isPresented: Bool) {
        publish("armed", "presented=\(isPresented)")
    }

    static func recordBinding(_ open: Bool) {
        if open {
            publish("binding-opened")
        } else if emitted.contains("binding-opened") {
            publish("binding-closed")
        }
    }

    static func recordProgress(_ measuredProgress: CGFloat) {
        guard measuredProgress.isFinite, measuredProgress > 0.005,
              !emitted.contains("binding-closed") else { return }
        latestProgress = measuredProgress
        let detail = String(format: "progress=%.3f", Double(measuredProgress))
        publish("first-edge", detail)
        if abs(measuredProgress - 1) < 0.005 { publish("target-edge", detail) }
    }

    static func claimCompletion() -> Bool {
        guard !completionClaimed else { return false }
        completionClaimed = true
        return true
    }

    static func recordCompletion() {
        let value = latestProgress.map { String(format: "%.3f", Double($0)) } ?? "unobserved"
        publish("transaction-complete", "latestMeasuredProgress=\(value)")
    }

    static func recordFooterAttachment(identifier: String) {
        publish("attached-\(identifier)")
    }

    private static func publish(_ event: String, _ detail: String = "") {
        guard emitted.insert(event).inserted else { return }
        NSLog("HANLIN_HISTORY_REVEAL_READBACK %@ %@", event, detail)
    }
}
#endif

/// Only the explicitly owned foreground host participates in native split
/// chrome reconciliation. History's separate host is never searched or adopted.
@MainActor
protocol HanlinSidebarForegroundNavigationOwner: AnyObject {
    var sidebarForegroundNavigationControllers: [UINavigationController] { get }
    var sidebarForegroundDidLayout: (() -> Void)? { get set }
}

/// SwiftUI's hidden modifier can leave bridged navigation and composer elements
/// in the accessibility tree. The foreground's native root owns that boundary;
/// History and its original footer remain outside it.
private struct HanlinSidebarForegroundHost<Content: View>: UIViewControllerRepresentable {
    let accessibilityHidden: Bool
    let content: Content

    init(accessibilityHidden: Bool, @ViewBuilder content: () -> Content) {
        self.accessibilityHidden = accessibilityHidden
        self.content = content()
    }

    struct HostedContent: View {
        let content: Content
        let environment: EnvironmentValues

        var body: some View {
            content.environment(\.self, environment)
        }
    }

    @MainActor
    final class Controller: UIHostingController<HostedContent>, HanlinSidebarForegroundNavigationOwner {
        private var hidesForegroundFromAccessibility = false
        var sidebarForegroundDidLayout: (() -> Void)?

        var sidebarForegroundNavigationControllers: [UINavigationController] {
            children.compactMap { $0 as? UINavigationController }
        }

        func setForegroundAccessibilityHidden(_ hidden: Bool) {
            hidesForegroundFromAccessibility = hidden
            reconcileAccessibilityVisibility()
        }

        private func reconcileAccessibilityVisibility() {
            guard let view = viewIfLoaded,
                  view.accessibilityElementsHidden != hidesForegroundFromAccessibility else { return }
            view.accessibilityElementsHidden = hidesForegroundFromAccessibility
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            reconcileAccessibilityVisibility()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            // A full-screen destination preserves History's state. Reconcile
            // that same state on return instead of unconditionally unhiding it.
            reconcileAccessibilityVisibility()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            reconcileAccessibilityVisibility()
            sidebarForegroundDidLayout?()
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller(rootView: HostedContent(content: content, environment: context.environment))
        // The original outer workspace already owns container and keyboard
        // avoidance. This extra native boundary must not add another inset.
        controller.safeAreaRegions = []
        controller.setForegroundAccessibilityHidden(accessibilityHidden)
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        withTransaction(context.transaction) {
            controller.rootView = HostedContent(content: content, environment: context.environment)
        }
        controller.setForegroundAccessibilityHidden(accessibilityHidden)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: Controller,
                     context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.sidebarForegroundDidLayout = nil
    }
}

enum HanlinSidebarDragPolicy {
    static func openingSign(for direction: LayoutDirection) -> CGFloat {
        direction == .rightToLeft ? -1 : 1
    }

    static func progress(isPresented: Bool, translation: CGFloat, width: CGFloat) -> CGFloat {
        guard width.isFinite, width > 0, translation.isFinite else { return isPresented ? 1 : 0 }
        return min(1, max(0, (isPresented ? 1 : 0) + translation / width))
    }

    static func destination(isPresented: Bool, translation: CGFloat, velocity: CGFloat,
                            width: CGFloat, cancelled: Bool) -> Bool {
        guard !cancelled, width.isFinite, width > 0,
              translation.isFinite, velocity.isFinite else { return isPresented }
        let projected = (isPresented ? width : 0) + translation + velocity * 0.15
        return projected > width * 0.5
    }
}

/// UIKit performs axis arbitration before recognition, while SwiftUI owns the
/// recognizer's lifetime and view scope. Nothing is installed on a shared window.
@MainActor
struct HanlinSidebarPan: UIGestureRecognizerRepresentable {
    @MainActor
    struct Configuration {
        var isEnabled: Bool
        var isPresented: Bool
        var reservesBackGesture: Bool
        var contentDirection: LayoutDirection
        var size: CGSize
        var sidebarWidth: CGFloat
        var hasPrimaryBack = false

        var openingSign: CGFloat {
            HanlinSidebarDragPolicy.openingSign(for: contentDirection)
        }

        func containsSidebar(_ point: CGPoint) -> Bool {
            isPresented && (openingSign > 0
                ? point.x < sidebarWidth
                : point.x > size.width - sidebarWidth)
        }

        // The drawer already waits for the native edge recognizer to fail.
        // When a hidden-chevron destination declines that gesture, the edge
        // must still return to Home, never open the drawer or drop the drag.
        func acceptsPrimaryBack(at point: CGPoint, velocity: CGPoint) -> Bool {
            guard hasPrimaryBack, reservesBackGesture, !isPresented, isEnabled,
                  CGRect(origin: .zero, size: size).contains(point) else { return false }
            let distance = openingSign > 0 ? point.x : size.width - point.x
            return distance < 32 && velocity.x * openingSign > abs(velocity.y) * 1.3
        }

        func completesPrimaryBack(translation: CGFloat, velocity: CGFloat) -> Bool {
            guard hasPrimaryBack, !isPresented, isEnabled, translation > 0, velocity >= 0,
                  size.width > 0 else { return false }
            return translation + velocity * 0.15 > size.width * 0.5
        }

        func acceptsStart(at point: CGPoint, velocity: CGPoint) -> Bool {
            let openingVelocity = velocity.x * openingSign
            guard isEnabled, CGRect(origin: .zero, size: size).contains(point),
                  abs(velocity.x) > abs(velocity.y) * 1.3,
                  isPresented ? openingVelocity < 0 : openingVelocity > 0 else { return false }
            if !isPresented && reservesBackGesture {
                let distanceFromBackEdge = contentDirection == .leftToRight
                    ? point.x : size.width - point.x
                if distanceFromBackEdge < 32 { return false }
            }
            return true
        }
    }

    let configuration: Configuration
    let onPrimaryBack: (() -> Void)?
    let onChanged: @MainActor (CGFloat) -> Void
    let onEnded: @MainActor (CGFloat, CGFloat, Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(configuration: configuration, converter: converter)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.cancelsTouchesInView = true
        recognizer.delegate = context.coordinator
        recognizer.isEnabled = configuration.isEnabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.configuration = configuration
        // Refresh on every update, including reactivation in the same window.
        recognizer.isEnabled = configuration.isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let direction = configuration.openingSign
        // UIKit window vectors are physical in both languages. SwiftUI's
        // local vectors may already have mirrored X in an RTL application.
        // Apply the reveal direction exactly once, including admission below.
        let delta = recognizer.translation(in: nil).x * direction
        if context.coordinator.returningHome {
            if recognizer.state == .ended,
               configuration.completesPrimaryBack(translation: delta, velocity: recognizer.velocity(in: nil).x * direction) {
                onPrimaryBack?()
            }
            return
        }
        switch recognizer.state {
        case .began, .changed:
            onChanged(delta)
        case .ended:
            onEnded(delta, recognizer.velocity(in: nil).x * direction, false)
        case .cancelled, .failed:
            onEnded(0, 0, true)
        default:
            break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var configuration: Configuration
        private let converter: CoordinateSpaceConverter
        private var startPoint: CGPoint = .zero
        private(set) var returningHome = false

        init(configuration: Configuration, converter: CoordinateSpaceConverter) {
            self.configuration = configuration
            self.converter = converter
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            returningHome = false
            startPoint = converter.convert(globalPoint: touch.location(in: nil), to: .local)
            let inSidebar = configuration.containsSidebar(startPoint)
            return configuration.isEnabled
                && !Self.preservesNativeInteraction(startingAt: touch.view, inSidebar: inSidebar)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            returningHome = configuration.acceptsPrimaryBack(at: startPoint, velocity: velocity)
            let reveal = configuration.acceptsStart(at: startPoint, velocity: velocity)
            #if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
            if ProcessInfo.processInfo.environment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] == "1" {
                print("[HANLIN_PAN] start=\(startPoint) velocity=\(velocity) primary=\(returningHome) drawer=\(reveal)")
            }
            #endif
            return returningHome || reveal
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // Native back navigation owns its screen edge. Do not initiate a
            // reveal and subsequently cancel the navigation controller's gesture.
            otherGestureRecognizer is UIScreenEdgePanGestureRecognizer
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // A transcript drag for keyboard dismissal can recognize at the
            // same time. Native edge navigation still has first refusal.
            if returningHome && !(otherGestureRecognizer is UIScreenEdgePanGestureRecognizer) { return true }
            guard let scroll = otherGestureRecognizer.view as? UIScrollView,
                  otherGestureRecognizer === scroll.panGestureRecognizer else { return false }
            // A strictly horizontal reveal may coexist with vertical scrolling;
            // horizontal carousels, native row actions and text selection keep
            // their own recognizers and are excluded before recognition.
            return !Self.scrollsHorizontally(scroll)
        }

        static func preservesNativeInteraction(startingAt view: UIView?, inSidebar: Bool) -> Bool {
            var candidate = view
            while let current = candidate {
                if current is UIControl || current is UITextView { return true }
                if inSidebar && (current is UITableViewCell || current is UICollectionViewCell) {
                    return true
                }
                if let scroll = current as? UIScrollView, scrollsHorizontally(scroll) { return true }
                candidate = current.superview
            }
            return false
        }

        private static func scrollsHorizontally(_ scroll: UIScrollView) -> Bool {
            scroll.alwaysBounceHorizontal
                || scroll.contentSize.width + scroll.adjustedContentInset.left
                    + scroll.adjustedContentInset.right > scroll.bounds.width + 1
        }
    }
}
