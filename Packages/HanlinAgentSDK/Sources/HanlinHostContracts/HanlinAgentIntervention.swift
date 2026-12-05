import Foundation

/// Exact original execution identity. Decoding this value grants no live authority.
public struct HanlinAgentInterventionScope: Codable, Hashable, Sendable {
    public let session: HanlinHostSession
    public let runID: UUID

    public init(session: HanlinHostSession, runID: UUID) {
        self.session = session; self.runID = runID
    }
}

/// One user request for the next original model-step boundary. The same ID must
/// retain the exact encoded payload, including its original sequence expectation.
public struct HanlinAgentInterventionRequest: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let scope: HanlinAgentInterventionScope
    /// The last intervention event sequence observed in this run, or zero.
    /// Ordinary transcript/model output does not advance this control sequence.
    public let expectedSequence: UInt64
    public let instruction: String
    /// Existing scoped registry references only; serialized handles are not grants.
    public let attachments: [HanlinAttachmentReference]

    public init(id: UUID = UUID(), scope: HanlinAgentInterventionScope,
                expectedSequence: UInt64, instruction: String,
                attachments: [HanlinAttachmentReference] = []) {
        self.id = id; self.scope = scope; self.expectedSequence = expectedSequence
        self.instruction = instruction; self.attachments = attachments
    }

    public func validate() throws {
        guard expectedSequence < UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        guard !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty else {
            throw HanlinHostError.invalidArguments
        }
        for attachment in attachments {
            guard attachment.namespace == scope.session.context.namespace,
                  attachment.byteCount >= 0,
                  !attachment.mediaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinHostError.invalidArguments
            }
        }
    }

    /// Use these exact original Codable bytes for UUID reuse, never String/Hashable
    /// equality: Swift considers some Unicode-distinct instructions equal.
    public func canonicalPayloadData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

public enum HanlinInterventionStatus: String, Codable, Hashable, Sendable {
    case queued, accepted, applied, rejected, cancelled

    public var isTerminal: Bool {
        switch self {
        case .applied, .rejected, .cancelled: return true
        case .queued, .accepted: return false
        }
    }
}

/// A typed explanation without arbitrary provider/credential diagnostic text.
public enum HanlinInterventionReason: Codable, Hashable, Sendable {
    case runEnded
    case runCancelled
    case runFailed
    case rejected(HanlinHostError)
}

/// Metadata in the existing ordered conversation transcript. `applied` means
/// admitted into this actual step's input context, never provider output or a Host
/// effect. Later cancellation can prevent that admitted step from making a request.
public struct HanlinAgentInterventionEvent: Codable, Hashable, Sendable {
    public let request: HanlinAgentInterventionRequest
    /// Independently ordered per original run; the outer transcript keeps its own order.
    public let sequence: UInt64
    public let status: HanlinInterventionStatus
    public let appliedStep: Int?
    public let reason: HanlinInterventionReason?

    public init(request: HanlinAgentInterventionRequest, sequence: UInt64,
                status: HanlinInterventionStatus, appliedStep: Int? = nil,
                reason: HanlinInterventionReason? = nil) {
        self.request = request; self.sequence = sequence; self.status = status
        self.appliedStep = appliedStep; self.reason = reason
    }

    public func validate() throws {
        try request.validate()
        guard sequence > 0, sequence > request.expectedSequence else { throw HanlinHostError.invalidRecord }
        switch status {
        case .queued, .accepted:
            guard appliedStep == nil, reason == nil else { throw HanlinHostError.invalidRecord }
        case .applied:
            guard let appliedStep, appliedStep >= 0, reason == nil else { throw HanlinHostError.invalidRecord }
        case .rejected:
            guard appliedStep == nil, case .rejected? = reason else { throw HanlinHostError.invalidRecord }
        case .cancelled:
            guard appliedStep == nil, let reason else { throw HanlinHostError.invalidRecord }
            switch reason {
            case .runEnded, .runCancelled, .runFailed: break
            case .rejected: throw HanlinHostError.invalidRecord
            }
        }
    }

    /// Pure history validation; this cannot admit a request or revive a stopped run.
    public func validateTransition(after previous: HanlinAgentInterventionEvent?) throws {
        try validate()
        guard let previous else {
            guard status == .queued else { throw HanlinHostError.invalidRecord }
            return
        }
        try previous.validate()
        guard sequence > previous.sequence, request.id == previous.request.id,
              try request.canonicalPayloadData() == previous.request.canonicalPayloadData() else {
            throw HanlinHostError.invalidRecord
        }
        switch previous.status {
        case .queued:
            guard status == .accepted || status == .rejected || status == .cancelled else {
                throw HanlinHostError.invalidRecord
            }
        case .accepted:
            guard status == .applied || status == .rejected || status == .cancelled else {
                throw HanlinHostError.invalidRecord
            }
        case .applied, .rejected, .cancelled:
            throw HanlinHostError.invalidRecord
        }
    }
}
