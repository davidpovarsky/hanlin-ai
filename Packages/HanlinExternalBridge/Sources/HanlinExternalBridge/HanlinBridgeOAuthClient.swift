import Foundation

/// Native public OAuth client. Login is explicit; accessToken never launches UI.
/// One actor coalesces refreshes. Keychain CAS fences protect revoke across awaits.
public actor HanlinBridgeOAuthClient: HanlinBridgeCredentialProvider {
    private struct Pending {
        let id: UUID
        let generation: UUID
        let task: Task<String, any Error>
        let isAuthorization: Bool
    }

    public nonisolated let configuration: HanlinBridgeOAuthConfiguration
    private let tokenStore: HanlinBridgeKeychainTokenStore
    private let verifyIdentity: HanlinBridgeOAuthIdentityVerifier
    private let http = HanlinBridgeOAuthHTTP()
    private var generation = UUID()
    private var pending: Pending?
    private var locallyRevoked = false
    private var isRevoking = false

    public init(
        configuration: HanlinBridgeOAuthConfiguration,
        tokenStore: HanlinBridgeKeychainTokenStore,
        identityVerifier: @escaping HanlinBridgeOAuthIdentityVerifier
    ) throws {
        guard tokenStore.account == configuration.expectedSubject else {
            throw HanlinBridgeOAuthError.invalidConfiguration
        }
        self.configuration = configuration
        self.tokenStore = tokenStore
        self.verifyIdentity = identityVerifier
    }

    /// Call only for a user-initiated connection from a live host scene.
    /// The supplied system session must enforce its configured HTTPS callback.
    public func authorize(using session: @escaping HanlinBridgeOAuthAuthorizationSession) async throws {
        guard pending == nil, !isRevoking else { throw HanlinBridgeOAuthError.operationInProgress }
        let configuration = configuration
        let store = tokenStore
        let verifier = verifyIdentity
        let http = http
        let task = Task<String, any Error> {
            let snapshot = try await store.snapshot()
            try Task.checkCancellation()
            let attempt = try HanlinBridgeOAuthAttempt.create(at: .now)
            let url = try attempt.authorizationURL(configuration: configuration)
            let callback = try await session(url, configuration.redirectURI)
            try Task.checkCancellation()
            let code = try attempt.validateCallback(callback, configuration: configuration, now: .now)
            let response = try await http.post(to: configuration.tokenEndpoint, fields: [
                "grant_type": "authorization_code",
                "client_id": configuration.clientID,
                "redirect_uri": configuration.redirectURI.absoluteString,
                "resource": configuration.resource.absoluteString,
                "code": code,
                "code_verifier": attempt.verifier
            ])
            let credential = try Self.decodeToken(response, configuration: configuration)
            try await Self.validateIdentity(credential, configuration: configuration, verifier: verifier)
            try Task.checkCancellation()
            try await store.replace(credential, expectedRevision: snapshot.revision)
            return credential.accessToken
        }
        let operation = Pending(id: UUID(), generation: generation, task: task, isAuthorization: true)
        pending = operation
        _ = try await withTaskCancellationHandler {
            try await resolve(operation)
        } onCancel: {
            task.cancel()
        }
        guard generation == operation.generation, !isRevoking else { throw HanlinBridgeOAuthError.superseded }
        locallyRevoked = false
    }

    public func accessToken(for resource: URL) async throws -> String {
        try Task.checkCancellation()
        guard resource.absoluteString == configuration.resource.absoluteString else {
            throw HanlinBridgeOAuthError.resourceMismatch
        }
        guard !locallyRevoked, !isRevoking else { throw HanlinBridgeOAuthError.requiresAuthorization }
        if let operation = pending {
            guard !operation.isAuthorization else { throw HanlinBridgeOAuthError.operationInProgress }
            return try await resolve(operation)
        }
        let configuration = configuration
        let store = tokenStore
        let verifier = verifyIdentity
        let http = http
        // Deliberate single-flight task, cancelled by revoke and shared by callers.
        let task = Task<String, any Error> {
            let snapshot = try await store.snapshot()
            try Task.checkCancellation()
            guard !snapshot.pendingRevocation, let credential = snapshot.credential else {
                throw HanlinBridgeOAuthError.requiresAuthorization
            }
            guard credential.matches(configuration) else { throw HanlinBridgeOAuthError.identityMismatch }
            if credential.isUsable(at: .now) { return credential.accessToken }
            guard let refreshToken = credential.refreshToken else { throw HanlinBridgeOAuthError.requiresAuthorization }
            // Persist first: a network loss/crash cannot safely replay a rotating token.
            let reservation = try await store.reserveRefresh(expectedRevision: snapshot.revision)
            try Task.checkCancellation()
            let response: HanlinBridgeOAuthHTTPResponse
            do {
                response = try await http.post(to: configuration.tokenEndpoint, fields: [
                    "grant_type": "refresh_token",
                    "client_id": configuration.clientID,
                    "resource": configuration.resource.absoluteString,
                    "refresh_token": refreshToken
                ])
            } catch is CancellationError {
                throw HanlinBridgeOAuthError.cancelled
            } catch {
                throw HanlinBridgeOAuthError.refreshOutcomeUnknown
            }
            let refreshed = try Self.decodeToken(
                response, configuration: configuration, previousRefreshToken: refreshToken
            )
            try await Self.validateIdentity(refreshed, configuration: configuration, verifier: verifier)
            try Task.checkCancellation()
            try await store.replace(refreshed, expectedRevision: reservation.revision)
            return refreshed.accessToken
        }
        let operation = Pending(id: UUID(), generation: generation, task: task, isAuthorization: false)
        pending = operation
        return try await resolve(operation)
    }

    /// Local authority is disabled immediately. A failed remote revocation retains
    /// only a Keychain tombstone for retry; accessToken cannot use that credential.
    public func revoke() async throws {
        guard !isRevoking else { throw HanlinBridgeOAuthError.operationInProgress }
        isRevoking = true
        locallyRevoked = true
        generation = UUID()
        pending?.task.cancel()
        pending = nil
        defer { isRevoking = false }
        let snapshot = try await tokenStore.beginRevocation()
        guard let credential = snapshot.credential else { return }
        guard credential.matches(configuration) else { throw HanlinBridgeOAuthError.identityMismatch }
        let tokens: [(String, String)] = credential.refreshToken.map {
            [($0, "refresh_token"), (credential.accessToken, "access_token")]
        } ?? [(credential.accessToken, "access_token")]
        for (token, hint) in tokens {
            do {
                let response = try await http.post(to: configuration.revocationEndpoint, fields: [
                    "client_id": configuration.clientID,
                    "token": token,
                    "token_type_hint": hint
                ])
                guard response.status == 200 else { throw HanlinBridgeOAuthError.remoteRevocationFailed }
            } catch {
                throw HanlinBridgeOAuthError.remoteRevocationFailed
            }
        }
        try await tokenStore.delete(expectedRevision: snapshot.revision)
    }

    private func resolve(_ operation: Pending) async throws -> String {
        do {
            let token = try await operation.task.value
            try Task.checkCancellation()
            guard generation == operation.generation else { throw HanlinBridgeOAuthError.superseded }
            if pending?.id == operation.id { pending = nil }
            return token
        } catch {
            if pending?.id == operation.id { pending = nil }
            if let error = error as? HanlinBridgeOAuthError { throw error }
            if error is CancellationError { throw HanlinBridgeOAuthError.cancelled }
            // Browser/IdP verifier errors can contain credential-bearing URLs.
            throw HanlinBridgeOAuthError.transportFailure
        }
    }

    private static func decodeToken(
        _ response: HanlinBridgeOAuthHTTPResponse,
        configuration: HanlinBridgeOAuthConfiguration,
        previousRefreshToken: String? = nil
    ) throws -> HanlinBridgeOAuthCredential {
        guard response.status == 200,
              response.contentType?.split(separator: ";").first?.trimmingCharacters(in: .whitespaces).lowercased() == "application/json",
              let token = try? JSONDecoder().decode(HanlinBridgeOAuthTokenResponse.self, from: response.data) else {
            throw HanlinBridgeOAuthError.invalidTokenResponse
        }
        return try token.validate(configuration: configuration, now: .now, previousRefreshToken: previousRefreshToken)
    }

    private static func validateIdentity(
        _ credential: HanlinBridgeOAuthCredential,
        configuration: HanlinBridgeOAuthConfiguration,
        verifier: HanlinBridgeOAuthIdentityVerifier
    ) async throws {
        let identity = try await verifier(credential.accessToken, configuration.resource)
        guard identity.issuer.absoluteString == configuration.issuer.absoluteString,
              identity.subject == configuration.expectedSubject,
              identity.resource.absoluteString == configuration.resource.absoluteString else {
            throw HanlinBridgeOAuthError.identityMismatch
        }
    }
}
