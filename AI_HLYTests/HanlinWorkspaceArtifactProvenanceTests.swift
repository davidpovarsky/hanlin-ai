import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
#if HANLIN_ARTIFACT_PROVENANCE_COMPONENT
@testable import ArtifactProvenanceComponent
#else
@testable import AI_Hanlin
#endif

@MainActor
@Suite("Navigate recorded artifact dependencies without replacing their versions")
struct HanlinWorkspaceArtifactProvenanceTests {
    private typealias Projection = HanlinWorkspaceArtifactProvenance
    private typealias Artifact = HanlinAgentArtifactDescriptor

    @Test(arguments: [false, true])
    func exactOlderVersionWinsOverAvailableNewerVersion(_ reversed: Bool) throws {
        let f = Fixture()
        let latest = copy(f.target, version: 9, reference: reference("9"), hash: String(repeating: "9", count: 64))
        let available = reversed ? [latest, f.source, f.target] : [f.target, f.source, latest]
        let snapshot = try f.snapshot(available: available)
        #expect(snapshot.rows.count == 1)
        #expect(snapshot.rows[0].artifact?.version == 1)
        let selected = try snapshot.selection(at: 0)
        let opened = try selected.resolve(context: f.context, workspace: f.workspace,
            source: f.source, target: f.target, available: available)
        #expect(opened.versionReference == f.target.versionReference)
        #expect(opened.referenceID == f.target.referenceID)
    }

    @Test(arguments: ["missing", "removed", "duplicate", "digest", "invalid", "foreign", "referenceCollision"])
    func unavailableVersionsNeverBecomeOpenChoices(_ mutation: String) throws {
        let f = Fixture()
        var targets = [f.target]
        let expected: Projection.Availability
        switch mutation {
        case "missing": targets = []; expected = .missing
        case "removed": targets = [copy(f.target, removedAt: .now)]; expected = .removed
        case "duplicate": targets.append(f.target); expected = .ambiguous
        case "digest": targets = [copy(f.target, hash: String(repeating: "8", count: 64))]; expected = .changed
        case "invalid": targets = [copy(f.target, byteCount: -1)]; expected = .invalid
        case "foreign": targets = [copy(f.target, owner: differentOwner(f.workspace, field: "app"))]; expected = .missing
        case "referenceCollision":
            targets.append(copy(f.target, id: UUID(), hash: String(repeating: "7", count: 64)))
            expected = .ambiguous
        default: throw TestFailure.invalidFixture
        }
        let snapshot = try f.snapshot(available: [f.source] + targets)
        #expect(snapshot.rows[0].availability == expected)
        #expect(!snapshot.rows[0].canOpen)
        #expect(throws: Projection.Failure.unavailable) { try snapshot.selection(at: 0) }
    }

    @Test(arguments: ["absent", "duplicate", "revision", "invalid", "foreign"])
    func sourceMustBeTheOriginalUniqueAvailableRecord(_ mutation: String) throws {
        let f = Fixture()
        var source = f.source
        var available = [f.source, f.target]
        switch mutation {
        case "absent": available = [f.target]
        case "duplicate": available.append(f.source)
        case "revision": available = [copy(f.source, revision: 2), f.target]
        case "invalid": source = copy(f.source, byteCount: -1); available = [source, f.target]
        case "foreign":
            source = copy(f.source, owner: differentOwner(f.workspace, field: "account"))
            available = [source, f.target]
        default: throw TestFailure.invalidFixture
        }
        #expect(throws: Error.self) { try f.snapshot(source: source, available: available) }
    }

    @Test func recordedOrderAndRepeatedPositionsArePreserved() throws {
        let f = Fixture()
        let other = copy(f.target, id: UUID(), reference: reference("3"), hash: String(repeating: "3", count: 64))
        let source = copy(f.source, dependencies: [other.versionReference, f.target.versionReference, other.versionReference])
        let snapshot = try f.snapshot(source: source, available: [f.target, source, other])
        #expect(snapshot.rows.map(\.id) == [0, 1, 2])
        #expect(snapshot.rows.map(\.reference) == source.dependencies)
        #expect(try snapshot.selection(at: 0).target.versionReference == other.versionReference)
        #expect(try snapshot.selection(at: 2).dependencyIndex == 2)
    }

    @Test(arguments: ["app", "account", "workspace", "space", "conversation", "profile", "temporary"])
    func foreignOpaqueWorkspaceComponentsCannotResolve(_ field: String) throws {
        let f = Fixture()
        let foreign = copy(f.target, owner: differentOwner(f.workspace, field: field))
        let snapshot = try f.snapshot(available: [f.source, foreign])
        #expect(snapshot.rows[0].availability == .missing)
        #expect(snapshot.rows[0].artifact == nil)
        #expect(!snapshot.rows[0].canOpen)
    }

    @Test func originalNamedWorkspaceCanRetainVersionsAcrossConversations() throws {
        let profile = UUID()
        let owner = HanlinAgentWorkspaceIdentity(app: "app", account: "account", workspace: "workspace",
            space: "space", conversationID: UUID(), profileID: profile, isTemporary: false)
        let f = Fixture(owner: owner)
        let earlierOwner = HanlinAgentWorkspaceIdentity(app: owner.app, account: owner.account,
            workspace: owner.workspace, space: owner.space, conversationID: UUID(),
            profileID: profile, isTemporary: false)
        #expect(owner.isSameWorkspace(as: earlierOwner))
        let target = copy(f.target, owner: earlierOwner)
        let snapshot = try f.snapshot(available: [f.source, target])
        let selected = try snapshot.selection(at: 0)
        #expect(try selected.resolve(context: f.context, workspace: owner,
            source: f.source, target: target, available: [f.source, target]).owner == earlierOwner)
    }

    @Test func removedSourceKeepsRecordedMetadataWithoutAnOpenAction() throws {
        let f = Fixture(), source = copy(f.source, removedAt: .now)
        let snapshot = try f.snapshot(source: source, available: [source, f.target])
        #expect(snapshot.rows.map(\.reference) == source.dependencies)
        #expect(snapshot.rows[0].artifact?.versionReference == f.target.versionReference)
        #expect(snapshot.rows[0].availability == .sourceRemoved)
        #expect(throws: Projection.Failure.unavailable) { try snapshot.selection(at: 0) }
    }

    @Test(arguments: ["center", "handle", "reference"])
    func retiredPresentationIdentityRejectsAnOtherwiseIdenticalSelection(_ component: String) throws {
        let f = Fixture(), replacement = NSObject()
        let selected = try f.snapshot().selection(at: 0)
        let changed = Projection.Context(
            center: component == "center" ? ObjectIdentifier(replacement) : f.context.center,
            handle: component == "handle" ? ObjectIdentifier(replacement) : f.context.handle,
            reference: component == "reference" ? reference("4") : f.context.reference)
        #expect(throws: Projection.Failure.changedSelection) {
            try selected.resolve(context: changed, workspace: f.workspace,
                source: f.source, target: f.target, available: f.available)
        }
        #expect(!selected.isCurrent(context: changed, workspace: f.workspace, available: f.available))
    }

    @Test(arguments: ["revision", "dependencies", "reference", "version", "digest", "removed"])
    func freshSourceChangeCannotReuseTheOpeningRelationship(_ mutation: String) throws {
        let f = Fixture()
        let selected = try f.snapshot().selection(at: 0)
        let changed: Artifact
        switch mutation {
        case "revision": changed = copy(f.source, revision: 2)
        case "dependencies": changed = copy(f.source, dependencies: [])
        case "reference": changed = copy(f.source, reference: reference("4"))
        case "version": changed = copy(f.source, version: 2)
        case "digest": changed = copy(f.source, hash: String(repeating: "4", count: 64))
        case "removed": changed = copy(f.source, removedAt: .now)
        default: throw TestFailure.invalidFixture
        }
        #expect(throws: Projection.Failure.changedSelection) {
            try selected.resolve(context: f.context, workspace: f.workspace,
                source: changed, target: f.target, available: f.available)
        }
    }

    @Test(arguments: ["revision", "reference", "version", "digest", "removed", "owner"])
    func freshTargetChangeCannotSubstituteTheRecordedVersion(_ mutation: String) throws {
        let f = Fixture()
        let selected = try f.snapshot().selection(at: 0)
        let changed: Artifact
        switch mutation {
        case "revision": changed = copy(f.target, revision: 2)
        case "reference": changed = copy(f.target, reference: reference("4"))
        case "version": changed = copy(f.target, version: 2)
        case "digest": changed = copy(f.target, hash: String(repeating: "4", count: 64))
        case "removed": changed = copy(f.target, removedAt: .now)
        case "owner": changed = copy(f.target, owner: differentOwner(f.workspace, field: "workspace"))
        default: throw TestFailure.invalidFixture
        }
        #expect(throws: Projection.Failure.changedSelection) {
            try selected.resolve(context: f.context, workspace: f.workspace,
                source: f.source, target: changed, available: f.available)
        }
    }

    @Test func duplicateAppearingAfterSelectionDoesNotOpenTheFirstRecord() throws {
        let f = Fixture()
        let selected = try f.snapshot().selection(at: 0)
        #expect(throws: Projection.Failure.changedSelection) {
            try selected.resolve(context: f.context, workspace: f.workspace,
                source: f.source, target: f.target, available: f.available + [f.target])
        }
    }

    @Test(arguments: ["missing", "removed", "sourceRemoved"])
    func currentDestinationInvalidatesAfterAnOriginalCenterRefresh(_ mutation: String) throws {
        let f = Fixture()
        let selected = try f.snapshot().selection(at: 0)
        #expect(selected.isCurrent(context: f.context, workspace: f.workspace, available: f.available))
        let available: [Artifact]
        switch mutation {
        case "missing": available = [f.source]
        case "removed": available = [f.source, copy(f.target, removedAt: .now)]
        case "sourceRemoved": available = [copy(f.source, removedAt: .now), f.target]
        default: throw TestFailure.invalidFixture
        }
        #expect(!selected.isCurrent(context: f.context, workspace: f.workspace, available: available))
    }

    @Test func retentionMetadataDoesNotInventPayloadEligibility() throws {
        let f = Fixture()
        let target = copy(f.target, retention: .init(kind: .cache, expiresAt: Date(timeIntervalSince1970: 1)))
        let snapshot = try f.snapshot(available: [f.source, target])
        #expect(snapshot.rows[0].canOpen)
        #expect(snapshot.rows[0].artifact?.retention.expiresAt == Date(timeIntervalSince1970: 1))
        // Opening a Detail is metadata navigation. Original payload reads and
        // cleanup remain authoritative; no payload readability is asserted here.
    }

    @Test func cyclicRecordedMetadataDoesNotRecursivelyTraverseTheGraph() throws {
        let f = Fixture()
        let target = copy(f.target, dependencies: [f.source.versionReference])
        let snapshot = try f.snapshot(available: [f.source, target])
        #expect(snapshot.rows.count == 1)
        #expect(snapshot.rows[0].artifact?.dependencies == [f.source.versionReference])
        let selected = try snapshot.selection(at: 0)
        #expect(try selected.resolve(context: f.context, workspace: f.workspace,
            source: f.source, target: target, available: [f.source, target]).versionReference == target.versionReference)
    }

    @Test(arguments: [-1, 1])
    func absentDependencyPositionsCannotBeSelected(_ index: Int) throws {
        let snapshot = try Fixture().snapshot()
        #expect(throws: Projection.Failure.unavailable) { try snapshot.selection(at: index) }
    }

    @Test func artifactWithoutRecordedDependenciesIsAnEmptyMetadataList() throws {
        let f = Fixture(), source = copy(f.source, dependencies: [])
        let snapshot = try f.snapshot(source: source, available: [source])
        #expect(snapshot.rows.isEmpty)
        #expect(throws: Projection.Failure.unavailable) { try snapshot.selection(at: 0) }
    }

#if !HANLIN_ARTIFACT_PROVENANCE_COMPONENT
    /// Whole original Store/Access/Center acceptance. The component gate must
    /// not claim this conditional App regression executed.
    @Test func originalStoreReopenResolvesExactDependencyAndRejectsRemovalAndRetiredAuthority() async throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "artifact-provenance-tests", account: UUID().uuidString,
                workspace: "test", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let center = HanlinWorkspaceArtifactCenter(handle: access)
        try await center.create(Data("שלום — original".utf8), title: "Original", mimeType: "text/plain",
            versionOf: nil, expectedLatestVersion: nil, retention: .durable)
        let original = try #require(center.lastCreated)
        try await center.create(Data("Derived version".utf8), title: "Derived", mimeType: "text/plain",
            versionOf: original, expectedLatestVersion: original.version, retention: .durable)
        let derived = try #require(center.lastCreated)
        #expect(derived.dependencies == [original.versionReference])

        let reopenedStore = ToolResultStore(workspace: owner)
        let authority = OriginalArtifactAuthority()
        let reopenedAccess = try HanlinAgentWorkspaceAccess(context: context, store: reopenedStore) {
            guard authority.active else { throw HanlinHostError.staleContext }
            return context
        }
        let reopened = HanlinWorkspaceArtifactCenter(handle: reopenedAccess)
        reopened.refresh()
        let source = try #require(reopened.artifact(derived.referenceID))
        let presentation = Projection.Context(center: ObjectIdentifier(reopened),
            handle: ObjectIdentifier(reopenedAccess), reference: source.referenceID)
        let snapshot = try Projection.Snapshot(context: presentation, workspace: owner,
            source: source, available: reopened.artifacts)
        let selected = try snapshot.selection(at: 0)
        let resolved = try selected.resolve(context: presentation, workspace: owner,
            source: reopenedAccess.artifact(reference: source.referenceID),
            target: reopenedAccess.artifact(reference: selected.target.referenceID), available: reopened.artifacts)
        #expect(resolved.versionReference == original.versionReference)
        #expect(resolved.version < source.version)
        #expect(reopened.exports.isEmpty && reopened.restores.isEmpty)

        try reopened.forget(resolved)
        #expect(!selected.isCurrent(context: presentation, workspace: owner, available: reopened.artifacts))
        #expect(throws: Projection.Failure.changedSelection) {
            try selected.resolve(context: presentation, workspace: owner,
                source: reopenedAccess.artifact(reference: source.referenceID),
                target: reopenedAccess.artifact(reference: selected.target.referenceID), available: reopened.artifacts)
        }
        authority.active = false
        #expect(throws: HanlinHostError.staleContext) { try reopenedAccess.artifact(reference: source.referenceID) }
    }
#endif

    private enum TestFailure: Error { case invalidFixture }

    /// Object tokens exercise presentation equality only. They substitute no
    /// Store, handle or runtime; all descriptors are original contract values.
    private struct Fixture {
        let center = NSObject()
        let handle = NSObject()
        let workspace: HanlinAgentWorkspaceIdentity
        let target: Artifact
        let source: Artifact

        init(owner: HanlinAgentWorkspaceIdentity? = nil) {
            workspace = owner ?? .init(app: "e\u{301}", account: "e\u{301}", workspace: "e\u{301}",
                space: "e\u{301}", conversationID: UUID(), profileID: nil, isTemporary: true)
            let targetReference = "ref_" + String(repeating: "1", count: 32)
            let sourceReference = "ref_" + String(repeating: "2", count: 32)
            let now = Date(timeIntervalSince1970: 1_700_000_000)
            target = .init(id: UUID(), version: 1, referenceID: targetReference,
                owner: workspace, title: "דו״ח 📄", mimeType: "text/plain", byteCount: 3,
                sha256: String(repeating: "1", count: 64), createdAt: now, updatedAt: now,
                source: .toolResult(targetReference))
            source = .init(id: UUID(), version: 1, referenceID: sourceReference,
                owner: workspace, title: "תוצר משולב", mimeType: "text/plain", byteCount: 5,
                sha256: String(repeating: "2", count: 64), createdAt: now, updatedAt: now,
                source: .toolResult(sourceReference), dependencies: [target.versionReference])
        }

        var context: Projection.Context {
            .init(center: ObjectIdentifier(center), handle: ObjectIdentifier(handle), reference: source.referenceID)
        }
        var available: [Artifact] { [source, target] }
        func snapshot(source replacement: Artifact? = nil, available values: [Artifact]? = nil) throws -> Projection.Snapshot {
            try .init(context: context, workspace: workspace, source: replacement ?? source, available: values ?? available)
        }
    }

    private func reference(_ character: String) -> String { "ref_" + String(repeating: character, count: 32) }

    private func copy(_ value: Artifact, id: UUID? = nil, version: UInt64? = nil, revision: UInt64? = nil,
                      reference: String? = nil, owner: HanlinAgentWorkspaceIdentity? = nil,
                      byteCount: Int? = nil, hash: String? = nil,
                      dependencies: [Artifact.VersionReference]? = nil,
                      retention: Artifact.Retention? = nil, removedAt: Date? = nil) -> Artifact {
        let actualReference = reference ?? value.referenceID
        return .init(id: id ?? value.id, version: version ?? value.version,
            metadataRevision: revision ?? value.metadataRevision, referenceID: actualReference,
            owner: owner ?? value.owner, title: value.title, mimeType: value.mimeType,
            byteCount: byteCount ?? value.byteCount, sha256: hash ?? value.sha256,
            createdAt: value.createdAt, updatedAt: value.updatedAt,
            source: .toolResult(actualReference), provenance: value.provenance,
            dependencies: dependencies ?? value.dependencies, retention: retention ?? value.retention,
            removedAt: removedAt ?? value.removedAt)
    }

    private func differentOwner(_ value: HanlinAgentWorkspaceIdentity, field: String) -> HanlinAgentWorkspaceIdentity {
        .init(app: field == "app" ? value.app.precomposedStringWithCanonicalMapping : value.app,
            account: field == "account" ? value.account.precomposedStringWithCanonicalMapping : value.account,
            workspace: field == "workspace" ? value.workspace.precomposedStringWithCanonicalMapping : value.workspace,
            space: field == "space" ? value.space.precomposedStringWithCanonicalMapping : value.space,
            conversationID: field == "conversation" ? UUID() : value.conversationID,
            profileID: field == "profile" ? UUID() : value.profileID,
            isTemporary: field == "temporary" ? !value.isTemporary : value.isTemporary)
    }
}

#if !HANLIN_ARTIFACT_PROVENANCE_COMPONENT
@MainActor
private final class OriginalArtifactAuthority {
    var active = true
}
#endif
