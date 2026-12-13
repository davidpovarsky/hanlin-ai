#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinAgentActivityCore
import HanlinPresentationKit
import HanlinChatUI

/// Explicit public plan only. Status comes from AgentRun receipts;
/// this view never advances work or displays private reasoning.
public struct HanlinWorkPlanTimeline: View {
    public let plan: HanlinPublicWorkPlan
    public let hebrew: Bool
    @State private var expanded = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init(plan: HanlinPublicWorkPlan, hebrew: Bool) {
        self.plan = plan; self.hebrew = hebrew
    }
    private func symbol(_ state: AgentActivityStatus) -> String {
        switch state {
        case .completed: "checkmark"
        case .running: "circle.dotted"
        case .failed: "exclamationmark"
        case .cancelled: "minus"
        case .pending: "circle"
        }
    }
    private func status(_ state: AgentActivityStatus) -> String {
        switch state {
        case .completed: hebrew ? "בוצע" : "Completed"
        case .running: hebrew ? "מתבצע" : "In progress"
        case .failed: hebrew ? "נכשל" : "Failed"
        case .cancelled: hebrew ? "בוטל" : "Cancelled"
        case .pending: hebrew ? "ממתין" : "Pending"
        }
    }
    private func color(_ state: AgentActivityStatus) -> Color {
        switch state {
        case .completed: .green
        case .running: HanlinMorphStyle.azure
        case .failed: .red
        default: .secondary
        }
    }

    public var body: some View {
        if !plan.steps.isEmpty {
            VStack(alignment: .leading,spacing: 10) {
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "list.bullet.clipboard")
                        Text(hebrew ? "תוכנית עבודה" : "Work plan").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(plan.completedCount)/\(plan.steps.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption)
                    }.foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-work-plan-toggle")
                .accessibilityValue("\(plan.completedCount)/\(plan.steps.count)")
                if expanded {
                    ProgressView(value: Double(plan.completedCount),total: Double(plan.steps.count))
                        .tint(HanlinMorphStyle.azure)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading,spacing: 0) {
                        ForEach(Array(plan.steps.enumerated()),id: \.element.id) { i, step in
                            HStack(alignment: .top,spacing: 10) {
                                VStack(spacing: 0) {
                                    Image(systemName: symbol(step.status))
                                        .font(.system(size: 12,weight: .semibold))
                                        .foregroundStyle(color(step.status))
                                        .frame(width: 27,height: 27)
                                        .background(color(step.status).opacity(0.09),in: Circle())
                                        .contentTransition(.symbolEffect(.replace))
                                    if i < plan.steps.count-1 {
                                        Rectangle().fill(color(step.status).opacity(0.20))
                                            .frame(width: 1.5).frame(minHeight: 15)
                                    }
                                }.frame(width: 28)
                                VStack(alignment: .leading,spacing: 3) {
                                    Text(step.title).font(.subheadline.weight(step.status == .running ? .semibold : .regular))
                                        .foregroundStyle(step.status == .pending ? .secondary : .primary)
                                    Text(status(step.status)).font(.caption).foregroundStyle(color(step.status))
                                    if let summary = step.userFacingSummary, summary != step.title, step.status == .running {
                                        Text(summary).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical,4)
                                .padding(.bottom,7)
                                Spacer(minLength: 0)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("hanlin-plan-step-" + step.id.uuidString)
                        }
                    }
                }
            }
            .padding(13)
            .frame(maxWidth: 420,alignment: .leading)
            .background(Color.secondary.opacity(0.045),in: RoundedRectangle(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(Color.secondary.opacity(0.13),lineWidth: 0.7) }
            .animation(reduceMotion ? nil : .smooth(duration: 0.22),value: plan.steps.map(\.status))
        }
    }
}
#endif
