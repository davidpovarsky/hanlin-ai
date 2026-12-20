import Foundation

/// A presentation snapshot. Only the host can establish run ownership or a committed result.
public enum HanlinConversationActivity: Equatable, Sendable {
    case idle, running(UUID), unread, failed

    public init(activeRunID: UUID?, hasUnread: Bool, hasFailed: Bool) {
        if let activeRunID { self = .running(activeRunID) }
        else if hasFailed { self = .failed }
        else if hasUnread { self = .unread }
        else { self = .idle }
    }

    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    public func animates(visible: Bool, activeScene: Bool, motionEnabled: Bool,
                         reduceMotion: Bool, voiceOver: Bool) -> Bool {
        isRunning && visible && activeScene && motionEnabled && !reduceMotion && !voiceOver
    }
}

#if canImport(SwiftUI)
import SwiftUI
import HanlinLocalization

public extension HanlinConversationActivity {
    var accessibilityText: String {
        switch self {
        case .idle: ""
        case .running: String(localized: "Running", table: "MCPLocalizable", bundle: HanlinLocalization.bundle)
        case .failed: String(localized: "Failed", table: "MCPLocalizable", bundle: HanlinLocalization.bundle)
        case .unread: String(localized: "Unread", table: "ConversationActivity", bundle: HanlinLocalization.bundle)
        }
    }
}

public extension View {
    func hanlinConversationActivity(_ activity: HanlinConversationActivity) -> some View {
        modifier(ConversationActivityTitle(activity: activity))
    }
}

private struct ConversationActivityTitle: ViewModifier {
    let activity: HanlinConversationActivity
    @State private var visible = false
    @Environment(\.scenePhase) private var scene
    @Environment(\.chatMotion) private var motion
    @Environment(\.hanlinActivityBranchVisible) private var branchVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.hanlinHostSurface) private var surface

    func body(content: Content) -> some View {
        let animate = activity.animates(visible: visible && branchVisible, activeScene: scene == .active,
            motionEnabled: motion.showsShimmer, reduceMotion: reduceMotion, voiceOver: voiceOver)
        HStack(spacing: 6) {
            content
                .bold(activity == .unread)
                .modifier(ChatShimmerModifier(isActive: animate, sweepDuration: 2.4))
            if activity != .idle {
                Group {
                    if activity == .failed {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    } else if animate {
                        dot.phaseAnimator([false, true]) { view, bright in
                            view.opacity(bright ? 1 : 0.45)
                        } animation: { _ in .easeInOut(duration: 1.2) }
                    } else {
                        dot
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: activity.accessibilityText))
            }
        }
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        .onDisappear { visible = false }
    }

    private var dot: some View {
        Circle().fill(surface.accent ?? Color.accentColor).frame(width: 6, height: 6)
    }
}
#endif

public extension HanlinConversationActivity {
    static func sidebar<S: Sequence>(ids: S, excluding current: UUID?, unread: Set<UUID>,
                                     activeRun: (UUID) -> UUID?) -> Self where S.Element == UUID {
        var hasUnread = false
        for id in ids where id != current {
            if let run = activeRun(id) { return .running(run) }
            hasUnread = hasUnread || unread.contains(id)
        }
        return hasUnread ? .unread : .idle
    }
}

public enum HanlinSidebarGlyphLayout {
    public static func displacement(progress: CGFloat, rtl: Bool) -> CGFloat {
        let fraction = progress.isFinite ? min(1, max(0, progress)) : 0
        return (rtl ? -1 : 1) * (fraction - 0.5) * 4
    }

    public static func visibleFraction(column: CGRect, viewport: CGRect, open: Bool) -> CGFloat {
        guard column.width > 0, column.width.isFinite, !viewport.isEmpty else { return open ? 1 : 0 }
        return min(1, max(0, column.intersection(viewport).width / column.width))
    }
}

#if canImport(SwiftUI)
public struct HanlinSidebarGlyph: View {
    private let progress: CGFloat
    private let activity: HanlinConversationActivity
    private let tracksGeometry: Bool
    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.hanlinHostSurface) private var surface
    @Environment(\.chatMotion) private var motion
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(progress: CGFloat, activity: HanlinConversationActivity, tracksGeometry: Bool = false) {
        self.progress = progress
        self.activity = activity
        self.tracksGeometry = tracksGeometry
    }

    public var body: some View {
        let shift = HanlinSidebarGlyphLayout.displacement(progress: progress, rtl: direction == .rightToLeft)
        let weight: CGFloat = contrast == .increased ? 2.75 : 2.25
        VStack(spacing: 7 - weight) {
            Capsule().frame(width: 18, height: weight).offset(x: shift)
            Capsule().frame(width: 12, height: weight).offset(x: -shift)
        }
        .foregroundStyle(.primary)
        .scaleEffect(min(1.16, max(1, scale)))
        .frame(width: 28, height: 28)
        .animation(reduceMotion || tracksGeometry ? nil : .spring(response: 0.32, dampingFraction: 0.9),
                   value: shift)
        .overlay(alignment: .topTrailing) {
            if activity.isRunning || activity == .unread {
                let dot = Circle().fill(surface.accent ?? Color.accentColor)
                    .overlay(Circle().stroke(Color.primary.opacity(contrast == .increased ? 1 : 0.35), lineWidth: 0.75))
                    .frame(width: 6, height: 6)
                if activity.animates(visible: true, activeScene: scene == .active,
                                     motionEnabled: motion.showsShimmer, reduceMotion: reduceMotion, voiceOver: voiceOver) {
                    dot.phaseAnimator([false, true]) { view, bright in
                        view.opacity(bright ? 1 : 0.6)
                    } animation: { _ in .easeInOut(duration: 1.2) }
                } else {
                    dot
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
#endif
