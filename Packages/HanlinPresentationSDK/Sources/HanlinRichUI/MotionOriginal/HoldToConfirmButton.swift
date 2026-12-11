import SwiftUI

// Original MIT MotionLibrary 541f258939b7e0b69c4225174c98b42931150317.
// Original SHA-256: 4d0e1cfb5e91d06c08ff377e6992bd9cd54f1c9256b7e7bd55df1dc433e40502.
// Hanlin adaptation: cancel the model fill target on every unconfirmed release,
// guard duplicate completed holds, and honor Reduce Motion in the existing
// animations. The public API and immediate accessibility action are unchanged.

/// A capsule button that fills with liquid while it is held and runs its
/// action only when the fill reaches the top. Letting go early drains it.
/// Good for destructive or irreversible actions.
public struct HoldToConfirmButton<Label: View>: View {
    private let duration: Double
    private let color: Color
    private let action: () -> Void
    private let label: Label

    @State private var progress: CGFloat = 0
    @State private var isPressing = false
    @State private var isConfirmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - duration: Seconds the user must hold.
    ///   - color: Colour of the liquid. The resting background is a tint
    ///     of it and the label is drawn in it, turning white where submerged.
    ///   - action: Runs once the hold completes.
    ///   - label: The button's content.
    public init(
        duration: Double = 1.2,
        color: Color = .red,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.duration = duration
        self.color = color
        self.action = action
        self.label = label()
    }

    @available(*, deprecated, renamed: "init(duration:color:action:label:)")
    public init(
        duration: Double = 1.2,
        fillColor: Color,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.init(duration: duration, color: fillColor, action: action, label: label)
    }

    public var body: some View {
        TimelineView(.animation(paused: reduceMotion || (!isPressing && progress == 0))) { timeline in
            let liquid = LiquidFill(
                progress: progress,
                phase: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate * 6,
                waveHeight: progress > 0 && progress < 1 ? 4 : 0
            )
            // The label sizes the button; the capsule and liquid only decorate it.
            content
                .foregroundStyle(color)
                .background(Capsule().fill(color.opacity(0.15)))
                .overlay {
                    // The liquid, with the label redrawn in white where it's submerged.
                    ZStack {
                        liquid.fill(color)
                        content.foregroundStyle(.white)
                    }
                    .mask(liquid)
                }
                .clipShape(Capsule())
        }
        .scaleEffect(reduceMotion ? 1 : (isPressing ? 0.97 : 1))
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: isPressing)
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: duration) {
            confirm()
        } onPressingChanged: { pressing in
            guard !isConfirmed else { return }
            isPressing = pressing
            if pressing {
                withAnimation(reduceMotion ? nil : .linear(duration: duration)) { progress = 1 }
            } else {
                // The model is already 1 during an in-flight fill animation;
                // only the presentation interpolates. Release must reset the
                // target even when that model value has reached 1.
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { progress = 0 }
            }
        }
        .haptic(.success, trigger: isConfirmed) { _, confirmed in confirmed }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Press and hold to confirm")
        .accessibilityAction { action() }
    }

    /// The label (swapped for a checkmark once confirmed), padded to button size.
    private var content: some View {
        label
            .opacity(isConfirmed ? 0 : 1)
            .overlay {
                Image(systemName: "checkmark")
                    .fontWeight(.bold)
                    .scaleEffect(isConfirmed ? 1 : 0.3)
                    .opacity(isConfirmed ? 1 : 0)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
    }

    private func confirm() {
        guard !isConfirmed else { return }
        isPressing = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6)) {
            // Completion may follow the final pressing-changed callback.
            progress = 1
            isConfirmed = true
        }
        action()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) {
                isConfirmed = false
                progress = 0
            }
        }
    }
}

public extension HoldToConfirmButton where Label == Text {
    /// A hold-to-confirm button with a text label.
    ///
    /// ```swift
    /// HoldToConfirmButton("Hold to delete") { deleteAccount() }
    /// ```
    init(
        _ title: LocalizedStringKey,
        duration: Double = 1.2,
        color: Color = .red,
        action: @escaping () -> Void
    ) {
        self.init(duration: duration, color: color, action: action) {
            Text(title).font(.headline)
        }
    }

    /// A hold-to-confirm button whose label is a string you already have, shown as is.
    @_disfavoredOverload
    init<S: StringProtocol>(
        _ title: S,
        duration: Double = 1.2,
        color: Color = .red,
        action: @escaping () -> Void
    ) {
        self.init(duration: duration, color: color, action: action) {
            Text(title).font(.headline)
        }
    }

    @available(*, deprecated, renamed: "init(_:duration:color:action:)")
    init(
        _ title: LocalizedStringKey,
        duration: Double = 1.2,
        fillColor: Color,
        action: @escaping () -> Void
    ) {
        self.init(title, duration: duration, color: fillColor, action: action)
    }
}

/// A rectangle filled from the bottom up to `progress`, with a sine wave on top.
private struct LiquidFill: Shape {
    var progress: CGFloat
    var phase: Double
    var waveHeight: CGFloat

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(progress, waveHeight) }
        set { progress = newValue.first; waveHeight = newValue.second }
    }

    nonisolated func path(in rect: CGRect) -> Path {
        // Overfill slightly so the wave crests are hidden when full.
        let level = rect.maxY - (rect.height + waveHeight * 2) * progress
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 24
        for step in 0...steps {
            let x = rect.minX + rect.width * CGFloat(step) / CGFloat(steps)
            let angle = Double(step) / Double(steps) * .pi * 3 + phase
            path.addLine(to: CGPoint(x: x, y: level + CGFloat(sin(angle)) * waveHeight))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

#Preview {
    HoldToConfirmButton("Hold to delete") { }
        .padding()
}
