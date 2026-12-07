import Foundation
import SwiftUI
import HanlinAgentActivityCore
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public nonisolated struct HanlinAgentActivityView: View, Equatable {
    public static func presentationRun(_ original: AgentRun?) -> AgentRun? {
        HanlinAgentActivitySnapshot.presentationRun(original)
    }

    public let run: AgentRun?
    public let reasoning: String
    public let reasoningTime: String?
    public let legacyToolContent: String
    public let disclosureExpanded: Bool
    @Binding public var isExpanded: Bool
    public let isActive: Bool
    public let hasAnswerText: Bool
    public let toolApproval: ChatToolApprovalPresentation?
    public let messageState: MessageOpenUIStateStore?
    public let delegation: AgentDelegationActivity?
    public let hierarchyDepth: Int
    public let ownerRunID: UUID?
    @Environment(\.hanlinAgentDelegationControls) private var delegationControls
    @Environment(\.hanlinResponseMotion) private var responseMotion
    @State private var legacyOrbStartedAt = Date()
    @State private var cancellationRequested = false
    @State private var cancellationError: String?
    @State private var expandedActivityIDs: Set<String> = []
    @State private var localDisclosure: HanlinActivityDisclosureState?
    @State private var legacyRunID = UUID()
    @State private var legacyDetailsExpanded = false


    @MainActor
    public init(run: AgentRun?, reasoning: String, reasoningTime: String?,
                legacyToolContent: String, disclosureExpanded: Bool, isExpanded: Binding<Bool>,
                isActive: Bool, hasAnswerText: Bool, toolApproval: ChatToolApprovalPresentation?,
                messageState: MessageOpenUIStateStore? = nil,
                delegation: AgentDelegationActivity? = nil, hierarchyDepth: Int = 0, ownerRunID: UUID? = nil) {
        self.run = run
        self.reasoning = reasoning
        self.reasoningTime = reasoningTime
        self.legacyToolContent = legacyToolContent
        self.disclosureExpanded = disclosureExpanded
        self._isExpanded = isExpanded
        self.isActive = isActive
        self.hasAnswerText = hasAnswerText
        self.toolApproval = toolApproval
        self.messageState = messageState
        self.delegation = delegation
        self.hierarchyDepth = hierarchyDepth
        self.ownerRunID = ownerRunID
    }

    @MainActor
    public init(snapshot: HanlinAgentActivitySnapshot, isExpanded: Binding<Bool>,
                toolApproval: ChatToolApprovalPresentation? = nil,
                messageState: MessageOpenUIStateStore? = nil) {
        self.init(run: snapshot.run, reasoning: snapshot.reasoning, reasoningTime: snapshot.reasoningTime,
            legacyToolContent: snapshot.legacyToolContent, disclosureExpanded: isExpanded.wrappedValue,
            isExpanded: isExpanded, isActive: snapshot.isActive, hasAnswerText: snapshot.hasAnswerText,
            toolApproval: toolApproval, messageState: messageState)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.run == rhs.run && lhs.reasoning == rhs.reasoning
            && lhs.reasoningTime == rhs.reasoningTime
            && lhs.legacyToolContent == rhs.legacyToolContent
            && lhs.disclosureExpanded == rhs.disclosureExpanded && lhs.isActive == rhs.isActive
            && lhs.hasAnswerText == rhs.hasAnswerText
            && lhs.delegation == rhs.delegation && lhs.hierarchyDepth == rhs.hierarchyDepth
            && lhs.ownerRunID == rhs.ownerRunID
            && lhs.toolApproval?.requestID == rhs.toolApproval?.requestID
            && lhs.toolApproval?.callID == rhs.toolApproval?.callID
            && lhs.toolApproval?.toolName == rhs.toolApproval?.toolName
            && lhs.toolApproval?.reviewText == rhs.toolApproval?.reviewText
            && lhs.toolApproval?.remembersDecision == rhs.toolApproval?.remembersDecision
    }

    @MainActor
    private func headerPhase(for activities: [AgentDisplayActivity],
                             approvals: [String: AgentToolApproval]) -> AgentActivityHeaderPhase {
        AgentActivityHeaderPhase.resolve(isRunActive: isActive,
            hasPendingApproval: toolApproval != nil || run?.approvals.contains {
                $0.disposition == .awaiting || $0.disposition == .providerRequired
            } == true,
            hasAnswerText: hasFinalAnswer,
            hasActiveOperation: run?.delegations.contains { $0.status == .running } == true || activities.contains {
                $0.status == .running && $0.kind != .reasoning && $0.kind != .narrative
                    && toolApproval?.callID != $0.id
                    && approvals[$0.id]?.disposition != .awaiting
                    && approvals[$0.id]?.disposition != .providerRequired
            },
            hasActiveReasoning: activities.contains { $0.kind == .reasoning && $0.status == .running },
            hasPendingModelRequest: hasLiveModelRequest)
    }

    @MainActor
    private func headerTitle(for phase: AgentActivityHeaderPhase, activities: [AgentDisplayActivity]) -> String {
        switch phase {
        case .working:
            return run.flatMap { AgentActivityTitleBuilder.activeTitle(for: $0, activities: activities) }
                ?? String(localized: "Thinking", bundle: HanlinLocalization.bundle)
        case .awaitingApproval:
            return String(localized: "Waiting for your confirmation", bundle: HanlinLocalization.bundle)
        case .history:
            let duration = AgentActivityHistoryPolicy.duration(for: run)
                .map(AgentActivityDurationFormatter.string)
                ?? reasoningTime.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            guard let duration else {
                return String(localized: "Reasoning", bundle: HanlinLocalization.bundle)
            }
            return String(format: String(localized: "Worked for %@", bundle: HanlinLocalization.bundle), duration)
        }
    }

    /// A provider can send commentary before another tool. Its first text delta
    /// is provisional, and must not collapse the activity as though work ended.
    @MainActor
    private var hasFinalAnswer: Bool {
        if let run { return run.finalAnswerStartedAt != nil }
        return hasAnswerText
    }

    @MainActor
    private var hasLiveModelRequest: Bool {
        AgentActivityHeaderPhase.showsModelRequestStatus(isRunActive: isActive,
            requestID: run?.pendingModelRequestID, hasAnswerText: hasFinalAnswer,
            hasPendingApproval: toolApproval != nil || run?.approvals.contains {
                $0.disposition == .awaiting || $0.disposition == .providerRequired
            } == true)
    }

    @MainActor
    private var disclosureRunID: UUID { run?.id ?? delegation?.id ?? messageState?.identity.messageID ?? legacyRunID }

    @MainActor
    private var disclosurePhase: HanlinActivityDisclosureState.Phase {
        !isActive ? .finished : hasFinalAnswer ? .answering : .active
    }

    @MainActor
    private var disclosureLifecycle: HanlinActivityDisclosureState {
        .init(runID: disclosureRunID, phase: disclosurePhase)
    }

    @MainActor
    private var currentDisclosure: HanlinActivityDisclosureState? {
        let value = messageState?.activityDisclosure ?? localDisclosure
        return value?.runID == disclosureRunID ? value : nil
    }

    @MainActor
    private var hierarchyIsExpanded: Bool { currentDisclosure?.isExpanded ?? isExpanded }

    @MainActor
    private func storeDisclosure(_ value: HanlinActivityDisclosureState) {
        if let messageState { messageState.setActivityDisclosure(value) }
        else { localDisclosure = value }
        if isExpanded != value.isExpanded { isExpanded = value.isExpanded }
    }

    @MainActor
    private func synchronizeDisclosure() {
        let previous = messageState?.activityDisclosure ?? localDisclosure
        let next = previous?.reconciled(runID: disclosureRunID, phase: disclosurePhase)
            ?? .init(runID: disclosureRunID, phase: disclosurePhase,
                     isExpanded: disclosurePhase == .active ? true : isExpanded)
        storeDisclosure(next)
    }

    @MainActor
    private func setHierarchyExpanded(_ expanded: Bool) {
        var value = currentDisclosure
            ?? .init(runID: disclosureRunID, phase: disclosurePhase)
        value.isExpanded = expanded
        storeDisclosure(value)
    }

    @MainActor
    private func liveActivities(in activities: [AgentDisplayActivity],
                                  phase: AgentActivityHeaderPhase,
                                  approvals: [String: AgentToolApproval]) -> [AgentDisplayActivity] {
        guard phase == .working else { return [] }
        return activities.filter { activity in
            AgentActivityVisibilityPolicy.animatesActivity(kind: activity.kind.rawValue,
                status: activity.status.rawValue, isRunActive: isActive, hasAnswerText: hasFinalAnswer,
                isAwaitingApproval: toolApproval?.callID == activity.id
                    || approvals[activity.id]?.disposition == .awaiting
                    || approvals[activity.id]?.disposition == .providerRequired)
        }
    }

    @MainActor
    public var body: some View {
        let timeline = run.map(AgentActivityComposer.compose)
        let activities = (timeline?.activities ?? []).filter { activity in
            activity.kind != .reasoning || (isActive && activity.status == .running)
                || run.map { !AgentActivityComposer.reasoningDisplayText(for: activity, in: $0).isEmpty } == true
        }
        let approvals = Dictionary((run?.approvals ?? []).map { ($0.callID, $0) },
            uniquingKeysWith: { _, latest in latest })
        let phase = headerPhase(for: activities, approvals: approvals)
        let activeActivities = liveActivities(in: activities, phase: phase, approvals: approvals)
        let paths = activeActivities.filter { $0.kind != .reasoning }.map {
            AgentActivityShimmerOwner.Path(activityID: $0.id, roundID: nil, isRoundExpanded: true)
        }
        let shimmerOwners = AgentActivityShimmerOwner.resolve(isWorking: phase.showsShimmer,
            isHierarchyExpanded: hierarchyIsExpanded, activePaths: paths)
        let legacyReasoning = AgentActivityHistoryPolicy.supplementalReasoning(
            for: run, activities: activities, publicLegacyReasoning: reasoning)
        let hasVisibleRows = activities.contains { activity in
            activity.kind != .reasoning || run.map {
                !AgentActivityComposer.reasoningDisplayText(for: activity, in: $0).isEmpty
            } == true
        }
        let hasHistory = hasVisibleRows || !legacyReasoning.isEmpty
            || (run == nil && !legacyToolContent.isEmpty) || toolApproval != nil
            || run?.delegations.isEmpty == false || delegation != nil
        let hasTimedHistory = phase == .history && (
            AgentActivityHistoryPolicy.duration(for: run) != nil
            || reasoningTime?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
        let reasoningOnly = activities.allSatisfy { $0.kind == .reasoning || $0.kind == .narrative }
            && run?.delegations.isEmpty != false && toolApproval == nil
        let usesOrb = responseMotion.thinking == .dotOrb && delegation == nil && hierarchyDepth == 0
        let orbPhase = usesOrb ? HanlinOrbActivityPolicy.resolve(run: run, activities: activities,
            headerPhase: phase, pendingApprovalCallID: toolApproval?.callID) : nil
        // Keep the root label mounted across pending request -> first tool ->
        // further tool receipts. Its original ML-231 morph owns phase changes.
        return Group {
            if hasHistory || hasTimedHistory || (usesOrb && (hasLiveModelRequest || (phase == .working && !activities.isEmpty))) {
                DisclosureGroup(isExpanded: Binding(
                    get: { hierarchyIsExpanded }, set: { if hasHistory { setHierarchyExpanded($0) } }
                )) {
                    if !legacyReasoning.isEmpty { ReasoningDisplayText(text: legacyReasoning) }
                    if let run {
                        // Model round IDs stay in the canonical transcript. They
                        // are not user work, so never become empty generic nodes.
                        ForEach(activities) { activity in
                            if activity.kind == .reasoning {
                                if reasoningOnly {
                                    let display = AgentActivityComposer.reasoningDisplayText(for: activity, in: run)
                                    if !display.isEmpty { ReasoningDisplayText(text: display) }
                                } else {
                                    reasoningRow(activity, run: run)
                                }
                            } else if activity.kind == .narrative {
                                Text(activity.title)
                                    .font(HanlinTypography.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("hanlin-progress-summary-\(activity.id)")
                            } else {
                                activityRow(activity, approval: approvals[activity.id],
                                    isCurrent: shimmerOwners.contains(.activity(activity.id)))
                            }
                        }
                        ForEach(run.unassociatedDelegations(activities: activities)) { child in
                            delegationBranch(child, depth: hierarchyDepth + 1)
                        }
                    } else {
                        if !legacyToolContent.isEmpty {
                            DisclosureGroup(isExpanded: $legacyDetailsExpanded) {
                                Self.technicalText(AgentActivityComposer.searchDisplayOutput(
                                    ClassicProjectedToolCallEntry.sanitizeUserFacingToolOutput(legacyToolContent), showsSources: false))
                            } label: {
                                HanlinActivityHierarchyHeader(title: String(localized: "Tool details", bundle: HanlinLocalization.bundle),
                                    symbol: "wrench.and.screwdriver", depth: 1,
                                    isExpanded: legacyDetailsExpanded, isActive: false)
                            }
                            .disclosureGroupStyle(HanlinActivityDisclosureStyle())
                        }
                    }
                    if let delegation { delegationDetails(delegation) }
                    if let pending = toolApproval,
                       !activities.contains(where: { $0.id == pending.callID }) {
                        approvalView(pending)
                    }
                } label: {
                    HanlinActivityHierarchyHeader(title: delegation == nil ? headerTitle(for: phase, activities: activities) : activityHierarchyTitle,
                        symbol: delegation == nil ? "sparkles" : "person.crop.circle", depth: hierarchyDepth,
                        isExpanded: hasHistory && hierarchyIsExpanded,
                        isActive: shimmerOwners.contains(.root), isHistory: phase == .history,
                        orbPhase: orbPhase, orbStartedAt: run?.startedAt ?? legacyOrbStartedAt,
                        orbRunID: disclosureRunID)
                        .accessibilityIdentifier(delegation.map { "hanlin-agent-title-" + $0.id.uuidString }
                            ?? ((hasHistory || hasTimedHistory) ? "hanlin-reasoning-toggle" : "hanlin-model-request-status"))
                }
                .disclosureGroupStyle(HanlinActivityDisclosureStyle(depth: hierarchyDepth,
                    isInteractive: hasHistory))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(delegation.map { "hanlin-agent-delegation-" + $0.id.uuidString }
                    ?? ((hasHistory || hasTimedHistory) ? "hanlin-agent-activity-toggle" : "hanlin-model-request-status"))
            } else if hasLiveModelRequest || (phase == .working && !activities.isEmpty) {
                // The same root status covers the admitted model request before
                // its first output. It adds no synthetic stored activity or row.
                HanlinActivityHierarchyHeader(
                    title: headerTitle(for: phase, activities: activities),
                    symbol: "sparkles", isExpanded: false, isActive: phase.showsShimmer)
                    .accessibilityIdentifier("hanlin-model-request-status")
            }
        }
        .onChange(of: disclosureLifecycle, initial: true) { _, _ in
            synchronizeDisclosure()
        }
    }

    @MainActor
    private func reasoningRow(_ activity: AgentDisplayActivity, run: AgentRun) -> some View {
        let display = AgentActivityComposer.reasoningDisplayText(for: activity, in: run)
        let stepIDs = Set(activity.sourceStepIDs)
        let summary = run.steps.filter { stepIDs.contains($0.id) }
            .sorted { $0.sequence > $1.sequence }
            .lazy.compactMap(AgentActivityTitleBuilder.semanticSummary).first
        return Group {
            if !display.isEmpty {
                // The timeline stays concise. The original permitted public
                // reasoning remains selectable in its own native disclosure.
                DisclosureGroup(isExpanded: Binding(
                    get: { activityIsExpanded(activity.id) },
                    set: { expanded in
                        if let state = messageState { state.setExpanded(expanded, activityID: activity.id) }
                        else if expanded { expandedActivityIDs.insert(activity.id) }
                        else { expandedActivityIDs.remove(activity.id) }
                    }
                )) {
                    ReasoningDisplayText(text: display)
                } label: {
                    HanlinActivityHierarchyHeader(
                        title: summary ?? String(localized: "Reasoning", bundle: HanlinLocalization.bundle),
                        symbol: "text.alignleft", depth: hierarchyDepth + 1,
                        isExpanded: activityIsExpanded(activity.id), isActive: false)
                }
                .disclosureGroupStyle(HanlinActivityDisclosureStyle(depth: hierarchyDepth + 1))
                .accessibilityIdentifier("hanlin-reasoning-details-\(activity.id)")
            }
        }
    }

    /// Read visibility inside the disclosure branch. Keep the text's natural
    /// height for animation while hiding its leaf; tool and consent state stays
    /// mounted in the surrounding hierarchy.
    nonisolated private struct ReasoningDisplayText: View {
        let text: String
        @Environment(\.hanlinActivityBranchVisible) private var branchIsVisible

        @MainActor
        var body: some View {
            if branchIsVisible {
                selectableText
            } else {
                selectableText.hidden()
            }
        }

        @MainActor
        private var selectableText: some View {
            Text(text)
                .font(HanlinTypography.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("hanlin-reasoning-expanded-text")
        }
    }

    @MainActor
    private func activityIsExpanded(_ id: String) -> Bool {
        messageState?.expandedActivityIDs.contains(id) ?? expandedActivityIDs.contains(id)
    }

    @MainActor
    private func activityDisplayTitle(_ activity: AgentDisplayActivity) -> String {
        guard !isActive, activity.status == .running || activity.status == .pending else {
            return activity.title
        }
        // An interrupted historical step may never receive a terminal
        // event. Keep its actual outcome; do not advertise live work or
        // fabricate success from the parent run's completion.
        let sourceIDs = Set(activity.sourceStepIDs)
        let steps = (run?.steps ?? []).filter { sourceIDs.contains($0.id) }
        let profile = steps.compactMap(\.presentationProfile).first
        let name = steps.compactMap(\.subtitle).first ?? ""
        return ToolPresentationRegistry.presentation(for: name, profile: profile).title
    }

    @ViewBuilder
    @MainActor
    private func activityRow(_ activity: AgentDisplayActivity,
                             approval: AgentToolApproval?, isCurrent: Bool) -> some View {
        let pending = toolApproval.flatMap { $0.callID == activity.id ? $0 : nil }
        VStack(alignment: .leading, spacing: 0) {
            if let pending {
                approvalView(pending)
            } else {
                DisclosureGroup(isExpanded: Binding(
                    get: { activityIsExpanded(activity.id) },
                    set: { expanded in
                        if let state = messageState { state.setExpanded(expanded, activityID: activity.id) }
                        else if expanded { expandedActivityIDs.insert(activity.id) }
                        else { expandedActivityIDs.remove(activity.id) }
                    }
                )) {
                    // Projection belongs to mounted details, not to the
                    // target expansion flag. Closing must retain the same
                    // measured subtree until the height reveal finishes.
                    AgentActivityDetailsView(activity: activity, run: run).equatable()
                    ForEach(run?.delegations(for: activity) ?? []) { child in
                        delegationBranch(child, depth: hierarchyDepth + 2)
                    }
                } label: {
                    HanlinToolActivityHeader(title: activityDisplayTitle(activity),
                        status: statusText(activity, approval: approval),
                        symbol: activity.executionPresentation?.resolvedSystemImage
                            ?? activity.systemImage ?? "wrench.and.screwdriver",
                        family: trustedActivityFamily(activity),
                        isActive: isActive && activity.status == .running
                            && approval?.disposition != .awaiting && approval?.disposition != .providerRequired,
                        showsShimmer: isCurrent,
                        isExpanded: activityIsExpanded(activity.id),
                        isFailure: activity.status == .failed,
                        isCancelled: activity.status == .cancelled,
                        startedAt: activity.startedAt, completedAt: activity.completedAt,
                        sources: activity.kind == .search ? [] : Self.sourceReferences(for: activity), icons: activity.icons,
                        presentationIconKey: activity.presentationIconKey)
                }
                .disclosureGroupStyle(HanlinActivityDisclosureStyle(depth: hierarchyDepth + 1, isTool: true))
                if activity.kind == .search, !activityIsExpanded(activity.id) {
                    // These are sibling controls, never nested inside the
                    // disclosure label's button. Every domain retains its links.
                    HanlinSearchSourceDomains(sources: Self.sourceReferences(for: activity,
                        searchState: AgentActivityComposer.searchDisplayState(for: activity, in: run)))
                }
            }
        }
        .accessibilityElement(children: .contain)
        // SwiftUI can expose this wrapper as the approval's sole AX
        // container. Preserve its immutable request owner at that boundary.
        .accessibilityIdentifier(pending.map { "hanlin-tool-approval-\($0.requestID)" }
            ?? "hanlin-agent-activity-\(activity.id)")
    }

    /// A dedicated body keeps projection lazy even when DisclosureGroup
    /// constructs its content value. Expansion is intentionally not an input:
    /// closing a parent retains this exact payload until it unmounts.
    nonisolated private struct AgentActivityDetailsView: View, Equatable {
        let activity: AgentDisplayActivity
        let run: AgentRun?

        @MainActor
        var body: some View {
            let entries = activity.kind == .search ? []
                : AgentActivityToolProjection.projectToolEntries(from: run, callID: activity.id)
            let searchState = activity.kind == .search
                ? AgentActivityComposer.searchDisplayState(for: activity, in: run) : nil
            let sources = HanlinAgentActivityView.sourceReferences(for: activity, searchState: searchState)
            let showsSources = sources.contains { $0.url != nil }
            return VStack(alignment: .leading, spacing: 8) {
                if !activity.queries.isEmpty {
                    Text(activity.queries.joined(separator: "\n"))
                        .font(HanlinTypography.footnote).textSelection(.enabled)
                }
                ForEach(sources) { source in
                    if let url = source.url {
                        Link(destination: url) {
                            Label {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.title)
                                    if let address = source.displayAddress {
                                        Text(verbatim: address)
                                            .font(HanlinTypography.caption)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .environment(\.layoutDirection, .leftToRight)
                                    }
                                }
                            } icon: { HanlinSourceIcon(url: source.iconURL) }
                        }
                            .font(HanlinTypography.footnote)
                    }
                }
                if activity.kind != .search, let input = activity.inputPreview {
                    HanlinAgentActivityView.technicalText(input)
                }
                if activity.kind == .search {
                    if activity.status == .completed, activity.errorDescription == nil {
                        switch searchState {
                        case .some(.empty):
                            Text("No results", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.footnote).foregroundStyle(.secondary)
                                .accessibilityIdentifier("hanlin-search-no-results")
                        case .some(.unavailable):
                            Text("Search result details are unavailable.", tableName: "SearchActivity",
                                bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.footnote).foregroundStyle(.secondary)
                                .accessibilityIdentifier("hanlin-search-results-unavailable")
                        default:
                            EmptyView()
                        }
                    }
                    if let error = activity.errorDescription {
                        Text(AgentDiagnosticsRedactor.sanitize(error))
                            .font(HanlinTypography.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                } else if entries.isEmpty {
                    let hasSearchEnvelope = run?.steps.contains {
                        activity.sourceStepIDs.contains($0.id) && $0.output.flatMap { AgentActivityComposer.searchDisplayParts($0) } != nil
                    } == true
                    if let output = activity.outputPreview, !(showsSources && hasSearchEnvelope) {
                        HanlinAgentActivityView.technicalText(output)
                    }
                    if let error = activity.errorDescription {
                        Text(AgentDiagnosticsRedactor.sanitize(error))
                            .font(HanlinTypography.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
                if activity.kind != .search {
                    ForEach(entries) { HanlinAgentActivityView.toolCallDetails($0, showsSources: showsSources && !activity.queries.isEmpty) }
                }
            }
        }
    }


    @MainActor
    private var activityHierarchyTitle: String {
        guard let delegation else { return "" }
        return delegation.agentName + " · " + delegationStatusText
    }

    @MainActor
    private var delegationStatusText: String {
        guard let delegation else { return "" }
        switch delegation.status {
        case .running:
            return isActive ? String(localized: "Working", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
                : String(localized: "Interrupted", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
        case .completed: return String(localized: "Completed", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
        case .failed: return String(localized: "Failed", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
        case .cancelled: return String(localized: "Cancelled", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
        case .skipped: return String(localized: "Skipped", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
        }
    }

    @ViewBuilder
    @MainActor
    private func delegationDetails(_ receipt: AgentDelegationActivity) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !receipt.role.isEmpty {
                Text(receipt.role).font(HanlinTypography.footnote).foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Text([receipt.providerID, receipt.modelID].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(HanlinTypography.caption).foregroundStyle(.secondary)
                .textSelection(.enabled)
            let result = receipt.resultText ?? run?.transcriptItems.filter { $0.kind == .assistantText }
                .compactMap(\.text).joined(separator: "\n") ?? ""
            if result.contains(where: { !$0.isWhitespace }) {
                #if canImport(UIKit)
                HanlinMarkdownView(text: result)
                #else
                Text(result).font(HanlinTypography.footnote).textSelection(.enabled)
                #endif
            }
            if let error = receipt.errorDescription, !error.isEmpty {
                Text(AgentDiagnosticsRedactor.sanitize(error))
                    .font(HanlinTypography.caption).foregroundStyle(.red).textSelection(.enabled)
            }
            if receipt.status == .running, isActive,
               let controls = delegationControls,
               controls.ownerRunID == (ownerRunID ?? run?.id) {
                Button {
                    guard !cancellationRequested else { return }
                    cancellationRequested = true
                    cancellationError = nil
                    Task { @MainActor in
                        do { try await controls.cancel(receipt.id) }
                        catch {
                            cancellationRequested = false
                            cancellationError = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                        }
                    }
                } label: {
                    Label(cancellationRequested
                        ? String(localized: "Cancellation requested", table: "AgentProfiles", bundle: HanlinLocalization.bundle)
                        : String(localized: "Cancel agent", table: "AgentProfiles", bundle: HanlinLocalization.bundle),
                        systemImage: "stop.circle")
                }
                .buttonStyle(.borderless)
                .disabled(cancellationRequested)
                .accessibilityIdentifier("hanlin-agent-cancel-\(receipt.id.uuidString)")
            }
            if let cancellationError {
                Text(cancellationError).font(HanlinTypography.caption).foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("hanlin-agent-result-\(receipt.id.uuidString)")
    }

    @MainActor
    private func delegationBranch(_ child: AgentDelegationActivity, depth: Int) -> some View {
        // Type erasure is confined to the recursive boundary; every branch
        // uses this same original renderer and disclosure implementation.
        AnyView(DelegationBranch(receipt: child, parentIsActive: isActive,
            depth: depth, ownerRunID: ownerRunID ?? run?.id))
            .id(child.id)
    }

    nonisolated private struct DelegationBranch: View {
        let receipt: AgentDelegationActivity
        let parentIsActive: Bool
        let depth: Int
        let ownerRunID: UUID?
        @State private var expanded = true

        @MainActor
        var body: some View {
            HanlinAgentActivityView(run: receipt.run, reasoning: "", reasoningTime: nil,
                legacyToolContent: "", disclosureExpanded: expanded, isExpanded: $expanded,
                isActive: parentIsActive && receipt.status == .running,
                hasAnswerText: receipt.resultText?.isEmpty == false,
                toolApproval: nil, messageState: nil, delegation: receipt,
                hierarchyDepth: depth, ownerRunID: ownerRunID)
                .equatable()
        }
    }

    @MainActor
    private func approvalView(_ pending: ChatToolApprovalPresentation) -> some View {
        let summary = AgentToolApprovalSummary.make(toolName: pending.toolName, reviewText: pending.reviewText)
        return HanlinInlineToolApproval(requestID: pending.requestID, toolName: pending.toolName,
            reviewText: pending.reviewText, remembersDecision: pending.remembersDecision,
            displayTitle: summary.title, systemImage: summary.systemImage,
            scopeSummary: summary.scope, requiresDetailedReview: summary.requiresDetailedReview,
            answer: pending.answer)
            .id(pending.requestID)
    }

    @MainActor
    private func statusText(_ activity: AgentDisplayActivity, approval: AgentToolApproval?) -> String {
        if approval?.disposition == .notApproved { return String(localized: "Not approved", bundle: HanlinLocalization.bundle) }
        if approval?.disposition == .awaiting || approval?.disposition == .providerRequired {
            return String(localized: "Awaiting approval", bundle: HanlinLocalization.bundle)
        }
        switch activity.status {
        case .pending: return isActive ? String(localized: "Pending", bundle: HanlinLocalization.bundle) : ""
        case .running: return ""
        case .completed: return ""
        case .failed: return String(localized: "Failed", bundle: HanlinLocalization.bundle)
        case .cancelled: return String(localized: "Cancelled", bundle: HanlinLocalization.bundle)
        }
    }

    @MainActor
    private func trustedActivityFamily(_ activity: AgentDisplayActivity) -> HanlinToolActivityHeader.Family {
        // Explicit family metadata has precedence over its generic motion
        // preset; otherwise map/file/image tools lose their family identity.
        if let family = activity.executionPresentation?.familyID {
            switch family {
            case .webSearch: return .webSearch
            case .sourceSearch: return .sourceSearch
            case .fileOperation: return .fileOperation
            case .codeExecution: return .codeExecution
            case .command: return .command
            case .imageGeneration: return .imageGeneration
            case .map: return .map
            case .calendarSearch: return .calendarSearch
            case .calendarRead: return .calendarRead
            case .calendarCreate: return .calendarCreate
            case .calendarUpdate: return .calendarUpdate
            case .calendarDelete: return .calendarDelete
            case .calendarComplete: return .calendarComplete
            case .calendarAccess: return .calendarAccess
            case .memorySave: return .memorySave
            case .memoryRecall: return .memoryRecall
            case .memoryUpdate: return .memoryUpdate
            default: break
            }
        }
        if activity.kind == .map { return .map }
        if activity.kind == .search { return .webSearch }
        if let animation = activity.executionPresentation?.animation {
            switch animation {
            case .search: return .webSearch
            case .execution: return .codeExecution
            case .common: return .generic
            }
        }
        return switch activity.executionPresentation?.familyID {
        case .webSearch?: .webSearch
        case .sourceSearch?: .sourceSearch
        case .fileOperation?: .fileOperation
        case .codeExecution?: .codeExecution
        case .command?: .command
        case .imageGeneration?: .imageGeneration
        case .map?: .map
        case .calendarSearch?: .calendarSearch
        case .calendarRead?: .calendarRead
        case .calendarCreate?: .calendarCreate
        case .calendarUpdate?: .calendarUpdate
        case .calendarDelete?: .calendarDelete
        case .calendarComplete?: .calendarComplete
        case .calendarAccess?: .calendarAccess
        case .memorySave?: .memorySave
        case .memoryRecall?: .memoryRecall
        case .memoryUpdate?: .memoryUpdate
        default: .generic
        }
    }

    @MainActor
    private static func sourceReferences(for activity: AgentDisplayActivity,
                                         searchState: AgentActivityComposer.SearchDisplayState? = nil) -> [HanlinSourceReference] {
        // A search state is authoritative, including empty/unavailable. Only
        // non-search rows use the original activity's unprojected source list.
        let sources = searchState?.sourceItems ?? activity.sources
        return sources.compactMap { source in
            guard let rawURL = source.url, let url = URL(string: rawURL),
                  ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
                  let host = url.host, host.lowercased() != "search.local" else { return nil }
            return HanlinSourceReference(id: source.id, title: source.displayTitle, url: url,
                iconURL: HanlinSourceReference.fallbackIconURL(for: url))
        }
    }

    @MainActor
    private static func technicalText(_ text: String) -> some View {
        #if canImport(UIKit)
        HanlinToolDetailsText(AgentDiagnosticsRedactor.sanitize(text))
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        #else
        HanlinToolDetailsText(AgentDiagnosticsRedactor.sanitize(text))
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        #endif
    }

    @MainActor
    private static func toolCallDetails(_ entry: ClassicProjectedToolCallEntry, showsSources: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // The outer row owns title and outcome. Details show the real
            // call's payload once, rather than another nested status card.
            let output = AgentActivityComposer.searchDisplayOutput(entry.output, showsSources: showsSources)
            if !output.isEmpty { technicalText(output) }
            if let error = entry.errorDescription, !error.isEmpty, !output.contains(error) {
                Text(AgentDiagnosticsRedactor.sanitize(error))
                    .font(HanlinTypography.caption).foregroundStyle(.red).textSelection(.enabled)
                    .accessibilityIdentifier("hanlin-tool-content-expanded-text")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-tool-call-row-\(entry.callID)")
    }
}
