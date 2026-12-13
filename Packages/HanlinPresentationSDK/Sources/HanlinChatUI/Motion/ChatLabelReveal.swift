#if canImport(SwiftUI)
import SwiftUI

/// A bounded reveal for a nonselectable label when its actual activity ends.
/// The existing native Text, layout and accessibility label remain the content.
/// Visual inspiration: BigTsung/SwiftUI-Motion-Library, BlurInText at 541f258939b7.
/// Source and retained MIT notice: docs/presentation-sdk/MOTION-LABEL-REVEAL.md.
private struct ChatLabelRevealModifier: ViewModifier {
    let isActive: Bool

    @Environment(\.chatMotion) private var motion
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var isMounted = false
    @State private var observedActive: Bool?
    @State private var generation: UInt = 0
    @State private var pending = false
    @State private var progress: Double = 1

    private var allowsReveal: Bool {
        isMounted && branchIsVisible && scenePhase == .active
            && motion.isAnimated && motion.resultDuration > 0
            && !reduceMotion && !reduceTransparency && !voiceOver
    }

    func body(content: Content) -> some View {
        content
            .modifier(ChatLabelRevealPresentation(progress: progress,
                isEnabled: allowsReveal && observedActive == false && !isActive))
            .onAppear {
                // A completed history row is already final. Mounting or returning
                // from a retired native subtree must not invent a completion.
                observedActive = isActive
                isMounted = true
                settle()
            }
            .onDisappear {
                observedActive = nil
                isMounted = false
                settle()
            }
            .onChange(of: isActive) { _, current in
                let previous = observedActive
                observedActive = current
                guard previous == true, !current, allowsReveal else {
                    if current || !allowsReveal { settle() }
                    return
                }
                generation &+= 1
                pending = true
                withoutAnimation { progress = 0 }
            }
            .onChange(of: allowsReveal) { _, allowed in
                if !allowed { settle() }
            }
            .onChange(of: motion) { _, _ in settle() }
            .task(id: generation) {
                guard pending, allowsReveal, observedActive == false else { return }
                let requestedGeneration = generation
                // Yield one structured UI turn before requesting the animation.
                // There is no delay timer, repeating task or separate clock.
                await Task.yield()
                guard !Task.isCancelled, pending,
                      generation == requestedGeneration,
                      allowsReveal, observedActive == false else { return }
                pending = false
                withAnimation(motion.resultAnimation) { progress = 1 }
            }
    }

    private func settle() {
        generation &+= 1
        pending = false
        withoutAnimation { progress = 1 }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

/// Keep the gate outside the interpolated value: an interrupted transition is
/// visually settled in the next committed frame even while SwiftUI retires its
/// finite animation. This never replaces or re-identifies the native content.
private nonisolated struct ChatLabelRevealPresentation: ViewModifier, Animatable {
    var progress: Double
    let isEnabled: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let fraction = isEnabled ? min(1, max(0, progress)) : 1
        content
            .blur(radius: 4 * (1 - fraction))
            .opacity(0.6 + 0.4 * fraction)
    }
}

public extension View {
    /// Reveals a nonselectable activity label once for an observed active-to-idle
    /// transition. Pass real activity state, never a text/token change or timer.
    /// First mount, restored history and title edits do not replay the effect.
    /// Existing motion, visibility, scene and accessibility policy is authoritative.
    func hanlinLabelReveal(isActive: Bool) -> some View {
        modifier(ChatLabelRevealModifier(isActive: isActive))
    }
}
#endif
