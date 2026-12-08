#if canImport(SwiftUI)
import SwiftUI

/// Truthful display state supplied by the owning host, not inferred from animation.
public enum HanlinExternalAIActivityState: String, CaseIterable, Sendable {
    case disconnected, connected, active
}

/// A fixed-width luminous line inspired by Motion Lab ML-063 (GlowBorder).
/// No independent connection state or timers when disconnected/idle.
public struct HanlinExternalAIActivityGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale

    public let state: HanlinExternalAIActivityState
    public let tint: Color
    public let secondaryTint: Color?

    public init(state: HanlinExternalAIActivityState, tint: Color = .accentColor,
                secondaryTint: Color? = nil) {
        self.state = state
        self.tint = tint
        self.secondaryTint = secondaryTint
    }

    public var body: some View {
        if state != .disconnected {
            Group {
                if state == .active && !reduceMotion && scenePhase == .active {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        let elapsed = timeline.date.timeIntervalSinceReferenceDate
                        let phase = elapsed.truncatingRemainder(dividingBy: 3.5) / 3.5
                        activeLine(phase: phase * 1.8 - 0.4)
                    }
                } else if state == .active {
                    activeLine(phase: 0.5)
                } else {
                    Rectangle().fill(tint.opacity(0.32))
                }
            }
            .frame(height: 3 / max(displayScale, 1))
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func activeLine(phase: Double) -> some View {
        let edge = secondaryTint ?? tint.opacity(0.42)
        let sweep = LinearGradient(
            stops: [
                .init(color: edge, location: 0),
                .init(color: tint, location: 0.34),
                .init(color: tint, location: 0.44),
                .init(color: .white.opacity(0.92), location: 0.5),
                .init(color: tint, location: 0.56),
                .init(color: tint, location: 0.66),
                .init(color: edge, location: 1)
            ],
            startPoint: UnitPoint(x: phase - 0.36, y: 0.5),
            endPoint: UnitPoint(x: phase + 0.36, y: 0.5)
        )
        return ZStack {
            Rectangle().fill(tint.opacity(0.55))
            Rectangle().fill(sweep).blur(radius: 4).opacity(0.85)
            Rectangle().fill(sweep)
        }
    }
}

public extension View {
    /// Attach once at the scene/window root. The full-width line occupies
    /// the outer top edge, including the container safe area; it does not
    /// reserve layout space or intercept navigation/content gestures.
    func hanlinExternalAIActivityGlow(
        _ state: HanlinExternalAIActivityState,
        tint: Color = .accentColor,
        secondaryTint: Color? = nil
    ) -> some View {
        overlay {
            if state != .disconnected {
                Color.clear
                    .overlay(alignment: .top) {
                        HanlinExternalAIActivityGlow(state: state, tint: tint,
                                                     secondaryTint: secondaryTint)
                    }
                    .ignoresSafeArea(.container, edges: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
#endif
