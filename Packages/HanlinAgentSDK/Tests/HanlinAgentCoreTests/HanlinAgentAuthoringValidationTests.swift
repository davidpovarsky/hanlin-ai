import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinAgentAuthoringValidationTests {
    private func fixture() -> (HanlinAgentProfile, HanlinAgentAuthoringInventory, HanlinComposerCapabilityDescriptor) {
        let model = HanlinModelReference(provider: "fixture", modelID: "base")
        let profile = HanlinAgentProfile(name: "Actual draft contract", model: model)
        let tool = HanlinComposerCapabilityDescriptor(reference: .init(kind: .tool, sourceID: "native.swift",
            capabilityID: "apple_notifications"), title: "Notifications", configuration: .init(panels: [
                .init(id: "settings", title: "Settings", fields: [
                    .init(key: "quiet", title: "Quiet", kind: .toggle, defaultValue: .bool(false))
                ])
            ]))
        let inventory = HanlinAgentAuthoringInventory(models: [
            .init(id: UUID(), reference: model, title: "Declared fixture", features: [.text, .toolUse, .structuredOutput])
        ], capabilities: [tool], appleOperations: [
            .init(operationID: "apple.notifications.pending", title: "Pending", frameworks: ["UserNotifications"],
                requestSchemaJSON: #"{"type":"object"}"#, implementationStatus: "implemented",
                runtimeAvailability: "unknown", sourcePath: "OriginalNotifications.swift", documentationURLs: [])
        ], presentations: [.init(id: "hanlin.research", version: 1, shellID: "hanlin.research", catalogIDs: ["original@1"])])
        return (profile, inventory, tool)
    }

    @Test func generatedCodableProposalKeepsExactIdentityAndNoFallbackOnBadResponse() throws {
        let (profile, _, tool) = fixture()
        var generated = profile
        generated.instructions = "Instructions actually returned by the producer"
        generated.tools = [.init(attachment: tool.makeAttachment(), exposure: .direct)]
        let proposal = HanlinAgentCreationProposal(profile: generated, explanation: "Use the existing native tool.")
        let bytes = try JSONEncoder().encode(proposal)
        let decoded = try HanlinAgentCreationProposal.decode(bytes, expectedProfileID: profile.id, expectedRevision: 1)
        #expect(decoded == proposal)
        #expect(throws: HanlinAgentProfileError.identityMismatch) {
            try HanlinAgentCreationProposal.decode(bytes, expectedProfileID: UUID(), expectedRevision: 1)
        }
        #expect(throws: HanlinAgentProfileError.revisionConflict) {
            try HanlinAgentCreationProposal.decode(bytes, expectedProfileID: profile.id, expectedRevision: 2)
        }
        #expect(throws: (any Error).self) {
            try HanlinAgentCreationProposal.decode(Data(("Here is a draft:\n" + String(decoding: bytes, as: UTF8.self)).utf8),
                expectedProfileID: profile.id, expectedRevision: 1)
        }
    }

    @Test func validDeclarationsAreNeverClaimedAsRuntimeOrPermissionSuccess() {
        var (profile, inventory, tool) = fixture()
        profile.tools = [.init(attachment: tool.makeAttachment(), exposure: .direct)]
        profile.presentationProfileID = "hanlin.research"; profile.presentationProfileVersion = 1
        profile.appleOperationIDs = ["apple.notifications.pending"]
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: inventory)
        #expect(report.canSave)
        #expect(report.findings.contains { $0.field == "tools[0]" && $0.state == .requiresRuntimeCheck })
        #expect(report.findings.contains { $0.reference == "apple.notifications.pending" && $0.source == "OriginalNotifications.swift" })
        #expect(report.findings.contains { $0.field == "presentationProfileID" && $0.state == .declared })
    }

    @Test func identicalToolNamesCannotInventAnotherProvidersCapability() {
        var (profile, inventory, tool) = fixture()
        var selection = tool.makeAttachment()
        selection.reference.sourceID = "different-provider"
        profile.tools = [.init(attachment: selection, exposure: .direct)]
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: inventory)
        #expect(!report.canSave && report.findings.contains { $0.field == "tools[0]" && $0.state == .unavailable })
        selection = tool.makeAttachment(); selection.reference.revision = "invented"
        profile.tools = [.init(attachment: selection)]
        #expect(!HanlinAgentAuthoringValidation.report(profile, inventory: inventory).canSave)
    }

    @Test func modelAndExactPresentationSupportAreRequired() {
        var (profile, inventory, _) = fixture()
        let textOnly = HanlinAgentAuthoringInventory(models: [
            .init(id: UUID(), reference: profile.model, title: "Text only", features: [.text])
        ], capabilities: inventory.capabilities)
        profile.defaultToolExposure = .direct
        profile.runtime.responseSchema = .object(["type": .string("object")])
        profile.presentationProfileID = "hanlin.research"; profile.presentationProfileVersion = 99
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: textOnly)
        #expect(!report.canSave)
        #expect(report.findings.contains { $0.field == "tools" && $0.state == .unsupported })
        #expect(report.findings.contains { $0.field == "runtime.responseSchema" && $0.state == .unsupported })
        #expect(report.findings.contains { $0.field == "presentationProfileID" && $0.state == .unavailable })
    }

    @Test func nativeWorkflowRespectsSameProfilesDisabledScope() {
        var (profile, inventory, _) = fixture()
        profile.freeAPIAccess = false
        profile.workflows = [.init(title: "Read pending", steps: [
            .init(id: "pending", kind: .appleAPI, appleOperationID: "apple.notifications.pending")
        ])]
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: inventory)
        #expect(!report.canSave)
        #expect(report.findings.contains { $0.field.hasPrefix("workflows.") && $0.source == "HanlinAgentProfile" })
    }

    @Test func missingComponentsRemainProposalsAndCannotBecomeInstalledReferences() {
        var (profile, inventory, _) = fixture()
        let missingID = UUID()
        profile.children = [.init(agentID: missingID, revision: 1)]
        profile.home = .init(kind: .miniApp, catalogID: "uninstalled", entrypointID: "invented")
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: inventory)
        #expect(!report.canSave)
        #expect(report.findings.contains { $0.field == "children" && $0.state == .unavailable })
        #expect(report.findings.contains { $0.field == "home" && $0.state == .unavailable })
        #expect(inventory.agents.isEmpty && inventory.miniApps.isEmpty)
    }
}

extension HanlinAgentAuthoringValidationTests {
    @Test func actualFallbackDeclarationStillRequiresOriginalRuntimeAdmission() {
        var (profile, inventory, _) = fixture()
        let target = HanlinModelReference(provider: "fallback-provider", modelID: "target")
        profile.runtime.fallbackModel = target
        let current = HanlinAgentAuthoringInventory(models: inventory.models + [
            .init(id: UUID(), reference: target, title: "Existing target", features: [.text, .toolUse, .structuredOutput])
        ], capabilities: inventory.capabilities)
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: current)
        let findings = report.findings.filter { $0.field == "runtime.fallbackModel" }
        #expect(report.canSave && findings.count == 1)
        #expect(findings.first?.state == .requiresRuntimeCheck && findings.first?.source == "AllModels")
        #expect(profile.runtime.fallbackModel == target && profile.model != target)
    }

    @Test(arguments: [0, 1, 2, 3])
    func unavailableOrAmbiguousFallbackCannotBeSaved(mode: Int) {
        var (profile, inventory, _) = fixture()
        let target = HanlinModelReference(provider: "fallback-provider", modelID: "target")
        profile.runtime.fallbackModel = target
        let entries: [HanlinAgentAuthoringInventory.Model]
        switch mode {
        case 0: entries = []
        case 1:
            entries = (0..<2).map { _ in .init(id: UUID(), reference: target, title: "Duplicate", features: [.text, .toolUse]) }
        case 2:
            entries = [.init(id: UUID(), reference: target, title: "Unavailable", features: [.text, .toolUse],
                unavailabilityReason: "Current original target is unavailable")]
        default:
            entries = [.init(id: UUID(), reference: .init(provider: "different-provider", modelID: target.modelID),
                title: "Same model name, different provider", features: [.text, .toolUse])]
        }
        let current = HanlinAgentAuthoringInventory(models: inventory.models + entries, capabilities: inventory.capabilities)
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: current)
        #expect(!report.canSave)
        #expect(report.findings.contains { $0.field == "runtime.fallbackModel" && $0.state == .unavailable })
    }

    @Test(arguments: [0, 1, 2, 3])
    func fallbackDeclarationMustPreserveTheRequestedModelCapabilities(mode: Int) {
        var (profile, inventory, _) = fixture()
        let target = HanlinModelReference(provider: "fallback-provider", modelID: "target")
        profile.runtime.fallbackModel = target
        profile.defaultToolExposure = .direct
        if mode == 2 { profile.runtime.responseSchema = .object(["type": .string("object")]) }
        if mode == 3 { profile.runtime.reasoningEffort = "medium" }
        var features = inventory.models[0].features
        switch mode {
        case 0: features.removeAll { $0 == .text }
        case 1: features.removeAll { $0 == .toolUse }
        case 2: features.removeAll { $0 == .structuredOutput }
        default: break // The original fixture deliberately does not declare reasoning.
        }
        let current = HanlinAgentAuthoringInventory(models: [
            .init(id: inventory.models[0].id, reference: profile.model, title: "Primary",
                features: [.text, .toolUse, .structuredOutput, .reasoning]),
            .init(id: UUID(), reference: target, title: "Missing requested capability", features: features)
        ], capabilities: inventory.capabilities)
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: current)
        #expect(!report.canSave)
        #expect(report.findings.contains { $0.field == "runtime.fallbackModel" && $0.state == .unsupported })
        #expect(!report.findings.contains { $0.field == "model" && $0.blocksSave })
    }

    @Test func retainedChildRevisionIsDeclaredWithoutReplacingTheCurrentCatalogEntry() {
        var (owner, inventory, _) = fixture()
        var child = HanlinAgentProfile(name: "Current child", model: owner.model)
        child.revision = 2
        owner.children = [.init(agentID: child.id, revision: 1)]
        let agents = [HanlinAgentAuthoringInventory.Agent(profile: child, retainedRevisions: [1])]
        let current = HanlinAgentAuthoringInventory(models: inventory.models,
            capabilities: inventory.capabilities, agents: agents)
        let report = HanlinAgentAuthoringValidation.report(owner, inventory: current)
        #expect(report.canSave)
        #expect(report.findings.contains {
            $0.field == "children" && $0.reference == child.id.uuidString + "@1"
                && $0.source == "AllModels.agentProfileHistory" && $0.state == .requiresRuntimeCheck
        })
        #expect(current.agents.count == 1 && current.agents[0].revision == 2)
        owner.children = [.init(agentID: child.id)]
        #expect(HanlinAgentAuthoringValidation.report(owner, inventory: current).findings.contains {
            $0.field == "children" && $0.reference == child.id.uuidString + "@2"
                && $0.source == "AllModels.agentProfileJSON"
        })
    }

    @Test func missingOrInconsistentRetainedDeclarationsRemainUnavailable() {
        var (owner, inventory, _) = fixture()
        var child = HanlinAgentProfile(name: "Current child", model: owner.model)
        child.revision = 2
        owner.children = [.init(agentID: child.id, revision: 1)]
        let invalid: [[Int]] = [[], [1, 1], [2], [3], [-1]]
        for revisions in invalid {
            let current = HanlinAgentAuthoringInventory(models: inventory.models,
                capabilities: inventory.capabilities,
                agents: [.init(profile: child, retainedRevisions: revisions)])
            let report = HanlinAgentAuthoringValidation.report(owner, inventory: current)
            #expect(!report.canSave)
            #expect(report.findings.contains { $0.field == "children" && $0.state == .unavailable })
        }
    }

    @Test func olderAgentInventoryWireRemainsCurrentOnly() throws {
        let (profile, _, _) = fixture()
        let current = HanlinAgentAuthoringInventory.Agent(profile: profile)
        var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(current)) as? [String: Any])
        legacy.removeValue(forKey: "retainedRevisions")
        let restored = try JSONDecoder().decode(HanlinAgentAuthoringInventory.Agent.self,
            from: JSONSerialization.data(withJSONObject: legacy))
        #expect(restored == current && restored.retainedRevisions.isEmpty)
        var updated = profile; updated.revision = 2
        let declared = HanlinAgentAuthoringInventory.Agent(profile: updated, retainedRevisions: [1])
        #expect(try JSONDecoder().decode(HanlinAgentAuthoringInventory.Agent.self,
            from: JSONEncoder().encode(declared)) == declared)
    }

}
