import Foundation
import HanlinPlatformContracts

/// Local authoring/release metadata. It is not a tool permission or a claim about
/// provider/device testing; changing it never mutates a pinned execution snapshot.
public enum HanlinAgentVersionState: String, Codable, CaseIterable, Hashable, Sendable {
    case draft, published, archived
}

public struct HanlinAgentVersionMetadata: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { revision }
    public let revision: Int
    public var state: HanlinAgentVersionState
    /// Nil for pre-migration history whose actual dates were not recorded.
    public var recordedAt: Date?
    public var stateChangedAt: Date?
    public var note: String
    public let source: HanlinAgentAuthoringSource?
    public let restoredFromRevision: Int?
    public init(revision: Int, state: HanlinAgentVersionState = .draft,
                recordedAt: Date? = nil, stateChangedAt: Date? = nil, note: String = "",
                source: HanlinAgentAuthoringSource? = nil, restoredFromRevision: Int? = nil) {
        self.revision = revision; self.state = state; self.recordedAt = recordedAt
        self.stateChangedAt = stateChangedAt; self.note = note
        self.source = source; self.restoredFromRevision = restoredFromRevision
    }
}

/// Actual creation/test source correlation. These values are evidence references,
/// never authority to read the referenced conversation or to resume its execution.
public struct HanlinAgentAuthoringSource: Codable, Hashable, Sendable {
    public let conversationID: UUID
    public let responseRowID: UUID
    public let uiRunID: UUID
    public let canonicalRunID: UUID?
    public let model: HanlinModelReference
    public init(conversationID: UUID, responseRowID: UUID, uiRunID: UUID,
                canonicalRunID: UUID?, model: HanlinModelReference) {
        self.conversationID = conversationID; self.responseRowID = responseRowID
        self.uiRunID = uiRunID; self.canonicalRunID = canonicalRunID; self.model = model
    }
}

/// A durable editor value remains separate from the active profile. A typed but
/// incomplete draft is allowed; the original execution/schema gates run on commit.
public struct HanlinAgentProfileDraft: Codable, Hashable, Sendable {
    public let id: UUID
    public var revision: UInt64
    public let baseProfileRevision: Int
    public var profile: HanlinAgentProfile
    public var updatedAt: Date
    public var source: HanlinAgentAuthoringSource?
    public init(id: UUID = UUID(), revision: UInt64 = 1, baseProfileRevision: Int,
                profile: HanlinAgentProfile, updatedAt: Date = Date(), source: HanlinAgentAuthoringSource? = nil) {
        self.id = id; self.revision = revision; self.baseProfileRevision = baseProfileRevision
        self.profile = profile; self.updatedAt = updatedAt; self.source = source
    }
}

/// Versioned codec for the ORIGINAL profile-history field. Hosts keep their original
/// persistence. The active profile remains in its original column and is not copied here.
public struct HanlinAgentProfileHistory: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 1
    public var schemaVersion: Int
    public var revision: UInt64
    public var snapshots: [HanlinAgentProfile]
    public var versions: [HanlinAgentVersionMetadata]
    public var draft: HanlinAgentProfileDraft?

    public init(revision: UInt64 = 0, snapshots: [HanlinAgentProfile] = [],
                versions: [HanlinAgentVersionMetadata] = [], draft: HanlinAgentProfileDraft? = nil) {
        self.schemaVersion = Self.currentSchemaVersion; self.revision = revision
        self.snapshots = snapshots; self.versions = versions; self.draft = draft
    }

    /// The legacy `[HanlinAgentProfile]` encoding is migrated without inventing
    /// publication or creation dates. No history entry is silently discarded.
    public static func imported(from data: Data, profileID: UUID, currentRevision: Int) throws -> Self {
        let first = data.first { ![UInt8(9), 10, 13, 32].contains($0) }
        let value: Self
        if first == 91 {
            value = .init(snapshots: try JSONDecoder().decode([HanlinAgentProfile].self, from: data))
        } else { value = try JSONDecoder().decode(Self.self, from: data) }
        try value.validate(profileID: profileID, currentRevision: currentRevision)
        return value
    }

    public func validate(profileID: UUID, currentRevision: Int) throws {
        guard schemaVersion == Self.currentSchemaVersion else { throw HanlinAgentProfileError.unsupportedSchema(schemaVersion) }
        guard currentRevision > 0, Set(snapshots.map(\.revision)).count == snapshots.count,
              snapshots.allSatisfy({ $0.id == profileID && $0.revision > 0 && $0.revision < currentRevision }),
              Set(versions.map(\.revision)).count == versions.count else {
            throw HanlinAgentProfileError.invalid("The original agent version history is inconsistent.")
        }
        for snapshot in snapshots { try snapshot.validate() }
        let available = Set(snapshots.map(\.revision) + [currentRevision])
        guard versions.allSatisfy({ available.contains($0.revision) }) else {
            throw HanlinAgentProfileError.invalid("Version metadata references an unavailable original snapshot.")
        }
        for version in versions {
            if let origin = version.restoredFromRevision,
               origin >= version.revision || !available.contains(origin) {
                throw HanlinAgentProfileError.invalid("The restored version references an unavailable earlier revision.")
            }
        }
        if let draft {
            guard draft.revision > 0, draft.baseProfileRevision > 0,
                  available.contains(draft.baseProfileRevision), draft.profile.id == profileID,
                  draft.profile.revision == draft.baseProfileRevision,
                  draft.profile.schemaVersion == HanlinAgentProfile.currentSchemaVersion else {
                throw HanlinAgentProfileError.invalid("The saved editor draft has invalid original version provenance.")
            }
        }
    }

    public func profile(revision: Int, current: HanlinAgentProfile) throws -> HanlinAgentProfile {
        try validate(profileID: current.id, currentRevision: current.revision)
        if revision == current.revision { return current }
        guard let value = snapshots.first(where: { $0.revision == revision }) else {
            throw HanlinAgentProfileError.missingRevision(revision)
        }
        return value
    }

    public func metadata(for revision: Int) -> HanlinAgentVersionMetadata? {
        versions.first { $0.revision == revision }
    }

    public var latestPublishedRevision: Int? {
        versions.filter { $0.state == .published }.map(\.revision).max()
    }

    /// Metadata-only operation. Archived snapshots remain addressable for history,
    /// explicit comparisons and tests. It neither runs nor changes an active agent.
    public mutating func setState(_ state: HanlinAgentVersionState, for profileRevision: Int,
                                  current: HanlinAgentProfile, note: String = "", at date: Date = Date()) throws {
        _ = try profile(revision: profileRevision, current: current)
        if let index = versions.firstIndex(where: { $0.revision == profileRevision }) {
            versions[index].state = state; versions[index].stateChangedAt = date; versions[index].note = note
        } else {
            versions.append(.init(revision: profileRevision, state: state,
                stateChangedAt: date, note: note))
        }
    }

    public mutating func recordSavedVersion(_ profile: HanlinAgentProfile, source: HanlinAgentAuthoringSource? = nil,
                                            restoredFromRevision: Int? = nil, at date: Date = Date()) {
        guard !versions.contains(where: { $0.revision == profile.revision }) else { return }
        versions.append(.init(revision: profile.revision, state: .draft, recordedAt: date, stateChangedAt: date,
            source: source, restoredFromRevision: restoredFromRevision))
    }

    public mutating func advanceRevision() throws {
        guard revision < UInt64.max else { throw HanlinAgentProfileError.invalid("The history revision cannot be advanced.") }
        revision += 1
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, revision, snapshots, versions, draft }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        revision = try c.decodeIfPresent(UInt64.self, forKey: .revision) ?? 0
        snapshots = try c.decodeIfPresent([HanlinAgentProfile].self, forKey: .snapshots) ?? []
        versions = try c.decodeIfPresent([HanlinAgentVersionMetadata].self, forKey: .versions) ?? []
        draft = try c.decodeIfPresent(HanlinAgentProfileDraft.self, forKey: .draft)
    }
}

public struct HanlinAgentProfileDiff: Codable, Hashable, Sendable {
    public enum Category: String, Codable, CaseIterable, Hashable, Sendable {
        case identity, instructions, model, tools, runtime, appleAPI, knowledge, memory
        case presentation, home, children, teams, workflows, triggers, actions, other
    }
    public struct Change: Codable, Hashable, Sendable {
        public let field: String
        public let category: Category
        public let before: HanlinJSONValue?
        public let after: HanlinJSONValue?
    }
    public let profileID: UUID
    public let fromRevision: Int
    public let toRevision: Int
    public let changes: [Change]

    /// Exact original serialized field comparison, including typed capability refs,
    /// direct/deferred/off settings and complete nested workflow/team/home values.
    public static func compare(_ before: HanlinAgentProfile, _ after: HanlinAgentProfile) throws -> Self {
        guard before.id == after.id else { throw HanlinAgentProfileError.identityMismatch }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let old = try HanlinJSONValue.decodeCanonicalJSON(encoder.encode(before), limits: .unbounded)
        let new = try HanlinJSONValue.decodeCanonicalJSON(encoder.encode(after), limits: .unbounded)
        guard case .object(let oldFields) = old, case .object(let newFields) = new else {
            throw HanlinAgentProfileError.invalid("The profile cannot be compared.")
        }
        let keys = Set(oldFields.keys + newFields.keys).subtracting(["revision", "schemaVersion", "id"])
        let changes = keys.sorted().compactMap { field -> Change? in
            guard oldFields[field] != newFields[field] else { return nil }
            return .init(field: field, category: category(field), before: oldFields[field], after: newFields[field])
        }
        return .init(profileID: before.id, fromRevision: before.revision, toRevision: after.revision, changes: changes)
    }

    private static func category(_ field: String) -> Category {
        switch field {
        case "name", "icon", "summary", "roles", "suggestedStarters": .identity
        case "instructions": .instructions
        case "model": .model
        case "tools", "defaultToolExposure": .tools
        case "runtime": .runtime
        case "freeAPIAccess", "appleOperationIDs": .appleAPI
        case "knowledgeReferences": .knowledge
        case "memoryScope": .memory
        case "presentationProfileID", "presentationProfileVersion": .presentation
        case "home": .home
        case "children": .children
        case "teams": .teams
        case "workflows": .workflows
        case "triggers": .triggers
        case "toolExports": .actions
        default: .other
        }
    }
}
