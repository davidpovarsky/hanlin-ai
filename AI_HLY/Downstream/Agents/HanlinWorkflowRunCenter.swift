import Foundation
import Observation
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts

/// An original stored or observed workflow. The conversation ID is its actual
/// storage owner, never a generated stand-in for the parent session.
struct HanlinWorkflowRunEntry: Identifiable, Hashable {
    let conversationID: UUID
    let conversationTitle: String
    let temporary: Bool
    let run: HanlinAgentWorkflowRun
    var id: String { conversationID.uuidString + "/" + (temporary ? "temporary/" : "stored/") + run.id.uuidString }
}

struct HanlinWorkflowRecordedCopy: Identifiable {
    let source: HanlinWorkflowRunEntry
    let profile: HanlinAgentProfile
    let definition: HanlinAgentWorkflowDefinition
    var id: UUID { definition.id }
}

enum HanlinWorkflowRunPresentation {
    static func merged(_ groups: [[HanlinWorkflowRunEntry]]) -> [HanlinWorkflowRunEntry] {
        var entries: [String: HanlinWorkflowRunEntry] = [:]
        for group in groups {
            for entry in group {
                if let previous = entries[entry.id], previous.run.updatedAt > entry.run.updatedAt { continue }
                entries[entry.id] = entry
            }
        }
        return entries.values.sorted {
            if $0.run.updatedAt != $1.run.updatedAt { return $0.run.updatedAt > $1.run.updatedAt }
            return $0.id < $1.id
        }
    }

    static func workspaceRuns(for entry: HanlinWorkflowRunEntry,
                              from originals: [HanlinAgentWorkspaceRun]) -> [HanlinAgentWorkspaceRun] {
        guard !entry.temporary else { return [] }
        var identifiers = Set(entry.run.checkpoints.values.compactMap { $0.receipt?.runID })
        identifiers.insert(entry.run.parentRunID)
        // Workflow journal IDs are independent of canonical agent-run identities.
        // Correlate SDK choices only through the original parent and step receipts.
        return originals.filter { identifiers.contains($0.id) }
    }

    static func canResume(_ run: HanlinAgentWorkflowRun, executing: Bool) -> Bool {
        !executing && run.state != .completed &&
            !run.checkpoints.values.contains { [.running, .uncertain, .failed].contains($0.state) }
    }
    static func canRetry(_ checkpoint: HanlinWorkflowStepCheckpoint, executing: Bool) -> Bool {
        !executing && checkpoint.state == .failed &&
            (checkpoint.receipt?.effectState == .notDispatched || checkpoint.receipt?.effectState == .confirmedNoEffect)
    }
    static func canReconcile(_ checkpoint: HanlinWorkflowStepCheckpoint, executing: Bool) -> Bool {
        !executing && (checkpoint.state == .running || checkpoint.state == .uncertain)
    }
}

struct HanlinWorkflowRunApproval: Identifiable {
    let id: UUID
    let owner: HanlinAppAgentSessionOwner
}

enum HanlinWorkflowRunUIError: LocalizedError {
    case contextUnavailable, profileUnavailable, temporaryStandaloneUnavailable, invalidInputs
    var errorDescription: String? {
        let key: String
        switch self {
        case .contextUnavailable: key = "workflow.run.contextUnavailable"
        case .profileUnavailable: key = "workflow.run.profileUnavailable"
        case .temporaryStandaloneUnavailable: key = "workflow.run.temporaryStandaloneUnavailable"
        case .invalidInputs: key = "workflow.run.invalidInputs"
        }
        return HanlinWorkflowRunText.value(key)
    }
}

/// A view owner for requests through the existing controller. It owns no store,
/// engine, journal or workflow coordinator. Tasks retain the original controller
/// while a user-started run continues after this panel is dismissed.
@MainActor @Observable
final class HanlinWorkflowRunCenter {
    let profileID: UUID
    let application: HanlinApplicationContext
    @ObservationIgnored let lifetime: HanlinConversationLifetime?
    private(set) var profile: HanlinAgentProfile?
    private(set) var storedRuns: [HanlinWorkflowRunEntry] = []
    private(set) var historyWarnings: [String] = []
    private(set) var conversationTitles: [UUID: String] = [:]
    private(set) var controllers: [UUID: HanlinConversationController] = [:]
    private(set) var preparingRequests: Set<UUID> = []
    private(set) var cancellationRequests: Set<String> = []
    private(set) var lastResults: [String: HanlinJSONValue] = [:]
    var error: String?
    @ObservationIgnored private let liveOwner: HanlinAppAgentSessionOwner?
    @ObservationIgnored private let liveConversationID: UUID?
    @ObservationIgnored private let liveTemporary: Bool
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

    init(profileID: UUID, application: HanlinApplicationContext,
         liveOwner: HanlinAppAgentSessionOwner? = nil,
         conversationID: UUID? = nil, temporary: Bool = false,
         lifetime: HanlinConversationLifetime? = nil) {
        self.profileID = profileID; self.application = application
        self.liveOwner = liveOwner; liveConversationID = conversationID; liveTemporary = temporary
        self.lifetime = lifetime
    }

    /// The displayed source qualifies this panel; the original workflow keeps
    /// its own target conversation, profile and canonical execution authority.
    func requireSource() throws {
        guard let lifetime else { return }
        guard lifetime.context === application else { throw HanlinHostError.staleContext }
        try lifetime.validateMountedSource()
        if let liveOwner {
            guard liveConversationID == lifetime.conversationID,
                  lifetime.admits(owner: liveOwner, sourceID: lifetime.executionSceneID) else {
                throw HanlinHostError.staleContext
            }
        }
    }

    private var sourceIsCurrent: Bool {
        do { try requireSource(); return true }
        catch { return false }
    }

    private func savedRow() throws -> AllModels {
        try requireSource()
        let id = profileID
        let rows = try application.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>(
            predicate: #Predicate { $0.id == id }))
        guard rows.count == 1, let row = rows.first, row.identity == "agent", !row.isHidden, !row.isDeleted else {
            throw HanlinWorkflowRunUIError.profileUnavailable
        }
        return row
    }

    private func savedProfile() throws -> HanlinAgentProfile {
        guard let profile = try savedRow().agentProfileSnapshot() else { throw HanlinWorkflowRunUIError.profileUnavailable }
        return profile
    }

    func refresh() {
        do { profile = try savedProfile() } catch { profile = nil; self.error = error.localizedDescription }
        refreshHistory()
    }

    func refreshHistory() {
        do { try requireSource() }
        catch { historyWarnings = [error.localizedDescription]; return }
        let context = application.modelContainer.mainContext
        var entries: [HanlinWorkflowRunEntry] = []
        var warnings: [String] = []
        var titles: [UUID: String] = [:]
        do {
            let rows = try context.fetch(FetchDescriptor<ChatRecords>(
                sortBy: [SortDescriptor(\ChatRecords.lastEdited, order: .reverse)]))
            for record in rows {
                guard let id = record.id else { continue }
                titles[id] = record.name ?? ""
                if record.agentChildSDKRecordsData != nil {
                    do {
                        entries += try HanlinAppAgentSessionOwner.workflowRuns(
                            conversation: record, modelContext: context, temporary: false)
                            .filter { $0.profile.id == profileID }
                            .map { .init(conversationID: id, conversationTitle: record.name ?? "",
                                         temporary: false, run: $0) }
                    } catch { warnings.append((record.name ?? id.uuidString) + ": " + error.localizedDescription) }
                }
                if liveTemporary, id == liveConversationID {
                    do {
                        entries += try HanlinAppAgentSessionOwner.workflowRuns(
                            conversation: record, modelContext: context, temporary: true)
                            .filter { $0.profile.id == profileID }
                            .map { .init(conversationID: id, conversationTitle: record.name ?? "",
                                         temporary: true, run: $0) }
                    } catch { warnings.append(error.localizedDescription) }
                }
            }
        } catch { warnings.append(error.localizedDescription) }
        storedRuns = entries
        conversationTitles.merge(titles, uniquingKeysWith: { _, latest in latest })
        // Reuse an existing trigger/headless owner when present. A newly obtained
        // idle controller grants no live status and dispatches nothing.
        for id in Set(entries.filter { !$0.temporary && ![.completed, .cancelled].contains($0.run.state) }.map(\.conversationID)) {
            if controllers[id] == nil, !(id == liveConversationID && liveOwner != nil) {
                do { controllers[id] = try application.conversationController(id) }
                catch { warnings.append(error.localizedDescription) }
            }
        }
        historyWarnings = warnings
    }

    var runs: [HanlinWorkflowRunEntry] {
        guard sourceIsCurrent else { return storedRuns }
        var observed: [HanlinWorkflowRunEntry] = []
        if let liveOwner, let id = liveConversationID {
            let title = conversationTitles[id] ?? ""
            observed += liveOwner.workflowRunSnapshots.values.filter { $0.profile.id == profileID }
                .map { .init(conversationID: id, conversationTitle: title, temporary: liveTemporary, run: $0) }
        }
        for (id, controller) in controllers {
            let title = conversationTitles[id] ?? ""
            observed += controller.sessionOwner.workflowRunSnapshots.values.filter { $0.profile.id == profileID }
                .map { .init(conversationID: id, conversationTitle: title, temporary: false, run: $0) }
        }
        return HanlinWorkflowRunPresentation.merged([storedRuns, observed])
    }

    func entry(_ id: String) -> HanlinWorkflowRunEntry? { runs.first { $0.id == id } }

    func recordedCopy(of original: HanlinWorkflowRunEntry) throws -> HanlinWorkflowRecordedCopy {
        try requireSource()
        refreshHistory()
        guard let current = entry(original.id), current.run.profile.id == profileID else {
            throw HanlinHostError.staleContext
        }
        if !current.temporary { _ = try application.conversation(current.conversationID) }
        let profile = try savedProfile()
        return .init(source: current, profile: profile,
            definition: try HanlinWorkflowEditing.recordedCopy(of: current.run, for: profile))
    }

    func saveRecordedCopy(_ definition: HanlinAgentWorkflowDefinition, from review: HanlinWorkflowRecordedCopy) throws {
        try requireSource()
        refreshHistory()
        guard let current = entry(review.source.id), current.run.profile.id == profileID,
              current.run.definition == review.source.run.definition,
              current.run.profile == review.source.run.profile,
              current.run.parentSession == review.source.run.parentSession,
              review.profile.id == profileID else { throw HanlinHostError.staleContext }
        if !current.temporary { _ = try application.conversation(current.conversationID) }
        let row = try savedRow()
        do {
            try HanlinWorkflowEditing.saveRecordedCopy(definition, copyID: review.id,
                source: current.run, profile: review.profile, row: row,
                context: application.modelContainer.mainContext)
        } catch {
            if HanlinConversationController.retainsDisplayedOperationFailure(error) {
                lifetime?.rememberWriteFailure(error)
            }
            throw error
        }
        refresh()
    }

    func workspaceRuns(for original: HanlinWorkflowRunEntry) throws -> [HanlinAgentWorkspaceRun] {
        try requireSource()
        guard let current = entry(original.id), current.run.profile.id == profileID else {
            throw HanlinHostError.staleContext
        }
        guard !current.temporary else { return [] }
        return HanlinWorkflowRunPresentation.workspaceRuns(for: current,
            from: try application.agentWorkspaceRuns(conversationID: current.conversationID))
    }

    private func owner(for entry: HanlinWorkflowRunEntry) -> HanlinAppAgentSessionOwner? {
        guard sourceIsCurrent else { return nil }
        if entry.conversationID == liveConversationID, entry.temporary == liveTemporary,
           let liveOwner, let uiRunID = liveOwner.workflowControlRunID,
           liveOwner.workflowRunSnapshots[entry.run.id]?.profile.id == profileID,
           liveOwner.isCurrentWorkflow(entry.run.id, uiRunID: uiRunID) {
            return liveOwner
        }
        guard !entry.temporary, let controller = controllers[entry.conversationID],
              let uiRunID = controller.sessionOwner.workflowControlRunID,
              controller.sessionOwner.workflowRunSnapshots[entry.run.id]?.profile.id == profileID,
              controller.sessionOwner.isCurrentWorkflow(entry.run.id, uiRunID: uiRunID) else { return nil }
        return controller.sessionOwner
    }

    func hasLiveOwner(_ entry: HanlinWorkflowRunEntry) -> Bool { owner(for: entry) != nil }
    func isExecuting(_ entry: HanlinWorkflowRunEntry) -> Bool {
        guard let owner = owner(for: entry), let uiRunID = owner.workflowControlRunID else { return false }
        return owner.isWorkflowExecuting(entry.run.id, uiRunID: uiRunID)
    }

    var liveAdmissionIDs: [UUID] {
        guard sourceIsCurrent else { return [] }
        var ids = controllers.values.compactMap { $0.sessionOwner.workflowControlRunID }
        if let id = liveOwner?.workflowControlRunID { ids.append(id) }
        return ids.sorted { $0.uuidString < $1.uuidString }
    }

    var approvals: [HanlinWorkflowRunApproval] {
        guard sourceIsCurrent else { return [] }
        var owners = controllers.values.map(\.sessionOwner)
        if let liveOwner { owners.append(liveOwner) }
        var seen: Set<UUID> = []
        return owners.compactMap {
            guard let id = $0.consent.pending?.id, seen.insert(id).inserted else { return nil }
            return HanlinWorkflowRunApproval(id: id, owner: $0)
        }
    }

    func answerApproval(_ approval: HanlinWorkflowRunApproval, allowed: Bool) throws {
        try requireSource()
        guard approvals.contains(where: { $0.id == approval.id && $0.owner === approval.owner }),
              approval.owner.consent.pending?.id == approval.id else {
            throw HanlinHostError.staleContext
        }
        // Keep the original consent's identity, deadline and remembered policy.
        approval.owner.consent.answer(id: approval.id, allowed: allowed)
    }

    func exportReceipt(for original: HanlinWorkflowRunEntry) throws -> String {
        try requireSource()
        guard let current = entry(original.id), current.run.profile.id == profileID else {
            throw HanlinHostError.staleContext
        }
        return try HanlinWorkflowJSON.display(current.run)
    }

    /// Start only the definition and profile the user actually reviewed.
    func start(_ definition: HanlinAgentWorkflowDefinition, profile expectedProfile: HanlinAgentProfile,
               inputs: HanlinJSONValue) throws {
        try requireSource()
        guard case .object = inputs else { throw HanlinWorkflowRunUIError.invalidInputs }
        let current = try savedProfile()
        guard current == expectedProfile, current.workflows.contains(definition) else {
            throw HanlinAgentProfileError.revisionConflict
        }
        let conversationID = try application.createAgentConversation(
            profileID: current.id, title: definition.title, requiresProvider: false)
        let controller = try application.conversationController(conversationID)
        controllers[conversationID] = controller
        conversationTitles[conversationID] = try application.conversation(conversationID).title
        let command = HanlinAgentWorkflowCommand(operation: .run, workflowID: definition.id, inputs: inputs,
            expectedRevision: definition.revision)
        let (requestID, stream) = try begin(command, on: controller)
        let originalControllerToken = controller.lastRequestID
        if let lifetime {
            do {
                try lifetime.retainOriginalRetirement(id: requestID) { [weak self] in
                    let original = self?.tasks[requestID]
                    original?.cancel()
                    return { if let original { await original.value } }
                }
            } catch {
                if let token = originalControllerToken { controller.stop(ifCurrent: token) }
                preparingRequests.remove(requestID)
                throw error
            }
        }
        tasks[requestID] = Task { @MainActor [self, controller] in
            defer {
                tasks.removeValue(forKey: requestID)
                preparingRequests.remove(requestID)
                lifetime?.originalRetirementFinished(requestID)
            }
            do {
                _ = try await HanlinConversationLifetime.withOriginalOperation(lifetime: lifetime) {
                    try await consume(stream, command: command, controller: controller, requestID: requestID)
                }
            } catch is CancellationError {} // The persisted workflow records its actual effect state.
            catch { self.error = error.localizedDescription }
        }
    }

    func control(_ operation: HanlinAgentWorkflowCommand.Operation, entry original: HanlinWorkflowRunEntry,
                 variables: [String: HanlinJSONValue]? = nil, inputs: HanlinJSONValue? = nil,
                 checkpointPath: String? = nil) async throws {
        try await HanlinConversationLifetime.withOriginalOperation(lifetime: lifetime) {
            try requireSource()
            guard let current = entry(original.id), current.run.profile.id == profileID else {
                throw HanlinHostError.staleContext
            }
            if operation == .intervene, current.run.state == .completed { throw HanlinHostError.staleContext }
            let command = HanlinAgentWorkflowCommand(operation: operation, runID: current.run.id,
                inputs: inputs, variables: variables, checkpointPath: checkpointPath)
            if let owner = owner(for: current), let uiRunID = owner.workflowControlRunID {
                // Capture the actual admission identity before awaiting. The owner
                // rejects a callback after cancellation or a newer request.
                let value: HanlinJSONValue
                do { value = try await owner.controlWorkflow(command, uiRunID: uiRunID) }
                catch {
                    if HanlinConversationController.retainsDisplayedOperationFailure(error) {
                        lifetime?.rememberWriteFailure(error)
                    }
                    throw error
                }
                lastResults[current.id] = value
                if operation == .cancel { cancellationRequests.insert(current.id) }
                refreshHistory()
                return
            }
            guard !current.temporary else { throw HanlinWorkflowRunUIError.temporaryStandaloneUnavailable }
            // Restoring history never creates a fabricated parent. The original
            // controller admits a fresh host operation against this same original row.
            let controller = try application.conversationController(current.conversationID)
            controllers[current.conversationID] = controller
            let (requestID, stream) = try begin(command, on: controller)
            _ = try await consume(stream, command: command, controller: controller, requestID: requestID)
        }
    }

    private func begin(_ command: HanlinAgentWorkflowCommand, on controller: HanlinConversationController) throws
        -> (UUID, AsyncThrowingStream<HanlinConversationUpdate, Error>) {
        let stream = try controller.sendWorkflow(command, profileID: profileID, lifetime: lifetime)
        let requestID = UUID() // UI request identity only; never a workflow/run receipt.
        preparingRequests.insert(requestID)
        return (requestID, stream)
    }

    private func consume(_ stream: AsyncThrowingStream<HanlinConversationUpdate, Error>,
                         command: HanlinAgentWorkflowCommand, controller: HanlinConversationController,
                         requestID: UUID) async throws -> HanlinJSONValue {
        defer {
            preparingRequests.remove(requestID)
            tasks.removeValue(forKey: requestID)
            refreshHistory()
        }
        var returnedValue: HanlinJSONValue?
        for try await update in stream {
            switch update {
            case .admitted:
                preparingRequests.remove(requestID)
            case .workflowResult(let value):
                returnedValue = value
                if let runID = command.runID {
                    let key = controller.conversationID.uuidString + "/stored/" + runID.uuidString
                    lastResults[key] = value
                    if command.operation == .cancel { cancellationRequests.insert(key) }
                }
                refreshHistory()
            case .state(let state):
                if state != .preparing { preparingRequests.remove(requestID) }
            case .message, .agentEvent, .approval, .teamResult:
                break // Original projection/owner already received these exact events.
            }
        }
        if let returnedValue { return returnedValue }
        try Task.checkCancellation()
        throw HanlinHostError.invalidRecord
    }
}
