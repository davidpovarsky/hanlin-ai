import Foundation
import HanlinPlatformContracts

/// Execution intent from the original caller. Query admission also requires the
/// current catalog's authoritative read-only guarantee; arguments never grant it.
public enum HanlinAgentHostOperationPurpose: String, Codable, Hashable, Sendable {
    case query
    case explicitAction
}

/// A persisted form-state address, not an executable Host or presentation identity.
public struct HanlinAgentHomeStateKey: Codable, Hashable, Sendable {
    public let profileID: UUID
    public let profileRevision: Int
    public let conversationID: UUID
    public let sceneID: UUID

    public init(profileID: UUID, profileRevision: Int, conversationID: UUID, sceneID: UUID) {
        self.profileID = profileID; self.profileRevision = profileRevision
        self.conversationID = conversationID; self.sceneID = sceneID
    }
}

/// Inert JSON in the original conversation's CAS. It contains no closures,
/// permission grants or live binding, and never modifies profile.home.content.
public struct HanlinAgentHomeState: Codable, Hashable, Sendable {
    public static let currentFormat = 1
    public let formatVersion: Int
    public let key: HanlinAgentHomeStateKey
    public let value: HanlinJSONValue

    public init(formatVersion: Int = Self.currentFormat, key: HanlinAgentHomeStateKey,
                value: HanlinJSONValue) {
        self.formatVersion = formatVersion; self.key = key; self.value = value
    }

    public func validate(conversationID: UUID) throws {
        guard formatVersion == Self.currentFormat else { throw HanlinHostError.unsupportedVersion }
        guard key.profileRevision > 0, key.conversationID == conversationID else {
            throw HanlinHostError.invalidRecord
        }
        _ = try value.canonicalJSONData()
    }
}

public struct HanlinAgentHomeStateSnapshot: Sendable, Equatable {
    public let recordRevision: UInt64?
    public let state: HanlinAgentHomeState?

    public init(recordRevision: UInt64?, state: HanlinAgentHomeState?) {
        self.recordRevision = recordRevision; self.state = state
    }
}
