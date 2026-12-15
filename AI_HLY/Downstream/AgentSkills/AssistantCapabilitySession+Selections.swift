import Foundation
import HanlinPlatformContracts
import HanlinHostContracts

extension AssistantCapabilitySession {
    #if !HANLIN_ASSISTANT_CAPABILITIES_SDK
    /// Resolve provider identities once per request and refresh the same snapshot
    /// after a catalog refresh. No tool executes while preparing these selections.
    @MainActor
    func prepareExplicitSelections(using prepared: AssistantToolBridge.PreparedTools,
                                   catalog: HanlinSkillCatalog = .shared,
                                   store: SkillStore = .shared,
                                   capabilityCatalog: [HanlinComposerCapabilityDescriptor]? = nil) async throws {
        try bindCapabilityRestriction(attachments: prepared.capabilityRestriction,
            routes: prepared.restrictedToolRoutes ?? [:], skills: prepared.restrictedSkillIDs ?? [])
        try await prepareAgentProfile(using: prepared, catalog: catalog, store: store, capabilityCatalog: capabilityCatalog)
        workflowInputSchema = { [weak self] step in
            guard let self, let reference = step.reference else { return nil }
            let aliases = self.resolvedAliases(for: .init(reference: reference, title: step.title.isEmpty ? reference.capabilityID : step.title, actionID: step.actionID), using: prepared)
            guard aliases.count == 1, let alias = aliases.first,
                  let wrapper = prepared.authority.schemasByAlias[alias],
                  let function = wrapper["function"] as? [String: Any],
                  let parameters = function["parameters"] as? [String: Any] else { return nil }
            return try HanlinJSONValue.decodeCanonicalJSON(JSONSerialization.data(withJSONObject: parameters), limits: .unbounded)
        }
        try await prepareExplicitSelections(availableAliases: Set(prepared.authority.schemasByAlias.keys),
            resolveAliases: { self.resolvedAliases(for: $0, using: prepared) },
            catalog: catalog, store: store,
            capabilityCatalog: capabilityCatalog ?? prepared.capabilityCatalog)
    }
    #endif

    @MainActor
    func prepareExplicitSelections(availableAliases: Set<String>,
                                   resolveAliases: @MainActor (HanlinCapabilityAttachment) throws -> [String],
                                   catalog: HanlinSkillCatalog = .shared,
                                   store: SkillStore = .shared,
                                   capabilityCatalog: [HanlinComposerCapabilityDescriptor]? = nil) async throws {
        guard !capabilityAttachments.isEmpty else { return }
        try HanlinComposerCapabilities.validate(capabilityAttachments, catalog: capabilityCatalog)
        var aliasesByAttachment: [UUID: [String]] = [:]
        for attachment in capabilityAttachments {
            if attachment.reference.kind == .skill {
                guard let skill = catalog.resolve(rawID: attachment.reference.capabilityID),
                      capabilityRestriction == nil || permitsSkill(skill.id),
                      try await catalog.permitsInvocation(skill.id, source: .user, store: store) else {
                    throw HanlinComposerCapabilityError.unavailable(attachment.title)
                }
                try Task.checkCancellation()
                try requireCurrentCapabilitySkill(skill.id)
                guard catalog.isCurrentEnabledSkill(skill, store: store) else {
                    throw HanlinComposerCapabilityError.unavailable(attachment.title)
                }
                if !isSkillLoaded(skill.id) {
                    let instructions = await catalog.loadInstructions(for: skill)
                    try Task.checkCancellation()
                    try requireCurrentCapabilitySkill(skill.id)
                    guard catalog.isCurrentEnabledSkill(skill, store: store) else {
                        throw HanlinComposerCapabilityError.unavailable(attachment.title)
                    }
                    recordSkillLoaded(id: skill.id, instructionText: instructions,
                                      preferredToolIDs: skill.preferredToolIDs)
                }
                recordExplicitSkill(skill.id)
                let hints = skill.preferredToolIDs.filter { availableAliases.contains($0) }
                exposeTools(aliases: hints)
                aliasesByAttachment[attachment.id] = hints
                continue
            }
            let aliases = try resolveAliases(attachment)
            guard !aliases.isEmpty else { throw HanlinComposerCapabilityError.unavailable(attachment.title) }
            aliasesByAttachment[attachment.id] = aliases
        }
        try requireCurrentCapabilityRestriction()
        try bindExplicitTools(aliasesByAttachment)
    }

    @MainActor
    func retainCurrentlyEligibleSkills(modelSkills: [HanlinSkillDescriptor],
                                      catalog: HanlinSkillCatalog = .shared,
                                      store: SkillStore = .shared) async {
        var allowed = Set(modelSkills.map(\.id).filter(permitsSkill))
        let selected = capabilityRestriction == nil ? explicitlySelectedSkillIDs : explicitlySelectedSkillIDs.union(restrictedSkillIDs)
        for id in selected {
            if permitsSkill(id), (try? await catalog.permitsInvocation(id, source: .user, store: store)) == true {
                allowed.insert(id)
            }
        }
        if capabilityRestriction != nil, !restrictedSkillIDs.isSubset(of: allowed) {
            revokeCapabilityRestriction()
            return
        }
        retainLoadedSkills(allowedIDs: allowed)
    }
}
