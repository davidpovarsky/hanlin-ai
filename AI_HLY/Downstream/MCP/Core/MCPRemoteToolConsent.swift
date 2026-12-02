import CryptoKit
import Foundation
import HanlinExternalBridge

/// A nonsecret expectation issued from the original live controller admission.
/// It is never decoded from model input and does not authorize or store credentials.
struct MCPRemoteToolConsent: Equatable, Encodable, Sendable {
    let controllerID: UUID
    let serverID: UUID
    let generation: UInt64
    let authorizationRevision: UInt64
    let intentRevision: UInt64
    let configuration: MCPRemoteServerConfiguration
    private let principalFingerprint: String

    init(controllerID: UUID, serverID: UUID, generation: UInt64,
         authorizationRevision: UInt64, intentRevision: UInt64,
         configuration: MCPRemoteServerConfiguration,
         verifiedIdentity: HanlinBridgeOAuthVerifiedIdentity) throws {
        self.controllerID = controllerID
        self.serverID = serverID
        self.generation = generation
        self.authorizationRevision = authorizationRevision
        self.intentRevision = intentRevision
        self.configuration = configuration
        let principal = Principal(issuer: verifiedIdentity.issuer.absoluteString,
            subject: verifiedIdentity.subject, resource: verifiedIdentity.resource.absoluteString)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        principalFingerprint = SHA256.hash(data: try encoder.encode(principal))
            .map { String(format: "%02x", $0) }.joined()
    }

    private struct Principal: Encodable {
        let issuer: String
        let subject: String
        let resource: String
    }
}

/// Expectations follow the original execution task, including nested native or
/// Skill calls. A missing expectation must not escape to direct-client behavior.
enum MCPRemoteToolConsentContext {
    @TaskLocal static var requiresBoundRemoteConsent = false
    @TaskLocal static var expected: MCPRemoteToolConsent?
    @TaskLocal static var originalMCPServerID: UUID?
    @TaskLocal static var validateOriginalDispatch: (@MainActor @Sendable (String) throws -> Void)?
    // Only the original transport's already-decoded tools/call envelope sets
    // this marker. Authenticated cancellation does not acquire business authority.
    @TaskLocal static var isToolCallSubmission = false
    @TaskLocal static var validateOriginalRemoteSubmission: (@Sendable () async throws -> Void)?
}
