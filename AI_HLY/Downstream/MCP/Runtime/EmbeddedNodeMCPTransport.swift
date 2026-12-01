import Foundation
import Logging
import MCP
import HanlinAgentCore

struct MCPTransportTermination: Sendable {
    let message: String
}

/// Request-local coordination around the original SDK's deferred registration.
/// No protocol result, execution authority or persistent state lives here.
final class MCPRequestCancellation: @unchecked Sendable {
    private enum Phase {
        case awaitingRegistration, registeredUnsubmitted, submissionInProgress, submitted, notSubmitted
    }

    let requestID: MCP.ID
    private let lock = NSLock()
    private var phase: Phase = .awaitingRegistration
    private var reason: String?
    private var ownerFinished = false
    private var sendFinished = false
    private var cancellationScheduled = false
    private var cancellationFinished = false
    private let deliverCancellation: @Sendable (MCPRequestCancellation, String) async -> Void

    init(requestID: MCP.ID, client: MCP.Client, transport: EmbeddedNodeMCPTransport) {
        self.requestID = requestID
        // Install the complete delivery callback before the ticket can be armed
        // or cancelled. Delivery must survive the interrupted owner's TaskLocals.
        deliverCancellation = { [weak transport] ticket, reason in
            try? await client.cancelRequest(requestID, reason: reason)
            ticket.didFinishCancellation()
            await transport?.retireManagedRequest(ticket)
        }
    }

    func cancel(reason: String) {
        let deliveryReason: String? = lock.withLock {
            guard !ownerFinished else { return nil }
            self.reason = self.reason ?? reason
            guard !cancellationScheduled,
                  phase == .submissionInProgress || phase == .submitted else { return nil }
            cancellationScheduled = true
            return self.reason
        }
        if let deliveryReason {
            Task.detached { await self.deliverCancellation(self, deliveryReason) }
        }
    }

    fileprivate func observeRegistration() throws {
        try lock.withLock {
            guard !ownerFinished, phase == .awaitingRegistration else { throw CancellationError() }
            phase = .registeredUnsubmitted
        }
    }

    fileprivate func checkBeforeSubmission() throws {
        try lock.withLock {
            guard !ownerFinished, reason == nil else { throw CancellationError() }
        }
    }

    fileprivate func beginSubmission() throws {
        try lock.withLock {
            guard !ownerFinished, reason == nil, phase == .registeredUnsubmitted else {
                throw CancellationError()
            }
            phase = .submissionInProgress
        }
    }

    fileprivate func didFinishSend(submitted: Bool) {
        lock.withLock {
            sendFinished = true
            phase = submitted ? .submitted : .notSubmitted
        }
    }

    fileprivate func finishOwner(contextCreated: Bool) {
        lock.withLock {
            ownerFinished = true
            if !contextCreated {
                sendFinished = true
                phase = .notSubmitted
            }
        }
    }

    fileprivate func preventUnsubmittedWork() {
        lock.withLock {
            if phase == .awaitingRegistration || phase == .registeredUnsubmitted {
                reason = reason ?? "The original MCP connection stopped."
            }
        }
    }

    private func didFinishCancellation() {
        lock.withLock { cancellationFinished = true }
    }

    fileprivate var canRetire: Bool {
        lock.withLock {
            ownerFinished && sendFinished && (!cancellationScheduled || cancellationFinished)
        }
    }
}

actor EmbeddedNodeMCPTransport: MCP.Transport {
    enum TransportState: Sendable {
        case disconnected
        case connecting
        case connected
        case disconnecting
        case finished
    }

    enum SchemaObservationError: LocalizedError {
        case invalidResponse(underlying: any Error)

        var errorDescription: String? {
            switch self {
            case .invalidResponse(let underlying):
                return "The MCP tools/list response could not preserve its original schemas: " + underlying.localizedDescription
            }
        }
    }

    nonisolated let logger: Logger
    nonisolated let unexpectedTerminations: AsyncStream<MCPTransportTermination>

    private let server: MCPServerConfiguration
    private let connection: RuntimeHostConnection
    private let startOperationID = UUID()
    private var generation: Int?
    private let messageStream: AsyncThrowingStream<Data, Swift.Error>
    private let continuation: AsyncThrowingStream<Data, Swift.Error>.Continuation
    private let terminationContinuation: AsyncStream<MCPTransportTermination>.Continuation
    private var eventTask: Task<Void, Never>?
    private var connectTask: Task<Void, Error>?
    private var disconnectTask: Task<Void, Never>?
    private var state: TransportState = .disconnected
    private var hostStarted = false
    private var continuationFinished = false
    private var terminationFinished = false
    private var originalSchemas: [String: Data] = [:]
    private var schemaRequestIDs: Set<Data> = []
    private var schemaObservationError: (any Error)?
    private var schemaObservationActive = false

    /// Internal deterministic admission seam; production callers leave it nil.
    enum RequestCheckpoint: Sendable {
        case registered, submissionEntered, cancellationWaiting, disconnecting
    }

    private final class ManagedRequest {
        let ticket: MCPRequestCancellation
        var submission: Result<Bool, Error>?
        var closed = false
        var waiters: [CheckedContinuation<Bool, Error>] = []

        init(_ ticket: MCPRequestCancellation) { self.ticket = ticket }
    }

    private struct OutboundEnvelope: Decodable {
        struct Parameters: Decodable { let requestId: MCP.ID? }
        let id: MCP.ID?
        let method: String?
        let params: Parameters?
    }

    private let requestCheckpoint: (@Sendable (MCP.ID, RequestCheckpoint) async -> Void)?
    private var managedRequests: [MCP.ID: ManagedRequest] = [:]
    private var requestDrainWaiters: [CheckedContinuation<Void, Never>] = []
    var managedRequestCount: Int { managedRequests.count }

    func armRequest(_ ticket: MCPRequestCancellation) throws {
        guard managedRequests[ticket.requestID] == nil else {
            throw MCP.MCPError.internalError("An MCP request ID is already in flight.")
        }
        let entry = ManagedRequest(ticket)
        entry.closed = state == .disconnecting || state == .finished || terminationFinished
        if entry.closed { ticket.preventUnsubmittedWork() }
        managedRequests[ticket.requestID] = entry
    }

    func finishRequest(_ ticket: MCPRequestCancellation, contextCreated: Bool) {
        ticket.finishOwner(contextCreated: contextCreated)
        retireManagedRequest(ticket)
    }

    fileprivate func retireManagedRequest(_ ticket: MCPRequestCancellation) {
        guard let entry = managedRequests[ticket.requestID],
              entry.ticket === ticket, ticket.canRetire else { return }
        managedRequests.removeValue(forKey: ticket.requestID)
        if managedRequests.isEmpty {
            let waiters = requestDrainWaiters
            requestDrainWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
    }

    private func closeManagedRequests() {
        for entry in Array(managedRequests.values) {
            entry.closed = true
            entry.ticket.preventUnsubmittedWork()
            let waiters = entry.waiters
            entry.waiters.removeAll()
            for waiter in waiters { waiter.resume(throwing: CancellationError()) }
            retireManagedRequest(entry.ticket)
        }
    }

    private func drainManagedRequests() async {
        if !managedRequests.isEmpty {
            await withCheckedContinuation { requestDrainWaiters.append($0) }
        }
    }

    private func finishSubmission(
        _ entry: ManagedRequest, result: Result<Bool, Error>, entered: Bool
    ) {
        entry.submission = result
        entry.ticket.didFinishSend(submitted: entered)
        let waiters = entry.waiters
        entry.waiters.removeAll()
        for waiter in waiters {
            if entry.closed { waiter.resume(throwing: CancellationError()) }
            else { waiter.resume(with: result) }
        }
        retireManagedRequest(entry.ticket)
    }

    private func awaitSubmission(_ entry: ManagedRequest) async throws -> Bool {
        guard !entry.closed else { throw CancellationError() }
        if let submission = entry.submission { return try submission.get() }
        return try await withCheckedThrowingContinuation { continuation in
            entry.waiters.append(continuation)
            if let requestCheckpoint {
                let id = entry.ticket.requestID
                // Test observation happens only after the actual waiter exists.
                Task { await requestCheckpoint(id, .cancellationWaiting) }
            }
        }
    }

    func beginSchemaObservation() {
        discardSchemaObservation()
        schemaObservationActive = true
    }

    func discardSchemaObservation() {
        schemaObservationActive = false
        originalSchemas.removeAll()
        schemaRequestIDs.removeAll()
        schemaObservationError = nil
    }

    func finishSchemaObservation() throws -> [String: Data] {
        defer { discardSchemaObservation() }
        if let schemaObservationError { throw schemaObservationError }
        return originalSchemas
    }

    init(server: MCPServerConfiguration, connection: RuntimeHostConnection,
         requestCheckpoint: (@Sendable (MCP.ID, RequestCheckpoint) async -> Void)? = nil) {
        self.server = server
        self.connection = connection
        self.requestCheckpoint = requestCheckpoint
        logger = Logger(label: "hanlin.mcp.transport.\(server.serverID.uuidString)")
        var streamContinuation: AsyncThrowingStream<Data, Swift.Error>.Continuation!
        messageStream = AsyncThrowingStream { streamContinuation = $0 }
        continuation = streamContinuation
        var lifecycleContinuation: AsyncStream<MCPTransportTermination>.Continuation!
        unexpectedTerminations = AsyncStream { lifecycleContinuation = $0 }
        terminationContinuation = lifecycleContinuation
    }

    func connect() async throws {
        while true {
            switch state {
            case .connected:
                return
            case .connecting:
                if let connectTask {
                    try await connectTask.value
                    return
                }
                state = .disconnected
            case .disconnecting:
                if let disconnectTask { await disconnectTask.value }
                throw MCPError.runtimeUnavailable("The server transport has finished.")
            case .finished:
                throw MCPError.runtimeUnavailable("The server transport has finished.")
            case .disconnected:
                state = .connecting
                let task = Task { [weak self] in
                    guard let self else { throw CancellationError() }
                    try await self.performConnect()
                }
                connectTask = task
                do {
                    try await task.value
                    return
                } catch {
                    if state == .connecting { state = .disconnected }
                    connectTask = nil
                    throw error
                }
            }
        }
    }

    func disconnect() async {
        while true {
            switch state {
            case .finished:
                return
            case .disconnecting:
                if let disconnectTask { await disconnectTask.value }
                return
            case .connecting:
                connectTask?.cancel()
                if let connectTask { _ = try? await connectTask.value }
                if state == .connecting { state = .disconnected }
            case .connected, .disconnected:
                state = .disconnecting
                let task = Task<Void, Never> { [weak self] in
                    guard let self else { return }
                    await self.performDisconnect()
                }
                disconnectTask = task
                await task.value
                return
            }
        }
    }

    func send(_ data: Data) async throws {
        if !managedRequests.isEmpty,
           let envelope = try? JSONDecoder().decode(OutboundEnvelope.self, from: data) {
            // Server-initiated requests use an independent ID domain. A response
            // to one must not be mistaken for our outgoing request with that ID.
            if envelope.method != nil, let id = envelope.id, let entry = managedRequests[id] {
                try await sendManagedFrame(data, entry: entry)
                return
            }
            if envelope.method == "notifications/cancelled",
               let id = envelope.params?.requestId, let entry = managedRequests[id] {
                // Client.cancelRequest already settled its pending handler. Only
                // delivery waits here, so a cancellation cannot overtake its request.
                guard try await awaitSubmission(entry) else { return }
                // A failed admitted send may still have delivered bytes. Preserve
                // the original cancellation notification; never replay the request.
                try await forwardOriginalFrame(data)
                return
            }
        }
        try await forwardOriginalFrame(data)
    }

    /// A failed Host observer does not establish that its queued stdin job has
    /// entered the server's stream. Keep this failure explicit when the original
    /// exact-operation cancellation/status APIs cannot establish that ordering.
    struct SubmissionOrderingError: LocalizedError, Sendable {
        let executionID: UUID
        let originalError: any Error
        let confirmationError: any Error

        var errorDescription: String? {
            "MCP request/cancellation ordering remains unresolved for Host operation "
                + executionID.uuidString.lowercased() + ". Original failure: "
                + originalError.localizedDescription + ". Confirmation failure: "
                + confirmationError.localizedDescription
        }
    }

    enum SubmissionEvidence: Sendable {
        case cancellationAcknowledged, interruptionAcknowledged, terminalReceipt
    }

    private struct CancellationAcknowledgement: Decodable { let cancelled: Bool }
    private struct InterruptionAcknowledgement: Decodable { let interruptionRequested: Bool }

    /// Join existing original control APIs once. Positive acknowledgement means
    /// controller abort/never-started or prior synchronous stdin reservation; it
    /// does not mean the asynchronous operation and output journal have drained.
    nonisolated static func confirmSubmissionOrdering(
        connection: RuntimeHostConnection, executionID: UUID, interruptionReason: String?
    ) async throws -> SubmissionEvidence {
        let route = "/v1/executions/\(executionID.uuidString.lowercased())"
        if let interruptionReason {
            let body = try JSONSerialization.data(withJSONObject: ["reason": interruptionReason])
            let acknowledgement = try await connection.decode(InterruptionAcknowledgement.self,
                path: route + "/interrupt", method: "POST", body: body, timeout: 5)
            if acknowledgement.interruptionRequested { return .interruptionAcknowledged }
        } else {
            let acknowledgement = try await connection.decode(CancellationAcknowledgement.self,
                path: route + "/cancel", method: "POST", body: Data("{}".utf8), timeout: 5)
            if acknowledgement.cancelled { return .cancellationAcknowledged }
        }
        // False can mean the original job is already terminal. One matching
        // completed journal result is evidence; a header, 404 or partial status
        // is not. Never repost the original stdin request or start a polling loop.
        let receipt = try await connection.decode(RuntimeJobSnapshot.self, path: route, timeout: 5)
        guard receipt.executionID == executionID, receipt.state.isTerminal,
              receipt.completedAt != nil, receipt.result?.executionID == executionID else {
            throw MCPError.runtimeUnavailable("The original Host operation has no matching terminal receipt.")
        }
        return .terminalReceipt
    }

    private func sendManagedFrame(_ data: Data, entry: ManagedRequest) async throws {
        var entered = false
        var operationID: UUID?
        do {
            // The pinned Client calls transport.send only AFTER registering its
            // pending handler. A recorded earlier cancellation therefore throws
            // through the SDK's original conditional remove/resume failure path.
            try entry.ticket.observeRegistration()
            guard !entry.closed else { throw CancellationError() }
            try entry.ticket.checkBeforeSubmission()
            if let requestCheckpoint {
                await requestCheckpoint(entry.ticket.requestID, .registered)
            }
            guard !entry.closed, state == .connected else { throw CancellationError() }
            try entry.ticket.beginSubmission()
            entered = true
            if let requestCheckpoint {
                await requestCheckpoint(entry.ticket.requestID, .submissionEntered)
            }
            guard !entry.closed else { throw CancellationError() }
            let id = UUID()
            operationID = id
            try await forwardOriginalFrame(data, executionID: id)
            finishSubmission(entry, result: .success(true), entered: entered)
        } catch {
            guard let operationID else {
                finishSubmission(entry, result: .success(false), entered: entered)
                throw error
            }
            let connection = connection
            let reason = RuntimeUserOperation.current?.snapshot.reason
            let confirmation = await Task.detached { () -> Result<SubmissionEvidence, Error> in
                do {
                    return .success(try await Self.confirmSubmissionOrdering(
                        connection: connection, executionID: operationID, interruptionReason: reason))
                } catch { return .failure(error) }
            }.value
            switch confirmation {
            case .success:
                // The original operation either cannot start, has already entered
                // stdinTail, or has a matching terminal journal result.
                finishSubmission(entry, result: .success(true), entered: entered)
                throw error
            case .failure(let confirmationError):
                let unresolved = SubmissionOrderingError(executionID: operationID,
                    originalError: error, confirmationError: confirmationError)
                logger.error("MCP Host request/cancellation ordering is unresolved; retain the original operation journal.",
                    metadata: ["executionID": .string(operationID.uuidString.lowercased())])
                // Local SDK cancellation remains settled. Its notification path
                // receives this explicit failure and cannot send an unordered frame.
                finishSubmission(entry, result: .failure(unresolved), entered: entered)
                throw unresolved
            }
        }
    }

    private func forwardOriginalFrame(_ data: Data, executionID id: UUID = UUID()) async throws {
        guard state == .connected else {
            throw MCPError.runtimeUnavailable("The server transport is disconnected.")
        }
        guard let generation else { throw MCPError.invalidHostResponse }
        if schemaObservationActive,
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           object["method"] as? String == "tools/list", let id = object["id"],
           let key = try? JSONSerialization.data(withJSONObject: ["id": id], options: [.sortedKeys]) {
            schemaRequestIDs.insert(key)
        }
        var framed = data
        framed.append(0x0A)
        let body = try JSONSerialization.data(withJSONObject: ["data": framed.base64EncodedString(),
            "generation": generation, "executionID": id.uuidString.lowercased(), "detached": true])
        let result = try await connection.performOperation(
            path: "/v1/servers/\(server.serverID.uuidString.lowercased())/stdin",
            id: id, body: body
        )
        guard result.executionID == id else { throw MCPError.invalidHostResponse }
    }

    func receive() -> AsyncThrowingStream<Data, Swift.Error> { messageStream }

    private func performConnect() async throws {
        let encoded = try JSONEncoder.mcp.encode(server)
        guard var configuration = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            throw MCPError.invalidHostResponse
        }
        configuration["executionID"] = startOperationID.uuidString.lowercased()
        configuration["detached"] = true
        let body = try JSONSerialization.data(withJSONObject: configuration)
        let result = try await connection.performOperation(
            path: "/v1/servers/\(server.serverID.uuidString.lowercased())/start",
            id: startOperationID, body: body
        )
        guard let value = result.value else { throw MCPError.invalidHostResponse }
        let identity = try JSONDecoder().decode(WorkerIdentity.self, from: JSONEncoder().encode(value))
        generation = identity.generation
        hostStarted = true
        guard state == .connecting else { throw CancellationError() }
        let request = connection.request(
            path: "/v1/servers/\(server.serverID.uuidString.lowercased())/events?generation=\(identity.generation)",
            timeout: 86_400
        )
        eventTask = Task { [weak self, request] in
            await self?.receiveEvents(request: request)
        }
        state = .connected
        connectTask = nil
    }

    private func performDisconnect() async {
        let closingIDs = Array(managedRequests.keys)
        closeManagedRequests()
        if let requestCheckpoint {
            for id in closingIDs { await requestCheckpoint(id, .disconnecting) }
        }
        discardSchemaObservation()
        let task = eventTask
        eventTask = nil
        task?.cancel()
        if let task { await task.value }

        // A cancelled observer may miss the successful startup receipt. Recover
        // its exact generation before cleanup, never stop a newer connection.
        if !hostStarted {
            let connection = connection, id = startOperationID
            let recovered = await Task.detached { () -> Int? in
                let route = "/v1/executions/\(id.uuidString.lowercased())"
                _ = try? await connection.data(path: route + "/cancel", method: "POST", body: Data("{}".utf8), timeout: 5)
                while let job = try? await connection.decode(RuntimeJobSnapshot.self, path: route, timeout: 5) {
                    if job.state.isTerminal {
                        guard let value = job.result?.value else { return nil }
                        return try? JSONDecoder().decode(WorkerIdentity.self, from: JSONEncoder().encode(value)).generation
                    }
                    // Completion may be hashing/publishing its receipt after
                    // startup succeeded. Drain it before generation cleanup.
                    try? await Task.sleep(for: .milliseconds(25))
                }
                return nil
            }.value
            if let recovered { generation = recovered; hostStarted = true }
        }
        if hostStarted, let generation {
            hostStarted = false
            let connection = connection, serverID = server.serverID
            // Cleanup must survive cancellation of the connecting owner.
            await Task.detached {
                _ = try? await connection.data(
                    path: "/v1/servers/\(serverID.uuidString.lowercased())/stop",
                    method: "POST",
                    body: try? JSONSerialization.data(withJSONObject: ["generation": generation]),
                    timeout: 10)
            }.value
        }
        finishContinuation()
        finishTerminationEvents()
        connectTask = nil
        // Keep the original disconnect task/state until its own requests and
        // cancellation deliveries drain. Other callers join this same cleanup.
        await drainManagedRequests()
        disconnectTask = nil
        state = .finished
    }

    private func receiveEvents(request: URLRequest) async {
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw MCPError.invalidHostResponse
            }
            for try await line in bytes.lines {
                if Task.isCancelled { break }
                guard let data = line.data(using: .utf8),
                      let event = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let channel = event["channel"] as? String else { continue }
                if channel == "stdout",
                   let encoded = event["data"] as? String,
                   let message = Data(base64Encoded: encoded) {
                    if let object = try? JSONSerialization.jsonObject(with: message) as? [String: Any],
                       let id = object["id"],
                       let key = try? JSONSerialization.data(withJSONObject: ["id": id], options: [.sortedKeys]),
                       schemaRequestIDs.remove(key) != nil {
                        do {
                            let schemas = try HanlinHostSchemaValidation.mcpToolSchemas(responseJSON: message)
                            for (name, schema) in schemas {
                                // A repeated name across pages is ambiguous, just as it is
                                // within one page. Never replace an earlier exact schema.
                                guard originalSchemas[name] == nil else {
                                    throw HanlinHostSchemaValidation.Failure.invalidArguments
                                }
                                originalSchemas[name] = schema
                            }
                        } catch {
                            // Still deliver the response to the original SDK so its request
                            // completes, then fail this catalog observation explicitly.
                            schemaObservationError = schemaObservationError ?? SchemaObservationError.invalidResponse(underlying: error)
                        }
                    }
                    continuation.yield(message)
                } else if channel == "lifecycle",
                          let eventName = event["event"] as? String,
                          ["error", "exit", "failed", "stopped"].contains(eventName) {
                    reportUnexpectedTermination(
                        "The MCP Worker event stream reported \(eventName)."
                    )
                    return
                }
            }
            if !Task.isCancelled {
                reportUnexpectedTermination("The MCP Worker event stream ended unexpectedly.")
            }
        } catch is CancellationError {
            // The owner finishes the continuation after the host stop completes.
        } catch let error as URLError where error.code == .cancelled {
            // The owner finishes the continuation after the host stop completes.
        } catch {
            reportUnexpectedTermination(error.localizedDescription, error: error)
        }
    }

    private func finishContinuation(throwing error: Error? = nil) {
        guard !continuationFinished else { return }
        continuationFinished = true
        if let error { continuation.finish(throwing: error) }
        else { continuation.finish() }
    }

    private func reportUnexpectedTermination(_ message: String, error: Error? = nil) {
        guard state == .connected, !terminationFinished else { return }
        closeManagedRequests()
        terminationFinished = true
        terminationContinuation.yield(MCPTransportTermination(message: message))
        terminationContinuation.finish()
        finishContinuation(throwing: error)
    }

    private func finishTerminationEvents() {
        guard !terminationFinished else { return }
        terminationFinished = true
        terminationContinuation.finish()
    }

    private struct WorkerIdentity: Decodable { let generation: Int }
}
