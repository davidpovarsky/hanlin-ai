import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@Suite @MainActor struct HanlinAgentCreatorPrivacyTests {
    @Test func originalRedactorMasksNestedNaturalValuesBeforeCodablePromptEncoding() throws {
        let secret = "actual-private-fixture-value"
        var profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "base"))
        profile.home.content = .object(["nested": .object(["outputOwnerPassword": .string(secret)])])
        profile.tools = [.init(attachment: .init(reference: .init(kind: .tool, sourceID: "native.swift",
            capabilityID: "read"), title: "Read", configuration: .object(["authorization": .string("Bearer " + secret)])))]
        let protected = try HanlinAgentCreatorPrivacy.profileTemplate(profile)
        let encoded = String(decoding: try JSONEncoder().encode(protected), as: UTF8.self)
        #expect(!encoded.contains(secret))
        #expect(profile.home.content != protected.home.content)
        #expect(try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).count == 2)
        #expect(protected.id == profile.id && protected.model == profile.model)
    }

    @Test func workflowAndTeamConditionsDoNotLeakLiteralCredentialsIntoCreatorPrompt() throws {
        let secret = "private-condition-fixture"
        var profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "base"))
        profile.workflows = [.init(title: "Original", defaultInputs: ["password": .string(secret)], steps: [
            .init(id: "guard", kind: .branch,
                condition: .equals(.literal(.object(["accessToken": .string(secret)])), .literal(.string("expected"))))
        ])]
        let projected = try HanlinAgentCreatorPrivacy.profileTemplate(profile)
        #expect(!String(decoding: try JSONEncoder().encode(projected), as: UTF8.self).contains(secret))
        #expect(profile.workflows[0].defaultInputs["password"] == .string(secret))
        #expect(try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).contains { $0.field == "workflows" && $0.blocksSave })
    }

    @Test func currentCapabilityDefaultsAreProjectedWithoutSecretValuesOrChangedReferences() throws {
        let descriptor = HanlinComposerCapabilityDescriptor(reference: .init(kind: .miniApp, sourceID: "installed",
            capabilityID: "assistant", revision: "9"), title: "Installed", configuration: .init(panels: [
                .init(id: "p", title: "Options", fields: [
                    .init(key: "apiKey", title: "Key", kind: .text, defaultValue: .string("private-value")),
                    .init(key: "enabled", title: "Enabled", kind: .toggle, defaultValue: .bool(true))
                ])
            ]))
        let safe = HanlinAgentCreatorPrivacy.catalogDescriptor(descriptor)
        #expect(safe.reference == descriptor.reference)
        #expect(safe.configuration?.panels[0].fields[0].defaultValue == nil)
        #expect(safe.configuration?.panels[0].fields[1].defaultValue == .bool(true))
        #expect(descriptor.configuration?.panels[0].fields[0].defaultValue == .string("private-value"))
    }

    @Test func wholePromptScrubsCredentialEchoesAcrossTextAndCatalogProjections() throws {
        let secret = "private-fixture-value"
        var profile = HanlinAgentProfile(name: "Original", model: .init(provider: "fixture", modelID: "actual"))
        profile.instructions = "Stored echo: " + secret
        profile.home.content = .object(["password": .string(secret)])
        let inventory = HanlinAgentAuthoringInventory(models: [
            .init(id: UUID(), reference: profile.model, title: secret, features: [.text])
        ], capabilities: [])
        let prompt = try HanlinAgentCreatorPrompt.system(template: profile, inventory: inventory)
        #expect(!prompt.contains(secret))
        #expect(prompt.contains(profile.id.uuidString) && profile.instructions.hasSuffix(secret))
        profile.instructions = "Use Authorization: Bearer " + secret
        #expect(try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).contains { $0.field == "instructions" && $0.blocksSave })
    }

    @Test func promptUsesOriginalCodecAndCatalogWithoutPretendingToGenerateOrTest() throws {
        let profile = HanlinAgentProfile(name: "Template", model: .init(provider: "fixture", modelID: "actual"))
        let inventory = HanlinAgentAuthoringInventory(models: [
            .init(id: UUID(), reference: profile.model, title: "Installed declaration", features: [.text])
        ], capabilities: [])
        let prompt = try HanlinAgentCreatorPrompt.system(template: profile, inventory: inventory)
        #expect(prompt.contains(profile.id.uuidString))
        #expect(prompt.contains("Installed declaration") && prompt.contains("missingComponents"))
        #expect(prompt.contains("ORIGINAL tagged HanlinJSONValue"))
        #expect(prompt.contains("not execution grants"))
        // Constructing a prompt is a fixture assertion, not a successful provider run.
        #expect(profile.name == "Template" && profile.revision == 1)
    }
}
