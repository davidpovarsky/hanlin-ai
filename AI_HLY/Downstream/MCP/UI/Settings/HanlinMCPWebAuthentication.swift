import AuthenticationServices
import Foundation
import HanlinExternalBridge
import SwiftUI

/// Adapts the current SwiftUI scene's native browser session to the shared
/// PKCE client. The host must register the real HTTPS callback's associated
/// web-credentials domain; this helper never chooses another scene's window.
@MainActor
public enum HanlinMCPWebAuthentication {
    public static func authorizationSession(
        using browser: WebAuthenticationSession
    ) -> HanlinBridgeOAuthAuthorizationSession {
        { authorizationURL, redirectURI in
            try await authenticate(
                authorizationURL: authorizationURL, redirectURI: redirectURI, browser: browser
            )
        }
    }

    private static func authenticate(
        authorizationURL: URL, redirectURI: URL, browser: WebAuthenticationSession
    ) async throws -> URL {
        try MCPRemoteServerConfiguration.validateHTTPS(redirectURI)
        guard authorizationURL.scheme?.lowercased() == "https",
              authorizationURL.host != nil,
              authorizationURL.user == nil, authorizationURL.password == nil,
              authorizationURL.fragment == nil,
              let callbackHost = redirectURI.host,
              !redirectURI.path.isEmpty else {
            throw MCPRemoteServerError.invalidEndpoint
        }
        // The PKCE client subsequently verifies the full callback URI, state,
        // response issuer, resource and trusted principal before storing tokens.
        return try await browser.authenticate(
            using: authorizationURL,
            callback: .https(host: callbackHost, path: redirectURI.path),
            preferredBrowserSession: .ephemeral,
            additionalHeaderFields: [:]
        )
    }
}
