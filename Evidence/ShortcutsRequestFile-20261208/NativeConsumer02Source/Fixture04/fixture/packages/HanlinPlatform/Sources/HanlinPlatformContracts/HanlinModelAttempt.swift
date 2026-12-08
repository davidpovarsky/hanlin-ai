import Foundation

/// Sanitized acquisition evidence. Never contains a URL, credential, prompt or provider response.
public struct HanlinProviderAcquisitionFailure: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case rateLimited, serviceUnavailable, networkUnavailable, requestTimedOut, nativeUnavailable
    }

    public let kind: Kind
    public let httpStatus: Int?

    public init(kind: Kind, httpStatus: Int? = nil) {
        self.kind = kind
        self.httpStatus = httpStatus
    }
}

/// Producer-observed model admission inside one original run. This is not an output/effect receipt.
public struct HanlinModelAttemptEvent: Codable, Hashable, Sendable {
    public enum Selection: String, Codable, Hashable, Sendable { case primary, fallback }
    public enum Phase: String, Codable, Hashable, Sendable { case admitted, streamOpened, failed }

    /// Starts at one per run, independently of the enclosing Agent event sequence.
    public let sequence: UInt64
    public let candidateID: UUID
    public let selection: Selection
    public let step: Int
    /// Starts at one per candidate; original SDK retries retain the same candidate identity.
    public let acquisitionIndex: Int
    public let phase: Phase
    public let providerKind: String
    public let modelID: String
    public let timestamp: Date
    public let failure: HanlinProviderAcquisitionFailure?

    public init(sequence: UInt64, candidateID: UUID, selection: Selection, step: Int,
                acquisitionIndex: Int, phase: Phase, providerKind: String, modelID: String,
                timestamp: Date = .now, failure: HanlinProviderAcquisitionFailure? = nil) {
        self.sequence = sequence
        self.candidateID = candidateID
        self.selection = selection
        self.step = step
        self.acquisitionIndex = acquisitionIndex
        self.phase = phase
        self.providerKind = providerKind
        self.modelID = modelID
        self.timestamp = timestamp
        self.failure = failure
    }
}
