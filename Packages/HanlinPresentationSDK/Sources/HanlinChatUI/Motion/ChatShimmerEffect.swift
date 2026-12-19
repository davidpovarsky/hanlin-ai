#if canImport(SwiftUI)
import SwiftUI
import HanlinLocalization

private struct HanlinActivityBranchVisibilityKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    /// Closing a hierarchy pauses its mounted descendants during height reveal.
    var hanlinActivityBranchVisible: Bool {
        get { self[HanlinActivityBranchVisibilityKey.self] }
        set { self[HanlinActivityBranchVisibilityKey.self] = newValue }
    }
}

/// The original Hanlin sweep, shared by both thinking styles and active tool titles.
public struct HanlinActivityTitle: View {
    private let title: String
    private let font: Font
    private let baseColor: Color
    private let active: Bool
    private let startedAt: Date?
    private let stoppedAt: Date?
    private let revealsOnCompletion: Bool
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(_ title: String, font: Font, baseColor: Color = .secondary, isActive: Bool,
                startedAt: Date? = nil, stoppedAt: Date? = nil, revealsOnCompletion: Bool = true) {
        self.title = title
        self.font = font
        self.baseColor = baseColor
        self.active = isActive
        self.startedAt = startedAt
        self.stoppedAt = stoppedAt
        self.revealsOnCompletion = revealsOnCompletion
    }

    public var body: some View {
        Text(title)
            .font(font)
            .foregroundStyle(active ? (appearance.activeTitle ?? .gray) : baseColor)
            .chatShimmer(isActive: active, startedAt: startedAt, stoppedAt: stoppedAt)
            // The activity row already owns its live/result crossfade.
            // Its title can opt out of a second blur/opacity replay.
            .hanlinLabelReveal(isActive: revealsOnCompletion && active)
    }
}

struct ChatShimmerModifier: ViewModifier {
    let isActive: Bool
    let colors: [Color]?
    let startedAt: Date?
    let stoppedAt: Date?
    let sweepDuration: Double?

    @State private var hasAppeared = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.chatMotion) private var motion
    @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface

    init(isActive: Bool = true, colors: [Color]? = nil,
         startedAt: Date? = nil, stoppedAt: Date? = nil, sweepDuration: Double? = nil) {
        self.sweepDuration = sweepDuration
        self.isActive = isActive
        self.colors = colors
        self.startedAt = startedAt
        self.stoppedAt = stoppedAt
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .leading) {
                if hasAppeared && isActive && branchIsVisible
                    && !reduceMotion && !reduceTransparency && !voiceOver
                    && scenePhase == .active && motion.showsShimmer {
                    GeometryReader { geometry in
                        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: stoppedAt != nil)) { timeline in
                            // Preserve the original full-width sweep and shared
                            // motion clock; color comes from the scoped appearance.
                            let width = geometry.size.width.isFinite ? max(0, geometry.size.width) : 0
                            let height = geometry.size.height.isFinite ? max(0, geometry.size.height) : 0
                            let beamWidth = width
                            let duration = sweepDuration ?? motion.shimmerDuration
                            let seconds = max(0, (stoppedAt ?? timeline.date)
                                .timeIntervalSince(startedAt ?? Date(timeIntervalSinceReferenceDate: 0)))
                            let progress = seconds.truncatingRemainder(dividingBy: duration) / duration
                            let position = CGFloat(progress) * (width + beamWidth) - beamWidth
                            LinearGradient(
                                colors: appearance.resolvedShimmerColors(explicit: colors, hostAccent: hostSurface.accent),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: beamWidth, height: height)
                            .offset(x: position)
                        }
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear { hasAppeared = true }
            .onDisappear { hasAppeared = false }
    }
}

public extension View {
    func chatShimmer(isActive: Bool = true, colors: [Color]? = nil,
                     startedAt: Date? = nil, stoppedAt: Date? = nil) -> some View {
        modifier(ChatShimmerModifier(isActive: isActive, colors: colors,
            startedAt: startedAt, stoppedAt: stoppedAt))
    }
}
#endif
