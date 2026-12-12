import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

extension AssistantCapabilitySession {
    /// Profile preferences participate in source preparation without becoming per-message
    /// attachments or changing global tool/MCP preferences.
    var catalogAttachments: [HanlinCapabilityAttachment] {
        var byKey: [String: HanlinCapabilityAttachment] = [:]
        for selection in agentProfile?.tools ?? [] where selection.exposure != .disabled {
            byKey[selection.id] = selection.attachment
        }
        for attachment in capabilityAttachments { byKey[attachment.selectionKey] = attachment }
        for attachment in capabilityRestriction ?? [] { byKey[attachment.selectionKey] = attachment }
        return byKey.values.sorted { $0.selectionKey < $1.selectionKey }
    }

    func permitsSkill(_ id: HanlinSkillID) -> Bool {
        guard permitsRestrictedSkill(id) else { return false }
        guard let agentProfile else { return true }
        return agentProfile.exposure(for: .init(kind: .skill, sourceID: "hanlin.skills",
            capabilityID: id.rawValue)) != .disabled
    }

    /// The scope is frozen for the request, resolved against the same current authority
    /// used by first-request schemas, discovery and execution.
    func prepareAgentProfile(using prepared: AssistantToolBridge.PreparedTools,
                             catalog: HanlinSkillCatalog = .shared,
                             store: SkillStore = .shared,
                             capabilityCatalog: [HanlinComposerCapabilityDescriptor]? = nil) async throws {
        guard let agentProfile else { return }
        try agentProfile.validate()
        let enabled = agentProfile.tools.filter { $0.exposure != .disabled }.map(\.attachment)
        try HanlinComposerCapabilities.validate(enabled, catalog: capabilityCatalog ?? prepared.capabilityCatalog)
        var policies = Dictionary(uniqueKeysWithValues: prepared.authority.schemasByAlias.keys.map {
            ($0, agentProfile.defaultToolExposure)
        })
        var defaults: [String: HanlinJSONValue] = [:]
        var matchingAliases: [String: [String]] = [:]
        for selection in agentProfile.tools where selection.attachment.reference.kind != .skill {
            let aliases = resolvedAliases(for: selection.attachment, using: prepared)
            if selection.exposure == .direct, aliases.isEmpty {
                throw HanlinComposerCapabilityError.unavailable(selection.attachment.title)
            }
            matchingAliases[selection.id] = aliases
        }
        // Apply source/group entries first; a selected action is more specific.
        let ordered = agentProfile.tools.sorted {
            let left = ($0.attachment.reference.capabilityID == "*" ? 0 : 2) + ($0.attachment.actionID == nil ? 0 : 1)
            let right = ($1.attachment.reference.capabilityID == "*" ? 0 : 2) + ($1.attachment.actionID == nil ? 0 : 1)
            return left == right ? $0.id < $1.id : left < right
        }
        for selection in ordered {
            for alias in matchingAliases[selection.id] ?? [] {
                policies[alias] = selection.exposure
                if selection.attachment.configuration != .object([:]) {
                    defaults[alias] = selection.attachment.configuration
                }
            }
        }
        for attachment in capabilityAttachments {
            if attachment.reference.kind == .skill {
                guard let id = try? HanlinSkillID(validating: attachment.reference.capabilityID), permitsSkill(id) else {
                    throw HanlinComposerCapabilityError.invalid("This skill is disabled in the selected agent. Enable it in the agent profile first.")
                }
            }
            for alias in resolvedAliases(for: attachment, using: prepared) where policies[alias] == .disabled {
                throw HanlinComposerCapabilityError.invalid("This capability is disabled in the selected agent. Enable it in the agent profile first.")
            }
        }
        let isInitialResolution = profileAllowedToolAliases == nil
        profileAllowedToolAliases = Set(policies.filter { $0.value != .disabled }.map(\.key))
        profileDirectToolAliases = Set(policies.filter { $0.value == .direct }.map(\.key))
        if capabilityRestriction != nil {
            profileDirectToolAliases = profileDirectToolAliases.filter(permitsToolAlias)
        }
        profileComposerConfigurations = defaults
        if isInitialResolution {
            // MCP/global defaults cannot turn explicitly deferred agent tools into direct schemas.
            exposedToolAliases.formIntersection(profileDirectToolAliases)
            discoveredToolAliases.removeAll { !profileDirectToolAliases.contains($0) }
        } else {
            exposedToolAliases = exposedToolAliases.filter(permitsToolAlias)
            discoveredToolAliases.removeAll { !permitsToolAlias($0) }
        }
        for selection in agentProfile.tools where selection.attachment.reference.kind == .skill && selection.exposure == .direct {
            let rawID = selection.attachment.reference.capabilityID
            if capabilityRestriction != nil,
               let id = try? HanlinSkillID(validating: rawID), !permitsRestrictedSkill(id) { continue }
            guard let skill = catalog.resolve(rawID: rawID),
                  permitsSkill(skill.id),
                  try await catalog.permitsInvocation(skill.id, source: .user, store: store) else {
                throw HanlinComposerCapabilityError.unavailable(selection.attachment.title)
            }
            try requireCurrentCapabilitySkill(skill.id)
            if !isSkillLoaded(skill.id) {
                let text = await catalog.loadInstructions(for: skill)
                try Task.checkCancellation()
                try requireCurrentCapabilitySkill(skill.id)
                recordSkillLoaded(id: skill.id, instructionText: text,
                    preferredToolIDs: skill.preferredToolIDs.filter(permitsToolAlias))
            }
            recordExplicitSkill(skill.id)
            profileDirectToolAliases.formUnion(skill.preferredToolIDs.filter {
                prepared.authority.schemasByAlias[$0] != nil && permitsToolAlias($0)
            })
        }
        exposeTools(aliases: profileDirectToolAliases.sorted())
    }

    func resolvedAliases(for attachment: HanlinCapabilityAttachment,
                         using prepared: AssistantToolBridge.PreparedTools) -> [String] {
        Self.resolveAliases(for: attachment, using: prepared)
    }

    /// The original provider resolver is also used to bind a request restriction.
    /// It remains a projection of the already admitted canonical authority.
    static func resolveAliases(for attachment: HanlinCapabilityAttachment,
                               using prepared: AssistantToolBridge.PreparedTools) -> [String] {
        let names = HanlinComposerCapabilities.explicitNativeNames(in: [attachment])
        let miniAppNames: Set<String>
        if attachment.reference.kind == .miniApp && attachment.reference.capabilityID != "assistantTools",
           let descriptor = HanlinMiniAppAssistantToolExports.descriptors().first(where: {
               $0.reference == attachment.reference
           }) {
            miniAppNames = Set(descriptor.actions.filter {
                attachment.actionID == nil || attachment.actionID == $0.id
            }.map { HanlinMiniAppAssistantToolExports.toolName(installedPackageID: attachment.reference.sourceID,
                entrypointID: attachment.reference.capabilityID, actionID: $0.id) })
        } else { miniAppNames = [] }
        return prepared.authority.backendRoutes.compactMap { entry -> String? in
            switch entry.backend {
            case .native(let provider, let name):
                if names.contains(name) || miniAppNames.contains(name) { return entry.route.alias }
                return attachment.reference.kind == .tool
                    && provider.rawValue == attachment.reference.sourceID
                    && (attachment.reference.capabilityID == name || attachment.reference.capabilityID == "*")
                    ? entry.route.alias : nil
            case .mcp(let serverID, let name):
                return attachment.reference.kind == .mcp
                    && serverID.uuidString.lowercased() == attachment.reference.sourceID.lowercased()
                    && (attachment.reference.capabilityID == "*" || attachment.reference.capabilityID == name)
                    ? entry.route.alias : nil
            case .legacy(let name):
                return attachment.reference.kind == .tool
                    && attachment.reference.sourceID == LegacyToolCanonicalAdapter.providerInstanceIDString
                    && (attachment.reference.capabilityID == name || attachment.reference.capabilityID == "*")
                    ? entry.route.alias : nil
            case .scripting:
                let logical = entry.route.logicalToolID
                return attachment.reference.kind == .tool
                    && attachment.reference.sourceID == logical.providerInstanceID.rawValue
                    && (attachment.reference.capabilityID == logical.localToolID.rawValue || attachment.reference.capabilityID == "*")
                    ? entry.route.alias : nil
            case .declaredContribution:
                let logical = entry.route.logicalToolID
                let matchesKind = UUID(uuidString: logical.providerInstanceID.rawValue) == nil
                    ? attachment.reference.kind == .tool : attachment.reference.kind == .mcp
                return matchesKind
                    && attachment.reference.sourceID == logical.providerInstanceID.rawValue
                    && (attachment.reference.capabilityID == logical.localToolID.rawValue || attachment.reference.capabilityID == "*")
                    ? entry.route.alias : nil
            }
        }.sorted()
    }
}
