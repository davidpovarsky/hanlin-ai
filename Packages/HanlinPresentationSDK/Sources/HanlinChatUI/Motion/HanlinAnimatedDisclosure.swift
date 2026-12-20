import HanlinLocalization
import Foundation

/// Finite geometry shared by disclosure measurement and placement. Layout may
/// probe zero/unspecified sizes while attaching scroll-backed descendants.
/// In particular, infinity * 0 must never escape as a NaN layer bound.
public enum ChatDisclosureGeometry {
    public static func extent(_ value: Double) -> Double {
        value.isFinite ? max(0, value) : 0
    }

    public static func fraction(_ progress: Double) -> Double {
        progress.isFinite ? min(1, max(0, progress)) : 0
    }

    public static func revealedHeight(naturalHeight: Double, spacing: Double, progress: Double) -> Double {
        let fullHeight = extent(naturalHeight) + extent(spacing)
        guard fullHeight.isFinite else { return 0 }
        return fullHeight * fraction(progress)
    }
}

#if canImport(SwiftUI)
import SwiftUI
import HanlinPresentationKit
#if canImport(UIKit)
import UIKit
#endif

/// Original implementation informed by Fatbobman's height/spacing discussion:
/// https://fatbobman.com/en/posts/taming-row-height-and-spacing-jumps/
/// No Gist source is incorporated (no explicit license was found).
/// The chat's LazyVStack remains the scrolling/layout owner.
public struct HanlinAnimatedDisclosure<Content: View>: View {
    let isExpanded: Bool
    var spacing: CGFloat = 6
    @ViewBuilder let content: () -> Content

    public init(isExpanded: Bool, spacing: CGFloat = 6, @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded; self.spacing = spacing; self.content = content
    }

    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible
    @State private var mounted = false
    @State private var isPresented = false
    @State private var animatesProgress = false
    @State private var progress: CGFloat = 0
    @State private var nativeContentHidden = true
    @State private var transitionGeneration: UInt = 0
    // The native hosting boundary retains interactive descendants across
    // collapse. Their ideal size can change independently of this SwiftUI
    // value (e.g. a nested tool disclosure). Publish the measured size
    // back across that boundary so the outer transcript relays out too.
    @State private var nativeNaturalSize: CGSize?

    private var allowsAnimation: Bool {
        isPresented && scenePhase == .active && branchIsVisible && motion.isAnimated
    }

    private var usesAnimatedProgress: Bool { allowsAnimation && animatesProgress }

    public var body: some View {
        ChatDisclosureLayout(progress: progress, usesAnimatedProgress: usesAnimatedProgress,
            isExpanded: isExpanded, spacing: spacing, nativeNaturalSize: nativeNaturalSize) {
            if mounted {
                retainedContent
                    .transition(.identity)
            }
        }
        .modifier(ChatDisclosureOpacity(progress: progress, usesAnimatedProgress: usesAnimatedProgress,
            isExpanded: isExpanded, collapsedOpacity: motion.collapsedOpacity))
        .clipped()
        .contentShape(Rectangle())
        .allowsHitTesting(isExpanded)
        .onAppear {
            isPresented = true
            settle()
        }
        .onDisappear {
            isPresented = false
            settle()
        }
        .onChange(of: isExpanded) { _, _ in transition() }
        .onChange(of: allowsAnimation) { _, allowed in
            if !allowed { settle() }
        }
        .onChange(of: motion) { _, _ in settle() }
    }

    private var disclosureContent: some View {
        VStack(alignment: .leading, spacing: 6, content: content)
            // A zero-height clip alone leaves retained selectable text in AX.
            // Keep the existing measured subtree, hiding its render endpoint.
            .modifier(ChatDisclosureContentVisibility(progress: progress,
                usesAnimatedProgress: usesAnimatedProgress, isExpanded: isExpanded))
            // Suppress retained descendants at their own AX boundary.
            // Hiding the container alone leaves native-backed children exposed.
            .accessibilityElement(children: isExpanded ? .contain : .ignore)
            // Do not override a nested disclosure's hidden state on expand.
            .accessibilityHidden(true, isEnabled: !isExpanded)
    }

    @ViewBuilder
    private var retainedContent: some View {
        #if canImport(UIKit)
        ChatDisclosureAccessibilityScope(isHidden: !isExpanded,
            isPhysicallyHidden: nativeContentHidden, content: disclosureContent,
            onNaturalSizeChange: { size in
                guard size.width.isFinite, size.height.isFinite,
                      size.width > 0, size.height >= 0 else { return }
                // Ignore subpixel noise from repeated native probes.
                if let old = nativeNaturalSize,
                   abs(old.width - size.width) < 0.25,
                   abs(old.height - size.height) < 0.25 { return }
                nativeNaturalSize = size
            })
        #else
        disclosureContent
        #endif
    }

    private func settle() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            transitionGeneration &+= 1
            animatesProgress = false
            nativeContentHidden = !isExpanded
            // A policy/lifecycle interruption must not discard native editing
            // state. First collapsed mount stays empty; already created content
            // keeps the same hosting graph and the original hidden AX boundary.
            mounted = mounted || isExpanded
            progress = isExpanded ? 1 : 0
        }
    }

    private func transition() {
        guard allowsAnimation else { settle(); return }
        // Keep the animatable ChatDisclosureLayout mounted at progress == 0 so
        // first expand starts immediately without an extra child onAppear turn.
        animateToTarget()
    }

    private func animateToTarget() {
        guard allowsAnimation else { settle(); return }
        let expanding = isExpanded
        transitionGeneration &+= 1
        let generation = transitionGeneration
        animatesProgress = true
        // Restore the same native subtree before its opening animation begins.
        if expanding { nativeContentHidden = false }
        // Reuse the measured content across animated collapse and reversal.
        // Recreating complex descendants here can delay the next visible frame
        // past rapid input. The native visibility gate closes only after the
        // original reveal animation finishes, without unmounting that content.
        withAnimation(motion.disclosureAnimation(expanding: expanding), completionCriteria: .removed) {
            if expanding { mounted = true }
            progress = expanding ? 1 : 0
        } completion: {
            // A reversal or an immediate settle invalidates an older completion.
            guard transitionGeneration == generation else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                animatesProgress = false
                nativeContentHidden = !expanding
            }
        }
    }
}

/// The nonanimatable lifecycle gate settles the next committed frame even when
/// SwiftUI is still retiring an earlier interpolation of the same target value.
private nonisolated struct ChatDisclosureOpacity: ViewModifier, Animatable {
    var progress: CGFloat
    let usesAnimatedProgress: Bool
    let isExpanded: Bool
    let collapsedOpacity: Double

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let fraction = usesAnimatedProgress
            ? ChatDisclosureGeometry.fraction(Double(progress)) : (isExpanded ? 1.0 : 0.0)
        content.opacity(collapsedOpacity + (1 - collapsedOpacity) * fraction)
    }
}

/// Keep the retained subtree render-hidden at the fully collapsed endpoint.
/// Interpolated progress preserves the preset's opacity for every visible frame;
/// using the target state here would change the entire collapse's fade curve.
private nonisolated struct ChatDisclosureContentVisibility: ViewModifier, Animatable {
    var progress: CGFloat
    let usesAnimatedProgress: Bool
    let isExpanded: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let fraction = usesAnimatedProgress
            ? ChatDisclosureGeometry.fraction(Double(progress)) : (isExpanded ? 1.0 : 0.0)
        content.opacity(fraction > 0 ? 1 : 0)
    }
}

#if canImport(UIKit)
/// Own the native semantic boundary for the retained content. On iOS, the
/// transparent SwiftUI clip can still expose native-backed accessibility nodes.
/// This root is created once while mounted. Completed collapse detaches the
/// owned child controller/view; reopening reattaches that same hosting graph.
@MainActor
private struct ChatDisclosureAccessibilityScope<Content: View>: UIViewControllerRepresentable {
    let isHidden: Bool
    let isPhysicallyHidden: Bool
    let content: Content
    let onNaturalSizeChange: @MainActor (CGSize) -> Void

    struct Root: View {
        let content: Content
        let environment: EnvironmentValues
        let isHidden: Bool
        let onNaturalSizeChange: @MainActor (CGSize) -> Void

        var body: some View {
            // Forward the complete environment, including custom chat values.
            // Virtual SwiftUI children belong to this hosting graph, so its
            // semantic visibility must receive the same logical disclosure state.
            content.environment(\.self, environment)
                .accessibilityHidden(true, isEnabled: isHidden)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
                    // Geometry changes include nested disclosure transitions,
                    // even when no outer representable input has changed.
                    // Deliver outside the current UIKit layout pass.
                    Task { @MainActor in onNaturalSizeChange(size) }
                }
        }
    }

    // Keep the same hosting graph alive while its native presentation leaves the
    // container. isHidden alone leaves SwiftUI automation children discoverable.
    final class ContainerController: UIViewController {
        let hostingController: UIHostingController<Root>

        init(rootView: Root) {
            hostingController = UIHostingController(rootView: rootView)
            super.init(nibName: nil, bundle: nil)
            hostingController.safeAreaRegions = []
            hostingController.sizingOptions = [.intrinsicContentSize]
            hostingController.view.backgroundColor = .clear
            hostingController.view.isAccessibilityElement = false
            hostingController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        }

        required init?(coder: NSCoder) { return nil }

        override func loadView() {
            let container = ContainerView(frame: .zero)
            container.hostedView = hostingController.view
            container.backgroundColor = .clear
            container.isAccessibilityElement = false
            view = container
        }

        func updateVisibility(isHidden: Bool, isPhysicallyHidden: Bool) {
            hostingController.view.isHidden = isPhysicallyHidden
            hostingController.view.accessibilityElementsHidden = isHidden
            view.accessibilityElementsHidden = isHidden
            if isPhysicallyHidden {
                if hostingController.parent === self {
                    hostingController.willMove(toParent: nil)
                    hostingController.view.removeFromSuperview()
                    hostingController.removeFromParent()
                }
            } else if hostingController.parent == nil {
                addChild(hostingController)
                hostingController.view.frame = view.bounds
                view.addSubview(hostingController.view)
                hostingController.didMove(toParent: self)
            }
            view.invalidateIntrinsicContentSize()
        }
    }

    // Preserve the hosting view's intrinsic fallback for unspecified proposals,
    // including while its view is detached but its measured content is retained.
    private final class ContainerView: UIView {
        weak var hostedView: UIView?

        override var intrinsicContentSize: CGSize {
            hostedView?.intrinsicContentSize ?? super.intrinsicContentSize
        }

        override func sizeThatFits(_ size: CGSize) -> CGSize {
            hostedView?.sizeThatFits(size) ?? super.sizeThatFits(size)
        }
    }

    func makeUIViewController(context: Context) -> ContainerController {
        let controller = ContainerController(rootView: Root(content: content, environment: context.environment,
            isHidden: isHidden, onNaturalSizeChange: onNaturalSizeChange))
        controller.updateVisibility(isHidden: isHidden, isPhysicallyHidden: isPhysicallyHidden)
        return controller
    }

    func updateUIViewController(_ controller: ContainerController, context: Context) {
        withTransaction(context.transaction) {
            controller.hostingController.rootView = Root(content: content, environment: context.environment,
                isHidden: isHidden, onNaturalSizeChange: onNaturalSizeChange)
        }
        controller.updateVisibility(isHidden: isHidden, isPhysicallyHidden: isPhysicallyHidden)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController controller: ContainerController,
                      context: Context) -> CGSize? {
        // Unspecified width uses the hosting view's native intrinsic sizing.
        // Height is always natural, never the collapsing viewport's height.
        guard let width = proposal.width, width.isFinite else { return nil }
        let natural = controller.hostingController.sizeThatFits(in: CGSize(width: max(0, width), height: .greatestFiniteMagnitude))
        return CGSize(width: ChatDisclosureGeometry.extent(Double(natural.width)),
            height: ChatDisclosureGeometry.extent(Double(natural.height)))
    }
}
#endif

/// Keep native DisclosureGroup ownership/identity, sharing only its presentation.
public struct HanlinMotionDisclosureStyle: DisclosureGroupStyle {
    public init() {}
    @Environment(\.chatMotion) private var motion

    public func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    configuration.label
                    Image(systemName: "chevron.down")
                        .font(HanlinTypography.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(configuration.isExpanded ? 180 : 0))
                        .animation(motion.disclosureAnimation(expanding: configuration.isExpanded), value: configuration.isExpanded)
                        .accessibilityHidden(true)
                }
                .frame(minWidth: HanlinControlMetrics.minimumHitTarget, minHeight: HanlinControlMetrics.minimumHitTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? Text("Expanded", bundle: HanlinLocalization.bundle) : Text("Collapsed", bundle: HanlinLocalization.bundle))
            HanlinAnimatedDisclosure(isExpanded: configuration.isExpanded) {
                configuration.content
            }
        }
    }
}

/// Only the reported height and the gap change. Measure unconstrained natural
/// height, then place the child at that full height during collapse/reversal.
private struct ChatDisclosureLayout: Layout {
    var progress: CGFloat
    let usesAnimatedProgress: Bool
    let isExpanded: Bool
    let spacing: CGFloat
    let nativeNaturalSize: CGSize?
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private var revealedProgress: CGFloat {
        usesAnimatedProgress ? progress : (isExpanded ? 1 : 0)
    }

    private func naturalSize(of subview: LayoutSubview, width: CGFloat?) -> CGSize {
        // The native root publishes updated natural geometry for nested
        // content and Dynamic Type changes. A width mismatch (including
        // rotation) still probes the child until that measurement arrives.
        // Do not probe and discard a second hosting measurement per pass.
        if let width, let nativeNaturalSize,
           abs(nativeNaturalSize.width - width) < 1,
           nativeNaturalSize.height.isFinite, nativeNaturalSize.height >= 0 {
            return CGSize(width: width, height: nativeNaturalSize.height)
        }
        return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let proposedWidth = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        let natural = naturalSize(of: subview, width: proposedWidth)
        let width = proposedWidth ?? CGFloat(ChatDisclosureGeometry.extent(Double(natural.width)))
        let height = ChatDisclosureGeometry.revealedHeight(naturalHeight: Double(natural.height),
            spacing: Double(spacing), progress: Double(revealedProgress))
        return CGSize(width: width, height: CGFloat(height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let width = CGFloat(ChatDisclosureGeometry.extent(Double(bounds.width)))
        let natural = naturalSize(of: subview, width: width)
        let naturalHeight = CGFloat(ChatDisclosureGeometry.extent(Double(natural.height)))
        let gap = CGFloat(ChatDisclosureGeometry.extent(Double(spacing))
            * ChatDisclosureGeometry.fraction(Double(revealedProgress)))
        let originX = bounds.minX.isFinite ? bounds.minX : 0
        let originY = bounds.minY.isFinite ? bounds.minY : 0
        // Preserve V17's full natural child height throughout the reveal. The
        // enclosing clip changes; nested ScrollViews never receive the shrinking
        // mask's zero/unspecified height as their attachment viewport.
        subview.place(at: CGPoint(x: originX, y: originY + gap), anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: naturalHeight))
    }

}

#endif
