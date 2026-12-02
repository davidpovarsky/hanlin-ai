import Foundation
import Testing
@testable import HanlinExternalBridge

struct HanlinBridgeOAuthValidationTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
    private let state = "test-state-that-is-not-a-production-credential"

    private func config(
        endpoint: String = "https://identity.example.test/authorize",
        subject: String = "subject-a"
    ) throws -> HanlinBridgeOAuthConfiguration {
        try HanlinBridgeOAuthConfiguration(
            issuer: #require(URL(string: "https://identity.example.test")),
            authorizationEndpoint: #require(URL(string: endpoint)),
            tokenEndpoint: #require(URL(string: "https://identity.example.test/token")),
            revocationEndpoint: #require(URL(string: "https://identity.example.test/revoke")),
            clientID: "native-client",
            redirectURI: #require(URL(string: "https://app.example.test/oauth/callback")),
            resource: #require(URL(string: "https://gateway.example.test/mcp")),
            expectedSubject: subject,
            scopes: ["bridge:read", "offline_access"]
        )
    }

    private func callback(_ items: [URLQueryItem], base: String = "https://app.example.test/oauth/callback") throws -> URL {
        var components = try #require(URLComponents(string: base))
        components.queryItems = items
        return try #require(components.url)
    }

    private var validItems: [URLQueryItem] {
        [
            .init(name: "state", value: state),
            .init(name: "iss", value: "https://identity.example.test"),
            .init(name: "code", value: "one-time-code")
        ]
    }

    private func attempt() -> HanlinBridgeOAuthAttempt {
        .init(verifier: verifier, state: state, createdAt: date)
    }

    @Test(arguments: [
        "http://identity.example.test/authorize",
        "https://user:password@identity.example.test/authorize",
        "https://identity.example.test/authorize?redirect_uri=wrong",
        "https://identity.example.test/authorize#fragment"
    ])
    func untrustedEndpointFormsAreRejected(endpoint: String) {
        #expect(throws: HanlinBridgeOAuthError.invalidConfiguration) { try config(endpoint: endpoint) }
    }

    @Test
    func exactIssuerStateAndRedirectAcceptOneCode() throws {
        let code = try attempt().validateCallback(callback(validItems), configuration: config(), now: date.addingTimeInterval(5))
        #expect(code == "one-time-code")
    }

    @Test
    func wrongStateAndIssuerFailBeforeCodeRedemption() throws {
        var items = validItems
        items[0] = .init(name: "state", value: "another-state")
        #expect(throws: HanlinBridgeOAuthError.stateMismatch) {
            try attempt().validateCallback(callback(items), configuration: config(), now: date)
        }
        items = validItems
        items[1] = .init(name: "iss", value: "https://identity.example.test/")
        #expect(throws: HanlinBridgeOAuthError.issuerMismatch) {
            try attempt().validateCallback(callback(items), configuration: config(), now: date)
        }
    }

    @Test(arguments: [
        "https://app.example.test/oauth/callback/other",
        "https://app.example.test:444/oauth/callback",
        "https://app.example.test.evil.test/oauth/callback",
        "http://app.example.test/oauth/callback",
        "https://app.example.test/oauth/callback#fragment"
    ])
    func callbackRedirectMustMatchExactly(base: String) throws {
        #expect(throws: HanlinBridgeOAuthError.invalidCallback) {
            try attempt().validateCallback(callback(validItems, base: base), configuration: config(), now: date)
        }
    }

    @Test
    func duplicateCallbackParametersAreRejected() throws {
        #expect(throws: HanlinBridgeOAuthError.invalidCallback) {
            try attempt().validateCallback(
                callback(validItems + [.init(name: "state", value: state)]),
                configuration: config(), now: date
            )
        }
    }

    @Test(arguments: [-1.0, 301.0])
    func expiredOrFutureAuthorizationIsRejected(elapsed: TimeInterval) throws {
        #expect(throws: HanlinBridgeOAuthError.authorizationExpired) {
            try attempt().validateCallback(callback(validItems), configuration: config(), now: date.addingTimeInterval(elapsed))
        }
    }

    @Test
    func oauthDenialDoesNotReturnProviderDescription() throws {
        let items = validItems.filter { $0.name != "code" } + [
            URLQueryItem(name: "error", value: "access_denied"),
            URLQueryItem(name: "error_description", value: "sensitive-provider-detail")
        ]
        #expect(throws: HanlinBridgeOAuthError.authorizationDenied) {
            try attempt().validateCallback(callback(items), configuration: config(), now: date)
        }
    }

    @Test
    func ambiguousCodeAndErrorAreRejected() throws {
        #expect(throws: HanlinBridgeOAuthError.invalidCallback) {
            try attempt().validateCallback(
                callback(validItems + [.init(name: "error", value: "access_denied")]),
                configuration: config(), now: date
            )
        }
    }

    @Test
    func formEncodingDoesNotTreatLiteralPlusOrAmpersandAsSyntax() throws {
        let data = HanlinBridgeOAuthForm.data(["token": "a+b&c=d\n"])
        #expect(String(decoding: data, as: UTF8.self) == "token=a%2Bb%26c%3Dd%0A")
    }

    @Test
    func tokenExpiryAndAccountBindingAreValidated() throws {
        let response = HanlinBridgeOAuthTokenResponse(
            accessToken: "test-access", refreshToken: "test-refresh", tokenType: "Bearer",
            expiresIn: 3600, scope: "bridge:read offline_access", error: nil
        )
        let credential = try response.validate(configuration: config(), now: date)
        #expect(credential.isUsable(at: date.addingTimeInterval(3569)))
        #expect(!credential.isUsable(at: date.addingTimeInterval(3570)))
        #expect(credential.matches(try config()))
        #expect(!credential.matches(try config(subject: "subject-b")))
        #expect(!String(reflecting: credential).contains("test-access"))
        #expect(!String(reflecting: credential).contains("test-refresh"))
    }

    @Test(arguments: [30.0, 0.0, -1.0, 86_401.0, Double.infinity])
    func invalidTokenLifetimeIsRejected(lifetime: Double) throws {
        let response = HanlinBridgeOAuthTokenResponse(
            accessToken: "test-access", refreshToken: nil, tokenType: "Bearer",
            expiresIn: lifetime, scope: nil, error: nil
        )
        #expect(throws: HanlinBridgeOAuthError.invalidTokenResponse) {
            try response.validate(configuration: config(), now: date)
        }
    }

    @Test
    func missingOrReusedRotatingRefreshTokenIsRejected() throws {
        for refresh in [nil, "old-refresh"] as [String?] {
            let response = HanlinBridgeOAuthTokenResponse(
                accessToken: "test-access", refreshToken: refresh, tokenType: "Bearer",
                expiresIn: 3600, scope: nil, error: nil
            )
            #expect(throws: HanlinBridgeOAuthError.invalidTokenResponse) {
                try response.validate(configuration: config(), now: date, previousRefreshToken: "old-refresh")
            }
        }
        let rotated = HanlinBridgeOAuthTokenResponse(
            accessToken: "test-access", refreshToken: "new-refresh", tokenType: "Bearer",
            expiresIn: 3600, scope: nil, error: nil
        )
        #expect(try rotated.validate(configuration: config(), now: date, previousRefreshToken: "old-refresh").refreshToken == "new-refresh")
    }

    @Test(arguments: ["bridge:read", "bridge:read offline_access admin:write"])
    func alteredScopeSetIsRejected(scope: String) throws {
        let response = HanlinBridgeOAuthTokenResponse(
            accessToken: "test-access", refreshToken: nil, tokenType: "Bearer",
            expiresIn: 3600, scope: scope, error: nil
        )
        #expect(throws: HanlinBridgeOAuthError.insufficientScope) {
            try response.validate(configuration: config(), now: date)
        }
    }

    #if canImport(CryptoKit)
    @Test
    func pkceMatchesRFC7636KnownVectorAndAuthorizationURL() throws {
        #expect(try HanlinBridgeOAuthAttempt.challenge(for: verifier) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let url = try attempt().authorizationURL(configuration: config())
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let values = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(values["code_challenge_method"] == "S256")
        #expect(values["resource"] == "https://gateway.example.test/mcp")
        #expect(values["redirect_uri"] == "https://app.example.test/oauth/callback")
        #expect(values["state"] == state)
        #expect(values["code_verifier"] == nil)
    }
    #endif
}
