import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Validates an actual draft against a fresh projection of existing catalogs.
/// These are declaration checks; the original runtime still owns live admission.
public enum HanlinAgentAuthoringValidation {
    public static func report(_ profile: HanlinAgentProfile, inventory: HanlinAgentAuthoringInventory) -> HanlinAgentAuthoringReport {
        var findings: [HanlinAgentAuthoringReport.Finding] = []
        func add(_ field: String, _ reference: String, _ source: String,
                 _ state: HanlinAgentAuthoringReport.Finding.State, _ explanation: String) {
            findings.append(.init(field: field, reference: reference, source: source, state: state, explanation: explanation))
        }
        do { try HanlinAgentProfileExecutionValidation.validate(profile) }
        catch { add("profile", profile.id.uuidString, "HanlinAgentProfileExecutionValidation", .invalid, error.localizedDescription) }
        let models = inventory.models.filter { $0.reference == profile.model }
        if models.count != 1 {
            add("model", profile.model.modelID, "AllModels", .unavailable, "The requested model is missing or ambiguous in the original model catalog.")
        } else if let model = models.first {
            if let reason = model.unavailabilityReason {
                add("model", model.id.uuidString, "AllModels", .unavailable, reason)
            } else {
                add("model", model.id.uuidString, "AllModels", .requiresRuntimeCheck,
                    "The original model is declared. Credential resolution and provider availability are checked by the real request.")
            }
            if !model.features.contains(.text) {
                add("model", model.id.uuidString, "AllModels", .unsupported, "This model does not declare text generation.")
            }
            if (profile.defaultToolExposure == .direct || profile.tools.contains { $0.exposure == .direct }),
               !model.features.contains(.toolUse) {
                add("tools", model.id.uuidString, "AllModels", .unsupported, "The selected model cannot receive directly exposed tools.")
            }
            if profile.runtime.responseSchema != nil, !model.features.contains(.structuredOutput) {
                add("runtime.responseSchema", model.id.uuidString, "AllModels", .unsupported,
                    "This original provider/model does not declare the requested structured output contract.")
            }
            if profile.runtime.reasoningEffort != nil, !model.features.contains(.reasoning) {
                add("runtime.reasoningEffort", model.id.uuidString, "AllModels", .unsupported,
                    "The configured model does not declare reasoning support.")
            }
        }
        if let fallback = profile.runtime.fallbackModel {
            let matches = inventory.models.filter { $0.reference == fallback }
            if matches.count != 1 {
                add("runtime.fallbackModel", fallback.modelID, "AllModels", .unavailable,
                    "The selected fallback is missing or ambiguous in the original model catalog.")
            } else if let model = matches.first {
                if let reason = model.unavailabilityReason {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .unavailable, reason)
                } else {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .requiresRuntimeCheck,
                        "The selected fallback is declared. Its original host resolver still checks current credentials, capabilities and admission after an eligible initial acquisition failure.")
                }
                if !model.features.contains(.text) {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .unsupported,
                        "The selected fallback does not declare text generation.")
                }
                if (profile.defaultToolExposure == .direct || profile.tools.contains { $0.exposure == .direct }),
                   !model.features.contains(.toolUse) {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .unsupported,
                        "The selected fallback cannot receive this profile's directly exposed tools.")
                }
                if profile.runtime.responseSchema != nil, !model.features.contains(.structuredOutput) {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .unsupported,
                        "The selected fallback does not declare the requested structured output contract.")
                }
                if profile.runtime.reasoningEffort != nil, !model.features.contains(.reasoning) {
                    add("runtime.fallbackModel", model.id.uuidString, "AllModels", .unsupported,
                        "The selected fallback does not declare the requested reasoning support.")
                }
            }
        }

        func capability(_ reference: HanlinCapabilityReference, field: String, actionID: String? = nil,
                        attachment: HanlinCapabilityAttachment? = nil, checkScope: Bool = false) {
            let matches = inventory.capabilities.filter { $0.reference.id == reference.id }
            guard matches.count == 1, let descriptor = matches.first else {
                add(field, reference.id, "HanlinComposerCapabilities.catalog", .unavailable,
                    "This stable capability reference is not uniquely present in the existing catalog."); return
            }
            guard descriptor.reference == reference else {
                add(field, reference.id, "HanlinComposerCapabilities.catalog", .unavailable,
                    "The installed capability revision changed. Select its actual current declaration."); return
            }
            if let attachment {
                let issues = descriptor.validationIssues(for: attachment)
                if !issues.isEmpty {
                    for issue in issues { add(field + "." + issue.key, reference.id, "HanlinComposerCapabilities.catalog", .invalid, issue.message) }
                    return
                }
            } else if let actionID, !descriptor.actions.contains(where: { $0.id == actionID }) {
                add(field, reference.id, "HanlinComposerCapabilities.catalog", .unavailable, "The declared action is unavailable."); return
            }
            if checkScope && profile.exposure(for: reference, actionID: actionID) == .disabled {
                add(field, reference.id, "HanlinAgentProfile.tools", .unavailable, "This operation is disabled in the same profile."); return
            }
            add(field, reference.id, "HanlinComposerCapabilities.catalog", .requiresRuntimeCheck,
                "The selected declaration and configuration match. Live permissions, MCP connection and host availability are checked during execution.")
        }
        for (index, selection) in profile.tools.enumerated() {
            capability(selection.attachment.reference, field: "tools[\(index)]", actionID: selection.attachment.actionID,
                attachment: selection.attachment)
        }
        func apple(_ operationID: String, field: String, executing: Bool) {
            let matches = inventory.appleOperations.filter { $0.operationID == operationID }
            guard matches.count == 1, let operation = matches.first else {
                add(field, operationID, "HanlinAppleCapabilityCatalog", .unavailable, "The native Apple operation is not in the original catalog."); return
            }
            guard operation.implementationStatus == "implemented" else {
                add(field, operationID, operation.sourcePath, .unavailable, "The native operation has not been implemented."); return
            }
            if executing && (!profile.freeAPIAccess || profile.appleOperationIDs.map { !$0.contains(operationID) } == true) {
                add(field, operationID, "HanlinAgentProfile", .unavailable, "The same profile does not allow this free Apple API operation."); return
            }
            add(field, operationID, operation.sourcePath, .requiresRuntimeCheck,
                "The original native implementation is present. OS version, device state, entitlements and permissions are checked by the actual service.")
        }
        for operationID in profile.appleOperationIDs ?? [] { apple(operationID, field: "appleOperationIDs", executing: false) }
        for reference in profile.knowledgeReferences {
            let matches = inventory.knowledge.filter { $0.reference == reference }
            add("knowledgeReferences", reference, "KnowledgeRecords", matches.count == 1 ? .declared : .unavailable,
                matches.count == 1 ? "This is an actual knowledge record in the original application context." : "This knowledge record is missing or ambiguous in the original context.")
        }
        func child(_ reference: HanlinAgentChildReference, field: String) {
            let matches = inventory.agents.filter { $0.id == reference.agentID && $0.id != profile.id }
            guard matches.count == 1, let agent = matches.first,
                  agent.revision > 0,
                  Set(agent.retainedRevisions).count == agent.retainedRevisions.count,
                  agent.retainedRevisions.allSatisfy({ $0 > 0 && $0 < agent.revision }) else {
                add(field, reference.agentID.uuidString, "AllModels.agentProfileHistory", .unavailable,
                    "The selected child is missing, self-referential or has inconsistent original revision history."); return
            }
            let revision = reference.revision ?? agent.revision
            guard revision == agent.revision || agent.retainedRevisions.contains(revision) else {
                add(field, reference.agentID.uuidString, "AllModels.agentProfileHistory", .unavailable,
                    "The explicitly pinned child revision is not retained in the original history."); return
            }
            add(field, agent.id.uuidString + "@" + String(revision),
                revision == agent.revision ? "AllModels.agentProfileJSON" : "AllModels.agentProfileHistory",
                .requiresRuntimeCheck,
                "This exact original revision will be resolved under current host authority and admitted by its independent original Session.")
        }
        for value in profile.children { child(value, field: "children") }
        for team in profile.teams {
            for value in team.savedAgentReferences { child(value, field: "teams.\(team.id).members") }
            for member in team.members {
                for attachment in member.routing?.requiredCapabilities ?? [] {
                    capability(attachment.reference, field: "teams.\(team.id).routing", actionID: attachment.actionID, attachment: attachment)
                }
                if let dynamic = member.dynamicProfile {
                    findings += report(dynamic, inventory: inventory).findings.map {
                        .init(field: "teams.\(team.id).dynamic." + $0.field, reference: $0.reference,
                            source: $0.source, state: $0.state, explanation: $0.explanation)
                    }
                }
            }
        }
        func steps(_ values: [HanlinWorkflowStep], path: String) {
            for step in values {
                let field = path + "." + step.id
                if let reference = step.reference { capability(reference, field: field, actionID: step.actionID, checkScope: true) }
                if let operation = step.appleOperationID { apple(operation, field: field, executing: true) }
                if let agent = step.agent { child(agent, field: field) }
                steps(step.steps, path: field + ".steps")
                steps(step.otherwise, path: field + ".otherwise")
                steps(step.onFailure, path: field + ".onFailure")
            }
        }
        for workflow in profile.workflows { steps(workflow.steps, path: "workflows.\(workflow.id)") }
        if let id = profile.presentationProfileID {
            let matches = inventory.presentations.filter { $0.id == id && $0.version == profile.presentationProfileVersion }
            add("presentationProfileID", id, "OpenUICatalogs.host", matches.count == 1 ? .declared : .unavailable,
                matches.count == 1 ? "The complete original presentation profile, shell and component libraries exist." : "The exact presentation profile version is unavailable.")
        }
        switch profile.home.kind {
        case .standard, .starterPrompts: break
        case .openUI:
            if let id = profile.home.catalogID, !inventory.componentCatalogIDs.contains(id) {
                add("home.catalogID", id, "OpenUICatalogs.host", .unavailable, "The component library is not declared by this host.")
            } else {
                add("home", profile.home.catalogID ?? "inherited", "OpenUICatalogs.host", .requiresRuntimeCheck,
                    "The original component library is available. The actual home source must still be parsed and rendered by the original UI.")
            }
        case .miniApp:
            let apps = inventory.miniApps.filter { $0.id == profile.home.catalogID }
            if apps.count == 1, let app = apps.first, app.appEntrypoints.count == 1,
               profile.home.entrypointID == nil || app.appEntrypoints.first == profile.home.entrypointID {
                add("home", app.id, "HanlinCanonicalMiniAppCatalog", .requiresRuntimeCheck,
                    "The actual installed MiniApp and its single supported app entrypoint are declared. The original host performs launch admission.")
            } else {
                add("home", profile.home.catalogID ?? "", "HanlinCanonicalMiniAppCatalog", .unavailable,
                    "The selected MiniApp or exact supported app entrypoint is unavailable.")
            }
        }
        return .init(findings: findings)
    }
}
