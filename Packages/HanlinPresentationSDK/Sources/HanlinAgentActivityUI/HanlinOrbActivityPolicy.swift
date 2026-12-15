import Foundation
import HanlinAgentActivityCore
import HanlinChatUI
import HanlinPlatformContracts

/// Resolves the one live root motion from admitted activity receipts. Never
/// interprets translated labels, raw reasoning, elapsed time or tool output as
/// semantic activity. A host may supply an explicit execution family on an
/// attributed current-round progress receipt; no new persisted schema is needed.
public enum HanlinOrbActivityPolicy {
    /// Explicit semantic family IDs for producers that already own the phase.
    /// The existing execution-family contract is extensible; other tool-row
    /// animation families are left unchanged.
    public static func semanticFamily(for phase: HanlinOrbPhase) -> HanlinExecutionPresentationFamilyID {
        switch phase {
        case .scanning: .webSearch
        case .braiding: "source-synthesis"
        case .drafting: "document-writing"
        case .breathing: "model-thinking"
        case .shaping: .imageGeneration
        case .gathering: .sourceSearch
        case .listening: "audio-processing"
        case .linking: "service-link"
        case .solving: .codeExecution
        }
    }

    /// One canonical root lifecycle, consumed by both the transcript and the
    /// toolbar. Provisional text is not a confirmed final answer.
    public static func headerPhase(run: AgentRun?, activities: [AgentDisplayActivity],
        isActive: Bool, hasAnswerText: Bool, pendingApprovalCallID: String? = nil) -> AgentActivityHeaderPhase {
        let approvals = Dictionary((run?.approvals ?? []).map { ($0.callID, $0.disposition) },
            uniquingKeysWith: { _, latest in latest })
        let pending = pendingApprovalCallID != nil || approvals.values.contains(.awaiting)
            || approvals.values.contains(.providerRequired)
        let hasFinalAnswer = run.map { $0.finalAnswerStartedAt != nil } ?? hasAnswerText
        return AgentActivityHeaderPhase.resolve(isRunActive: isActive,
            hasPendingApproval: pending, hasAnswerText: hasFinalAnswer,
            hasActiveOperation: run?.delegations.contains { $0.status == .running } == true || activities.contains {
                $0.status == .running && $0.kind != .reasoning && $0.kind != .narrative
                    && pendingApprovalCallID != $0.id
                    && approvals[$0.id] != .awaiting && approvals[$0.id] != .providerRequired
            },
            hasActiveReasoning: activities.contains { $0.kind == .reasoning && $0.status == .running },
            hasPendingModelRequest: AgentActivityHeaderPhase.showsModelRequestStatus(isRunActive: isActive,
                requestID: run?.pendingModelRequestID, hasAnswerText: hasFinalAnswer, hasPendingApproval: pending))
    }

    /// A toolbar consumes the current admitted snapshot, never historical rows
    /// or an independent phase timer. Terminal and approval-only runs are idle.
    public static func toolbarPhase(for snapshot: HanlinAgentActivitySnapshot,
                                   pendingApprovalCallID: String? = nil) -> HanlinOrbPhase? {
        guard snapshot.isActive, let run = snapshot.run else { return nil }
        let activities = AgentActivityComposer.compose(run).activities
        let phase = headerPhase(run: run, activities: activities, isActive: snapshot.isActive,
            hasAnswerText: snapshot.hasAnswerText, pendingApprovalCallID: pendingApprovalCallID)
        return resolve(run: run, activities: activities, headerPhase: phase,
            pendingApprovalCallID: pendingApprovalCallID)
    }

    public static func resolve(run: AgentRun?, activities: [AgentDisplayActivity],
                               headerPhase: AgentActivityHeaderPhase,
                               pendingApprovalCallID: String? = nil) -> HanlinOrbPhase? {
        guard headerPhase == .working else { return nil }
        guard let run else { return .breathing }
        guard run.status == .running || run.status == .pending else { return nil }

        let approvals = Dictionary(run.approvals.map { ($0.callID, $0.disposition) },
                                   uniquingKeysWith: { _, latest in latest })
        let active = activities.filter { activity in
            activity.id != pendingApprovalCallID
                && approvals[activity.id] != .awaiting
                && approvals[activity.id] != .providerRequired
                && approvals[activity.id] != .notApproved
                && activity.kind != .reasoning
                && AgentActivityVisibilityPolicy.animatesActivity(
                    kind: activity.kind.rawValue, status: activity.status.rawValue,
                    isRunActive: true, hasAnswerText: run.finalAnswerStartedAt != nil,
                    isAwaitingApproval: false)
        }
        // Count distinct canonical call IDs, not raw invocation/execution
        // receipts. A delegated worker associated with its parent call is one
        // operation, not two parallel operations.
        let activeIDs = Set(active.map(\.id))
        if activeIDs.count > 1 { return .braiding }

        let delegations = run.delegations.filter { $0.status == .running }
        if !delegations.isEmpty {
            let associatedCalls = Set(delegations.compactMap(\.parentToolCallID)).intersection(activeIDs)
            // Replace each active parent call with its actual live children.
            // One parent with two concurrent children is also parallel work.
            let operationCount = activeIDs.count - associatedCalls.count + delegations.count
            if operationCount > 1 { return .braiding }
            return .linking
        }

        if let activity = active.first {
            let stepIDs = Set(activity.sourceStepIDs)
            let steps = run.steps.filter { stepIDs.contains($0.id) }.sorted {
                if $0.status == .running && $1.status != .running { return true }
                if $1.status == .running && $0.status != .running { return false }
                return $0.sequence > $1.sequence
            }
            if let value = phase(for: activity.executionPresentation?.familyID) { return value }
            // Exact native tool identifiers (not substring matching). These
            // original tools predate explicit audio/writing family metadata.
            for step in steps {
                switch step.subtitle {
                case "apple_speech", "apple_sound_analysis", "apple_shazam",
                     "apple_music_understanding": return .listening
                case "apple_image": return .shaping
                case "apple_pdf", "apple_vision", "apple_visionkit",
                     "apple_screen_capture": return .gathering
                case "apple_translation", "apple_message_compose": return .drafting
                case "apple_cloud": return .linking
                default: break
                }
            }
            if let kind = steps.compactMap(\.presentationProfile?.activity.kind).first {
                switch kind {
                case .search: return .scanning
                case .retrieve, .read, .inspect: return .gathering
                case .write: return .drafting
                case .generate: return .shaping
                case .execute, .calculate, .navigate: return .solving
                case .communicate, .generic: return .linking
                }
            }
            switch activity.kind {
            case .search: return .scanning
            case .source, .document, .calendar, .health: return .gathering
            case .code, .map: return .solving
            default: return .linking
            }
        }

        // A confirmed final answer or terminal run cannot replay a previous
        // phase. During a new model round, do not inherit old tool summaries.
        guard run.finalAnswerStartedAt == nil else { return nil }
        let round = run.pendingModelRequestID
            ?? run.transcriptItems.filter { $0.roundID != nil }
                .max(by: { $0.sequence < $1.sequence })?.roundID
        let boundary = run.steps.filter {
            !AgentActivityVisibilityPolicy.hidesRoutineMemory($0) &&
            AgentActivityVisibilityPolicy.showsInvocation(kind: $0.kind.rawValue,
                toolName: $0.subtitle, hasIdentity: $0.externalID?.isEmpty == false)
        }.map(\.sequence).max() ?? -1
        let latest = run.steps.filter { step in
            guard [.progress, .planning, .reasoning].contains(step.kind),
                  step.status != .failed, step.status != .cancelled,
                  step.kind != .reasoning || step.status == .running,
                  step.sequence >= boundary,
                  AgentActivityTitleBuilder.semanticSummary(for: step) != nil
            else { return false }
            if let round {
                let linked = Set(run.transcriptItems.filter { $0.activityStepID == step.id }.compactMap(\.roundID))
                return linked == [round]
            }
            return true
        }.max { $0.sequence < $1.sequence }
        return phase(for: latest?.canonicalExecutionPresentation?.familyID
            ?? latest?.presentationProfile?.canonicalExecutionPresentation?.familyID) ?? .breathing
    }

    private static func phase(for family: HanlinExecutionPresentationFamilyID?) -> HanlinOrbPhase? {
        guard let family else { return nil }
        switch family {
        case .webSearch, .calendarSearch: return .scanning
        case .sourceSearch, .fileOperation, .calendarRead, .calendarAccess, .memoryRecall: return .gathering
        case .command, .codeExecution, .map: return .solving
        case .imageGeneration: return .shaping
        case .calendarCreate, .calendarUpdate, .calendarDelete, .calendarComplete,
             .memorySave, .memoryUpdate: return .drafting
        default:
            switch family.rawValue {
            case "source-synthesis": return .braiding
            case "document-writing": return .drafting
            case "model-thinking": return .breathing
            case "audio-processing": return .listening
            case "service-link": return .linking
            default: return nil
            }
        }
    }
}
