import Foundation

public struct HanlinPublicWorkPlan: Equatable {
    public let steps: [AgentActivityStep]
    public init(run: AgentRun) {
        steps = run.steps.filter {
            $0.kind == .planning && $0.summarySource != nil &&
                $0.userFacingSummary?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        }.sorted { $0.sequence < $1.sequence }
    }
    /// Keep the original receipt intact while avoiding duplicate presentation.
    public func activityOutsidePlan(in run: AgentRun) -> AgentRun {
        let ids = Set(steps.map(\.id))
        var copy = run
        copy.steps.removeAll { ids.contains($0.id) }
        return copy
    }

    public var completedCount: Int { steps.filter { $0.status == .completed }.count }
}
