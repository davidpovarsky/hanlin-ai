import Foundation
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
struct ExplicitSkillSelectionFreshnessTests {
    enum Change: CaseIterable, Sendable {
        case unchanged
        case disabled
        case replaced
    }

    @Test(arguments: Change.allCases)
    func suspendedInstructionsRequireTheCurrentEnabledSelection(change: Change) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "explicit-skill-selection-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = SkillStore(rootDirectoryURL: root.appending(path: "skills"), onCatalogChange: {})
        let catalog = HanlinSkillCatalog()
        let id = try HanlinSkillID(validating: "explicit-" + UUID().uuidString.lowercased())
        let instructions = "Original selected Skill instructions"
        let alias = "selected_skill_tool"
        let skill = try HanlinSkillDescriptor(id: id, title: "Selected Skill", summary: "Original Skill",
            instructions: .inline(instructions), preferredToolIDs: [alias])
        let capability = HanlinComposerCapabilityDescriptor(
            reference: .init(kind: .skill, sourceID: "hanlin.skills", capabilityID: id.rawValue), title: "Selected Skill")
        let attachment = capability.makeAttachment()
        let session = AssistantCapabilitySession(isTemporaryChat: true,
            resultStore: ToolResultStore(directory: root.appending(path: "results")),
            initialExposedAliases: ["previously_exposed"], capabilityAttachments: [attachment])
        let originalAliases = session.exposedToolAliases
        let originalDiscoveries = session.discoveredToolAliases

        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        catalog.register(descriptor: skill, instructionLoader: {
            entered.continuation.yield(())
            var signal = release.stream.makeAsyncIterator()
            _ = await signal.next()
            return instructions
        })

        let preparation = Task { @MainActor in
            defer { entered.continuation.finish() }
            try await session.prepareExplicitSelections(availableAliases: [alias], resolveAliases: { _ in
                Issue.record("A Skill attachment should use its own preferred tools")
                return []
            }, catalog: catalog, store: store, capabilityCatalog: [capability])
        }
        defer {
            preparation.cancel()
            release.continuation.finish()
        }

        var started = entered.stream.makeAsyncIterator()
        guard await started.next() != nil else {
            Issue.record("Explicit selection did not enter its instruction loader: \(await preparation.result)")
            return
        }
        switch change {
        case .unchanged:
            break
        case .disabled:
            try store.setSkillEnabledPersisting(id: id, enabled: false)
            #expect(catalog.resolve(id: id) == skill)
            #expect(!store.isSkillEnabled(id: id))
        case .replaced:
            let replacement = try HanlinSkillDescriptor(id: id, title: "Replacement Skill", summary: "Changed Skill",
                instructions: .inline("Replacement instructions"), preferredToolIDs: ["replacement_tool"])
            catalog.register(descriptor: replacement)
            #expect(catalog.resolve(id: id) == replacement)
            #expect(store.isSkillEnabled(id: id))
        }

        release.continuation.finish()
        if change == .unchanged {
            try await preparation.value
            #expect(session.loadedSkillIDs == [id])
            #expect(session.loadedSkillInstructions == [instructions])
            #expect(session.explicitlySelectedSkillIDs == [id])
            #expect(session.activeSkillToolHints == [alias])
            #expect(session.exposedToolAliases == originalAliases.union([alias]))
            #expect(session.discoveredToolAliases == originalDiscoveries + [alias])
            #expect(session.explicitSelectionInstruction?.contains(attachment.id.uuidString) == true)
        } else {
            do {
                try await preparation.value
                Issue.record("A stale Skill selection completed")
            } catch HanlinComposerCapabilityError.unavailable(let title) {
                #expect(title == attachment.title)
            }
            #expect(session.loadedSkillIDs.isEmpty && session.loadedSkillInstructions.isEmpty)
            #expect(session.explicitlySelectedSkillIDs.isEmpty && session.activeSkillToolHints.isEmpty)
            #expect(session.exposedToolAliases == originalAliases)
            #expect(session.discoveredToolAliases == originalDiscoveries)
            #expect(session.explicitSelectionInstruction == nil)
        }
    }
}
