import Foundation
import MCP
import Testing
import HanlinAgentCore
import HanlinExternalBridge
@testable import AI_Hanlin

@MainActor
@Suite("Original MCP client over authenticated HTTPS", .timeLimit(.minutes(1)))
struct MCPRemoteHTTPTransportTests {
    @Test(arguments: [false, true])
    func originalClientDiscoversExactSchemasAndPreservesToolsResourcesAndPrompts(_ sse: Bool) async throws {
        try await withRemoteFixture(mode: sse ? .sse : .normal) { f in
            let tools = try await f.session.connect()
            #expect(tools.map(\.originalName) == ["remote_echo"])
            let tool = try #require(tools.first)
            #expect(tool.originalInputSchemaVerified == true)
            let validator = try HanlinHostSchemaValidation(schemaJSON: tool.inputSchemaJSON)
            try validator.validate(argumentsJSON: Data(#"{"text":"ok","number":1.234567890123456789}"#.utf8))
            #expect(throws: HanlinHostSchemaValidation.Failure.invalidArguments) {
                try validator.validate(argumentsJSON: Data(#"{"text":"ok","number":1.2345678901234567}"#.utf8))
            }
            let output = try await f.session.call(name: "remote_echo", argumentsJSON: #"{"text":"שלום"}"#)
            #expect(!output.isError)
            #expect(output.structuredContent != nil)
            let resources = try await f.session.resources(cursor: nil)
            #expect(resources.resources.first?.uri == "fixture://document")
            let content = try await f.session.readResource(uri: "fixture://document")
            #expect(content.contents.first?.text == "Original remote content")
            let prompts = try await f.session.prompts(cursor: nil)
            #expect(prompts.prompts.first?.name == "remote_prompt")
            let prompt = try await f.session.prompt(name: "remote_prompt", arguments: ["topic": "authorized"])
            #expect(prompt.messages.count == 1)
            let packets = await f.peer.recorded()
            #expect(packets.allSatisfy { $0.request.url == f.endpoint })
            #expect(packets.allSatisfy { $0.request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token" })
            #expect(packets.allSatisfy { $0.request.value(forHTTPHeaderField: "MCP-Protocol-Version") == "2025-11-25" })
            #expect(packets.allSatisfy { !String(decoding: $0.body, as: UTF8.self).contains("fixture-token") })
            #expect(await f.credentials.requestedResources().allSatisfy { $0 == f.endpoint })
            #expect(await f.peer.count("tools/call") == 1)
        }
    }

    @Test(arguments: ["unauthorized", "forbidden", "redirect", "foreignResponse",
                      "oversized", "duplicateKeys", "wrongVersion", "mismatchedID",
                      "duplicateResponse", "bothResultAndError", "missingResultAndError", "nullError", "incompleteSSE"])
    func failedAdmissionNeverReplaysOrStartsInteractiveAuthorization(_ value: String) async throws {
        let mode = try #require(RemotePeer.Mode(rawValue: value))
        try await withRemoteFixture(mode: mode) { f in
            do {
                _ = try await f.session.connect()
                Issue.record("An invalid remote handshake was accepted.")
            } catch {
                #expect(await f.session.tools.isEmpty)
            }
            #expect(await f.peer.count("initialize") == 1)
            #expect(await f.peer.count("tools/list") == 0)
            #expect(await f.credentials.requestedResources().count == 1)
        }
    }

    @Test func revocationFailsBeforeTheNextHTTPRequest() async throws {
        try await withRemoteFixture { f in
            _ = try await f.session.connect()
            await f.credentials.revoke()
            do {
                _ = try await f.session.call(name: "remote_echo", argumentsJSON: #"{"text":"denied"}"#)
                Issue.record("A revoked credential reached the remote tool.")
            } catch {}
            #expect(await f.peer.count("tools/call") == 0)
        }
    }

    @Test func disconnectDuringCredentialResolutionPreventsLaterSubmission() async throws {
        let gate = RemoteCheckpointGate()
        try await withRemoteFixture { f in
            await f.credentials.pauseNextLookup(gate)
            try await f.transport.connect()
            let sending = Task { try await f.transport.send(Data(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#.utf8)) }
            await gate.waitUntilEntered()
            await f.transport.disconnect()
            await gate.release()
            do { try await sending.value; Issue.record("A stale transport submitted after credential resolution.") }
            catch is CancellationError {}
            #expect(await f.peer.recorded().isEmpty)
        }
    }

    @Test func cancellationBeforeDeferredRegistrationNeverSubmitsTheTool() async throws {
        let gate = RemoteCheckpointGate()
        try await withRemoteFixture(checkpoint: { _, stage in
            if case .registered = stage { await gate.pause() }
        }) { f in
            _ = try await f.session.connect()
            let operation = Task { try await f.session.call(name: "remote_echo", argumentsJSON: #"{"text":"cancelled"}"#) }
            await gate.waitUntilEntered()
            operation.cancel()
            await gate.release()
            do { _ = try await operation.value; Issue.record("A cancelled tool returned successful content.") }
            catch is CancellationError {}
            await f.session.disconnect()
            #expect(await f.peer.count("tools/call") == 0)
            #expect(await f.transport.managedRequestCount == 0)
        }
    }

    @Test func cancellationAfterSubmissionUsesOriginalIDAndDoesNotReplayOrPublishLateContent() async throws {
        try await withRemoteFixture(mode: .holdCall) { f in
            _ = try await f.session.connect()
            let operation = Task { try await f.session.call(name: "remote_echo", argumentsJSON: #"{"text":"one effect"}"#) }
            await f.peer.waitFor("tools/call")
            operation.cancel()
            await f.peer.waitFor("notifications/cancelled")
            await f.peer.releaseCall()
            do { _ = try await operation.value; Issue.record("Late cancelled content escaped the original client.") }
            catch is CancellationError {}
            await f.session.disconnect()
            let packets = await f.peer.recorded()
            let original = try #require(packets.first { $0.method == "tools/call" })
            let cancellation = try #require(packets.first { $0.method == "notifications/cancelled" })
            let originalObject = try JSONSerialization.jsonObject(with: original.body) as? [String: Any]
            let cancellationObject = try JSONSerialization.jsonObject(with: cancellation.body) as? [String: Any]
            let requestedID = try JSONSerialization.data(withJSONObject: #require(originalObject?["id"]), options: [.fragmentsAllowed])
            let cancelledID = try JSONSerialization.data(withJSONObject: #require((cancellationObject?["params"] as? [String: Any])?["requestId"]), options: [.fragmentsAllowed])
            #expect(requestedID == cancelledID)
            #expect(await f.peer.count("tools/call") == 1)
            #expect(await f.peer.count("notifications/cancelled") == 1)
            #expect(await f.transport.managedRequestCount == 0)
        }
    }

    @Test func SSEFramingHandlesByteBoundariesAndRejectsIncompleteOrExcessiveEvents() throws {
        var framing = MCPRemoteHTTPFraming(mode: .eventStream)
        let source = Data("\u{feff}: keepalive\r\nevent: message\r\ndata: {\"text\":\"שלום\",\r\ndata: \"value\":1}\r\n\r\n".utf8)
        var frames: [Data] = []
        for byte in source { frames += try framing.append(Data([byte])) }
        frames += try framing.finish()
        #expect(frames.count == 1)
        let object = try JSONSerialization.jsonObject(with: #require(frames.first)) as? [String: Any]
        #expect(object?["text"] as? String == "שלום")
        var incomplete = MCPRemoteHTTPFraming(mode: .eventStream)
        _ = try incomplete.append(Data("data: {}\n".utf8))
        #expect(throws: MCPRemoteTransportError.invalidResponse) { _ = try incomplete.finish() }
        var excessive = MCPRemoteHTTPFraming(mode: .json)
        #expect(throws: MCPRemoteTransportError.responseTooLarge) {
            _ = try excessive.append(Data(repeating: 32, count: MCPRemoteHTTPFraming.maximumBytes + 1))
        }
    }

    @Test(arguments: ["http://example.invalid/mcp", "https://user@example.invalid/mcp",
                      "https://example.invalid/mcp?token=forbidden", "https://example.invalid/mcp#fragment"])
    func unsafeEndpointFailsBeforeCredentialsOrNetwork(_ value: String) throws {
        let endpoint = try #require(URL(string: value))
        #expect(throws: MCPRemoteTransportError.invalidEndpoint) {
            _ = try MCPRemoteHTTPTransport(serverID: UUID(), endpoint: endpoint, credentials: RemoteTestCredentials())
        }
    }
}

private struct RemotePacket: Sendable {
    let request: URLRequest
    let body: Data
    let method: String
}

private actor RemoteTestCredentials: HanlinBridgeCredentialProvider {
    private var resources: [URL] = []
    private var revoked = false
    private var gate: RemoteCheckpointGate?
    func accessToken(for resource: URL) async throws -> String {
        resources.append(resource)
        if let gate { self.gate = nil; await gate.pause() }
        guard !revoked else { throw MCPRemoteTransportError.unauthenticated }
        return "fixture-token"
    }
    func revoke() { revoked = true }
    func pauseNextLookup(_ gate: RemoteCheckpointGate) { self.gate = gate }
    func requestedResources() -> [URL] { resources }
}

private actor RemoteCheckpointGate {
    private var entered = false
    private var released = false
    private var entries: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<Void, Never>?
    func pause() async {
        entered = true
        for entry in entries { entry.resume() }
        entries.removeAll()
        guard !released else { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func waitUntilEntered() async {
        guard !entered else { return }
        await withCheckedContinuation { entries.append($0) }
    }
    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

private final class RemoteTestExchange: MCPRemoteHTTPExchanging, @unchecked Sendable {
    let events: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>
    private let continuation: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.Continuation
    private let peer: RemotePeer
    init(peer: RemotePeer) {
        self.peer = peer
        let (events, continuation) = AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.makeStream()
        self.events = events
        self.continuation = continuation
    }
    func start(request: URLRequest, body: Data) {
        Task { await peer.accept(request: request, body: body, exchange: self) }
    }
    func cancel() { continuation.finish(throwing: CancellationError()) }
    func respond(status: Int, endpoint: URL, body: Data, type: String = "application/json") {
        continuation.yield(.response(.init(status: status, url: endpoint, contentType: type,
                                          sessionID: nil, expectedLength: -1)))
        if !body.isEmpty { continuation.yield(.bytes(body)) }
        continuation.finish()
    }
}

private actor RemotePeer {
    enum Mode: String, Sendable {
        case normal, sse, unauthorized, forbidden, redirect, foreignResponse, oversized, duplicateKeys, wrongVersion, holdCall
        case mismatchedID, duplicateResponse, bothResultAndError, missingResultAndError, nullError, incompleteSSE
    }
    private let mode: Mode
    private var packets: [RemotePacket] = []
    private var arrivals: [String: [CheckedContinuation<Void, Never>]] = [:]
    private let callGate = RemoteCheckpointGate()
    init(mode: Mode) { self.mode = mode }
    nonisolated func exchange() -> RemoteTestExchange { RemoteTestExchange(peer: self) }
    func recorded() -> [RemotePacket] { packets }
    func count(_ method: String) -> Int { packets.filter { $0.method == method }.count }
    func waitFor(_ method: String) async {
        guard !packets.contains(where: { $0.method == method }) else { return }
        await withCheckedContinuation { arrivals[method, default: []].append($0) }
    }
    func releaseCall() async { await callGate.release() }

    func accept(request: URLRequest, body: Data, exchange: RemoteTestExchange) async {
        do {
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let method = try #require(object["method"] as? String)
            let endpoint = try #require(request.url)
            packets.append(.init(request: request, body: body, method: method))
            for waiter in arrivals.removeValue(forKey: method) ?? [] { waiter.resume() }
            if mode == .holdCall, method == "tools/call" { await callGate.pause() }
            if mode == .unauthorized || mode == .forbidden || mode == .redirect {
                let status = mode == .unauthorized ? 401 : (mode == .forbidden ? 403 : 302)
                exchange.respond(status: status, endpoint: endpoint, body: Data())
                return
            }
            guard let id = object["id"] else {
                exchange.respond(status: 202, endpoint: endpoint, body: Data())
                return
            }
            let idJSON = String(decoding: try JSONSerialization.data(withJSONObject: id, options: [.fragmentsAllowed]), as: UTF8.self)
            let result: String
            switch method {
            case "initialize":
                let version = mode == .wrongVersion ? "2026-07-28" : "2025-11-25"
                result = #"{"protocolVersion":"VERSION","capabilities":{"tools":{},"resources":{},"prompts":{}},"serverInfo":{"name":"controlled-peer","version":"1"}}"#
                    .replacingOccurrences(of: "VERSION", with: version)
            case "tools/list":
                result = #"{"tools":[{"name":"remote_echo","description":"Original remote tool","inputSchema":{"type":"object","properties":{"text":{"type":"string"},"number":{"const":1.234567890123456789}},"required":["text"],"additionalProperties":false},"annotations":{"readOnlyHint":true}}]}"#
            case "tools/call": result = #"{"content":[{"type":"text","text":"Authorized remote result"}],"structuredContent":{"verified":true},"isError":false}"#
            case "resources/list": result = #"{"resources":[{"uri":"fixture://document","name":"Original remote resource"}]}"#
            case "resources/read": result = #"{"contents":[{"uri":"fixture://document","mimeType":"text/plain","text":"Original remote content"}]}"#
            case "prompts/list": result = #"{"prompts":[{"name":"remote_prompt","description":"Original remote prompt"}]}"#
            case "prompts/get": result = #"{"messages":[{"role":"user","content":{"type":"text","text":"Original remote prompt"}}]}"#
            default: result = "{}"
            }
            var response = "{\"jsonrpc\":\"2.0\",\"id\":" + idJSON + ",\"result\":" + result + "}"
            if mode == .mismatchedID { response = response.replacingOccurrences(of: "\"id\":" + idJSON, with: "\"id\":\"wrong-request\"") }
            if mode == .bothResultAndError { response.removeLast(); response += ",\"error\":{\"code\":-32603,\"message\":\"Fixture\"}}" }
            if mode == .missingResultAndError { response = "{\"jsonrpc\":\"2.0\",\"id\":" + idJSON + "}" }
            if mode == .nullError { response = "{\"jsonrpc\":\"2.0\",\"id\":" + idJSON + ",\"error\":null}" }
            let bytes: Data
            if mode == .oversized { bytes = Data(repeating: 32, count: MCPRemoteHTTPFraming.maximumBytes + 1) }
            else if mode == .duplicateKeys { bytes = Data(response.replacingOccurrences(of: "\"jsonrpc\":\"2.0\"", with: "\"jsonrpc\":\"2.0\",\"jsonrpc\":\"2.0\"").utf8) }
            else if mode == .sse { bytes = Data(("event: message\r\ndata: " + response + "\r\n\r\n").utf8) }
            else if mode == .duplicateResponse { bytes = Data(("data: " + response + "\n\ndata: " + response + "\n\n").utf8) }
            else if mode == .incompleteSSE { bytes = Data(("data: " + response + "\n").utf8) }
            else { bytes = Data(response.utf8) }
            let replyURL = mode == .foreignResponse ? URL(string: "https://foreign.invalid/mcp")! : endpoint
            exchange.respond(status: 200, endpoint: replyURL, body: bytes,
                             type: [.sse, .duplicateResponse, .incompleteSSE].contains(mode) ? "text/event-stream" : "application/json")
        } catch {
            Issue.record("The controlled remote peer could not decode its fixture request.")
            exchange.cancel()
        }
    }
}

@MainActor
private struct RemoteFixture {
    let endpoint = URL(string: "https://gateway.example.invalid/mcp")!
    let peer: RemotePeer
    let credentials = RemoteTestCredentials()
    let transport: MCPRemoteHTTPTransport
    let session: MCPClientSession

    init(mode: RemotePeer.Mode, checkpoint: (@Sendable (MCP.ID, MCPRemoteHTTPTransport.RequestCheckpoint) async -> Void)?) throws {
        let peer = RemotePeer(mode: mode)
        self.peer = peer
        let server = MCPServerDescriptor(id: UUID(), slug: "remote-fixture", displayName: "Remote fixture",
            packageName: "controlled-test-fixture", resolvedVersion: "1", entryPoint: "/unused-test-fixture",
            packageRoot: "/unused-test-fixture", compatibility: .pendingProbe)
        transport = try MCPRemoteHTTPTransport(serverID: server.id, endpoint: endpoint, credentials: credentials,
            exchangeFactory: { peer.exchange() }, requestCheckpoint: checkpoint)
        session = MCPClientSession(server: server, transport: transport)
    }
    func close() async {
        await peer.releaseCall()
        await session.disconnect()
    }
}

@MainActor
private func withRemoteFixture(mode: RemotePeer.Mode = .normal,
    checkpoint: (@Sendable (MCP.ID, MCPRemoteHTTPTransport.RequestCheckpoint) async -> Void)? = nil,
    body: @MainActor (RemoteFixture) async throws -> Void) async throws {
    let fixture = try RemoteFixture(mode: mode, checkpoint: checkpoint)
    do { try await body(fixture) }
    catch { await fixture.close(); throw error }
    await fixture.close()
}
