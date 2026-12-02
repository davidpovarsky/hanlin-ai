import Foundation
import HanlinExternalBridge

/// The host resolves its current account for this exact server and resource.
/// Never infer a principal from a user-entered URL, decoded unverified JWT, or
/// another app's stored token. The resolver is consulted for each new session.
/// The host retains one OAuth client for each account/resource binding so its
/// refresh rotation and revocation continue to use that client's existing actor.
public typealias MCPRemoteCredentialResolver = @Sendable (
    _ serverID: UUID, _ configuration: MCPRemoteServerConfiguration
) async throws -> MCPRemoteAuthorizationBinding

/// An ephemeral host-supplied trust binding, deliberately not Codable.
/// The identity must come from the host's trusted issuer/verifier. Constructing
/// this value validates its shape, not the issuer's cryptographic authority.
public struct MCPRemoteAuthorizationBinding: Sendable {
    public let verifiedIdentity: HanlinBridgeOAuthVerifiedIdentity
    public let credentials: any HanlinBridgeCredentialProvider
    public let authorize: @MainActor @Sendable (
        _ session: @escaping HanlinBridgeOAuthAuthorizationSession
    ) async throws -> Void

    public init(
        verifiedIdentity: HanlinBridgeOAuthVerifiedIdentity,
        credentials: any HanlinBridgeCredentialProvider,
        authorize: @escaping @MainActor @Sendable (
            _ session: @escaping HanlinBridgeOAuthAuthorizationSession
        ) async throws -> Void
    ) throws {
        try MCPRemoteServerConfiguration.validateHTTPS(verifiedIdentity.issuer)
        try MCPRemoteServerConfiguration.validateHTTPS(verifiedIdentity.resource)
        guard !verifiedIdentity.subject.isEmpty,
              verifiedIdentity.subject.utf8.count <= 1_024,
              !verifiedIdentity.subject.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0)
              }) else {
            throw MCPRemoteServerError.identityMismatch
        }
        self.verifiedIdentity = verifiedIdentity
        self.credentials = credentials
        self.authorize = authorize
    }

    public func validate(for configuration: MCPRemoteServerConfiguration) throws {
        guard verifiedIdentity.resource.absoluteString == configuration.resource.absoluteString else {
            throw MCPRemoteServerError.identityMismatch
        }
    }

    func hasSameIdentity(as other: MCPRemoteAuthorizationBinding) -> Bool {
        verifiedIdentity.issuer.absoluteString == other.verifiedIdentity.issuer.absoluteString
            && verifiedIdentity.subject == other.verifiedIdentity.subject
            && verifiedIdentity.resource.absoluteString == other.verifiedIdentity.resource.absoluteString
    }
}
