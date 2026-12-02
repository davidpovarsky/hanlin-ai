import Foundation
import Logging
import MCP
import HanlinAgentCore
import HanlinPlatformContracts
import HanlinExternalBridge

/// Authenticated Streamable HTTP for the pinned original MCP client's 2025-11-25
/// lifecycle. It transports original JSON-RPC bytes and never owns tool authority.
actor MCPRemoteHTTPTransport: MCPManagedTransport {
    static let protocolVersion = "2025-11-25"
    static let maximumRequestBytes = 524_288
    static let maximumConcurrentRequests = 16

    nonisolated let logger: Logger
    nonisolated let unexpectedTerminations: AsyncStream<MCPTransportTermination>
    private let terminationContinuation: AsyncStream<MCPTransportTermination>.Continuation
    private let messages: AsyncThrowingStream<Data, Error>
    private let messageContinuation: AsyncThrowingStream<Data, Error>.Continuation
    private let endpoint: URL
    private let credentials: any HanlinBridgeCredentialProvider
    private let exchangeFactory: @Sendable () -> any MCPRemoteHTTPExchanging
    private let requestCheckpoint: (@Sendable (MCP.ID, RequestCheckpoint) async -> Void)?
    private var connected = false
    private var closed = false
    private var epoch = UUID()
    private var sessionID: String?
    private var pendingSends = 0
    private var exchanges: [UUID: any MCPRemoteHTTPExchanging] = [:]
    private var requests: [MCP.ID: UUID] = [:]
    private var managed: [MCP.ID: ManagedRequest] = [:]
    private var drainWaiters: [CheckedContinuation<Void, Never>] = []
    private var schemaObservationActive = false
    private var schemaRequestIDs = Set<MCP.ID>()
    private var originalSchemas: [String: Data] = [:]
    private var schemaObservationError: (any Error)?

    enum RequestCheckpoint: Sendable { case registered, submitted, cancellationWaiting }
    private final class ManagedRequest {
        let ticket: MCPRequestCancellation
        var submitted: Bool?
        var closed = false
        var waiters: [CheckedContinuation<Bool, Never>] = []
        init(_ ticket: MCPRequestCancellation) { self.ticket = ticket }
    }
    private struct Envelope: Decodable {
        struct Parameters: Decodable { let requestId: MCP.ID? }
        let id: MCP.ID?
        let method: String?
        let params: Parameters?
    }

    init(serverID: UUID, endpoint: URL, credentials: any HanlinBridgeCredentialProvider,
         exchangeFactory: @escaping @Sendable () -> any MCPRemoteHTTPExchanging = { MCPRemoteHTTPExchange() },
         requestCheckpoint: (@Sendable (MCP.ID, RequestCheckpoint) async -> Void)? = nil) throws {
        guard endpoint.scheme == "https", let host = endpoint.host, !host.isEmpty,
              endpoint.user == nil, endpoint.password == nil,
              endpoint.query == nil, endpoint.fragment == nil, !endpoint.path.isEmpty,
              endpoint.port.map({ (1 ... 65_535).contains($0) }) ?? true else {
            throw MCPRemoteTransportError.invalidEndpoint
        }
        self.endpoint = endpoint
        self.credentials = credentials
        self.exchangeFactory = exchangeFactory
        self.requestCheckpoint = requestCheckpoint
        // The pinned client's malformed-message diagnostics can contain raw frames.
        // Remote payloads never enter logs; lifecycle reports contain safe codes only.
        logger = Logger(label: "hanlin.mcp.remote." + serverID.uuidString.lowercased(),
                        factory: { _ in SwiftLogNoOpLogHandler() })
        let (messages, messageContinuation) = AsyncThrowingStream<Data, Error>.makeStream(bufferingPolicy: .bufferingOldest(32))
        self.messages = messages
        self.messageContinuation = messageContinuation
        let (terminations, terminationContinuation) = AsyncStream<MCPTransportTermination>.makeStream(bufferingPolicy: .bufferingNewest(1))
        unexpectedTerminations = terminations
        self.terminationContinuation = terminationContinuation
    }

    func connect() throws {
        guard !closed else { throw MCPRemoteTransportError.sessionExpired }
        connected = true
    }

    func didNegotiateProtocolVersion(_ version: String) throws {
        guard version == Self.protocolVersion else {
            failConnection(.unsupportedProtocol)
            throw MCPRemoteTransportError.unsupportedProtocol
        }
    }

    func receive() -> AsyncThrowingStream<Data, Error> { messages }

    func armRequest(_ ticket: MCPRequestCancellation) throws {
        guard managed[ticket.requestID] == nil, managed.count < Self.maximumConcurrentRequests else {
            throw MCPRemoteTransportError.capacityExceeded
        }
        let entry = ManagedRequest(ticket)
        entry.closed = closed || !connected
        if entry.closed { ticket.preventUnsubmittedWork() }
        managed[ticket.requestID] = entry
    }

    func finishRequest(_ ticket: MCPRequestCancellation, contextCreated: Bool) {
        ticket.finishOwner(contextCreated: contextCreated)
        retireManagedRequest(ticket)
    }

    func retireManagedRequest(_ ticket: MCPRequestCancellation) {
        guard let entry = managed[ticket.requestID], entry.ticket === ticket, ticket.canRetire else { return }
        managed.removeValue(forKey: ticket.requestID)
        if managed.isEmpty {
            let waiters = drainWaiters
            drainWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
    }

    var managedRequestCount: Int { managed.count }

    func beginSchemaObservation() {
        discardSchemaObservation()
        schemaObservationActive = true
    }

    func discardSchemaObservation() {
        schemaObservationActive = false
        schemaRequestIDs.removeAll()
        originalSchemas.removeAll()
        schemaObservationError = nil
    }

    func finishSchemaObservation() throws -> [String: Data] {
        defer { discardSchemaObservation() }
        if let schemaObservationError { throw schemaObservationError }
        return originalSchemas
    }

    func send(_ data: Data) async throws {
        guard connected, !closed else { throw MCPRemoteTransportError.sessionExpired }
        guard data.count <= Self.maximumRequestBytes else { throw MCPRemoteTransportError.responseTooLarge }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        if envelope.method != nil, let id = envelope.id, let entry = managed[id] {
            try await sendManaged(data, envelope: envelope, entry: entry)
        } else if envelope.method == "notifications/cancelled", let id = envelope.params?.requestId,
                  let entry = managed[id] {
            if let requestCheckpoint { await requestCheckpoint(id, .cancellationWaiting) }
            let submitted = await awaitSubmission(entry)
            guard submitted, connected, !closed else { return }
            // The original request has already been submitted to URLSession. A
            // cancellation cannot precede its deferred SDK registration/start.
            // Both HTTP abort and the protocol notification are best effort;
            // neither proves rollback of a write.
            defer { if let request = requests[id] { exchanges[request]?.cancel() } }
            try await forward(data, envelope: envelope, cancelling: id)
        } else {
            try await forward(data, envelope: envelope)
        }
    }

    private func sendManaged(_ data: Data, envelope: Envelope, entry: ManagedRequest) async throws {
        do {
            try entry.ticket.observeRegistration()
            if let requestCheckpoint { await requestCheckpoint(entry.ticket.requestID, .registered) }
            guard !entry.closed, connected, !closed else { throw CancellationError() }
            try entry.ticket.checkBeforeSubmission()
            try entry.ticket.beginSubmission()
            try await forward(data, envelope: envelope, entry: entry)
            entry.ticket.didFinishSend(submitted: entry.submitted == true)
            retireManagedRequest(entry.ticket)
        } catch {
            if entry.submitted == nil { completeSubmission(entry, submitted: false) }
            entry.ticket.didFinishSend(submitted: entry.submitted == true)
            retireManagedRequest(entry.ticket)
            throw error
        }
    }

    private func awaitSubmission(_ entry: ManagedRequest) async -> Bool {
        if let submitted = entry.submitted { return submitted }
        if entry.closed { return false }
        return await withCheckedContinuation { entry.waiters.append($0) }
    }

    private func completeSubmission(_ entry: ManagedRequest, submitted: Bool) {
        guard entry.submitted == nil else { return }
        entry.submitted = submitted
        let waiters = entry.waiters
        entry.waiters.removeAll()
        for waiter in waiters { waiter.resume(returning: submitted) }
    }

    private func forward(_ data: Data, envelope: Envelope, entry: ManagedRequest? = nil,
                         cancelling: MCP.ID? = nil) async throws {
        // Bound work before an asynchronous credential refresh, reserving one
        // HTTP slot for cancellation of an already submitted request.
        let admissionLimit = cancelling == nil ? Self.maximumConcurrentRequests - 1 : Self.maximumConcurrentRequests
        guard pendingSends < admissionLimit else { throw MCPRemoteTransportError.capacityExceeded }
        pendingSends += 1
        defer { pendingSends -= 1 }
        let owner = epoch
        let token: String
        do {
            token = try await MCPRemoteToolConsentContext.$isToolCallSubmission.withValue(
                envelope.method == "tools/call"
            ) {
                try await credentials.accessToken(for: endpoint)
            }
        }
        catch {
            if owner == epoch, connected, !closed { failConnection(.unauthenticated) }
            throw MCPRemoteTransportError.unauthenticated
        }
        guard owner == epoch, connected, !closed else { throw CancellationError() }
        if let entry {
            guard !entry.closed else { throw CancellationError() }
            try entry.ticket.checkBeforeSubmission()
        }
        guard !token.isEmpty, token.utf8.count <= 8_192,
              token.unicodeScalars.allSatisfy({ (33 ... 126).contains(Int($0.value)) }) else {
            failConnection(.unauthenticated)
            throw MCPRemoteTransportError.unauthenticated
        }
        guard exchanges.count < Self.maximumConcurrentRequests else { throw MCPRemoteTransportError.capacityExceeded }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(Self.protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let sessionID { request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        let expectsResponse = envelope.method != nil && envelope.id != nil
        if expectsResponse, let requestID = envelope.id, requests[requestID] != nil {
            throw MCPRemoteTransportError.invalidResponse
        }
        let id = UUID()
        let exchange = exchangeFactory()
        exchanges[id] = exchange
        if expectsResponse, let requestID = envelope.id { requests[requestID] = id }
        if schemaObservationActive, envelope.method == "tools/list", let requestID = envelope.id {
            schemaRequestIDs.insert(requestID)
        }
        exchange.start(request: request, body: data)
        if let entry { completeSubmission(entry, submitted: true) }
        if let cancelling, let original = requests[cancelling] { exchanges[original]?.cancel() }
        defer {
            exchange.cancel()
            exchanges[id] = nil
            if let requestID = envelope.id, requests[requestID] == id { requests[requestID] = nil }
        }
        if let entry, let requestCheckpoint { await requestCheckpoint(entry.ticket.requestID, .submitted) }
        var framing: MCPRemoteHTTPFraming?
        var responseSeen = false
        var completedResponse = false
        do {
            for try await event in exchange.events {
                guard owner == epoch, connected, !closed else { throw CancellationError() }
                switch event {
                case .response(let response):
                    guard !responseSeen, response.url == endpoint,
                          response.expectedLength <= MCPRemoteHTTPFraming.maximumBytes else {
                        throw MCPRemoteTransportError.invalidResponse
                    }
                    responseSeen = true
                    framing = try responseFraming(response, expectsResponse: expectsResponse)
                case .bytes(let bytes):
                    guard var active = framing else { throw MCPRemoteTransportError.invalidResponse }
                    let frames = try active.append(bytes)
                    framing = active
                    for frame in frames {
                        if try admit(frame, responseTo: envelope, responseAlreadyCompleted: completedResponse) {
                            completedResponse = true
                        }
                    }
                }
            }
            guard var active = framing, responseSeen else { throw MCPRemoteTransportError.invalidResponse }
            for frame in try active.finish() {
                if try admit(frame, responseTo: envelope, responseAlreadyCompleted: completedResponse) {
                    completedResponse = true
                }
            }
            guard !expectsResponse || completedResponse else { throw MCPRemoteTransportError.invalidResponse }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as MCPRemoteTransportError {
            if owner == epoch, connected, !closed { failConnection(error) }
            throw error
        } catch {
            if owner == epoch, connected, !closed { failConnection(.transportFailed) }
            throw MCPRemoteTransportError.transportFailed
        }
    }

    private func responseFraming(_ response: MCPRemoteHTTPResponse, expectsResponse: Bool) throws -> MCPRemoteHTTPFraming {
        switch response.status {
        case 200: break
        case 202, 204:
            guard !expectsResponse else { throw MCPRemoteTransportError.invalidResponse }
            return .init(mode: .empty)
        case 300 ... 399: throw MCPRemoteTransportError.redirectRefused
        case 401: throw MCPRemoteTransportError.unauthenticated
        case 403: throw MCPRemoteTransportError.denied
        case 404, 409, 410: throw MCPRemoteTransportError.sessionExpired
        default: throw MCPRemoteTransportError.transportFailed
        }
        if let issued = response.sessionID {
            guard !issued.isEmpty, issued.utf8.count <= 128,
                  issued.unicodeScalars.allSatisfy({ (33 ... 126).contains(Int($0.value)) }),
                  sessionID == nil || sessionID == issued else { throw MCPRemoteTransportError.invalidResponse }
            sessionID = issued
        }
        let type = response.contentType?.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch type {
        case "application/json": return .init(mode: .json)
        case "text/event-stream": return .init(mode: .eventStream)
        default: throw MCPRemoteTransportError.invalidResponse
        }
    }

    @discardableResult
    private func admit(_ data: Data, responseTo request: Envelope, responseAlreadyCompleted: Bool) throws -> Bool {
        let json = try HanlinJSONValue.decodeCanonicalJSON(data,
            limits: .init(maximumDepth: 48, maximumArrayItems: 4_096,
                          maximumStringBytes: 524_288, maximumPayloadBytes: MCPRemoteHTTPFraming.maximumBytes,
                          maximumNodes: 65_536))
        guard case .object(let object) = json, object["jsonrpc"] == .string("2.0") else {
            throw MCPRemoteTransportError.invalidResponse
        }
        // Validate the pinned wire value's decodability, but retain and forward
        // the original bytes, including exact original schema numbers.
        _ = try JSONDecoder().decode(MCP.Value.self, from: data)
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        let isResponse = envelope.method == nil && envelope.id != nil
        guard isResponse || envelope.method?.isEmpty == false else { throw MCPRemoteTransportError.invalidResponse }
        if isResponse {
            guard !responseAlreadyCompleted else { throw MCPRemoteTransportError.invalidResponse }
            guard request.method != nil, envelope.id == request.id else { throw MCPRemoteTransportError.invalidResponse }
            guard (object["result"] != nil) != (object["error"] != nil) else { throw MCPRemoteTransportError.invalidResponse }
            if let error = object["error"] {
                guard case .object(let fields) = error, case .integer? = fields["code"],
                      case .string? = fields["message"] else { throw MCPRemoteTransportError.invalidResponse }
            }
            if request.method == "initialize", case .object(let result)? = object["result"] {
                guard result["protocolVersion"] == .string(Self.protocolVersion) else { throw MCPRemoteTransportError.unsupportedProtocol }
            }
            if let id = envelope.id, schemaRequestIDs.remove(id) != nil {
                do {
                    for (name, schema) in try HanlinHostSchemaValidation.mcpToolSchemas(responseJSON: data) {
                        guard originalSchemas[name] == nil else { throw HanlinHostSchemaValidation.Failure.invalidArguments }
                        originalSchemas[name] = schema
                    }
                } catch { schemaObservationError = schemaObservationError ?? error }
            }
        }
        switch messageContinuation.yield(data) {
        case .enqueued: break
        case .dropped: throw MCPRemoteTransportError.responseTooLarge
        case .terminated: throw CancellationError()
        @unknown default: throw MCPRemoteTransportError.transportFailed
        }
        return isResponse
    }

    func disconnect() async {
        close()
        if !managed.isEmpty { await withCheckedContinuation { drainWaiters.append($0) } }
    }

    private func close() {
        guard !closed else { return }
        connected = false
        closed = true
        epoch = UUID()
        sessionID = nil
        for entry in Array(managed.values) {
            entry.closed = true
            entry.ticket.preventUnsubmittedWork()
            if entry.submitted == nil { completeSubmission(entry, submitted: false) }
            retireManagedRequest(entry.ticket)
        }
        discardSchemaObservation()
        for exchange in exchanges.values { exchange.cancel() }
        messageContinuation.finish()
        terminationContinuation.finish()
    }

    private func failConnection(_ error: MCPRemoteTransportError) {
        guard !closed else { return }
        terminationContinuation.yield(.init(message: "Remote MCP connection failed (" + error.rawValue + ")."))
        messageContinuation.finish(throwing: error)
        close()
    }
}
