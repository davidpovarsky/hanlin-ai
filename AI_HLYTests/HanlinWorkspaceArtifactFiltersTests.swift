import Foundation
import Testing
#if !HANLIN_WORKSPACE_ARTIFACT_FILTERS_COMPONENT
import HanlinHostContracts
@testable import AI_Hanlin
#endif

@Suite("Artifact filters preserve exact metadata selection")
struct HanlinWorkspaceArtifactFiltersTests {
    private typealias Filters = HanlinWorkspaceArtifactFilters
    private typealias Choice = Filters.Choice

    @Test func emptySelectionIncludesUnknownMetadataWithoutCreatingChoices() {
        let filters = Filters()
        #expect(!filters.isActive)
        #expect(filters.includes(sourceKind: "future-source", retentionKind: "future-retention",
                                 mimeType: "application/custom", workspaceID: "scope"))
        #expect(!Filters.Options().hasUnavailableSelection(filters))
    }

    @Test(arguments: ["source", "retention", "mime", "workspace"])
    func selectedDimensionsIntersectExactly(changed: String) {
        let filters = Filters(source: .init(value: "hostFile", title: "Files"),
            retention: .init(value: "durable", title: "Persistent"),
            mimeType: .init(value: "text/plain", title: "Text"),
            workspace: .init(value: "workspace-a", title: "Research"))
        #expect(filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                 mimeType: "text/plain", workspaceID: "workspace-a"))
        #expect(!filters.includes(sourceKind: changed == "source" ? "toolResult" : "hostFile",
                                  retentionKind: changed == "retention" ? "cache" : "durable",
                                  mimeType: changed == "mime" ? "text/markdown" : "text/plain",
                                  workspaceID: changed == "workspace" ? "workspace-b" : "workspace-a"))
    }

    @Test func opaqueWorkspaceIdentityDoesNotNormalizeUnicode() {
        let composed = Choice(value: "caf\u{00E9}", title: "Same visible name")
        let decomposed = Choice(value: "cafe\u{0301}", title: "Same visible name")
        #expect(composed != decomposed)
        #expect(Set([composed, decomposed]).count == 2)
        let filters = Filters(workspace: composed)
        #expect(filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                 mimeType: "text/plain", workspaceID: composed.value))
        #expect(!filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                  mimeType: "text/plain", workspaceID: decomposed.value))
    }

    @Test func choicesDeduplicateByExactIdentityAndPreserveTheFirstTitle() {
        let first = Choice(value: "workspace-a", title: "First title")
        let renamed = Choice(value: "workspace-a", title: "Renamed title")
        let composed = Choice(value: "\u{00E9}", title: "Same")
        let decomposed = Choice(value: "e\u{0301}", title: "Same")
        let options = Filters.Options(workspaces: [first, renamed, composed, decomposed])
        #expect(options.workspaces.count == 3)
        #expect(options.workspaces.first { $0 == first }?.title == first.title)
        #expect(Filters.Options(workspaces: [decomposed, composed]).workspaces.map(\.id)
            == Filters.Options(workspaces: [composed, decomposed]).workspaces.map(\.id))
        #expect(!options.hasUnavailableSelection(Filters(workspace: renamed)))
    }

    @Test func unavailableWorkspaceNeverBroadensSelectionUntilExplicitClear() {
        let previous = Choice(value: "old-scope", title: "Previous workspace")
        var filters = Filters(workspace: previous)
        let currentOptions = Filters.Options(workspaces: [.init(value: "new-scope", title: "Current workspace")])
        #expect(currentOptions.hasUnavailableSelection(filters))
        #expect(filters.workspace == previous)
        #expect(!filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                  mimeType: "text/plain", workspaceID: "new-scope"))
        filters = .init()
        #expect(!currentOptions.hasUnavailableSelection(filters))
        #expect(filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                 mimeType: "text/plain", workspaceID: "new-scope"))
    }

    @Test(arguments: ["source", "retention", "mime"])
    func unavailableMetadataChoiceRemainsExplicit(dimension: String) {
        let missing = Choice(value: "original", title: "Selected")
        var filters = Filters()
        if dimension == "source" { filters.source = missing }
        if dimension == "retention" { filters.retention = missing }
        if dimension == "mime" { filters.mimeType = missing }
        #expect(Filters.Options().hasUnavailableSelection(filters))
        #expect(filters.selectedChoices == [missing])
        #expect(!filters.includes(sourceKind: "different", retentionKind: "different",
                                  mimeType: "different", workspaceID: "scope"))
    }

    @Test func metadataValuesAreComparedLiterallyWithoutPrefixOrWhitespaceCoercion() {
        let filters = Filters(mimeType: .init(value: "text/plain", title: "Text"))
        #expect(!filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                  mimeType: "text/plain; charset=utf-8", workspaceID: "scope"))
        #expect(!filters.includes(sourceKind: "hostFile", retentionKind: "durable",
                                  mimeType: " text/plain", workspaceID: "scope"))
        #expect(filters.includes(sourceKind: "toolResult", retentionKind: "cache",
                                 mimeType: "text/plain", workspaceID: "other-scope"))
    }

#if !HANLIN_WORKSPACE_ARTIFACT_FILTERS_COMPONENT
    /// Original App contracts are used directly. This method is not part of the isolated component gate.
    @MainActor @Test func originalGroupsKeepEarlierVersionsAndRespectRemovedLatestSelection() throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "artifact-filter-tests", account: UUID().uuidString,
                                 workspace: "test", space: "selected"),
            sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let owner = try #require(context.agentWorkspace), id = UUID()
        func descriptor(_ version: UInt64, title: String, retention: HanlinAgentArtifactDescriptor.Retention,
                        removedAt: Date? = nil) -> HanlinAgentArtifactDescriptor {
            let reference = "ref_" + String(repeating: String(version), count: 32)
            return .init(id: id, version: version, referenceID: reference, owner: owner, title: title,
                         mimeType: "text/plain", byteCount: 0, sha256: String(repeating: "0", count: 64),
                         source: .toolResult(reference), retention: retention, removedAt: removedAt)
        }
        let original = descriptor(1, title: "Earlier title", retention: .init(kind: .cache))
        let latest = descriptor(2, title: "Current title", retention: .durable)
        let removed = descriptor(3, title: "Removed title", retention: .init(kind: .cache), removedAt: .now)
        let all = [removed, original, latest]
        let filters = Filters(retention: .init(value: "durable", title: "Persistent"))
        let visible = HanlinWorkspaceArtifactPresentation.visibleGroups(all, search: "Earlier", showsRemoved: false)
        let group = try #require(visible.first), displayed = try #require(group.versions.first)
        #expect(filters.includes(sourceKind: displayed.source.kind.rawValue,
                                 retentionKind: displayed.retention.kind.rawValue,
                                 mimeType: displayed.mimeType, workspaceID: "scope"))
        #expect(group.versions.map(\.version) == [2, 1])
        let withRemoved = try #require(HanlinWorkspaceArtifactPresentation
            .visibleGroups(all, search: "", showsRemoved: true).first)
        let displayedRemoved = try #require(withRemoved.versions.first)
        #expect(!filters.includes(sourceKind: displayedRemoved.source.kind.rawValue,
                                  retentionKind: displayedRemoved.retention.kind.rawValue,
                                  mimeType: displayedRemoved.mimeType, workspaceID: "scope"))
        #expect(withRemoved.versions.map(\.version) == [3, 2, 1])
    }
#endif
}
