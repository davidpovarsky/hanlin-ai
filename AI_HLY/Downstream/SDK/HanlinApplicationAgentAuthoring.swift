import Foundation
import HanlinHostContracts
import SwiftData

public struct HanlinAgentProfileVersion: Sendable, Identifiable {
    public var id: Int { profile.revision }
    public let profile: HanlinAgentProfile
    public let metadata: HanlinAgentVersionMetadata?
    public let isCurrent: Bool
    public let historyRevision: UInt64
}

public extension HanlinApplicationContext {
    /// Reads the actual original row. A missing historical revision is an error,
    /// never an implicit request to substitute the currently configured agent.
    func agentProfile(_ profileID: UUID, revision: Int? = nil) throws -> HanlinAgentProfile {
        let row = try authoringAgentRow(profileID)
        guard let current = try row.agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        return try revision.map { try row.agentVersionHistory().profile(revision: $0, current: current) } ?? current
    }

    func agentVersionHistory(_ profileID: UUID) throws -> HanlinAgentProfileHistory {
        try authoringAgentRow(profileID).agentVersionHistory()
    }

    func agentVersions(_ profileID: UUID) throws -> [HanlinAgentProfileVersion] {
        let row = try authoringAgentRow(profileID)
        guard let current = try row.agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        let history = try row.agentVersionHistory()
        return (history.snapshots + [current]).sorted { $0.revision > $1.revision }.map {
            .init(profile: $0, metadata: history.metadata(for: $0.revision),
                isCurrent: $0.revision == current.revision, historyRevision: history.revision)
        }
    }

    func compareAgentVersions(_ profileID: UUID, from: Int, to: Int) throws -> HanlinAgentProfileDiff {
        try .compare(agentProfile(profileID, revision: from), agentProfile(profileID, revision: to))
    }

    /// Status is local version-library metadata, not a permission or test pass.
    /// Publishing/archiving never edits an already pinned run or historical profile.
    @discardableResult
    func setAgentVersionState(_ state: HanlinAgentVersionState, profileID: UUID, revision: Int,
                              expectedHistoryRevision: UInt64, note: String = "") throws -> HanlinAgentProfileHistory {
        let row = try authoringAgentRow(profileID)
        return try saveAuthoringMutation(row) {
            try row.updateAgentVersionHistory(expectedRevision: expectedHistoryRevision) { history, current in
                try history.setState(state, for: revision, current: current, note: note)
            }
            return try row.agentVersionHistory()
        }
    }

    /// Save incomplete typed editor state without changing the live profile.
    /// A stale draft remains available for comparison until explicitly discarded.
    @discardableResult
    func saveAgentDraft(_ profile: HanlinAgentProfile, expectedHistoryRevision: UInt64,
                        expectedDraftRevision: UInt64? = nil,
                        source: HanlinAgentAuthoringSource? = nil) throws -> HanlinAgentProfileDraft {
        let row = try authoringAgentRow(profile.id)
        return try saveAuthoringMutation(row) {
            try row.updateAgentVersionHistory(expectedRevision: expectedHistoryRevision) { history, current in
                if let previous = history.draft {
                    guard previous.revision == expectedDraftRevision,
                          profile.revision == previous.baseProfileRevision, previous.revision < UInt64.max else {
                        throw HanlinAgentProfileError.revisionConflict
                    }
                    history.draft = .init(id: previous.id, revision: previous.revision + 1,
                        baseProfileRevision: previous.baseProfileRevision, profile: profile,
                        source: source ?? previous.source)
                } else {
                    guard expectedDraftRevision == nil, profile.revision == current.revision else {
                        throw HanlinAgentProfileError.revisionConflict
                    }
                    history.draft = .init(baseProfileRevision: current.revision, profile: profile, source: source)
                }
            }
            guard let draft = try row.agentVersionHistory().draft else { throw HanlinHostError.invalidRecord }
            return draft
        }
    }

    @discardableResult
    func commitAgentDraft(profileID: UUID, expectedHistoryRevision: UInt64,
                          expectedDraftRevision: UInt64) throws -> HanlinAgentProfile {
        let row = try authoringAgentRow(profileID)
        return try saveAuthoringMutation(row) {
            try row.commitAgentProfileDraft(expectedHistoryRevision: expectedHistoryRevision,
                expectedDraftRevision: expectedDraftRevision)
            guard let value = try row.agentProfileSnapshot() else { throw HanlinHostError.invalidRecord }
            return value
        }
    }

    func discardAgentDraft(profileID: UUID, expectedHistoryRevision: UInt64,
                           expectedDraftRevision: UInt64) throws {
        let row = try authoringAgentRow(profileID)
        try saveAuthoringMutation(row) {
            try row.updateAgentVersionHistory(expectedRevision: expectedHistoryRevision) { history, _ in
                guard history.draft?.revision == expectedDraftRevision else { throw HanlinAgentProfileError.revisionConflict }
                history.draft = nil
            }
        }
    }

    /// Restore is a new monotonically numbered configuration, preserving every
    /// old snapshot and any separately saved editor draft.
    @discardableResult
    func restoreAgentVersion(profileID: UUID, revision: Int, expectedProfileRevision: Int,
                             expectedHistoryRevision: UInt64) throws -> HanlinAgentProfile {
        let row = try authoringAgentRow(profileID)
        return try saveAuthoringMutation(row) {
            guard try row.agentProfileSnapshot()?.revision == expectedProfileRevision,
                  try row.agentVersionHistory().revision == expectedHistoryRevision else {
                throw HanlinAgentProfileError.revisionConflict
            }
            try row.restoreAgentProfile(revision: revision)
            guard let value = try row.agentProfileSnapshot() else { throw HanlinHostError.invalidRecord }
            return value
        }
    }

    @discardableResult
    func saveAgentProfile(_ profile: HanlinAgentProfile) throws -> HanlinAgentProfile {
        let row = try authoringAgentRow(profile.id)
        return try saveAuthoringMutation(row) {
            try row.setAgentProfile(profile)
            guard let value = try row.agentProfileSnapshot() else { throw HanlinHostError.invalidRecord }
            return value
        }
    }

    /// An explicit create/save action uses the original model row and writer.
    /// Merely generating or editing a draft never calls this method.
    @discardableResult
    func createAgentProfile(_ profile: HanlinAgentProfile, source: HanlinAgentAuthoringSource? = nil) throws -> HanlinAgentProfile {
        let context = modelContainer.mainContext
        let rows = try context.fetch(FetchDescriptor<AllModels>())
        guard !rows.contains(where: { $0.id == profile.id }) else { throw HanlinAgentProfileError.identityMismatch }
        let bases = rows.filter { $0.identity == "model" && !$0.isDeleted && $0.company == profile.model.provider
            && restoreBaseModelName(from: $0.name ?? "") == profile.model.modelID }
        guard bases.count == 1 else { throw HanlinAgentProfileError.invalid("Choose one installed original base model.") }
        let position = rows.compactMap(\.position).max().flatMap { value -> Int? in
            let next = value.addingReportingOverflow(1); return next.overflow ? nil : next.partialValue
        }
        let row = AllModels(id: profile.id, name: profile.model.modelID + "_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: position,
            company: profile.model.provider, systemProvision: false)
        try row.setAgentProfile(profile, in: context, source: source)
        context.insert(row)
        do { try context.save() }
        catch { context.delete(row); throw error }
        guard let value = try row.agentProfileSnapshot() else { throw HanlinHostError.invalidRecord }
        return value
    }
}

extension HanlinApplicationContext {
    func authoringAgentRow(_ profileID: UUID) throws -> AllModels {
        let row = try HanlinApplicationModelAccess(context: modelContainer.mainContext).model(profileID)
        guard !row.isDeleted, row.identity == "agent", row.modelContext === modelContainer.mainContext else {
            throw HanlinHostError.staleContext
        }
        return row
    }

    private func saveAuthoringMutation<Value>(_ row: AllModels, _ mutation: () throws -> Value) throws -> Value {
        let before = AllModels.AgentProfileStorageSnapshot(row)
        do {
            let value = try mutation()
            try modelContainer.mainContext.save()
            return value
        } catch { before.restore(row); throw error }
    }
}
