import SwiftUI
import HanlinChatUI
import HanlinAgentActivityCore
import HanlinLocalization

/// Optional principal toolbar content for native hosts. The same nine-phase
/// Canvas and run policy as the inline root are used; the idle content can be
/// a host brand mark, a title, or a static instance of the original orb.
public struct HanlinToolbarActivityTitle<TitleContent: View, IdleContent: View>: View {
    private let snapshot: HanlinAgentActivitySnapshot
    private let pendingApprovalCallID: String?
    private let showsIdleOrb: Bool
    private let size: CGFloat
    private let titleContent: TitleContent
    private let idleContent: IdleContent
    @Environment(\.hanlinResponseMotion) private var motion
    @Environment(\.hanlinOrbDisplayConfiguration) private var configuration

    public init(snapshot: HanlinAgentActivitySnapshot, pendingApprovalCallID: String? = nil,
                showsIdleOrb: Bool = false, size: CGFloat = 32,
                @ViewBuilder title: () -> TitleContent, @ViewBuilder idle: () -> IdleContent) {
        self.snapshot = snapshot; self.pendingApprovalCallID = pendingApprovalCallID
        self.showsIdleOrb = showsIdleOrb; self.size = min(40, max(24, size))
        self.titleContent = title(); self.idleContent = idle()
    }

    private var activeTitle: String {
        snapshot.run.flatMap { AgentActivityTitleBuilder.activeTitle(for: $0,
            activities: AgentActivityComposer.compose($0).activities) }
            ?? String(localized: "Thinking", bundle: HanlinLocalization.bundle)
    }

    public var body: some View {
        if motion.thinking.displaysToolbarOrb {
            let phase = HanlinOrbActivityPolicy.toolbarPhase(for: snapshot,
                pendingApprovalCallID: pendingApprovalCallID)
            Group {
                if phase != nil || showsIdleOrb {
                    HanlinThinkingOrb(phase: phase ?? .breathing,
                        isActive: phase != nil && configuration.stoppedAt == nil,
                        size: size, particles: configuration.particles)
                        .id(snapshot.run?.id)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(phase == nil
                            ? Text("Hanlin", bundle: HanlinLocalization.bundle)
                            : Text(activeTitle))
                        .accessibilityIdentifier(phase.map { "hanlin-toolbar-orb-phase-\($0.rawValue)" }
                            ?? "hanlin-toolbar-orb-idle")
                } else {
                    idleContent
                        .accessibilityIdentifier("hanlin-toolbar-orb-idle")
                }
            }
            .frame(width: size, height: size)
        } else {
            titleContent
        }
    }
}
