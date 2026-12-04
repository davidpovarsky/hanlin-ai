import Foundation
import HanlinPlatformContracts

/// A metadata-only consumer of the original registry's recorded dependencies.
/// These values never issue a handle, grant access or read artifact payloads.
enum HanlinWorkspaceArtifactProvenance {
    typealias Artifact = HanlinAgentArtifactDescriptor
    typealias Version = Artifact.VersionReference

    struct Context: Equatable, Sendable {
        let center: ObjectIdentifier
        let handle: ObjectIdentifier
        let reference: String

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.center == rhs.center && lhs.handle == rhs.handle &&
                lhs.reference.utf8.elementsEqual(rhs.reference.utf8)
        }
    }

    enum Availability: Equatable, Sendable {
        case available, missing, removed, ambiguous, changed, invalid, sourceRemoved
    }

    struct Row: Identifiable, Sendable {
        let index: Int
        let reference: Version
        let artifact: Artifact?
        let availability: Availability
        var id: Int { index }
        var canOpen: Bool { availability == .available }
    }

    enum Failure: Error, Equatable, Sendable {
        case unavailable, changedSelection
    }

    private struct VersionKey: Hashable {
        let id: UUID
        let version: UInt64
        init(_ artifact: Artifact) { id = artifact.id; version = artifact.version }
        init(_ reference: Version) { id = reference.id; version = reference.version }
    }

    struct Snapshot: Sendable {
        let context: Context
        let workspace: HanlinAgentWorkspaceIdentity
        let source: Artifact
        let rows: [Row]

        init(context: Context, workspace: HanlinAgentWorkspaceIdentity,
             source: Artifact, available: [Artifact]) throws {
            try source.validate()
            guard source.referenceID.utf8.elementsEqual(context.reference.utf8),
                  source.owner.isSameWorkspace(as: workspace) else { throw Failure.unavailable }

            // The original center may contain all historical versions. Build
            // metadata indexes once; never promote a dependency to the latest.
            let references = Dictionary(grouping: available, by: { Data($0.referenceID.utf8) })
            guard let originals = references[Data(source.referenceID.utf8)], originals.count == 1,
                  matchesOpening(source, originals[0]) else { throw Failure.changedSelection }
            let owned = available.filter { $0.owner.isSameWorkspace(as: workspace) }
            let versions = Dictionary(grouping: owned, by: VersionKey.init)
            self.context = context
            self.workspace = workspace
            self.source = source
            rows = source.dependencies.enumerated().map { index, reference in
                let candidates = versions[VersionKey(reference)] ?? []
                let artifact: Artifact?
                let availability: Availability
                if candidates.isEmpty {
                    artifact = nil; availability = .missing
                } else if candidates.count != 1 {
                    artifact = nil; availability = .ambiguous
                } else {
                    let candidate = candidates[0]
                    if references[Data(candidate.referenceID.utf8)]?.count != 1 {
                        artifact = nil; availability = .ambiguous
                    } else if (try? candidate.validate()) == nil {
                        artifact = nil; availability = .invalid
                    } else if candidate.versionReference != reference {
                        artifact = nil; availability = .changed
                    } else {
                        artifact = candidate
                        availability = candidate.removedAt == nil ? .available : .removed
                    }
                }
                return Row(index: index, reference: reference, artifact: artifact,
                           availability: source.removedAt == nil ? availability : .sourceRemoved)
            }
        }

        func selection(at index: Int) throws -> Selection {
            guard rows.indices.contains(index), rows[index].canOpen,
                  let target = rows[index].artifact else { throw Failure.unavailable }
            return Selection(context: context, workspace: workspace, source: source,
                             target: target, dependencyIndex: index)
        }
    }

    struct Selection: Sendable {
        let context: Context
        let workspace: HanlinAgentWorkspaceIdentity
        let source: Artifact
        let target: Artifact
        let dependencyIndex: Int

        /// The caller supplies freshly read descriptors from the SAME original
        /// issued handle. This only rejects stale UI choices; it is not authority.
        func resolve(context currentContext: Context,
                     workspace currentWorkspace: HanlinAgentWorkspaceIdentity,
                     source currentSource: Artifact?, target currentTarget: Artifact?,
                     available: [Artifact]) throws -> Artifact {
            guard currentContext == context, currentWorkspace.isSameWorkspace(as: workspace),
                  let currentSource, let currentTarget,
                  currentSource.removedAt == nil, currentTarget.removedAt == nil,
                  currentSource.owner.isSameWorkspace(as: currentWorkspace),
                  currentTarget.owner.isSameWorkspace(as: currentWorkspace),
                  matchesOpening(source, currentSource),
                  matchesOpening(target, currentTarget) else { throw Failure.changedSelection }
            try currentSource.validate()
            try currentTarget.validate()
            let current = try Snapshot(context: currentContext, workspace: currentWorkspace,
                                       source: currentSource, available: available)
            guard current.rows.indices.contains(dependencyIndex),
                  current.rows[dependencyIndex].canOpen,
                  current.rows[dependencyIndex].reference == target.versionReference,
                  let resolved = current.rows[dependencyIndex].artifact,
                  matchesOpening(resolved, currentTarget) else { throw Failure.changedSelection }
            return currentTarget
        }

        /// Used only to invalidate a displayed destination when the original
        /// center refreshes/rebinds. Actual opening still rereads issued metadata.
        func isCurrent(context currentContext: Context,
                       workspace currentWorkspace: HanlinAgentWorkspaceIdentity,
                       available: [Artifact]) -> Bool {
            let currentSource = available.first {
                $0.referenceID.utf8.elementsEqual(source.referenceID.utf8)
            }
            let currentTarget = available.first {
                $0.referenceID.utf8.elementsEqual(target.referenceID.utf8)
            }
            return (try? resolve(context: currentContext, workspace: currentWorkspace,
                                 source: currentSource, target: currentTarget,
                                 available: available)) != nil
        }
    }

    private static func matchesOpening(_ opening: Artifact, _ current: Artifact) -> Bool {
        // Metadata revision is the original registry's change token. Payload
        // version, owner and ordered dependency tuples remain independently bound.
        opening.versionReference == current.versionReference &&
            opening.metadataRevision == current.metadataRevision &&
            opening.referenceID.utf8.elementsEqual(current.referenceID.utf8) &&
            opening.owner == current.owner && opening.removedAt == current.removedAt &&
            opening.dependencies == current.dependencies
    }
}
