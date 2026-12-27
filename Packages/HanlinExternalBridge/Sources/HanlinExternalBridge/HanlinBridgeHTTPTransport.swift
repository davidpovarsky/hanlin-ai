import Foundation
import HanlinHostContracts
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

/// Exchanges an existing account session for a short-lived device grant. The account
/// authority verifies the enrolled namespace. Document and selection never go to it.
public actor HanlinAccountBridgeCredentials: HanlinBridgeCredentialProvider {
    private let service: String
    private let appID: String
    private let deviceID: String
    private let sessionToken: @Sendable () async throws -> String
    private var context: HanlinHostContext?
    private var generation = UUID()
    private var cached: (session: String, token: String, client: String, until: Date)?

    public init(service: String, appID: String, deviceID: String,
                sessionToken: @escaping @Sendable () async throws -> String) {
        self.service = service
        self.appID = appID
        self.deviceID = deviceID
        self.sessionToken = sessionToken
    }

    public func bind(_ context: HanlinHostContext) {
        self.context = context
        generation = UUID()
        cached = nil
    }

    public func accessToken(for resource: URL) async throws -> String {
        guard resource.absoluteString == "https://mcp.itorah.pp.ua/mcp", let context else {
            throw HanlinExternalBridgeError.unauthenticated
        }
        let expected = generation
        let session = try await sessionToken()
        guard generation == expected else { throw HanlinExternalBridgeError.staleRoute }
        if let cached {
            guard cached.session == session else { throw HanlinExternalBridgeError.staleRoute }
            if cached.until > .now { return cached.token }
        }
        let ns = context.namespace
        let data = try JSONSerialization.data(withJSONObject: [
            "service": service, "app_id": appID, "device_id": deviceID,
            "namespace": ["app": ns.app, "account": ns.account, "workspace": ns.workspace, "space": ns.space],
            "scene_id": context.sceneID.uuidString.lowercased(),
            "generation": context.generation.uuidString.lowercased()
        ] as [String: Any])
        let bytes = try await post("native-host", session: session, body: data)
        struct Grant: Decodable { let access_token: String; let client_id: String; let expires_in: Int }
        let grant = try JSONDecoder().decode(Grant.self, from: bytes)
        guard try await sessionToken() == session, generation == expected, grant.expires_in > 0,
              !grant.access_token.isEmpty else { throw HanlinExternalBridgeError.staleRoute }
        cached = (session, grant.access_token, grant.client_id, Date().addingTimeInterval(Double(grant.expires_in - 30)))
        return grant.access_token
    }

    public func revoke() async throws {
        let previous = cached
        generation = UUID()
        context = nil
        cached = nil
        guard let previous else { return }
        guard try await sessionToken() == previous.session else { throw HanlinExternalBridgeError.staleRoute }
        let data = try JSONEncoder().encode(["client_id": previous.client])
        _ = try await post("connections/revoke", session: previous.session, body: data)
    }

    private func post(_ path: String, session: String, body: Data) async throws -> Data {
        guard !session.isEmpty, !session.contains("\r"), !session.contains("\n"),
              let url = URL(string: "https://mcp.itorah.pp.ua/api/auth/" + path) else {
            throw HanlinExternalBridgeError.unauthenticated
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + session, forHTTPHeaderField: "Authorization")
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        let transport = URLSession(configuration: config, delegate: HanlinBridgeNoRedirect(), delegateQueue: nil)
        defer { transport.invalidateAndCancel() }
        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == url, http.statusCode == 200,
              http.mimeType == "application/json", data.count <= 32768 else {
            throw HanlinExternalBridgeError.unauthenticated
        }
        return data
    }
}
