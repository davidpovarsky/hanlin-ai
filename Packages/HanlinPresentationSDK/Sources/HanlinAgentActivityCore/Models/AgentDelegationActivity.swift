import Foundation
import HanlinPlatformContracts

/// A receipt of one real delegation. An unavailable run/session stays nil when
/// admission failed; no placeholder execution is invented for failed/skipped work.
public struct AgentDelegationActivity: Codable, Hashable, Identifiable {
    public enum Status: String, Codable, Hashable, Sendable {
        case running, completed, failed, cancelled, skipped
        public var isTerminal: Bool { self != .running }
    }
    public let id: UUID
    public let parentRunID: UUID
    public let parentToolCallID: String?
    public let agentID: UUID
    public let agentRevision: Int
    public let agentName: String
    public let agentIcon: String
    public let providerID: String
    public let modelID: String
    public let role: String
    public var sessionID: UUID?
    public var conversationID: UUID?
    public var status: Status
    public var startedAt: Date?
    public var completedAt: Date?
    public var run: AgentRun?
    public var resultText: String?
    public var structuredParts: [HanlinChatStructuredPart]
    public var errorDescription: String?

    public init(id: UUID, parentRunID: UUID, parentToolCallID: String?,
                agentID: UUID, agentRevision: Int, agentName: String,
                agentIcon: String, providerID: String, modelID: String, role: String,
                sessionID: UUID? = nil, conversationID: UUID? = nil,
                status: Status = .running, startedAt: Date? = nil,
                completedAt: Date? = nil, run: AgentRun? = nil, resultText: String? = nil,
                structuredParts: [HanlinChatStructuredPart] = [], errorDescription: String? = nil) {
        self.id = id; self.parentRunID = parentRunID; self.parentToolCallID = parentToolCallID
        self.agentID = agentID; self.agentRevision = agentRevision; self.agentName = agentName
        self.agentIcon = agentIcon; self.providerID = providerID; self.modelID = modelID; self.role = role
        self.sessionID = sessionID; self.conversationID = conversationID
        self.status = status; self.startedAt = startedAt; self.completedAt = completedAt
        self.run = run; self.resultText = resultText; self.structuredParts = structuredParts
        self.errorDescription = errorDescription
    }
}

extension AgentRun {
    /// Updates only the already observed delegation identity. Terminal receipts
    /// cannot be revived by an old stream delta or a restored snapshot.
    public mutating func applyDelegation(_ snapshot: AgentDelegationActivity) {
        if let index = delegations.firstIndex(where: { $0.id == snapshot.id }) {
            let previous = delegations[index]
            guard previous.parentRunID == snapshot.parentRunID,
                  previous.parentToolCallID == snapshot.parentToolCallID,
                  previous.agentID == snapshot.agentID,
                  previous.agentRevision == snapshot.agentRevision,
                  !previous.status.isTerminal else { return }
            delegations[index] = snapshot
        } else { delegations.append(snapshot) }
    }

    public func delegations(for activity: AgentDisplayActivity) -> [AgentDelegationActivity] {
        let stepIDs = Set(activity.sourceStepIDs)
        let calls = Set(steps.filter { stepIDs.contains($0.id) }.compactMap(\.toolCallID) + [activity.id])
        return delegations.filter { $0.parentToolCallID.map(calls.contains) == true }
    }

    public func unassociatedDelegations(activities: [AgentDisplayActivity]) -> [AgentDelegationActivity] {
        let associated = Set(activities.flatMap { delegations(for: $0).map(\.id) })
        return delegations.filter { !associated.contains($0.id) }
    }
}
