import Foundation

/// Obtains credentials for one exact gateway resource. Calling this never opens login UI.
public protocol HanlinBridgeCredentialProvider: Sendable {
    func accessToken(for resource: URL) async throws -> String
    func revoke() async throws
}

public enum HanlinBridgeOAuthError: String, Error, Sendable {
    case invalidConfiguration, invalidCallback, stateMismatch, issuerMismatch
    case authorizationExpired, authorizationDenied, requiresAuthorization, operationInProgress
    case invalidTokenResponse, identityMismatch, insufficientScope, resourceMismatch
    case transportFailure, redirectRejected, responseTooLarge, cancelled
    case refreshOutcomeUnknown, remoteRevocationFailed, superseded
    case keychainUnavailable, invalidStoredCredential, platformUnavailable
}

/// These endpoints must come from the deployment's validated issuer metadata.
/// This value does not infer identity or trust an arbitrary discovery URL.
public struct HanlinBridgeOAuthConfiguration: Sendable {
    public let issuer: URL
    public let authorizationEndpoint: URL
    public let tokenEndpoint: URL
    public let revocationEndpoint: URL
    public let clientID: String
    public let redirectURI: URL
    public let resource: URL
    public let expectedSubject: String
    public let scopes: Set<String>
    public let requiresAuthorizationResponseIssuer: Bool
    public let maximumAccessTokenLifetime: TimeInterval

    public init(
        issuer: URL,
        authorizationEndpoint: URL,
        tokenEndpoint: URL,
        revocationEndpoint: URL,
        clientID: String,
        redirectURI: URL,
        resource: URL,
        expectedSubject: String,
        scopes: Set<String>,
        requiresAuthorizationResponseIssuer: Bool = true,
        maximumAccessTokenLifetime: TimeInterval = 86_400
    ) throws {
        for url in [issuer, authorizationEndpoint, tokenEndpoint, revocationEndpoint, redirectURI, resource] {
            guard Self.isPinnedHTTPSURL(url) else { throw HanlinBridgeOAuthError.invalidConfiguration }
        }
        guard Self.isBoundedIdentifier(clientID, maximum: 512),
              Self.isBoundedIdentifier(expectedSubject, maximum: 1024),
              !scopes.isEmpty, scopes.count <= 32,
              scopes.allSatisfy(Self.isScopeToken),
              maximumAccessTokenLifetime.isFinite,
              (60...86_400).contains(maximumAccessTokenLifetime) else {
            throw HanlinBridgeOAuthError.invalidConfiguration
        }
        self.issuer = issuer
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.revocationEndpoint = revocationEndpoint
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.resource = resource
        self.expectedSubject = expectedSubject
        self.scopes = scopes
        self.requiresAuthorizationResponseIssuer = requiresAuthorizationResponseIssuer
        self.maximumAccessTokenLifetime = maximumAccessTokenLifetime
    }

    static func isPinnedHTTPSURL(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return components.scheme == "https" && components.host?.isEmpty == false
            && components.user == nil && components.password == nil
            && components.query == nil && components.fragment == nil
            && url.absoluteString.utf8.count <= 2048
    }

    static func isBoundedIdentifier(_ value: String, maximum: Int) -> Bool {
        !value.isEmpty && value.utf8.count <= maximum
            && !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    static func isScopeToken(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 256
            && value.utf8.allSatisfy { $0 == 0x21 || (0x23...0x5b).contains($0) || (0x5d...0x7e).contains($0) }
    }
}

/// The host returns this only after its existing trusted issuer/gateway verifies
/// the access token. Decoding unsigned JWT claims is not an implementation.
public struct HanlinBridgeOAuthVerifiedIdentity: Sendable {
    public let issuer: URL
    public let subject: String
    public let resource: URL

    public init(issuer: URL, subject: String, resource: URL) {
        self.issuer = issuer
        self.subject = subject
        self.resource = resource
    }
}

public typealias HanlinBridgeOAuthIdentityVerifier =
    @Sendable (_ accessToken: String, _ resource: URL) async throws -> HanlinBridgeOAuthVerifiedIdentity

/// Present the system authentication session from the currently authorized scene.
/// The host must honour task cancellation and return only its received callback.
public typealias HanlinBridgeOAuthAuthorizationSession =
    @Sendable (_ authorizationURL: URL, _ exactRedirectURI: URL) async throws -> URL

struct HanlinBridgeOAuthCredential: Codable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date
    let issuer: String
    let resource: String
    let clientID: String
    let subject: String
    let scopes: Set<String>

    var description: String { "HanlinBridgeOAuthCredential(<redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }

    func matches(_ configuration: HanlinBridgeOAuthConfiguration) -> Bool {
        issuer == configuration.issuer.absoluteString
            && resource == configuration.resource.absoluteString
            && clientID == configuration.clientID
            && subject == configuration.expectedSubject
            && configuration.scopes.isSubset(of: scopes)
            && scopes.isSubset(of: configuration.scopes)
    }

    func isUsable(at date: Date) -> Bool {
        expiresAt.timeIntervalSince(date) > 30
    }
}
