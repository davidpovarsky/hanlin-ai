import Foundation

public enum HanlinBridgeConnectionPhase: String, Codable, Sendable {
    case disabled, disconnected, connecting, connected, busy, reconnecting, failed
}

public struct HanlinBridgeToolSummary: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let readOnly: Bool

    public init(id: String, title: String, readOnly: Bool) {
        self.id = id
        self.title = title
        self.readOnly = readOnly
    }
}

/// Metadata only. Document text, arguments, credentials and raw errors are never accepted.
public struct HanlinBridgeAuditEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let date: Date
    public let toolAlias: String
    public let outcome: String

    public init(id: UUID, date: Date, toolAlias: String, outcome: String) {
        self.id = id
        self.date = date
        self.toolAlias = toolAlias
        self.outcome = outcome
    }
}

public struct HanlinBridgeConnectionSnapshot: Equatable, Sendable {
    public var phase: HanlinBridgeConnectionPhase
    public var leaseExpiresAt: Date?
    public var appDisplayName: String
    public var deviceDisplayName: String
    public var clientNames: [String]
    public var allowedTools: [HanlinBridgeToolSummary]
    public var allowsSelection: Bool
    public var allowsWrites: Bool
    public var lastErrorCode: String?
    public var audit: [HanlinBridgeAuditEntry]

    public init(
        phase: HanlinBridgeConnectionPhase = .disabled,
        leaseExpiresAt: Date? = nil,
        appDisplayName: String,
        deviceDisplayName: String,
        clientNames: [String] = [],
        allowedTools: [HanlinBridgeToolSummary] = [],
        allowsSelection: Bool = false,
        allowsWrites: Bool = false,
        lastErrorCode: String? = nil,
        audit: [HanlinBridgeAuditEntry] = []
    ) {
        self.phase = phase
        self.leaseExpiresAt = leaseExpiresAt
        self.appDisplayName = appDisplayName
        self.deviceDisplayName = deviceDisplayName
        self.clientNames = clientNames
        self.allowedTools = allowedTools
        self.allowsSelection = allowsSelection
        self.allowsWrites = allowsWrites
        self.lastErrorCode = lastErrorCode
        self.audit = audit
    }

    /// Renderers must use current time, including when the process received no new state event.
    public func hasLiveLease(at date: Date = .now) -> Bool {
        (phase == .connected || phase == .busy) && leaseExpiresAt.map { $0 > date } == true
    }
}

public enum HanlinExternalBridgeError: String, Error, Codable, Sendable {
    case invalidConfiguration, invalidEnvelope, unauthenticated, denied, offline
    case staleRoute, expiredLease, unsupportedVersion, invalidResponse, responseTooLarge
    case transportFailure, cancelled, deadlineExceeded, idempotencyConflict, unresolvedWrite
}
