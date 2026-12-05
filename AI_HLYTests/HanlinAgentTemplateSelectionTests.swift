import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@Suite("Saved agent template selection")
@MainActor
struct HanlinAgentTemplateSelectionTests {
    private typealias Selection = HanlinAgentTemplateSelection

    @Test
    func originalCodableSnapshotRoundTripRetainsProfileAndStructuredValues() throws {
        var source = profile("Stored source")
        source.revision = 7
        source.home.content = .object(["integer": .integer(Int64.max),
            "nested": .array([.string("עברית"), .bool(false), .null])])
        let original = try Selection.Snapshot(source)
        let loaded = try HanlinAgentProfile.imported(from: source.exportedData())
        #expect(try original.matches(loaded))
        #expect(try Selection.Snapshot(loaded) == original)
        #expect(source.home.content == loaded.home.content)
        #expect(source.revision == 7)
    }

    @Test(arguments: ["revision", "instructions", "provider", "nested-value"])
    func aChangedStoredTemplateCannotReplaceTheDraft(_ change: String) throws {
        let source = profile("Source")
        let destination = profile("Current draft")
        let reviewedSource = try Selection.Snapshot(source)
        let reviewedDraft = try Selection.Snapshot(destination)
        var currentSource = source
        switch change {
        case "revision": currentSource.revision += 1
        case "instructions": currentSource.instructions = "Updated in another window"
        case "provider": currentSource.model = .init(provider: "different-provider", modelID: currentSource.model.modelID)
        default: currentSource.home.content = .object(["new": .string("value")])
        }
        var currentDraft = destination
        var replacements = 0
        #expect(throws: Selection.Conflict.templateChanged) {
            try Selection.apply(template: reviewedSource, destination: reviewedDraft,
                currentTemplate: currentSource, currentDestination: currentDraft) {
                    replacements += 1
                    currentDraft = $0
                }
        }
        #expect(replacements == 0)
        #expect(try reviewedDraft.matches(currentDraft))
        #expect(try reviewedSource.matches(source))
    }

    @Test(arguments: ["template", "destination"])
    func canonicallyEquivalentUnicodeStillRequiresFreshReview(_ changedSide: String) throws {
        var source = profile("Source")
        var destination = profile("Draft")
        source.instructions = "Café"
        destination.instructions = "Café"
        let reviewedSource = try Selection.Snapshot(source)
        let reviewedDraft = try Selection.Snapshot(destination)
        var currentSource = source
        var currentDraft = destination
        if changedSide == "template" { currentSource.instructions = "Cafe\u{301}" }
        else { currentDraft.instructions = "Cafe\u{301}" }
        // These compare equal as Swift Strings; they are different saved bytes.
        #expect(source.instructions == currentSource.instructions)
        #expect(destination.instructions == currentDraft.instructions)
        let expected: Selection.Conflict = changedSide == "template" ? .templateChanged : .destinationChanged
        var replaced = false
        #expect(throws: expected) {
            try Selection.apply(template: reviewedSource, destination: reviewedDraft,
                currentTemplate: currentSource, currentDestination: currentDraft) { _ in replaced = true }
        }
        #expect(!replaced)
    }

    @Test
    func aNewDestinationRevisionOrUnsavedValueIsNeverOverwritten() throws {
        let source = profile("Source")
        let destination = profile("Draft")
        let sourceSnapshot = try Selection.Snapshot(source)
        let draftSnapshot = try Selection.Snapshot(destination)
        var current = destination
        current.runtime.maxSteps = 42
        var replaced = false
        #expect(throws: Selection.Conflict.destinationChanged) {
            try Selection.apply(template: sourceSnapshot, destination: draftSnapshot,
                currentTemplate: source, currentDestination: current) { _ in replaced = true }
        }
        current = destination
        current.revision += 1
        #expect(throws: Selection.Conflict.destinationChanged) {
            try Selection.apply(template: sourceSnapshot, destination: draftSnapshot,
                currentTemplate: source, currentDestination: current) { _ in replaced = true }
        }
        #expect(!replaced)
        #expect(current.revision == destination.revision + 1)
    }

    @Test
    func aDeletedTemplateNeverInvokesTheExistingReplacement() throws {
        let source = try Selection.Snapshot(profile("Source"))
        let destination = profile("Kept draft")
        let baseline = try Selection.Snapshot(destination)
        var replaced = false
        #expect(throws: Selection.Conflict.templateUnavailable) {
            try Selection.apply(template: source, destination: baseline,
                currentTemplate: nil, currentDestination: destination) { _ in replaced = true }
        }
        #expect(!replaced)
        #expect(try baseline.matches(destination))
    }

    @Test
    func preparationSearchAndFullPreviewArePrivateAndDoNotAlterOriginalSnapshots() throws {
        let secret = "template-fixture-secret-42"
        var source = profile("Review " + secret)
        source.summary = "**Literal** <data> · שלום " + secret
        source.roles = ["חוקר"]
        source.home.content = .object(["access_token": .string(secret),
            "echo": .string("Contains " + secret), "count": .integer(Int64.max)])
        source.runtime.responseSchema = .object(["type": .string("object")])
        source.presentationProfileID = "existing-presentation"
        source.presentationProfileVersion = 2
        let original = try Selection.Snapshot(source)
        let preview = try Selection.Preview(source)
        #expect(preview.matches("שלום"))
        #expect(preview.matches("חוקר"))
        #expect(preview.matches("fixture-provider"))
        #expect(preview.matches(source.id.uuidString))
        #expect(preview.matches("  "))
        #expect(!preview.matches(secret))
        #expect(!preview.name.contains(secret))
        #expect(!preview.summary.contains(secret))
        #expect(preview.summary.contains("**Literal** <data>"))

        let json = try preview.configurationJSON()
        #expect(!json.contains(secret))
        let displayObject = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let originalObject = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(source)) as? [String: Any])
        #expect(Set(displayObject.keys) == Set(originalObject.keys))
        #expect(json.contains(String(Int64.max)))
        #expect(try original.matches(source))
        #expect(try original.matches(preview.snapshot.profile))
        // An explicit Use passes the raw original snapshot, never its redacted display.
        let draft = profile("Destination")
        var applied: HanlinAgentProfile?
        try Selection.apply(template: preview.snapshot, destination: Selection.Snapshot(draft),
            currentTemplate: source, currentDestination: draft) { applied = $0 }
        #expect(try original.matches(#require(applied)))
    }

    @Test
    func nestedWorkflowCredentialsCannotEscapeThroughPreviewTextSearchOrJSON() throws {
        let secret = "workflow-template-secret-fixture-73"
        var source = profile("Name echo " + secret)
        source.summary = "Summary echo " + secret
        source.instructions = "Instructions echo " + secret
        source.workflows = [.init(title: "Stored workflow",
            defaultInputs: ["access_token": .string(secret)])]
        let original = try Selection.Snapshot(source)
        let preview = try Selection.Preview(source)
        #expect(!preview.name.contains(secret))
        #expect(!preview.summary.contains(secret))
        #expect(!preview.text(preview.profile.instructions).contains(secret))
        #expect(!preview.matches(secret))
        #expect(!(try preview.configurationJSON()).contains(secret))
        #expect(try original.matches(source))
        let destination = profile("Unchanged destination")
        var applied: HanlinAgentProfile?
        try Selection.apply(template: preview.snapshot, destination: Selection.Snapshot(destination),
            currentTemplate: source, currentDestination: destination) { applied = $0 }
        #expect(try original.matches(#require(applied)))
    }

    @Test
    func originalDuplicationRetainsIdentityRulesAndDisablesCopiedTriggers() throws {
        var source = profile("Source")
        source.revision = 9
        let externalAgent = UUID()
        source.children = [.init(agentID: UUID(), revision: 3, role: "Reviewer")]
        source.triggers = [
            .init(revision: 4, title: "Self trigger", enabled: true, eventKind: .manual,
                  target: .agent, agentID: source.id, agentRevision: 9,
                  task: .literal(.string("Review")), mode: .automatic),
            .init(revision: 5, title: "External trigger", enabled: true, eventKind: .manual,
                  target: .agent, agentID: externalAgent, agentRevision: 22,
                  task: .literal(.string("Review elsewhere")), mode: .automatic)
        ]
        let original = try Selection.Snapshot(source)
        var destination = profile("Existing draft")
        destination.revision = 31
        var calls = 0
        var received: HanlinAgentProfile?
        try Selection.apply(template: original, destination: Selection.Snapshot(destination),
            currentTemplate: source, currentDestination: destination) { rawSource in
                calls += 1
                received = rawSource
            }
        #expect(calls == 1)
        #expect(try original.matches(#require(received)))
        // Exercise the ORIGINAL DTO duplication used by unchanged replaceDraft.
        // This does not claim execution of the App's SwiftUI callback.
        let copy = source.duplicated(id: destination.id)
        #expect(copy.id == destination.id)
        #expect(copy.revision == 1)
        #expect(copy.children == source.children)
        #expect(copy.triggers.allSatisfy { !$0.enabled && $0.revision == 1 })
        #expect(Set(copy.triggers.map(\.id)).isDisjoint(with: source.triggers.map(\.id)))
        #expect(copy.triggers[0].agentID == destination.id)
        #expect(copy.triggers[0].agentRevision == nil)
        #expect(copy.triggers[1].agentID == externalAgent)
        #expect(copy.triggers[1].agentRevision == 22)
        #expect(destination.revision == 31)
        #expect(try original.matches(source))
    }

    @Test
    func incompleteDestinationIsComparableWithoutAddingAValidationAuthority() throws {
        let source = profile("Source")
        var draft = profile("")
        draft.model = .init(provider: "", modelID: "")
        let baseline = try Selection.Snapshot(draft)
        var selected: HanlinAgentProfile?
        try Selection.apply(template: Selection.Snapshot(source), destination: baseline,
            currentTemplate: source, currentDestination: draft) { selected = $0 }
        #expect(selected?.id == source.id)
        #expect(try baseline.matches(draft))
        #expect(draft.name.isEmpty)
    }

    @Test
    func replacementFailureIsPropagatedWithoutRetryOrMutationByTheSelectionHelper() throws {
        enum OriginalFailure: Error, Equatable { case rejected }
        let source = profile("Source")
        let draft = profile("Kept draft")
        let baseline = try Selection.Snapshot(draft)
        var calls = 0
        #expect(throws: OriginalFailure.rejected) {
            try Selection.apply(template: Selection.Snapshot(source), destination: baseline,
                currentTemplate: source, currentDestination: draft) { _ in
                    calls += 1
                    throw OriginalFailure.rejected
                }
        }
        #expect(calls == 1)
        #expect(try baseline.matches(draft))
    }

    @Test
    func anUnencodableSourceDoesNotProduceAPartialPreview() throws {
        var source = profile("Unreadable")
        source.runtime.temperature = .nan
        #expect(throws: (any Error).self) { _ = try Selection.Preview(source) }
        #expect(source.name == "Unreadable")
        #expect(source.runtime.temperature?.isNaN == true)
    }

    @Test
    func partialTemplateReadsKeepValidProfilesAndExposeEveryUnavailableSource() async throws {
        let source = profile("Readable")
        let baseline = try Selection.Snapshot(source)
        enum ReadFailure: Error { case unreadable }
        var reads: [Int] = []
        let inventory = try await Selection.readTemplates([0, 1, 2]) { index in
            reads.append(index)
            if index == 1 { return nil }
            if index == 2 { throw ReadFailure.unreadable }
            return source
        }
        #expect(reads == [0, 1, 2])
        #expect(inventory.profiles.count == 1)
        #expect(inventory.unavailableCount == 2)
        #expect(try baseline.matches(#require(inventory.profiles.first)))
        #expect(try baseline.matches(source))
    }

    @Test
    func unavailableInventoryIsDistinctFromAnEmptySavedLibrary() async throws {
        enum ReadFailure: Error { case unreadable }
        let unavailable = try await Selection.readTemplates([0, 1]) { _ -> HanlinAgentProfile? in
            throw ReadFailure.unreadable
        }
        let empty = try await Selection.readTemplates([Int]()) { _ -> HanlinAgentProfile? in nil }
        #expect(unavailable.profiles.isEmpty && unavailable.unavailableCount == 2)
        #expect(empty.profiles.isEmpty && empty.unavailableCount == 0)
    }

    private func profile(_ name: String) -> HanlinAgentProfile {
        .init(name: name, instructions: "Original instructions",
              model: .init(provider: "fixture-provider", modelID: "fixture-model"))
    }
}
