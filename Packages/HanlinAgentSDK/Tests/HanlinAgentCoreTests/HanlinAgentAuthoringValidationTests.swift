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
