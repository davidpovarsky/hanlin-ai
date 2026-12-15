import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
struct AgentProfileSkillFreshnessTests {
    enum Change: CaseIterable, Sendable {
        case unchanged, disabled, replaced
    }

    @Test(arguments: Change.allCases)
    func directSkillMustStayCurrentWhileInstructionsLoad(change: Change) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "profile-skill-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SkillStore(rootDirectoryURL: root.appending(path: "skills"), onCatalogChange: {})
        let catalog = HanlinSkillCatalog()

        let tool = MCPToolDescriptor(serverID: UUID(), serverSlug: "profile_skill_fixture",
            serverDisplayName: "Profile Skill fixture", originalName: "read",
            exposedName: "mcp__profile_skill_fixture__read", title: "Read", summary: "Fixture tool",
            inputSchemaJSON: Data(#"{"type":"object","properties":{}}"#.utf8))
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [tool])
        let alias = try #require(authority.backendRoutes.first?.route.alias)
        let prepared = AssistantToolBridge.PreparedTools(authority: authority)

        let id = try HanlinSkillID(validating: "profile-skill-fixture")
        let instructions = "Instructions from the originally selected Skill."
        let skill = try HanlinSkillDescriptor(id: id, title: "Original Skill",
            summary: "Suspended direct profile load", instructions: .inline(instructions), preferredToolIDs: [alias])
        let capability = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .skill, sourceID: "hanlin.skills", capabilityID: id.rawValue),
            title: "Original Skill")
        let profile = HanlinAgentProfile(name: "Direct Skill fixture",
            model: .init(provider: "fixture", modelID: "fixture"),
            tools: [.init(attachment: capability.makeAttachment(), exposure: .direct)])
        let session = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: root.appending(path: "results")), agentProfile: profile)

        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        catalog.register(descriptor: skill, instructionLoader: {
            entered.continuation.yield(())
            var iterator = release.stream.makeAsyncIterator()
            _ = await iterator.next()
            return instructions
        })
        let operation = Task { @MainActor in
            defer { entered.continuation.finish() }
            try await session.prepareAgentProfile(using: prepared, catalog: catalog, store: store,
                                                  capabilityCatalog: [capability])
        }
        defer {
            operation.cancel()
            release.continuation.finish()
        }

        var entry = entered.stream.makeAsyncIterator()
        guard await entry.next() != nil else {
            try await operation.value
            Issue.record("Direct profile preparation returned without reaching the Skill instruction loader.")
            return
        }
        do {
            switch change {
            case .unchanged: break
            case .disabled:
                try store.setSkillEnabledPersisting(id: id, enabled: false)
                #expect(!store.isSkillEnabled(id: id))
            case .replaced:
                let replacement = try HanlinSkillDescriptor(id: id, title: "Replacement Skill",
                    summary: "Same ID, different descriptor", instructions: .inline("Replacement instructions."))
                catalog.register(descriptor: replacement)
                #expect(catalog.resolve(id: id) == replacement)
            }
        } catch {
            operation.cancel()
            release.continuation.finish()
            _ = await operation.result
            throw error
        }
        release.continuation.yield(())
        release.continuation.finish()

        if change == .unchanged {
            try await operation.value
            #expect(session.loadedSkillIDs == [id])
            #expect(session.loadedSkillInstructions == [instructions])
            #expect(session.explicitlySelectedSkillIDs == [id])
            #expect(session.activeSkillToolHints == [alias])
            #expect(session.profileDirectToolAliases == [alias] && session.exposedToolAliases == [alias])
            #expect(session.discoveredToolAliases == [alias])
        } else {
            do {
                try await operation.value
                Issue.record("Direct profile preparation accepted a Skill that changed during loading.")
            } catch HanlinComposerCapabilityError.unavailable(let title) {
                #expect(title == capability.title)
            }
            #expect(session.loadedSkillIDs.isEmpty && session.loadedSkillInstructions.isEmpty)
            #expect(session.explicitlySelectedSkillIDs.isEmpty && session.activeSkillToolHints.isEmpty)
            #expect(session.profileDirectToolAliases.isEmpty && session.exposedToolAliases.isEmpty)
            #expect(session.discoveredToolAliases.isEmpty)
        }
    }
}
