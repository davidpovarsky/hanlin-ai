import Foundation
import SwiftData
import HanlinChatCore
import HanlinHostContracts

/// UI transactions use AllModels' existing versioned writer. A failed save only
/// restores the rows this edit owns; unrelated pending host edits stay intact.
@MainActor
enum HanlinAgentEditorPersistence {
    static func makeRow(profile: HanlinAgentProfile, base: AllModels,
                        position: Int, hidden: Bool = false,
                        cachePolicyJSON: String? = nil, source: HanlinAgentAuthoringSource? = nil,
                        context: ModelContext) throws -> AllModels {
        var profile = profile
        profile.model = .init(provider: base.company ?? "", modelID: restoreBaseModelName(from: base.name ?? ""))
        try profile.validate()
        try validateKnownCapabilities(profile, context: context)
        let row = AllModels(id: profile.id,
            name: profile.model.modelID + "_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: position,
            company: profile.model.provider, isHidden: hidden, systemProvision: false)
        applyCapabilities(from: base, to: row)
        row.promptCachePolicyJSON = cachePolicyJSON
        // A fresh unattached row retains revision 1. Inserting it first would
        // correctly make the writer treat it as an existing legacy agent.
        try row.setAgentProfile(profile, in: context, source: source)
        return row
    }

    static func save(profile: HanlinAgentProfile, row: AllModels, base: AllModels?,
                     copyBase: AllModels?, copyPosition: Int,
                     cacheMutation: HanlinPromptCachePolicyMutation,
                     cachePolicyJSON: String?, copyCachePolicyJSON: String?,
                     draftHistoryRevision: UInt64? = nil, draftRevision: UInt64? = nil,
                     context: ModelContext) throws {
        guard !row.isDeleted, row.modelContext === context else {
            throw HanlinAgentProfileError.invalid("The agent is no longer available.")
        }
        let previous = Snapshot(row)
        var copy: AllModels?
        do {
            var candidate = profile
            if let base {
                candidate.model = .init(provider: base.company ?? "", modelID: restoreBaseModelName(from: base.name ?? ""))
            }
            try validateKnownCapabilities(candidate, context: context)
            guard (draftHistoryRevision == nil) == (draftRevision == nil) else {
                throw HanlinAgentProfileError.revisionConflict
            }
            if let draftHistoryRevision, let draftRevision {
                let history = try row.agentVersionHistory()
                guard history.revision == draftHistoryRevision, history.draft?.revision == draftRevision,
                      history.draft?.profile == candidate else { throw HanlinAgentProfileError.revisionConflict }
                try row.commitAgentProfileDraft(expectedHistoryRevision: draftHistoryRevision,
                    expectedDraftRevision: draftRevision)
            } else {
                try row.setAgentProfile(candidate)
            }
            if let base { applyCapabilities(from: base, to: row) }
            if case .replace = cacheMutation { row.promptCachePolicyJSON = cachePolicyJSON }
            if let copyBase {
                let duplicate = candidate.duplicated(name: candidate.name + " · " + HanlinAgentEditorText.string("Copy"))
                let created = try makeRow(profile: duplicate, base: copyBase, position: copyPosition,
                    hidden: row.isHidden, cachePolicyJSON: copyCachePolicyJSON, context: context)
                copy = created
                context.insert(created)
            }
            try context.save()
        } catch {
            if let copy { context.delete(copy) }
            previous.restore(row)
            throw error
        }
    }

    /// Stage incomplete editor values in the original history column. The live
    /// profile stays unchanged until Save consumes this exact original draft.
    static func stageDraft(_ profile: HanlinAgentProfile, row: AllModels,
                           expectedHistoryRevision: UInt64, expectedDraftRevision: UInt64?,
                           context: ModelContext) throws -> HanlinAgentProfileHistory {
        guard !row.isDeleted, row.modelContext === context, row.id == profile.id else {
            throw HanlinHostError.staleContext
        }
        let previous = Snapshot(row)
        do {
            try row.updateAgentVersionHistory(expectedRevision: expectedHistoryRevision) { history, current in
                if let draft = history.draft {
                    guard draft.revision == expectedDraftRevision,
                          profile.revision == draft.baseProfileRevision, draft.revision < UInt64.max else {
                        throw HanlinAgentProfileError.revisionConflict
                    }
                    history.draft = .init(id: draft.id, revision: draft.revision + 1,
                        baseProfileRevision: draft.baseProfileRevision, profile: profile, source: draft.source)
                } else {
                    guard expectedDraftRevision == nil, profile.revision == current.revision else {
                        throw HanlinAgentProfileError.revisionConflict
                    }
                    history.draft = .init(baseProfileRevision: current.revision, profile: profile)
                }
            }
            let history = try row.agentVersionHistory()
            try context.save()
            return history
        } catch {
            previous.restore(row)
            throw error
        }
    }

    /// A reviewed action may advance its observed history only through this
    /// editor's successful draft save. Foreign revisions must be reviewed again.
    static func prepareVersionChange(profile: HanlinAgentProfile, lastPersistedProfile: HanlinAgentProfile?,
                                     row: AllModels, selection: HanlinAgentEditorHistorySelection,
                                     editorHistoryRevision: UInt64?, editorDraftRevision: UInt64?,
                                     context: ModelContext) throws -> HanlinAgentProfileHistory {
        guard !row.isDeleted, row.modelContext === context, row.id == profile.id,
              row.id == selection.profileID else { throw HanlinHostError.staleContext }
        guard editorHistoryRevision == selection.historyRevision,
              editorDraftRevision == selection.draftRevision,
              try row.agentProfileSnapshot()?.revision == selection.profileRevision else {
            throw HanlinAgentProfileError.revisionConflict
        }
        let history = try row.agentVersionHistory()
        guard history.revision == selection.historyRevision,
              history.draft?.id == selection.draftID,
              history.draft?.revision == selection.draftRevision else {
            throw HanlinAgentProfileError.revisionConflict
        }
        if profile != lastPersistedProfile {
            return try stageDraft(profile, row: row,
                expectedHistoryRevision: selection.historyRevision,
                expectedDraftRevision: selection.draftRevision, context: context)
        }
        return history
    }

    static func discardDraft(row: AllModels, expectedHistoryRevision: UInt64,
                             expectedDraftRevision: UInt64, context: ModelContext) throws -> HanlinAgentProfileHistory {
        guard !row.isDeleted, row.modelContext === context else { throw HanlinHostError.staleContext }
        let previous = Snapshot(row)
        do {
            try row.updateAgentVersionHistory(expectedRevision: expectedHistoryRevision) { history, _ in
                guard history.draft?.revision == expectedDraftRevision else { throw HanlinAgentProfileError.revisionConflict }
                history.draft = nil
            }
            let history = try row.agentVersionHistory()
            try context.save()
            return history
        } catch {
            previous.restore(row)
            throw error
        }
    }

    private static func validateKnownCapabilities(_ profile: HanlinAgentProfile, context: ModelContext?) throws {
        let otherProfiles = try context?.fetch(FetchDescriptor<AllModels>())
            .filter { $0.identity == "agent" && $0.id != profile.id }
            .compactMap { try? $0.agentProfileSnapshot() } ?? []
        let catalog = HanlinComposerCapabilities.catalog()
            + HanlinAgentAssistantToolExports.descriptors(profiles: otherProfiles)
        for selection in profile.tools where selection.exposure != .disabled {
            // Uninstalled references remain importable and visible as unavailable.
            // Installed declarations reuse the same native composer validator.
            guard let descriptor = catalog.first(where: { $0.id == selection.attachment.reference.id }) else { continue }
            let issues = descriptor.validationIssues(for: selection.attachment)
            if !issues.isEmpty { throw HanlinAgentProfileError.invalid(issues.map(\.message).joined(separator: " ")) }
        }
    }

    private static func applyCapabilities(from base: AllModels, to row: AllModels) {
        row.price = base.price
        row.supportsSearch = base.supportsSearch
        row.supportsTextGen = base.supportsTextGen
        row.supportsMultimodal = base.supportsMultimodal
        row.supportsReasoning = base.supportsReasoning
        row.supportReasoningChange = base.supportReasoningChange
        row.supportsImageGen = base.supportsImageGen
        row.supportsVoiceGen = base.supportsVoiceGen
        row.supportsToolUse = base.supportsToolUse
    }

    private struct Snapshot {
        let profile: AllModels.AgentProfileStorageSnapshot
        let cache: String?

        init(_ row: AllModels) {
            profile = .init(row)
            cache = row.promptCachePolicyJSON
        }

        func restore(_ row: AllModels) {
            profile.restore(row)
            row.promptCachePolicyJSON = cache
        }
    }
}
