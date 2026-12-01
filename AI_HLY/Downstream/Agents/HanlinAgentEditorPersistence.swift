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
                     context: ModelContext) throws {
        guard !row.isDeleted, row.modelContext === context else {
            throw HanlinAgentProfileError.invalid("The agent is no longer available.")
        }
        let previous = Snapshot(row)
        var copy: AllModels?
        do {
            var candidate = profile
            if let base {
                candidate.model = .init(provider: base.company ?? "", modelID: base.name ?? "")
            }
            try validateKnownCapabilities(candidate, context: context)
            try row.setAgentProfile(candidate)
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
        let profile: String?, history: String?, name: String?, company: String?, displayName: String?
        let icon: String?, summary: String?, instructions: String?, knowledge: String?, cache: String?
        let price: Int16
        let search: Bool, text: Bool, multimodal: Bool, reasoning: Bool, reasoningChange: Bool
        let image: Bool, voice: Bool, tools: Bool

        init(_ row: AllModels) {
            profile = row.agentProfileJSON; history = row.agentProfileHistoryJSON
            name = row.name; company = row.company; displayName = row.displayName
            icon = row.icon; summary = row.briefDescription; instructions = row.characterDesign
            knowledge = row.relatedKnowledge; cache = row.promptCachePolicyJSON
            price = row.price; search = row.supportsSearch; text = row.supportsTextGen
            multimodal = row.supportsMultimodal; reasoning = row.supportsReasoning
            reasoningChange = row.supportReasoningChange; image = row.supportsImageGen
            voice = row.supportsVoiceGen; tools = row.supportsToolUse
        }
        func restore(_ row: AllModels) {
            row.agentProfileJSON = profile; row.agentProfileHistoryJSON = history
            row.name = name; row.company = company; row.displayName = displayName
            row.icon = icon; row.briefDescription = summary; row.characterDesign = instructions
            row.relatedKnowledge = knowledge; row.promptCachePolicyJSON = cache
            row.price = price; row.supportsSearch = search; row.supportsTextGen = text
            row.supportsMultimodal = multimodal; row.supportsReasoning = reasoning
            row.supportReasoningChange = reasoningChange; row.supportsImageGen = image
            row.supportsVoiceGen = voice; row.supportsToolUse = tools
        }
    }
}
