import Foundation

/// Metadata only: restoring this record never grants execution authority.
public struct HanlinAgentRunLineage: Codable, Hashable, Sendable {
    public let parentSessionID: UUID
    public let parentRunID: UUID
    public let delegationID: UUID
    public let role: String
    public let ancestorAgentIDs: [UUID]
    public let team: HanlinAgentTeamRunBinding?
    public init(parentSessionID: UUID, parentRunID: UUID, delegationID: UUID,
                role: String = "", ancestorAgentIDs: [UUID] = [], team: HanlinAgentTeamRunBinding? = nil) {
        self.parentSessionID = parentSessionID; self.parentRunID = parentRunID
        self.delegationID = delegationID; self.role = role; self.ancestorAgentIDs = ancestorAgentIDs; self.team = team
    }
}
