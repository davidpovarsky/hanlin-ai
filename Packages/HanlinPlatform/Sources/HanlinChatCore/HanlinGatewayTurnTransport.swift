import AISDKProvider
import AISDKProviderUtils
import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One explicitly selected Gateway generation on the original provider SDK.
/// The host must supply its approved first-party origin and an authorization
/// closure bound to one original, consented account. This is not an issuer,
/// credential store, account link, provider capability, or live-service grant.
public final class HanlinGatewayTurnTransport: Sendable {
    public enum Failure: Error, Equatable, Sendable {
        case invalidOrigin
        case invalidRequestID
        case unqualifiedModel
        case unsupportedRequest
        case conflictingTransportOrFallback
        case authenticationRequired
        case permissionRequired
        case scopeRequired
        case accountNotLinked
        case quotaUnavailable
        case rejected(status: Int, code: String?)
        case invalidServiceResponse
        case statusRequired(requestID: String)
    }

    /// Only the existing synthetic native-text contracts are qualified here.
    /// Other catalog entries remain visible but cannot create a turn.
    public struct Model: Sendable {
        fileprivate let service: Service
        fileprivate let wire: ModelWire

        public var id: String { wire.id }
        public var protocolName: String { wire.protocolName }
        public var maximumOutputTokens: Int { wire.maxOutput }
        public var maximumInputUTF8Bytes: Int { wire.capabilities.maxInput }
        public var isQualifiedTextModel: Bool {
            guard let kind = WireProtocol(rawValue: wire.protocolName) else { return false }
            let capabilities = wire.capabilities
            return wire.streaming && wire.route == kind.route
                && !wire.id.isEmpty && wire.id.utf8.count <= 128
                && (1...128).contains(wire.maxOutput)
                && (1...512).contains(capabilities.maxInput)
                && capabilities.qualification == "synthetic-only"
                && capabilities.inputModalities == ["text"]
                && !capabilities.clientTools && !capabilities.hostedTools
                && !capabilities.cacheWrites && !capabilities.multimodal
                && !capabilities.reasoningControls && !capabilities.liveProvider
                && !capabilities.commercialBilling && !capabilities.automaticRetry
                && !capabilities.automaticFallback
        }
    }

    /// Uses the same immutable account authorization for catalog, generation,
    /// and status. A caller must create another service for another account;
    /// the closure must not consult a mutable "currently selected account".
    public final class Service: Sendable {
        fileprivate let origin: URL
        private let authorization: @Sendable () async throws -> String
        private let fetch: FetchFunction

        public convenience init(
            origin: URL,
            authorization: @escaping @Sendable () async throws -> String
        ) throws {
            try self.init(origin: origin, authorization: authorization,
                fetch: HanlinAISDKProviderFactory.makeFetch(
                    sessionConfiguration: Self.sessionConfiguration()))
        }

        // Injection is only for the original transport fixture, not a public
        // alternative session that can silently re-enable redirects or cookies.
        init(origin: URL, authorization: @escaping @Sendable () async throws -> String,
             fetch: @escaping FetchFunction) throws {
            guard var parts = URLComponents(url: origin, resolvingAgainstBaseURL: false),
                  parts.scheme?.lowercased() == "https",
                  let host = parts.host, !host.isEmpty,
                  parts.user == nil, parts.password == nil,
                  parts.query == nil, parts.fragment == nil,
                  parts.path.isEmpty || parts.path == "/" else {
                throw Failure.invalidOrigin
            }
            parts.path = ""
            guard let normalized = parts.url else { throw Failure.invalidOrigin }
            self.origin = normalized
            self.authorization = authorization
            self.fetch = fetch
        }

        static func sessionConfiguration() -> URLSessionConfiguration {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCredentialStorage = nil
            configuration.urlCache = nil
            configuration.httpAdditionalHeaders = [:]
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            return configuration
        }

        public func models() async throws -> [Model] {
            let response = try await request(path: "/ai/models", body: nil, requestID: nil)
            try await requireSuccess(response, requestID: nil)
            let catalog = try await decode(CatalogWire.self, response: response)
            guard catalog.mode == "synthetic-only",
                  Set(catalog.data.map(\.id)).count == catalog.data.count else {
                throw Failure.invalidServiceResponse
            }
            return catalog.data.map { Model(service: self, wire: $0) }
        }

        fileprivate func request(path: String, body: Data?, requestID: String?) async throws -> FetchResponse {
            try Task.checkCancellation()
            try HanlinChatTransportCancellation.current?.checkCancellation()
            let token = try await authorization()
            try Task.checkCancellation()
            try HanlinChatTransportCancellation.current?.checkCancellation()
            guard !token.isEmpty, token.utf8.count <= 16_384,
                  token.utf8.allSatisfy({ $0 >= 33 && $0 <= 126 }) else {
                throw Failure.authenticationRequired
            }
            // Build a fresh request. No vendor headers, query keys, URL userinfo,
            // cookies, or saved URL credentials cross this first-party boundary.
            let url = origin.appendingPathComponent(String(path.dropFirst()))
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.httpMethod = body == nil ? "GET" : "POST"
            request.httpShouldHandleCookies = false
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            request.setValue(body == nil ? "application/json" : "text/event-stream",
                             forHTTPHeaderField: "Accept")
            if let body {
                request.httpBody = body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
            }
            do {
                let response = try await fetch(request)
                try Task.checkCancellation()
                try HanlinChatTransportCancellation.current?.checkCancellation()
                guard let http = response.urlResponse as? HTTPURLResponse,
                      http.url == url else { throw Failure.invalidServiceResponse }
                return response
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                if let requestID { throw Failure.statusRequired(requestID: requestID) }
                throw error
            }
        }

        fileprivate func requireSuccess(_ response: FetchResponse, requestID: String?) async throws {
            guard let http = response.urlResponse as? HTTPURLResponse else {
                throw Failure.invalidServiceResponse
            }
            guard http.statusCode == 200 else {
                // Return only documented service codes, never arbitrary server
                // bodies/provider detail. These identify original consent/scope
                // repair without converting the error into retry permission.
                struct Rejection: Decodable { let error: String }
                let code: String?
                do {
                    let received = try await decode(Rejection.self, response: response).error
                    code = ["authentication_required", "scope_required", "account_not_linked",
                            "quota_unavailable", "duplicate_request", "upstream_reconciliation_required",
                            "fixture_configuration_invalid", "fixture_required", "invalid_fixture_request",
                            "fixture_storage_unavailable", "unsupported_content_type", "not_found"]
                        .contains(received) ? received : nil
                } catch is CancellationError { throw CancellationError() }
                catch { code = nil }
                switch http.statusCode {
                case 401: throw Failure.authenticationRequired
                case 403:
                    if code == "scope_required" { throw Failure.scopeRequired }
                    if code == "account_not_linked" { throw Failure.accountNotLinked }
                    throw Failure.permissionRequired
                case 402: throw Failure.quotaUnavailable
                case 409, 500...599:
                    if let requestID { throw Failure.statusRequired(requestID: requestID) }
                    throw Failure.rejected(status: http.statusCode, code: code)
                default: throw Failure.rejected(status: http.statusCode, code: code)
                }
            }
            let expected = requestID == nil ? "application/json" : "text/event-stream"
            guard http.value(forHTTPHeaderField: "Content-Type")?
                .split(separator: ";").first?.trimmingCharacters(in: .whitespaces).lowercased() == expected else {
                if let requestID { throw Failure.statusRequired(requestID: requestID) }
                throw Failure.invalidServiceResponse
            }
        }

        fileprivate func decode<T: Decodable>(_ type: T.Type, response: FetchResponse) async throws -> T {
            var data = Data()
            switch response.body {
            case .none: throw Failure.invalidServiceResponse
            case .data(let bytes): data = bytes
            case .stream(let stream):
                for try await bytes in stream {
                    try Task.checkCancellation()
                    guard bytes.count <= 65_536 - data.count else { throw Failure.invalidServiceResponse }
                    data.append(bytes)
                }
            }
            guard data.count <= 65_536 else { throw Failure.invalidServiceResponse }
            do { return try JSONDecoder().decode(type, from: data) }
            catch { throw Failure.invalidServiceResponse }
        }
    }

    public struct RequestStatus: Decodable, Sendable {
        public enum State: String, Decodable, Sendable { case reserved, settled, released }
        public struct Usage: Decodable, Sendable {
            public let inputTokens: Int
            public let outputTokens: Int
            public let cachedInputTokens: Int
            public let reasoningTokens: Int?
            enum CodingKeys: String, CodingKey {
                case inputTokens = "input_tokens", outputTokens = "output_tokens"
                case cachedInputTokens = "cached_input_tokens", reasoningTokens = "reasoning_tokens"
            }
        }
        public let id: String
        public let state: State
        public let pendingReason: String?
        public let model: String
        public let rateRevision: String
        public let reservedFixtureUnits: Int
        public let usedFixtureUnits: Int
        public let illustrativeQuoteNanosUSD: Int
        public let illustrativeCostNanosUSD: Int?
        public let usage: Usage?
        fileprivate let mode: String
        enum CodingKeys: String, CodingKey {
            case id, state, model, usage, mode
            case pendingReason = "pending_reason", rateRevision = "rate_revision"
            case reservedFixtureUnits = "reserved_fixture_units", usedFixtureUnits = "used_fixture_units"
            case illustrativeQuoteNanosUSD = "illustrative_quote_nanos_usd"
            case illustrativeCostNanosUSD = "illustrative_cost_nanos_usd"
        }
    }

    public let requestID: String
    public let model: Model
    private let claimed = Mutex(false)

    /// True after admission, including cancellation or a rejected/ambiguous
    /// response. Only original status can establish a receipt; this is never
    /// reset, even after a settled/released status or a successful text stream.
    public var requiresStatusLookup: Bool { claimed.withLock { $0 } }

    public init(model: Model, requestID: String) throws {
        guard (1...96).contains(requestID.utf8.count),
              requestID.utf8.allSatisfy({
                  (48...57).contains($0) || (65...90).contains($0)
                    || (97...122).contains($0) || $0 == 45 || $0 == 95
              }) else { throw Failure.invalidRequestID }
        guard model.isQualifiedTextModel else { throw Failure.unqualifiedModel }
        self.model = model
        self.requestID = requestID
    }

    public func status() async throws -> RequestStatus {
        let service = model.service
        let response = try await service.request(path: "/ai/requests/" + requestID, body: nil, requestID: nil)
        try await service.requireSuccess(response, requestID: nil)
        let status = try await service.decode(RequestStatus.self, response: response)
        guard status.mode == "synthetic-only", status.id == requestID, status.model == model.id else {
            throw Failure.invalidServiceResponse
        }
        return status
    }

    func validateRequest(
        configuration: HanlinChatModelConfiguration, messages: [HanlinAISDKMessage],
        hasTools: Bool, hasStructuredOutput: Bool, temperature: Double?, reasoningEffort: String?
    ) throws {
        guard let kind = WireProtocol(rawValue: model.protocolName),
              kind.providerKind == HanlinAISDKProviderFactory.descriptor(for: configuration).kind,
              configuration.baseModelID == model.id,
              configuration.apiType?.lowercased() != "openai-chatgpt-plan",
              (1...model.maximumOutputTokens).contains(configuration.maxTokens),
              !(configuration.promptCachePolicy ?? .automatic).requestsExplicitControls,
              !configuration.supportsReasoning, !hasTools, !hasStructuredOutput,
              (temperature ?? configuration.temperature) == HanlinChatGenerationDefaults.temperature,
              configuration.topP == HanlinChatGenerationDefaults.topP,
              reasoningEffort == nil,
              messages.allSatisfy({ message in
                  !message.cacheBreakpoint && message.parts.allSatisfy { part in
                      if case .text = part { return true }; return false
                  }
              }) else { throw Failure.unsupportedRequest }
    }

    func turnTransport() -> HanlinAISDKTurnTransport {
        HanlinAISDKTurnTransport { [self] incoming in
            guard incoming.httpMethod == "POST", incoming.httpBodyStream == nil,
                  let body = incoming.httpBody, !body.isEmpty, body.count <= 16_384 else {
                throw Failure.unsupportedRequest
            }
            try validateBody(body)
            try Task.checkCancellation()
            try HanlinChatTransportCancellation.current?.checkCancellation()
            // Claim synchronously before the first-party credential callback or
            // any suspension. Copies/replays share this same never-rearmed state.
            let admitted = claimed.withLock { value in
                if value { return false }
                value = true
                return true
            }
            guard admitted else { throw Failure.statusRequired(requestID: requestID) }
            let response = try await model.service.request(path: model.wire.route, body: body, requestID: requestID)
            try await model.service.requireSuccess(response, requestID: requestID)
            // Preserve the original stream, native decoder, TaskLocal network
            // cancellation owner and exact body bytes; do not forward in a new Task.
            return response
        }
    }

    private func validateBody(_ body: Data) throws {
        do {
            let value = try JSONDecoder().decode(JSONValue.self, from: body)
            let kind = WireProtocol(rawValue: model.protocolName)
            var inputBytes = 0
            let limit: JSONValue?
            switch kind {
            case .responses:
                let fields = try Self.object(value, keys: ["model", "input", "stream", "store", "max_output_tokens"])
                guard fields["model"] == .string(model.id), fields["stream"] == .bool(true),
                      fields["store"] == .bool(false) else { throw Failure.unsupportedRequest }
                if case .string(let text) = fields["input"] {
                    inputBytes += try Self.textSize(text)
                } else {
                    for row in try Self.array(fields["input"]) {
                        let message = try Self.object(row, keys: ["role", "content"])
                        guard case .string(let role) = message["role"],
                              ["system", "developer", "user", "assistant"].contains(role) else {
                            throw Failure.unsupportedRequest
                        }
                        inputBytes += try Self.blocks(message["content"], kind: role == "assistant" ? "output_text" : "input_text")
                    }
                }
                limit = fields["max_output_tokens"]
            case .messages:
                let fields = try Self.object(value, keys: ["model", "messages", "system", "stream", "max_tokens"])
                guard fields["model"] == .string(model.id), fields["stream"] == .bool(true) else {
                    throw Failure.unsupportedRequest
                }
                if let system = fields["system"] { inputBytes += try Self.blocks(system, kind: "text") }
                for row in try Self.array(fields["messages"]) {
                    let message = try Self.object(row, keys: ["role", "content"])
                    guard case .string(let role) = message["role"], ["user", "assistant"].contains(role) else {
                        throw Failure.unsupportedRequest
                    }
                    inputBytes += try Self.blocks(message["content"], kind: "text")
                }
                limit = fields["max_tokens"]
            case .gemini:
                let fields = try Self.object(value, keys: ["contents", "systemInstruction", "generationConfig"])
                if let system = fields["systemInstruction"] {
                    inputBytes += try Self.parts(Self.object(system, keys: ["parts"])["parts"])
                }
                for row in try Self.array(fields["contents"]) {
                    let message = try Self.object(row, keys: ["role", "parts"])
                    guard case .string(let role) = message["role"], ["user", "model"].contains(role) else {
                        throw Failure.unsupportedRequest
                    }
                    inputBytes += try Self.parts(message["parts"])
                }
                guard let raw = fields["generationConfig"] else { throw Failure.unsupportedRequest }
                let settings = try Self.object(raw, keys: ["maxOutputTokens", "candidateCount"])
                if let count = settings["candidateCount"], count != .number(1) { throw Failure.unsupportedRequest }
                limit = settings["maxOutputTokens"]
            case nil:
                throw Failure.unqualifiedModel
            }
            guard (1...model.maximumInputUTF8Bytes).contains(inputBytes),
                  case .number(let output) = limit, output.isFinite,
                  output.rounded() == output, output >= 1, output <= Double(model.maximumOutputTokens) else {
                throw Failure.unsupportedRequest
            }
        } catch { throw Failure.unsupportedRequest }
    }

    private static func object(_ value: JSONValue, keys: Set<String>) throws -> [String: JSONValue] {
        guard case .object(let fields) = value, Set(fields.keys).isSubset(of: keys) else {
            throw Failure.unsupportedRequest
        }
        return fields
    }

    private static func array(_ value: JSONValue?) throws -> [JSONValue] {
        guard case .array(let values) = value, (1...24).contains(values.count) else {
            throw Failure.unsupportedRequest
        }
        return values
    }

    private static func textSize(_ text: String) throws -> Int {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.unsupportedRequest }
        return text.utf8.count
    }

    private static func blocks(_ value: JSONValue?, kind: String) throws -> Int {
        if case .string(let text) = value { return try textSize(text) }
        return try array(value).reduce(0) { total, value in
            let part = try object(value, keys: ["type", "text"])
            guard part["type"] == .string(kind), case .string(let text) = part["text"] else {
                throw Failure.unsupportedRequest
            }
            return total + (try textSize(text))
        }
    }

    private static func parts(_ value: JSONValue?) throws -> Int {
        try array(value).reduce(0) { total, value in
            let part = try object(value, keys: ["text"])
            guard case .string(let text) = part["text"] else { throw Failure.unsupportedRequest }
            return total + (try textSize(text))
        }
    }

    fileprivate enum WireProtocol: String {
        case responses, messages, gemini
        var route: String {
            switch self {
            case .responses: "/ai/responses"
            case .messages: "/ai/messages"
            case .gemini: "/ai/gemini/stream"
            }
        }
        var providerKind: HanlinAISDKProviderKind {
            switch self {
            case .responses: .openAIResponses
            case .messages: .anthropic
            case .gemini: .google
            }
        }
    }

    fileprivate struct CatalogWire: Decodable {
        let mode: String
        let data: [ModelWire]
    }

    fileprivate struct ModelWire: Decodable, Sendable {
        let id: String
        let streaming: Bool
        let route: String
        let protocolName: String
        let maxOutput: Int
        let capabilities: Capabilities
        enum CodingKeys: String, CodingKey {
            case id, streaming, route, capabilities
            case protocolName = "protocol", maxOutput = "max_output"
        }
    }

    fileprivate struct Capabilities: Decodable, Sendable {
        let qualification: String
        let inputModalities: [String]
        let maxInput: Int
        let clientTools: Bool
        let hostedTools: Bool
        let cacheWrites: Bool
        let multimodal: Bool
        let reasoningControls: Bool
        let liveProvider: Bool
        let commercialBilling: Bool
        let automaticRetry: Bool
        let automaticFallback: Bool
        enum CodingKeys: String, CodingKey {
            case qualification, multimodal
            case inputModalities = "input_modalities", maxInput = "max_input_utf8_bytes"
            case clientTools = "client_tool_definitions", hostedTools = "hosted_tools"
            case cacheWrites = "cache_writes", reasoningControls = "reasoning_controls"
            case liveProvider = "live_provider_verified", commercialBilling = "commercial_billing_enabled"
            case automaticRetry = "automatic_retry_after_ambiguous_dispatch"
            case automaticFallback = "automatic_provider_fallback"
        }
    }
}
