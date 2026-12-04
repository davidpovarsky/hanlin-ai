import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Issued by the original running Session only after Core has exhausted and
/// drained an eligible initial acquisition. It carries no credentials or grants.
public struct HanlinAgentFallbackRequest: Sendable {
    public let session: HanlinHostSession
    public let runID: UUID
    public let profile: HanlinAgentProfile
    public let model: HanlinModelReference
    public let acquisition: HanlinAISDKFallbackRequest

    init(session: HanlinHostSession, runID: UUID, profile: HanlinAgentProfile,
         model: HanlinModelReference, acquisition: HanlinAISDKFallbackRequest) {
        self.session = session; self.runID = runID; self.profile = profile
        self.model = model; self.acquisition = acquisition
    }
}

public struct HanlinAgentResolvedFallback: Sendable {
    public let model: HanlinModelReference
    public let candidate: HanlinAISDKModelCandidate
    /// The original resolver's current catalog/provider authority, retained for
    /// native as well as HTTP admission. It is never serialized as provenance.
    public let validateAdmission: (@MainActor @Sendable () throws -> Void)?

    public init(model: HanlinModelReference, candidate: HanlinAISDKModelCandidate,
                validateAdmission: (@MainActor @Sendable () throws -> Void)? = nil) {
        self.model = model; self.candidate = candidate; self.validateAdmission = validateAdmission
    }
}

public typealias HanlinAgentFallbackResolver =
    @MainActor @Sendable (HanlinAgentFallbackRequest) async throws -> HanlinAgentResolvedFallback
