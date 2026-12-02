import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

struct HanlinBridgeOAuthAttempt: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let verifier: String
    let state: String
    let createdAt: Date

    var description: String { "HanlinBridgeOAuthAttempt(<redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }

    static func create(at date: Date) throws -> Self {
        Self(verifier: try randomSecret(), state: try randomSecret(), createdAt: date)
    }

    private static func randomSecret() throws -> String {
        #if canImport(Security)
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let address = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, address)
        }
        guard status == errSecSuccess else { throw HanlinBridgeOAuthError.platformUnavailable }
        return base64URL(Data(bytes))
        #else
        throw HanlinBridgeOAuthError.platformUnavailable
        #endif
    }

    static func challenge(for verifier: String) throws -> String {
        guard (43...128).contains(verifier.utf8.count),
              verifier.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0)
                  || (48...57).contains($0) || [45, 46, 95, 126].contains($0) }) else {
            throw HanlinBridgeOAuthError.invalidConfiguration
        }
        #if canImport(CryptoKit)
        return base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        #else
        throw HanlinBridgeOAuthError.platformUnavailable
        #endif
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    func authorizationURL(configuration: HanlinBridgeOAuthConfiguration) throws -> URL {
        guard var components = URLComponents(url: configuration.authorizationEndpoint, resolvingAgainstBaseURL: false) else {
            throw HanlinBridgeOAuthError.invalidConfiguration
        }
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURI.absoluteString),
            URLQueryItem(name: "resource", value: configuration.resource.absoluteString),
            URLQueryItem(name: "scope", value: configuration.scopes.sorted().joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: try Self.challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let url = components.url else { throw HanlinBridgeOAuthError.invalidConfiguration }
        return url
    }

    func validateCallback(
        _ callback: URL,
        configuration: HanlinBridgeOAuthConfiguration,
        now: Date
    ) throws -> String {
        guard (0...300).contains(now.timeIntervalSince(createdAt)) else {
            throw HanlinBridgeOAuthError.authorizationExpired
        }
        guard callback.absoluteString.utf8.count <= 8192,
              var components = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              components.fragment == nil, components.user == nil, components.password == nil else {
            throw HanlinBridgeOAuthError.invalidCallback
        }
        let items = components.queryItems ?? []
        components.query = nil
        guard components.url?.absoluteString == configuration.redirectURI.absoluteString else {
            throw HanlinBridgeOAuthError.invalidCallback
        }
        var parameters = [String: String]()
        for item in items {
            guard let value = item.value, parameters[item.name] == nil else {
                throw HanlinBridgeOAuthError.invalidCallback
            }
            parameters[item.name] = value
        }
        guard let returnedState = parameters["state"], Self.constantTimeEqual(returnedState, state) else {
            throw HanlinBridgeOAuthError.stateMismatch
        }
        if let issuer = parameters["iss"] {
            guard issuer == configuration.issuer.absoluteString else { throw HanlinBridgeOAuthError.issuerMismatch }
        } else if configuration.requiresAuthorizationResponseIssuer {
            throw HanlinBridgeOAuthError.issuerMismatch
        }
        if parameters["error"] != nil {
            guard parameters["code"] == nil else { throw HanlinBridgeOAuthError.invalidCallback }
            throw HanlinBridgeOAuthError.authorizationDenied
        }
        guard let code = parameters["code"],
              HanlinBridgeOAuthConfiguration.isBoundedIdentifier(code, maximum: 4096) else {
            throw HanlinBridgeOAuthError.invalidCallback
        }
        return code
    }

    private static func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        return zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

struct HanlinBridgeOAuthTokenResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let tokenType: String?
    let expiresIn: Double?
    let scope: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope, error
    }

    func validate(
        configuration: HanlinBridgeOAuthConfiguration,
        now: Date,
        previousRefreshToken: String? = nil
    ) throws -> HanlinBridgeOAuthCredential {
        guard error == nil, let token = accessToken, Self.isBearerToken(token),
              tokenType?.lowercased() == "bearer",
              let expiresIn, expiresIn.isFinite, expiresIn > 30,
              expiresIn <= configuration.maximumAccessTokenLifetime else {
            throw HanlinBridgeOAuthError.invalidTokenResponse
        }
        let grantedScopes: Set<String>
        if let scope {
            let entries = scope.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            guard entries.allSatisfy(HanlinBridgeOAuthConfiguration.isScopeToken) else {
                throw HanlinBridgeOAuthError.invalidTokenResponse
            }
            grantedScopes = Set(entries)
        } else {
            grantedScopes = configuration.scopes
        }
        guard grantedScopes == configuration.scopes else { throw HanlinBridgeOAuthError.insufficientScope }
        if let refreshToken {
            guard HanlinBridgeOAuthConfiguration.isBoundedIdentifier(refreshToken, maximum: 16_384) else {
                throw HanlinBridgeOAuthError.invalidTokenResponse
            }
            if let previousRefreshToken, refreshToken == previousRefreshToken {
                throw HanlinBridgeOAuthError.invalidTokenResponse
            }
        } else if previousRefreshToken != nil {
            // Public clients require rotation; never silently retain a consumed refresh token.
            throw HanlinBridgeOAuthError.invalidTokenResponse
        }
        return HanlinBridgeOAuthCredential(
            accessToken: token,
            refreshToken: refreshToken,
            expiresAt: now.addingTimeInterval(expiresIn),
            issuer: configuration.issuer.absoluteString,
            resource: configuration.resource.absoluteString,
            clientID: configuration.clientID,
            subject: configuration.expectedSubject,
            scopes: grantedScopes
        )
    }

    private static func isBearerToken(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 16_384
            && value.utf8.allSatisfy {
                (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0)
                    || [45, 46, 95, 126, 43, 47, 61].contains($0)
            }
    }
}

enum HanlinBridgeOAuthForm {
    static func data(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let value = fields.sorted { $0.key < $1.key }.map { key, value in
            let name = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return name + "=" + encoded
        }.joined(separator: "&")
        return Data(value.utf8)
    }
}
