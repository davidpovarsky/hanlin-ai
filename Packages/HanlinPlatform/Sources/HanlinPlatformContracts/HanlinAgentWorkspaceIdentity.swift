import Foundation
import CryptoKit

/// A value projection of an original Session's file owner. It conveys no authority by
/// itself: hosts must derive it from their admitted Session or canonical history.
public struct HanlinAgentWorkspaceIdentity: Codable, Hashable, Sendable {
    public let app: String
    public let account: String
    public let workspace: String
    public let space: String
    public let conversationID: UUID
    public let profileID: UUID?
    public let isTemporary: Bool

    public init(app: String, account: String, workspace: String, space: String,
                conversationID: UUID, profileID: UUID?, isTemporary: Bool) {
        self.app = app; self.account = account; self.workspace = workspace; self.space = space
        self.conversationID = conversationID; self.profileID = profileID; self.isTemporary = isTemporary
    }

    /// Every opaque namespace component participates byte-for-byte. A named agent can
    /// retain its workspace only inside the same full namespace. Temporary work and
    /// plain-model runs also retain their original conversation boundary.
    private var storageComponents: [String] {
        var values = ["hanlin-agent-workspace-v1", app, account, workspace, space,
                      isTemporary ? "temporary" : "durable"]
        if let profileID { values += ["profile", profileID.uuidString.lowercased()] }
        else { values += ["conversation", conversationID.uuidString.lowercased()] }
        if isTemporary { values += ["temporary-conversation", conversationID.uuidString.lowercased()] }
        return values
    }

    public var storageIdentifier: String {
        var data = Data()
        for component in storageComponents {
            let bytes = Data(component.utf8)
            var count = UInt64(bytes.count).bigEndian
            withUnsafeBytes(of: &count) { data.append(contentsOf: $0) }
            data.append(bytes)
        }
        return "workspace-" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public func isSameWorkspace(as other: Self) -> Bool {
        let lhs = storageComponents, rhs = other.storageComponents
        return lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.conversationID == rhs.conversationID && lhs.profileID == rhs.profileID
            && lhs.isTemporary == rhs.isTemporary
            && zip([lhs.app, lhs.account, lhs.workspace, lhs.space],
                   [rhs.app, rhs.account, rhs.workspace, rhs.space]).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    public func hash(into hasher: inout Hasher) {
        for value in [app, account, workspace, space] { hasher.combine(Data(value.utf8)) }
        hasher.combine(conversationID); hasher.combine(profileID); hasher.combine(isTemporary)
    }
}
