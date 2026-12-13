import Foundation
import Observation
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts

struct HanlinTeamRecordedMember: Identifiable, Hashable {
    let id: UUID // Actual child run, not a UI-created receipt.
    let memberID: UUID
    let conversationID: UUID
    let profile: HanlinAgentProfile?
    let entries: [HanlinTranscriptEntry]
    // The coordinator can reject an output schema after the provider stream ends.
    // Only the original activity receipt reports the final team-member outcome.
    var outcome: String {
        for entry in entries.reversed() {
            switch entry.payload {
            case .finished: return "streamFinished"
            case .cancelled: return "streamCancelled"
            case .failed: return "streamFailed"
            default: continue
            }
        }
        return "recorded"
    }
    var output: String {
        entries.compactMap { if case .text(let text) = $0.payload { text } else { nil } }.joined()
    }
}

struct HanlinTeamRunHistory: Identifiable, Hashable {
    let id: String
    let invocationID: UUID
    let conversationID: UUID
    let parentRunID: UUID
    let parentConversationID: UUID
    let rowID: UUID?
    let profile: HanlinAgentProfile
    let definition: HanlinAgentTeamDefinition
    var members: [HanlinTeamRecordedMember]
    var updatedAt: Date?
}

/// Display-only projection of the original canonical records. No Session or
/// authority is reconstructed, and absence of a terminal receipt is explicit.
@MainActor
enum HanlinTeamHistoryProjection {
    static func entries(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                        profileID: UUID) throws -> [HanlinTeamRunHistory] {
        let choices = try HanlinAgentWorkspaceAccess.runChoices(root: root, children: children)
        var sessions = Dictionary(uniqueKeysWithValues:
            try HanlinAppAgentSessionOwner.historicalBindings(in: root).map { ($0.canonicalRunID, $0.session) })
        var parentRecords: [UUID: HanlinConversationRecord] = [:]
        for choice in choices where !choice.isDelegated { parentRecords[choice.id] = root }
        let allowed = Set(choices.map(\.id))
        for record in children {
            for entry in record.entries {
                guard case .hostResultIdentity(_, let call) = entry.payload, allowed.contains(call.runID) else { continue }
                if let previous = sessions[call.runID], previous != call.session { throw HanlinHostError.invalidRecord }
                sessions[call.runID] = call.session; parentRecords[call.runID] = record
            }
        }
        var groups: [String: HanlinTeamRunHistory] = [:]
        for record in children {
            try record.validate()
            guard record.namespace == root.namespace else { throw HanlinHostError.invalidRecord }
            for (runID, lineage) in record.agentRunLineage ?? [:] {
                guard let binding = lineage.team, lineage.delegationID == record.conversationID,
                      let session = sessions[lineage.parentRunID], session.id == lineage.parentSessionID,
                      let parent = parentRecords[lineage.parentRunID],
                      let profile = parent.agentProfileSnapshots?[lineage.parentRunID], profile.id == profileID,
                      let definition = profile.teams.first(where: { $0.id == binding.teamID && $0.revision == binding.teamRevision }),
                      definition.members.contains(where: { $0.id == binding.memberID }) else { continue }
                let key = root.conversationID.uuidString + "/" + binding.invocationID.uuidString
                let member = HanlinTeamRecordedMember(id: runID, memberID: binding.memberID,
                    conversationID: record.conversationID, profile: record.agentProfileSnapshots?[runID],
                    entries: record.entries.filter { $0.runID == runID })
                if var existing = groups[key] {
                    guard existing.parentRunID == lineage.parentRunID,
                          existing.parentConversationID == parent.conversationID, existing.profile == profile,
                          existing.definition == definition, !existing.members.contains(where: { $0.id == runID }) else {
                        throw HanlinHostError.invalidRecord
                    }
                    existing.members.append(member)
                    existing.updatedAt = [existing.updatedAt, member.entries.last?.timestamp].compactMap { $0 }.max()
                    groups[key] = existing
                } else {
                    groups[key] = .init(id: key, invocationID: binding.invocationID,
                        conversationID: root.conversationID, parentRunID: lineage.parentRunID,
                        parentConversationID: parent.conversationID,
                        rowID: choices.first(where: { $0.id == lineage.parentRunID })?.rowID,
                        profile: profile, definition: definition, members: [member], updatedAt: member.entries.last?.timestamp)
                }
            }
        }
        return groups.values.sorted {
            if $0.updatedAt != $1.updatedAt { return ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
            return $0.id < $1.id
        }
    }

    /// Correlates display choices only. Opening the existing browser still issues
    /// and revalidates the original workspace authority for the root and run.
    static func workspaceRuns(for entry: HanlinTeamRunHistory,
                              from originals: [HanlinAgentWorkspaceRun]) -> [HanlinAgentWorkspaceRun] {
        originals.filter { run in
            if run.id == entry.parentRunID {
                return run.conversationID == entry.parentConversationID && run.profileID == entry.profile.id
            }
            return run.isDelegated && entry.members.contains { member in
                member.id == run.id && member.conversationID == run.conversationID
                    && member.profile?.id == run.profileID
            }
        }
    }
}

/// Owns only UI requests and existing controllers. Tasks retain their original
/// admitted owner through completion, including when this panel is dismissed.
@MainActor @Observable
final class HanlinTeamRunCenter {
    let profileID: UUID
    let application: HanlinApplicationContext
    private(set) var profile: HanlinAgentProfile?
    private(set) var candidates: [HanlinAgentProfile] = []
    private(set) var history: [HanlinTeamRunHistory] = []
    private(set) var warnings: [String] = []
    private(set) var controllers: [UUID: HanlinConversationController] = [:]
    private(set) var startedDefinitions: [UUID: HanlinAgentTeamDefinition] = [:]
    private(set) var preparing: Set<UUID> = []
    var error: String?
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

    init(profileID: UUID, application: HanlinApplicationContext) {
        self.profileID = profileID; self.application = application
    }

    private func savedProfile() throws -> HanlinAgentProfile {
        let id = profileID
        let rows = try application.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == id }))
        guard rows.count == 1, let row = rows.first, row.identity == "agent", !row.isHidden,
              let profile = try row.agentProfileSnapshot() else { throw HanlinWorkflowRunUIError.profileUnavailable }
        return profile
    }

    func refresh() {
        do {
            profile = try savedProfile()
            candidates = try application.modelContainer.mainContext.fetch(FetchDescriptor<AllModels>())
                .filter { $0.identity == "agent" && !$0.isHidden && $0.id != profileID }
                .compactMap { try $0.agentProfileSnapshot() }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch { profile = nil; candidates = []; self.error = error.localizedDescription }
        refreshHistory()
    }

    func refreshHistory() {
        var values: [HanlinTeamRunHistory] = [], failures: [String] = []
        do {
            let context = application.modelContainer.mainContext
            let rows = try context.fetch(FetchDescriptor<ChatRecords>(sortBy: [SortDescriptor(\ChatRecords.lastEdited, order: .reverse)]))
            for row in rows where row.agentChildSDKRecordsData != nil {
                guard let conversationID = row.id else { continue }
                do {
                    let namespace = try application.configuration.namespace(conversationID: conversationID, temporary: false)
                    let store = HanlinAppConversationStore(context: context, conversation: row,
                        namespace: namespace, conversationID: conversationID, temporary: false)
                    guard let root = try store.canonicalHistorySnapshot() else { continue }
                    values += try HanlinTeamHistoryProjection.entries(root: root, children: store.childRecordSnapshots(), profileID: profileID)
                } catch { failures.append((row.name ?? conversationID.uuidString) + ": " + error.localizedDescription) }
            }
        } catch { failures.append(error.localizedDescription) }
        history = values.sorted {
            if $0.updatedAt != $1.updatedAt { return ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
            return $0.id < $1.id
        }
        warnings = failures
    }

    func workspaceRuns(for original: HanlinTeamRunHistory) throws -> [HanlinAgentWorkspaceRun] {
        guard original.profile.id == profileID else { throw HanlinHostError.staleContext }
        let row = try application.record(original.conversationID)
        let namespace = try application.configuration.namespace(conversationID: original.conversationID, temporary: false)
        let store = HanlinAppConversationStore(context: application.modelContainer.mainContext, conversation: row,
            namespace: namespace, conversationID: original.conversationID, temporary: false)
        guard let root = try store.canonicalHistorySnapshot() else { throw HanlinHostError.staleContext }
        let children = try store.childRecordSnapshots()
        guard let current = try HanlinTeamHistoryProjection.entries(root: root, children: children, profileID: profileID)
            .first(where: { $0.id == original.id }),
              current.parentRunID == original.parentRunID,
              current.parentConversationID == original.parentConversationID,
              current.profile == original.profile, current.definition == original.definition else {
            throw HanlinHostError.staleContext
        }
        return HanlinTeamHistoryProjection.workspaceRuns(for: current,
            from: try HanlinAgentWorkspaceAccess.runChoices(root: root, children: children))
    }

    func start(_ definition: HanlinAgentTeamDefinition, profile expected: HanlinAgentProfile,
               inputs: HanlinJSONValue, assignments: [UUID: UUID]) throws {
        let current = try savedProfile()
        guard current == expected, current.teams.contains(definition) else { throw HanlinAgentProfileError.revisionConflict }
        try HanlinStandaloneAgentHostCommand.team(id: definition.id, revision: definition.revision,
            inputs: inputs, assignments: assignments).validate(profile: current)
        for member in definition.members {
            if let routing = member.routing, routing.mode != .automatic, assignments[member.id] == nil {
                throw HanlinAgentProfileError.invalid(HanlinTeamText.value("assignmentRequired"))
            }
        }
        let id = try application.createAgentConversation(profileID: profileID, title: definition.title, requiresProvider: false)
        let controller = try application.conversationController(id)
        let stream = try controller.sendTeam(teamID: definition.id, expectedRevision: definition.revision,
            profileID: profileID, inputs: inputs, assignments: assignments)
        controllers[id] = controller; startedDefinitions[id] = definition; preparing.insert(id)
        tasks[id] = Task { @MainActor [self, controller] in
            defer { preparing.remove(id); tasks.removeValue(forKey: id); refreshHistory() }
            do {
                for try await event in stream {
                    switch event {
                    case .admitted, .teamResult: preparing.remove(id); refreshHistory()
                    case .state(let state): if state != .preparing { preparing.remove(id) }
                    case .message, .agentEvent, .approval, .workflowResult: break
                    }
                }
            } catch is CancellationError {} // Canonical child receipts retain their own outcome.
            catch { self.error = error.localizedDescription }
        }
    }

    func stop(conversationID: UUID, admission: HanlinConversationRunAdmission) throws {
        guard let controller = controllers[conversationID], controller.isRunning,
              controller.lastAdmission == admission, admission.conversationID == conversationID,
              admission.profileID == profileID else { throw HanlinHostError.staleContext }
        controller.stop()
    }

    func stopPreparing(_ controller: HanlinConversationController) throws {
        guard controllers[controller.conversationID] === controller,
              tasks[controller.conversationID] != nil, preparing.contains(controller.conversationID),
              controller.state == .preparing, controller.lastAdmission == nil else { throw HanlinHostError.staleContext }
        controller.stop()
    }
}
