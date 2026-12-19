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
