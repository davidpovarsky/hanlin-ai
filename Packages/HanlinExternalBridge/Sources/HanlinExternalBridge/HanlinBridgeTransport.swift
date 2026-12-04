import Foundation
import HanlinPlatformContracts

/// Internal substitution point for deterministic channel-lifecycle tests.
/// The public client initializer continues to require the production HTTPS transport.
protocol HanlinBridgeTransport: Sendable {
    func post<Response: Decodable & Sendable>(_ path: String, body: HanlinJSONValue,
                                             as: Response.Type) async throws -> Response
    func revokeCredentials() async throws
}

extension HanlinBridgeHTTPTransport: HanlinBridgeTransport {}
