import Foundation
import HanlinPlatformContracts

/// HTTPS-only, ephemeral transport. Credentials are resolved transiently for the gateway's
/// exact resource audience, never included in request bodies, diagnostics or redirected requests.
public actor HanlinBridgeHTTPTransport {
    private let baseURL: URL
    private let resourceURL: URL
    private let credentials: any HanlinBridgeCredentialProvider
    private let session: URLSession

    public init(gatewayURL: URL, credentials: any HanlinBridgeCredentialProvider) throws {
        guard gatewayURL.scheme == "https", let host = gatewayURL.host, !host.isEmpty,
              gatewayURL.user == nil, gatewayURL.password == nil,
              gatewayURL.query == nil, gatewayURL.fragment == nil,
              gatewayURL.path.isEmpty || gatewayURL.path == "/" else {
            throw HanlinExternalBridgeError.invalidConfiguration
        }
        baseURL = gatewayURL
        resourceURL = gatewayURL.appendingPathComponent("mcp")
        self.credentials = credentials
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 35
        session = URLSession(configuration: configuration, delegate: HanlinBridgeNoRedirect(), delegateQueue: nil)
    }

    func post<Response: Decodable & Sendable>(_ path: String, body: HanlinJSONValue,
                                             as: Response.Type) async throws -> Response {
        guard path.hasPrefix("/v1/devices/"),
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL,
              url.host == baseURL.host, url.scheme == "https" else {
            throw HanlinExternalBridgeError.invalidConfiguration
        }
        let token = try await credentials.accessToken(for: resourceURL)
        guard !token.isEmpty, token.utf8.count <= 16_384,
              !token.contains("\r"), !token.contains("\n") else {
            throw HanlinExternalBridgeError.unauthenticated
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let bodyData = try body.canonicalJSONData()
        guard bodyData.count <= HanlinBridgeWire.maximumBytes else {
            throw HanlinExternalBridgeError.invalidEnvelope
        }
        request.httpBody = bodyData
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.url == url else {
                throw HanlinExternalBridgeError.invalidResponse
            }
            switch http.statusCode {
            case 200 ... 299: break
            case 401: throw HanlinExternalBridgeError.unauthenticated
            case 403: throw HanlinExternalBridgeError.denied
            case 404, 409, 410: throw HanlinExternalBridgeError.staleRoute
            default: throw HanlinExternalBridgeError.transportFailure
            }
            guard http.mimeType == "application/json",
                  response.expectedContentLength <= HanlinBridgeWire.maximumBytes else {
                throw HanlinExternalBridgeError.responseTooLarge
            }
            var data = Data()
            for try await byte in bytes {
                guard data.count < HanlinBridgeWire.maximumBytes else {
                    throw HanlinExternalBridgeError.responseTooLarge
                }
                data.append(byte)
            }
            _ = try HanlinJSONValue.decodeCanonicalJSON(data,
                limits: .init(maximumDepth: 32, maximumArrayItems: 4096,
                              maximumPayloadBytes: HanlinBridgeWire.maximumBytes, maximumNodes: 16_384))
            return try HanlinBridgeWire.decoder().decode(Response.self, from: data)
        } catch is CancellationError {
            throw HanlinExternalBridgeError.cancelled
        } catch let error as HanlinExternalBridgeError {
            throw error
        } catch {
            // Never surface URLSession or decoder strings containing URLs, headers or body text.
            throw HanlinExternalBridgeError.transportFailure
        }
    }

    public func revokeCredentials() async throws { try await credentials.revoke() }
}

private final class HanlinBridgeNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
