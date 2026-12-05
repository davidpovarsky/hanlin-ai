import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
@Suite("Saved agent action review over original contracts")
struct HanlinAgentToolReuseEditingTests {
    private typealias Editing = HanlinAgentToolReuseEditing
    private let providerID = "fixture.agent.provider"

    // These are explicit test catalog entries, not a replacement exporter/hash.
    // The App hook alone calls the unchanged original exporter and toolName.
    private func route(_ profileID: UUID, _ actionID: String) -> String {
        profileID.uuidString + "/" + actionID
    }

    private func profile(exposure: HanlinAgentToolExposure = .deferred) -> HanlinAgentProfile {
        .init(revision: 7, name: "Saved specialist", summary: "Read documents",
            instructions: "Keep the original instructions",
            model: .init(provider: "fixture", modelID: "model"),
            freeAPIAccess: false, appleOperationIDs: ["existing.native"],
            knowledgeReferences: ["knowledge-1"], home: .init(content: .object([
                "exact": .integer(Int64.max), "unicode": .string("e\u{0301}")
            ])), toolExports: [
                .init(id: "read", title: "Read document", summary: "Review the document",
                    outputSchema: .bool(false), exposure: exposure, instructions: "Keep action instructions")
            ])
    }

    private func descriptor(_ source: HanlinAgentProfile, actionIndex: Int = 0)
        -> HanlinComposerCapabilityDescriptor {
        let action = source.toolExports[actionIndex]
        return .init(reference: .init(kind: .tool, sourceID: providerID,
                     capabilityID: route(source.id, action.id), revision: String(source.revision)),
                     title: action.title, summary: action.summary, systemImage: "doc",
                     presentationIconKey: "fixture.presentation")
    }

    private func candidate(_ source: HanlinAgentProfile,
                           descriptors: [HanlinComposerCapabilityDescriptor]? = nil,
                           actionIndex: Int = 0) throws -> Editing.Candidate {
        try Editing.candidate(source: Editing.Source(source), actionID: source.toolExports[actionIndex].id,
            descriptors: descriptors ?? [descriptor(source, actionIndex: actionIndex)],
            providerID: providerID, capabilityID: route(source.id, source.toolExports[actionIndex].id))
    }

    private func destination() -> HanlinAgentProfile {
        var value = profile()
        value.name = "" // An unfinished draft remains editable.
        value.defaultToolExposure = .disabled
        value.tools = [.init(attachment: .init(reference: .init(kind: .skill,
            sourceID: "missing.saved.provider", capabilityID: "unknown.saved.tool", revision: "old"),
            title: "Keep existing", actionID: "saved.action",
            configuration: .object(["exact": .integer(Int64.max), "text": .string("e\u{0301}")]),
            configurationVersion: 9), exposure: .disabled)]
        return value
    }

    @Test(arguments: [HanlinAgentToolExposure.direct, .deferred])
    func explicitAddUsesCanonicalAttachmentAndPreservesTheWholeDraft(exposure: HanlinAgentToolExposure) throws {
        let source = profile(exposure: exposure == .direct ? .deferred : .direct)
        let selected = try candidate(source)
        let draft = destination()
        let opening = try HanlinAgentTemplateSelection.Snapshot(draft)
        let result = try Editing.appending(selected, destination: opening,
            currentSource: selected, currentDestination: draft, exposure: exposure)
        let added = try #require(result.tools.last)
        #expect(added.exposure == exposure)
        #expect(selected.action.exposure == source.toolExports[0].exposure)
        #expect(added.attachment.reference == selected.descriptor.reference)
        #expect(added.attachment.title == selected.descriptor.title)
        #expect(added.attachment.actionID == nil)
        #expect(added.attachment.presentationIconKey == selected.descriptor.presentationIconKey)
        #expect(selected.descriptor.validationIssues(for: added.attachment).isEmpty)
        var unchanged = result
        unchanged.tools.removeLast()
        #expect(try opening.matches(unchanged))
        #expect(result.defaultToolExposure == .disabled)
        #expect(try opening.matches(draft))
        try Editing.verifyApplied(result, current: result)
    }

    @Test(arguments: 0..<16)
    func entireLiveDestinationMustStillMatchTheOpeningDraft(change: Int) throws {
        let selected = try candidate(profile())
        let draft = destination()
        let opening = try HanlinAgentTemplateSelection.Snapshot(draft)
        var current = draft
        switch change {
        case 0: current.id = UUID()
        case 1: current.revision += 1
        case 2: current.name = "Changed"
        case 3: current.instructions += "Changed"
        case 4: current.model = .init(provider: "other", modelID: "model")
        case 5: current.defaultToolExposure = .direct
        case 6: current.tools[0].exposure = .direct
        case 7: current.tools[0].attachment.configuration = .object(["changed": .bool(true)])
        case 8: current.runtime.responseSchema = .bool(false)
        case 9: current.home.content = .null
        case 10: current.children = [.init(agentID: UUID(), revision: 3)]
        case 11: current.knowledgeReferences.append("knowledge-2")
        case 12: current.appleOperationIDs = nil
        case 13: current.freeAPIAccess.toggle()
        case 14: current.toolExports[0].instructions += "Changed"
        default: current.memoryScope = .off
        }
        #expect(throws: Editing.Failure.changedDestination) {
            try Editing.appending(selected, destination: opening,
                currentSource: selected, currentDestination: current, exposure: .direct)
        }
        #expect(try opening.matches(draft))
    }

    @Test(arguments: 0..<12)
    func entireSavedSourceMustStillMatchTheReviewedSnapshot(change: Int) throws {
        let original = profile()
        let selected = try candidate(original)
        var changed = original
        switch change {
        case 0: changed.id = UUID()
        case 1: changed.revision += 1
        case 2: changed.name += "Changed"
        case 3: changed.instructions += "Changed"
        case 4: changed.model = .init(provider: "other", modelID: "model")
        case 5: changed.toolExports[0].title += "Changed"
        case 6: changed.toolExports[0].inputSchema = .object(["type": .string("object"), "additionalProperties": .bool(false)])
        case 7: changed.toolExports[0].outputSchema = nil
        case 8: changed.toolExports[0].exposure = .direct
        case 9: changed.knowledgeReferences.append("another")
        case 10: changed.home.content = .object(["exact": .integer(Int64.max - 1)])
        default: changed.runtime.allowsDynamicChildren.toggle()
        }
        let current = try candidate(changed)
        let draft = destination()
        #expect(throws: Editing.Failure.changedSource) {
            try Editing.appending(selected, destination: .init(draft),
                currentSource: current, currentDestination: draft, exposure: .direct)
        }
    }

    @Test(arguments: 0..<5)
    func canonicalDescriptorMetadataCannotChangeDuringReview(change: Int) throws {
        let source = profile()
        let selected = try candidate(source)
        var changed = descriptor(source)
        switch change {
        case 0: changed.title += "Changed"
        case 1: changed.summary += "Changed"
        case 2: changed.systemImage = "folder"
        case 3: changed.presentationIconKey = "other.presentation"
        default: changed.actions = [.init(id: "another", title: "Another action")]
        }
        let current = try candidate(source, descriptors: [changed])
        let draft = destination()
        #expect(throws: Editing.Failure.changedSource) {
            try Editing.appending(selected, destination: .init(draft),
                currentSource: current, currentDestination: draft, exposure: .deferred)
        }
    }

    @Test(arguments: 0..<6)
    func sameTitleForeignProviderKindRouteAndRevisionAreNeverAccepted(change: Int) throws {
        let source = profile()
        var foreign = descriptor(source)
        switch change {
        case 0: foreign.reference.kind = .skill
        case 1: foreign.reference.sourceID = "another.provider"
        case 2: foreign.reference.capabilityID += "another"
        case 3: foreign.reference.revision = nil
        case 4: foreign.reference.revision = String(source.revision + 1)
        default: foreign.reference.sourceID = providerID.uppercased()
        }
        #expect(foreign.title == source.toolExports[0].title)
        #expect(throws: Editing.Failure.descriptorUnavailable) {
            try candidate(source, descriptors: [foreign])
        }
    }

    @Test(arguments: [HanlinAgentToolExposure.direct, .deferred, .disabled])
    func duplicateSelectionKeepsExistingRevisionConfigurationAndVisibility(exposure: HanlinAgentToolExposure) throws {
        let source = profile()
        let selected = try candidate(source)
        var draft = destination()
        var existing = selected.descriptor.makeAttachment()
        existing.reference.revision = "older"
        existing.configuration = .object(["keep": .string("custom"), "exact": .integer(Int64.max)])
        draft.tools.insert(.init(attachment: existing, exposure: exposure), at: 0)
        let opening = try HanlinAgentTemplateSelection.Snapshot(draft)
        #expect(throws: Editing.Failure.duplicateSelection) {
            try Editing.appending(selected, destination: opening,
                currentSource: selected, currentDestination: draft, exposure: .direct)
        }
        #expect(try opening.matches(draft))
    }

    @Test func privacyReuseRedactsNestedCredentialsAndEchoesWithoutChangingApply() throws {
        let secret = "fixture-private-value-123456789"
        var source = profile()
        source.home.content = .object(["access_token": .string(secret)])
        source.summary = "Summary " + secret
        source.toolExports[0].title = "Action " + secret
        source.toolExports[0].summary = "Summary " + secret
        source.toolExports[0].instructions = "Instructions " + secret
        source.toolExports[0].inputSchema = .object([
            "type": .string("object"), "description": .string(secret)
        ])
        let selected = try candidate(source)
        #expect(!selected.title.contains(secret))
        #expect(!selected.summary.contains(secret))
        #expect(!selected.instructions.contains(secret))
        #expect(!selected.source.preview.summary.contains(secret))
        #expect(!selected.matches(secret))
        #expect(!(try #require(try selected.detailJSON(.inputSchema))).contains(secret))
        #expect(!(try #require(try selected.detailJSON(.sourceConfiguration))).contains(secret))
        let draft = destination()
        let result = try Editing.appending(selected, destination: .init(draft),
            currentSource: selected, currentDestination: draft, exposure: .deferred)
        #expect(result.tools.last?.attachment.title == source.toolExports[0].title)
        #expect(try selected.source.snapshot.matches(source))
    }

    @Test func schemaDetailsPreserveExactNumbersAndOptionalAbsence() throws {
        var source = profile()
        source.toolExports[0].inputSchema = .object(["type": .string("object"),
            "properties": .object(["value": .object(["const": .integer(Int64.max)])]),
            "description": .string("e\u{0301}")])
        source.toolExports[0].outputSchema = nil
        let selected = try candidate(source)
        let input = try #require(try selected.detailJSON(.inputSchema))
        #expect(input.contains(String(Int64.max)))
        let reread = try HanlinJSONValue.decodeCanonicalJSON(Data(input.utf8), limits: .unbounded)
        #expect(try reread.canonicalJSONData(limits: .unbounded)
            == source.toolExports[0].inputSchema.canonicalJSONData(limits: .unbounded))
        #expect(try selected.detailJSON(.outputSchema) == nil)
        source.toolExports[0].outputSchema = .bool(false)
        #expect(try candidate(source).detailJSON(.outputSchema) == "false")
    }

    @Test func inventoryKeepsUnreadableAndAmbiguousSourcesDistinctFromDisabledActions() async throws {
        let good = profile()
        let missing = profile()
        let duplicate = profile()
        let disabled = profile(exposure: .disabled)
        var invalid = profile()
        invalid.name = ""
        let profiles = [good, missing, duplicate, duplicate, disabled, invalid]
        let inventory = try await Editing.inventory(profiles: profiles, unavailableProfileCount: 2,
            descriptors: [descriptor(good)], providerID: providerID, capabilityID: route)
        #expect(inventory.candidates.count == 1)
        #expect(inventory.candidates.first?.source.profile.id == good.id)
        #expect(inventory.unavailableProfileCount == 5)
        #expect(inventory.unavailableActionCount == 1)
    }

    @Test func cancellationDoesNotReturnASuccessfulInventory() async throws {
        let source = profile()
        let task = Task { @MainActor in
            _ = try await Editing.inventory(profiles: [source], unavailableProfileCount: 0,
                descriptors: [descriptor(source)], providerID: providerID, capabilityID: route)
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelled inventory unexpectedly completed")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test(arguments: [false, true])
    func missingSourceAndSelfReuseNeverChangeTheDraft(selfReuse: Bool) throws {
        let source = profile()
        let selected = try candidate(source)
        let draft = selfReuse ? source : destination()
        #expect(throws: Editing.Failure.sourceUnavailable) {
            try Editing.appending(selected, destination: .init(draft),
                currentSource: selfReuse ? selected : nil, currentDestination: draft, exposure: .direct)
        }
    }

    @Test func disabledExportAndExplicitDisabledAddRemainUnavailable() throws {
        #expect(throws: Editing.Failure.actionUnavailable) { try candidate(profile(exposure: .disabled)) }
        let selected = try candidate(profile())
        let draft = destination()
        #expect(throws: Editing.Failure.invalidExposure) {
            try Editing.appending(selected, destination: .init(draft),
                currentSource: selected, currentDestination: draft, exposure: .disabled)
        }
    }

    @Test func originalValidationAndCanonicalDescriptorAmbiguityFailClosed() throws {
        var invalid = profile()
        invalid.toolExports.append(invalid.toolExports[0])
        #expect(throws: HanlinAgentProfileError.self) { try Editing.Source(invalid) }
        let source = profile()
        #expect(throws: Editing.Failure.ambiguousDescriptor) {
            try candidate(source, descriptors: [descriptor(source), descriptor(source)])
        }
    }

    @Test(arguments: [false, true])
    func canonicallyEquivalentUnicodeIsStillAnExactSourceOrDraftChange(inSource: Bool) throws {
        var source = profile()
        source.instructions = "e\u{0301}"
        let selected = try candidate(source)
        var draft = destination()
        draft.instructions = "e\u{0301}"
        let opening = try HanlinAgentTemplateSelection.Snapshot(draft)
        if inSource {
            source.instructions = "\u{00e9}"
            let current = try candidate(source)
            #expect(throws: Editing.Failure.changedSource) {
                try Editing.appending(selected, destination: opening,
                    currentSource: current, currentDestination: draft, exposure: .direct)
            }
        } else {
            draft.instructions = "\u{00e9}"
            #expect(throws: Editing.Failure.changedDestination) {
                try Editing.appending(selected, destination: opening,
                    currentSource: selected, currentDestination: draft, exposure: .direct)
            }
        }
    }

    @Test func postWriteReadbackNeverReportsAnIgnoredOrDifferentBindingAsApplied() throws {
        let selected = try candidate(profile())
        let draft = destination()
        let next = try Editing.appending(selected, destination: .init(draft),
            currentSource: selected, currentDestination: draft, exposure: .deferred)
        #expect(throws: Editing.Failure.writeNotRetained) {
            try Editing.verifyApplied(next, current: draft)
        }
        var changed = next
        changed.tools[changed.tools.count - 1].attachment.title = "Different retained value"
        #expect(throws: Editing.Failure.writeNotRetained) {
            try Editing.verifyApplied(next, current: changed)
        }
    }

    @Test func sameTitleActionsRemainDistinctAndSearchPreviewDoesNotMutateSnapshots() async throws {
        var source = profile()
        var second = source.toolExports[0]
        second.id = "second"
        source.toolExports.append(second)
        let original = try HanlinAgentTemplateSelection.Snapshot(source)
        let inventory = try await Editing.inventory(profiles: [source], unavailableProfileCount: 0,
            descriptors: [descriptor(source), descriptor(source, actionIndex: 1)],
            providerID: providerID, capabilityID: route)
        #expect(inventory.candidates.count == 2)
        #expect(Set(inventory.candidates.map(\.id)).count == 2)
        for selected in inventory.candidates {
            #expect(selected.matches("Read document"))
            _ = try selected.detailJSON(.inputSchema)
            _ = try selected.detailJSON(.sourceConfiguration)
            #expect(try selected.source.snapshot.matches(source))
        }
        #expect(try original.matches(source))
    }
}
