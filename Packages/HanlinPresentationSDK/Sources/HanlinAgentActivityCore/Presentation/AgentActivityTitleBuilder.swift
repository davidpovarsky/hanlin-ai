import HanlinLocalization
import Foundation

public enum AgentActivityTitleBuilder {
    /// Only an explicitly attributed progress summary can become live UI text.
    /// In particular, reasoning output, tool payloads and transport diagnostics
    /// never become a title merely because they happen to be short.
    public static func semanticSummary(for step: AgentActivityStep) -> String? {
        guard let source = step.summarySource,
              !AgentActivityCompositionPolicy.isInternalTransport(step),
              ![AgentActivityKind.error, .cancellation, .result].contains(step.kind)
        else { return nil }
        let summary = source == .providerReasoningSummary
            ? ProgressSummarySanitizer.sanitizeProviderReasoningSummary(step.userFacingSummary)
            : ProgressSummarySanitizer.sanitize(step.userFacingSummary)
        guard let summary, !isGeneric(summary),
              !AgentActivityCompositionPolicy.isInternalTransportText(summary)
        else { return nil }
        return summary
    }

    /// Resolves the current parent run only. Child runs retain their own header.
    /// A new admitted model round must not inherit a summary from its predecessor.
    public static func activeTitle(for run: AgentRun, activities: [AgentDisplayActivity]) -> String? {
        guard run.status == .running || run.status == .pending else { return nil }
        let approvals = Dictionary(run.approvals.map { ($0.callID, $0.disposition) },
            uniquingKeysWith: { _, latest in latest })
        let active = activities.filter {
            $0.status == .running && $0.kind != .narrative && $0.kind != .reasoning
                && $0.kind != .error && $0.kind != .result
                && approvals[$0.id] != .awaiting && approvals[$0.id] != .providerRequired
                && approvals[$0.id] != .notApproved
        }
        let activeStepIDs = Set(active.flatMap(\.sourceStepIDs))
        var roundsByStep: [UUID: Set<String>] = [:]
        for item in run.transcriptItems {
            if let stepID = item.activityStepID, let roundID = item.roundID {
                roundsByStep[stepID, default: []].insert(roundID)
            }
        }
        let currentRound = run.pendingModelRequestID
            ?? run.transcriptItems.filter { $0.roundID != nil }.max(by: { $0.sequence < $1.sequence })?.roundID
        let invocationBoundary = run.steps.filter {
            !AgentActivityVisibilityPolicy.hidesRoutineMemory($0) &&
            AgentActivityVisibilityPolicy.showsInvocation(kind: $0.kind.rawValue,
                toolName: $0.subtitle, hasIdentity: $0.externalID?.isEmpty == false)
        }.map(\.sequence).max() ?? -1
        let candidates = run.steps.filter { step in
            if activeStepIDs.contains(step.id) { return step.status == .running }
            // Progress is a timestamped receipt, so completed here means that
            // the summary was received, not that the reported work finished.
            guard run.finalAnswerStartedAt == nil,
                  step.kind == .progress || step.kind == .planning || step.kind == .reasoning,
                  step.status != .failed && step.status != .cancelled,
                  step.kind != .reasoning || step.status == .running
            else { return false }
            if let currentRound {
                guard roundsByStep[step.id] == Set([currentRound]) else { return false }
            }
            // Unattributed legacy summaries may not cross a later tool boundary.
            return step.sequence >= invocationBoundary
        }.sorted {
            $0.sequence == $1.sequence ? $0.startedAt > $1.startedAt : $0.sequence > $1.sequence
        }
        if let summary = candidates.lazy.compactMap(semanticSummary).first { return summary }
        let sequences = Dictionary(run.steps.map { ($0.id, $0.sequence) },
            uniquingKeysWith: max)
        return active.sorted {
            ($0.sourceStepIDs.compactMap { sequences[$0] }.max() ?? -1)
                > ($1.sourceStepIDs.compactMap { sequences[$0] }.max() ?? -1)
        }.lazy.compactMap { activity -> String? in
            guard let title = ProgressSummarySanitizer.sanitize(activity.title), !isGeneric(title) else { return nil }
            return title
        }.first
    }

    public static func title(
        for steps: [AgentActivityStep],
        kind: AgentDisplayActivityKind,
        queries: [String],
        status: AgentActivityStatus
    ) -> String {
        if status == .failed || status == .cancelled {
            let name = steps.compactMap(\.subtitle).first ?? ""
            let profile = steps.compactMap(\.presentationProfile).first
            let presentation = ToolPresentationRegistry.presentation(for: name, profile: profile)
            if status == .failed,
               let terminal = steps.last(where: { $0.status == .failed && $0.isExecutionLifecycleStep }),
               let title = ProgressSummarySanitizer.sanitize(terminal.title),
               let normalizedTitle = AgentActivityDeduplicator.normalized(title),
               !isGeneric(title) {
                // Preserve an explicit failure outcome, but not an operation or
                // an earlier running label retained by the terminal update.
                let operationLabels = [presentation.title, presentation.runningDescription,
                    presentation.completedDescription]
                let isOperationLabel = operationLabels.contains {
                    AgentActivityDeduplicator.normalized($0) == normalizedTitle
                }
                let isRetainedLabel = terminal.toolCallID.map { callID in
                    steps.contains {
                        $0.sequence < terminal.sequence && $0.status != .failed
                            && $0.toolCallID == callID
                            && AgentActivityDeduplicator.normalized(
                                ProgressSummarySanitizer.sanitize($0.title)) == normalizedTitle
                    }
                } ?? false
                // A different running sentence is still not a failure outcome.
                // Only titles emitted by the execution producer have provenance
                // here; arbitrary diagnostics stay in the existing disclosure.
                let failureProfile = ToolPresentationProfileRegistry.resolve(
                    toolName: terminal.subtitle ?? name,
                    explicitProfile: terminal.presentationProfile ?? profile)
                let failureLabels = [
                    failureProfile.activity.failedTitle,
                    String(localized: "Invalid arguments", bundle: HanlinLocalization.bundle),
                    String(localized: "Denied", bundle: HanlinLocalization.bundle),
                    String(localized: "Unavailable", bundle: HanlinLocalization.bundle),
                    String(localized: "Timed out", bundle: HanlinLocalization.bundle)
                ]
                let isDeclaredFailure = failureLabels.contains {
                    AgentActivityDeduplicator.normalized($0) == normalizedTitle
                }
                if isDeclaredFailure && !isOperationLabel && !isRetainedLabel { return title }
            }
            // Cancellation and non-semantic terminal labels name the operation;
            // the row separately presents the actual outcome and diagnostics.
            return presentation.title
        }

        // Historical completion uses the completed presentation below, never
        // a retained in-progress summary from an earlier lifecycle event.
        if status == .running, let summary = steps.sorted(by: { $0.sequence > $1.sequence })
            .filter({ $0.status == .running })
            .lazy.compactMap(semanticSummary).first {
            return summary
        }

        if kind == .search, status != .pending {
            if let profile = steps.compactMap(\.presentationProfile).first,
               profile.activity.kind == .search {
                let title = status == .running
                    ? profile.activity.runningTitle
                    : profile.activity.completedTitle
                return title
            }
            return ToolPresentationRegistry.presentation(for: "search_online").completedOrRunningTitle(status)
        }

        let toolName = steps.compactMap(\.subtitle).first ?? ""
        let profile = steps.compactMap(\.presentationProfile).first
        let presentation = ToolPresentationRegistry.presentation(for: toolName, profile: profile)
        if status == .pending { return presentation.title }
        return status == .running ? presentation.runningDescription : presentation.completedDescriptionForTimeline
    }

    private static func isGeneric(_ value: String) -> Bool {
        let normalized = AgentActivityDeduplicator.normalized(value) ?? ""
        // A permission receipt describes consent, never the result or the name
        // of the subsequent operation. Keep it in the approval state only.
        let permissionLabels = ["Allowed once", "Allowed and remembered", "Awaiting approval", "Not approved",
            String(localized: "Allowed and remembered", bundle: HanlinLocalization.bundle),
            String(localized: "Allowed once", bundle: HanlinLocalization.bundle), String(localized: "Awaiting approval", bundle: HanlinLocalization.bundle),
            String(localized: "Not approved", bundle: HanlinLocalization.bundle)]
        return ["done", "thinking", "reasoning", "working", "using a tool", "using tools", "loading skill", "loading skill...",
            "working through your request", "preparing your answer", "progress update", "עדכון התקדמות"].contains(normalized)
            || permissionLabels.contains { AgentActivityDeduplicator.normalized($0) == normalized }
            || [String(localized: "Thinking", bundle: HanlinLocalization.bundle),
                String(localized: "Reasoning", bundle: HanlinLocalization.bundle),
                String(localized: "Working", bundle: HanlinLocalization.bundle)]
                .contains { AgentActivityDeduplicator.normalized($0) == normalized }
    }
}

private extension ToolPresentation {
    func completedOrRunningTitle(_ status: AgentActivityStatus) -> String {
        status == .running ? runningDescription : completedDescriptionForTimeline
    }
    var completedDescriptionForTimeline: String {
        completedDescription == String(localized: "Done", bundle: HanlinLocalization.bundle) ? title : completedDescription
    }
}
