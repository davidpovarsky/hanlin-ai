import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Temporary review over original saved profiles and canonical descriptors.
/// No registry, persistence, exposure resolver or execution authority lives here.
@MainActor
enum HanlinAgentToolReuseEditing {
    enum Failure: Error, Equatable {
        case sourceUnavailable, ambiguousSource, actionUnavailable, ambiguousAction
        case descriptorUnavailable, ambiguousDescriptor, changedSource, changedDestination
        case duplicateSelection, invalidExposure, invalidAttachment, writeNotRetained
    }

    struct Source {
        let preview: HanlinAgentTemplateSelection.Preview
        var snapshot: HanlinAgentTemplateSelection.Snapshot { preview.snapshot }
        var profile: HanlinAgentProfile { snapshot.profile }

        @MainActor
        init(_ profile: HanlinAgentProfile) throws {
            // A saved source must satisfy its original contract. An unfinished
            // destination is deliberately not validated by this browser.
            try profile.validate()
            preview = try HanlinAgentTemplateSelection.Preview(profile)
        }
    }

    struct ReviewID: Hashable {
        let source: HanlinAgentTemplateSelection.Snapshot
        let descriptor: Data
        let actionIndex: Int
    }

    enum Detail: Hashable {
        case inputSchema, outputSchema, sourceConfiguration
    }

    struct Candidate: Identifiable {
        let source: Source
        let actionIndex: Int
        let descriptor: HanlinComposerCapabilityDescriptor
        fileprivate let descriptorBytes: Data

        var id: String { descriptor.id }
        var action: HanlinAgentToolExport { source.profile.toolExports[actionIndex] }
        var title: String { source.preview.text(action.title) }
        var summary: String { source.preview.text(action.summary) }
        var actionID: String { source.preview.text(action.id) }
        var instructions: String { source.preview.text(action.instructions) }
        var reviewID: ReviewID {
            .init(source: source.snapshot, descriptor: descriptorBytes, actionIndex: actionIndex)
        }

        func matches(_ query: String) -> Bool {
            let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || source.preview.matches(query)
                || [title, summary, actionID].contains { $0.localizedStandardContains(query) }
        }

        /// Called only by a presented detail. Preserve original schema numbers
        /// and optional absence; reuse original privacy for all displayed text.
        func detailJSON(_ detail: Detail) throws -> String? {
            if detail == .sourceConfiguration { return try source.preview.configurationJSON() }
            let schema = detail == .inputSchema ? action.inputSchema : action.outputSchema
            guard let schema else { return nil }
            let json = try schema.canonicalJSONData(limits: .unbounded)
            return source.preview.text(String(decoding: json, as: UTF8.self))
        }
    }

    struct Inventory {
        let candidates: [Candidate]
        let unavailableProfileCount: Int
        let unavailableActionCount: Int
    }

    /// The caller supplies the original exporter's provider and toolName result.
    /// Display names and aliases never determine the selected route.
    static func candidate(source: Source, actionID: String,
                          descriptors: [HanlinComposerCapabilityDescriptor],
                          providerID: String, capabilityID: String) throws -> Candidate {
        let indices = source.profile.toolExports.indices.filter {
            source.profile.toolExports[$0].id == actionID
        }
        guard indices.count <= 1 else { throw Failure.ambiguousAction }
        guard let index = indices.first,
              sameText(source.profile.toolExports[index].id, actionID),
              source.profile.toolExports[index].exposure != .disabled else {
            throw Failure.actionUnavailable
        }
        let found = descriptors.filter {
            $0.reference.kind == .tool
                && sameText($0.reference.sourceID, providerID)
                && sameText($0.reference.capabilityID, capabilityID)
        }
        guard found.count <= 1 else { throw Failure.ambiguousDescriptor }
        guard let descriptor = found.first,
              descriptor.reference.revision.map({ sameText($0, String(source.profile.revision)) }) == true else {
            throw Failure.descriptorUnavailable
        }
        return Candidate(source: source, actionIndex: index, descriptor: descriptor,
                         descriptorBytes: try bytes(descriptor))
    }

    /// Cancellable projection of actual saved snapshots. Unreadable sources,
    /// ambiguous identities and unavailable routes stay visible as counts.
    static func inventory(profiles: [HanlinAgentProfile], unavailableProfileCount: Int,
                          descriptors: [HanlinComposerCapabilityDescriptor], providerID: String,
                          capabilityID: (UUID, String) -> String) async throws -> Inventory {
        let counts = Dictionary(grouping: profiles, by: \.id).mapValues(\.count)
        var unavailableProfiles = unavailableProfileCount
        var unavailableActions = 0
        var candidates: [Candidate] = []
        for profile in profiles {
            try Task.checkCancellation()
            guard counts[profile.id] == 1 else {
                unavailableProfiles += 1
                await Task.yield()
                continue
            }
            let source: Source
            do { source = try Source(profile) }
            catch is CancellationError { throw CancellationError() }
            catch {
                unavailableProfiles += 1
                await Task.yield()
                continue
            }
            for action in profile.toolExports where action.exposure != .disabled {
                try Task.checkCancellation()
                do {
                    candidates.append(try candidate(source: source, actionID: action.id,
                        descriptors: descriptors, providerID: providerID,
                        capabilityID: capabilityID(profile.id, action.id)))
                } catch is CancellationError { throw CancellationError() }
                catch { unavailableActions += 1 }
                await Task.yield()
            }
            await Task.yield()
        }
        try Task.checkCancellation()
        // A canonical route cannot silently select one of multiple sources.
        let routes = Dictionary(grouping: candidates, by: \.id).mapValues(\.count)
        let unique = candidates.filter { routes[$0.id] == 1 }
        unavailableActions += candidates.count - unique.count
        return Inventory(candidates: unique, unavailableProfileCount: unavailableProfiles,
                         unavailableActionCount: unavailableActions)
    }

    /// The caller performs its fresh original ModelContext fetch, then this
    /// comparison, original makeAttachment and binding assignment synchronously.
    static func appending(_ selected: Candidate,
                          destination: HanlinAgentTemplateSelection.Snapshot,
                          currentSource: Candidate?, currentDestination: HanlinAgentProfile,
                          exposure: HanlinAgentToolExposure) throws -> HanlinAgentProfile {
        guard exposure == .direct || exposure == .deferred else { throw Failure.invalidExposure }
        guard let currentSource, currentSource.source.profile.id != currentDestination.id else {
            throw Failure.sourceUnavailable
        }
        guard selected.reviewID == currentSource.reviewID else { throw Failure.changedSource }
        guard try destination.matches(currentDestination) else { throw Failure.changedDestination }

        let attachment = currentSource.descriptor.makeAttachment()
        guard currentSource.descriptor.validationIssues(for: attachment).isEmpty else {
            throw Failure.invalidAttachment
        }
        guard !currentDestination.tools.contains(where: { $0.id == attachment.selectionKey }) else {
            throw Failure.duplicateSelection
        }
        var result = currentDestination
        result.tools.append(.init(attachment: attachment, exposure: exposure))
        return result
    }

    static func verifyApplied(_ expected: HanlinAgentProfile, current: HanlinAgentProfile) throws {
        guard try HanlinAgentTemplateSelection.Snapshot(expected).matches(current) else {
            throw Failure.writeNotRetained
        }
    }

    static func sameText(_ left: String, _ right: String) -> Bool {
        left.utf8.elementsEqual(right.utf8)
    }

    private static func bytes<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Ephemeral exact original Codable bytes: no logging or persistence.
        return try encoder.encode(value)
    }
}
