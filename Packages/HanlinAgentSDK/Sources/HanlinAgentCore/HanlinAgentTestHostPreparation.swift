import Foundation
import HanlinHostContracts

/// A matrix row before an application has allocated its original conversation.
/// The host issues the real Session identity; the runner never guesses a generation.
public struct HanlinAgentTestHostPreparationRequest: Sendable {
    public let batchID: UUID
    public let observationID: UUID
    public let testCase: HanlinAgentTestCase
    public let variant: HanlinAgentTestVariant
    public let iteration: Int
    public let localeIdentifier: String
}

/// Preparation using an application's original conversation/owner/provider path.
/// The factory must allocate a fresh conversation for each call and clean up its own
/// allocations if it throws before returning. Neither callback grants tool authority.
public struct HanlinAgentTestHostPreparation: Sendable {
    public let namespaceForConversation: @MainActor @Sendable (UUID) throws -> HanlinConversationNamespace
    public let prepare: @MainActor @Sendable (HanlinAgentTestHostPreparationRequest) async throws -> HanlinAgentTestPreparedSession

    public init(
        namespaceForConversation: @escaping @MainActor @Sendable (UUID) throws -> HanlinConversationNamespace,
        prepare: @escaping @MainActor @Sendable (HanlinAgentTestHostPreparationRequest) async throws -> HanlinAgentTestPreparedSession
    ) {
        self.namespaceForConversation = namespaceForConversation
        self.prepare = prepare
    }
}

/// A matrix row for which no Session was admitted. Kept separately from observations
/// so cancellation/preparation errors never fabricate a live conversation identity.
public struct HanlinAgentTestUnpreparedObservation: Codable, Hashable, Sendable, Identifiable {
    public enum Status: String, Codable, Hashable, Sendable { case notRun, blocked, cancelled }
    public let id: UUID
    public let batchID: UUID
    public let caseID: UUID
    public let caseFingerprint: String
    public let variant: HanlinAgentTestVariant
    public let iteration: Int
    public var status: Status
    public var startedAt: Date?
    public var elapsedSeconds: Double?
    public var failureCode: String?

    init(request: HanlinAgentTestHostPreparationRequest, fingerprint: String) {
        id = request.observationID; batchID = request.batchID; caseID = request.testCase.id
        caseFingerprint = fingerprint; variant = request.variant; iteration = request.iteration
        status = .notRun
    }
}
