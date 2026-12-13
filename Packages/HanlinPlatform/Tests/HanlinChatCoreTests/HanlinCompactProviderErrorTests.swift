import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinCompactProviderErrorTests {
    @Test(arguments: ["\n\n", "\r\n\r\n", ""])
    func prebuiltStreamRejectsProviderErrorAfterHTTP200(_ ending: String) async throws {
        let message = "Overloaded — שירות🙂"
        let errorLine = try Self.dataLine([
            "type": "error",
            "error": ["type": "overloaded_error", "message": message]
        ], ending: ending)
        let wire = Data("event: error\n".utf8) + errorLine
        let fixture = CompactErrorFixture(bytes: wire, bytewise: true)
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let trace = CompactErrorTrace()
        let engine = Self.engine()
        let stream = await engine.stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint),
            transportObserver: { trace.append($0) })
        let result = await Self.collect(stream)

        let failure = try #require(result.error as? HanlinAnthropicStreamError)
        #expect(failure.providerErrorType == "overloaded_error")
        #expect(failure.providerMessage == message)
        #expect(failure.errorDescription == message)
        #expect(result.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(result.events.compactMap(\.responseMetadata).map(\.providerRequestID) == ["synthetic-request"])
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(result.events.compactMap(\.content).isEmpty)
        #expect(fixture.requests.count == 1)
        let consumed = ending.isEmpty ? wire : Data(wire.dropLast(ending == "\n\n" ? 1 : 2))
        try Self.assertFailureTrace(trace, bytes: consumed)
    }

    @Test(arguments: ["anthropic", "ANTHROPIC"])
    func partialDeltasAndUsageSurviveButLateTailDoesNot(_ apiType: String) async throws {
        let partial = "שלום🙂"
        let reasoning = "בדיקה جزئية"
        var prefix = try Self.dataLine([
            "type": "message_start",
            "message": ["usage": ["input_tokens": 7, "output_tokens": 2]]
        ])
        prefix += try Self.dataLine([
            "type": "content_block_delta",
            "delta": ["type": "text_delta", "text": partial]
        ])
        prefix += try Self.dataLine([
            "type": "content_block_delta",
            "delta": ["type": "thinking_delta", "thinking": reasoning]
        ])
        prefix += try Self.dataLine([
            "type": "error",
            "error": ["type": "api_error", "message": "Synthetic upstream failure"]
        ], ending: "\n")
        var tail = try Self.dataLine([
            "type": "content_block_delta",
            "delta": ["type": "text_delta", "text": "late text"]
        ])
        tail += try Self.dataLine([
            "type": "content_block_start", "index": 0,
            "content_block": ["type": "tool_use", "id": "late-tool", "name": "must_not_run"]
        ])
        tail += try Self.dataLine([
            "type": "message_delta", "delta": ["stop_reason": "end_turn"],
            "usage": ["output_tokens": 999]
        ])
        tail += try Self.dataLine(["type": "message_stop"])
        let fixture = CompactErrorFixture(bytes: prefix + tail)
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let trace = CompactErrorTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: apiType),
            transportObserver: { trace.append($0) })
        let result = await Self.collect(stream)

        let failure = try #require(result.error as? HanlinAnthropicStreamError)
        #expect(failure.providerErrorType == "api_error")
        #expect(result.events.compactMap(\.content).joined() == partial)
        #expect(result.events.compactMap(\.reasoning).joined() == reasoning)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 7 && usage.outputTokens == 2)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil && $0.toolCalls == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertFailureTrace(trace, bytes: prefix)
    }

    @Test
    func publicMessageEntryBuildsOriginalAnthropicRequestAndFailsOnce() async throws {
        let fixture = CompactErrorFixture(bytes: try Self.dataLine([
            "type": "error",
            "error": ["type": "overloaded_error", "message": "Synthetic overload"]
        ]))
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let stream = try await Self.engine().stream(messages: [.user("Synthetic request")],
            configuration: Self.model(endpoint))
        let result = await Self.collect(stream)
        #expect(result.error is HanlinAnthropicStreamError)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let requests = fixture.requests
        try #require(requests.count == 1)
        let request = requests[0].request
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "synthetic-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        let data = try #require(requests[0].body)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "synthetic-anthropic")
        #expect(body["stream"] as? Bool == true)
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 1 && messages.first?["role"] as? String == "user")
        #expect(messages.first?["content"] as? String == "Synthetic request")
    }

    enum MissingDetail: String, CaseIterable, Sendable {
        case missing, null, string, wrongTypes, blankStrings
    }

    @Test(arguments: MissingDetail.allCases)
    func explicitErrorEnvelopeCannotBecomeNormalEOF(_ detail: MissingDetail) async throws {
        var object: [String: Any] = ["type": "error"]
        switch detail {
        case .missing: break
        case .null: object["error"] = NSNull()
        case .string: object["error"] = "not an object"
        case .wrongTypes: object["error"] = ["type": 7, "message": false]
        case .blankStrings: object["error"] = ["type": "", "message": " \t"]
        }
        let fixture = CompactErrorFixture(bytes: try Self.dataLine(object, ending: ""))
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(
            request: URLRequest(url: endpoint), configuration: Self.model(endpoint)))
        let failure = try #require(result.error as? HanlinAnthropicStreamError)
        #expect(failure.providerErrorType == (detail == .blankStrings ? "" : nil))
        #expect(failure.providerMessage == (detail == .blankStrings ? " \t" : nil))
        #expect(failure.errorDescription == "Anthropic reported a streaming error.")
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
    }

    enum OrdinaryData: String, CaseIterable, Sendable {
        case literalErrorText, nestedErrorObject, unrelatedEventType
    }

    @Test(arguments: OrdinaryData.allCases)
    func ordinaryDataIsNotMisclassifiedAsAProviderError(_ data: OrdinaryData) async throws {
        let content = #"literal {"type":"error","error":{"message":"quoted"}} text"#
        var object: [String: Any] = [
            "type": "content_block_delta",
            "delta": ["type": "text_delta", "text": content]
        ]
        var prefix = Data()
        switch data {
        case .literalErrorText: break
        case .nestedErrorObject:
            object["extra"] = ["type": "error", "error": ["message": "nested"]]
        case .unrelatedEventType:
            prefix = try Self.dataLine(["type": "ping", "error": ["message": "unrelated"]])
        }
        let wire = prefix + (try Self.dataLine(object)) + (try Self.dataLine(["type": "message_stop"]))
        let fixture = CompactErrorFixture(bytes: wire)
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let trace = CompactErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))
        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == content)
        #expect(result.events.filter(\.isDone).count == 1)
        let facts = trace.facts()
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] == nil)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func normalEOFDoesNotInventAProviderCompletion() async throws {
        let wire = try Self.dataLine([
            "type": "content_block_delta",
            "delta": ["type": "text_delta", "text": "partial normal EOF"]
        ], ending: "")
        let fixture = CompactErrorFixture(bytes: wire, bytewise: true)
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let trace = CompactErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))
        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == "partial normal EOF")
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let facts = trace.facts()
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] == nil && facts.bytes == wire)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func cancellingSuspendedStreamPreservesPartialTextAndOwnedTermination() async throws {
        let wire = try Self.dataLine([
            "type": "content_block_delta",
            "delta": ["type": "text_delta", "text": "before cancellation"]
        ])
        let fixture = CompactErrorFixture(bytes: wire, suspended: true)
        let endpoint = CompactErrorProtocol.register(fixture)
        defer { CompactErrorProtocol.remove(endpoint) }
        let trace = CompactErrorTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        let (visible, visibility) = AsyncStream<Void>.makeStream()
        let consumer = Task {
            defer { visibility.finish() }
            var events: [HanlinChatStreamEvent] = []
            do {
                for try await event in stream {
                    events.append(event)
                    if event.content == "before cancellation" {
                        visibility.yield(())
                    }
                }
                return CompactErrorOutcome(events: events, error: nil, cancelled: Task.isCancelled)
            } catch {
                return CompactErrorOutcome(events: events, error: error, cancelled: Task.isCancelled)
            }
        }
        defer { consumer.cancel() }
        var observedPartial = false
        for await _ in visible { observedPartial = true; break }
        consumer.cancel()
        let result = await consumer.value
        let transportEnded = await trace.waitForEnd()
        let requestStopped = await fixture.waitForStop()
        if !transportEnded || !requestStopped {
            // Failure cleanup only: never satisfy the cancellation assertions
            // by injecting the fixture's own terminal error.
            fixture.failHeldRequest()
            _ = await trace.waitForEnd()
        }
        try #require(observedPartial)
        #expect(transportEnded && requestStopped)
        #expect(result.cancelled)
        #expect(!(result.error is HanlinAnthropicStreamError))
        #expect(result.events.compactMap(\.content).joined() == "before cancellation")
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let facts = trace.facts()
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] != nil)
        #expect(fixture.requests.count == 1 && fixture.stopCount == 1)
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [CompactErrorProtocol.self]
        return HanlinChatEngine(sessionConfiguration: session)
    }

    private static func model(_ endpoint: URL, apiType: String = "anthropic") -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "synthetic-anthropic", company: "Anthropic",
            apiType: apiType, endpoint: endpoint, apiKey: "synthetic-key")
    }

    private static func dataLine(_ object: [String: Any], ending: String = "\n\n") throws -> Data {
        Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            + Data(ending.utf8)
    }

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> CompactErrorOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return CompactErrorOutcome(events: events, error: nil, cancelled: Task.isCancelled)
        } catch {
            return CompactErrorOutcome(events: events, error: error, cancelled: Task.isCancelled)
        }
    }

    private static func assertFailureTrace(_ trace: CompactErrorTrace, bytes: Data) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] != nil)
        #expect(facts.bytes == bytes)
    }
}

private struct CompactErrorOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
    let cancelled: Bool
}

private final class CompactErrorTrace: Sendable {
    struct Facts: Sendable {
        var requests = 0
        var responses = 0
        var identities = Set<UUID>()
        var bytes = Data()
        var ends: [String?] = []
    }
    private let storage = Mutex(Facts())

    func append(_ event: HanlinChatTransportEvent) {
        storage.withLock { facts in
            switch event {
            case .request(let id, _):
                facts.requests += 1; facts.identities.insert(id)
            case .response(let id, _):
                facts.responses += 1; facts.identities.insert(id)
            case .bytes(let id, let bytes):
                facts.identities.insert(id); facts.bytes.append(bytes)
            case .end(let id, let error):
                facts.identities.insert(id); facts.ends.append(error)
            }
        }
    }

    func facts() -> Facts { storage.withLock { $0 } }

    // Join cleanup independently of a cancelled test task, as the original
    // transport fixtures do, while retaining a finite failure bound.
    func waitForEnd() async -> Bool {
        await Task.detached { [self] in
            for _ in 0..<500 {
                if !facts().ends.isEmpty { return true }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return false
        }.value
    }
}

private struct CompactErrorRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class CompactErrorFixture: Sendable {
    private struct State: Sendable {
        var requests: [CompactErrorRequest] = []
        var stops = 0
        var failHeldRequest: (@Sendable () -> Void)?
    }
    let chunks: [Data]
    let suspended: Bool
    private let storage = Mutex(State())

    init(bytes: Data, bytewise: Bool = false, suspended: Bool = false) {
        chunks = bytewise ? bytes.map { Data([$0]) } : [bytes]
        self.suspended = suspended
    }

    func record(_ request: URLRequest, failHeldRequest: @escaping @Sendable () -> Void) throws {
        let body: Data?
        if let data = request.httpBody {
            body = data
        } else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1_024)
            while true {
                let count = stream.read(&buffer, maxLength: 1_024)
                guard count >= 0 else { throw stream.streamError ?? URLError(.cannotDecodeContentData) }
                if count == 0 { break }
                guard data.count + count <= 65_536 else { throw URLError(.dataLengthExceedsMaximum) }
                data.append(contentsOf: buffer.prefix(count))
            }
            body = data
        } else {
            body = nil
        }
        storage.withLock {
            $0.requests.append(CompactErrorRequest(request: request, body: body))
            $0.failHeldRequest = failHeldRequest
        }
    }
    var requests: [CompactErrorRequest] { storage.withLock { $0.requests } }
    var stopCount: Int { storage.withLock { $0.stops } }
    func stop() {
        storage.withLock { $0.stops += 1; $0.failHeldRequest = nil }
    }
    func failHeldRequest() {
        let failure = storage.withLock { state in
            let failure = state.failHeldRequest
            state.failHeldRequest = nil
            return failure
        }
        failure?()
    }
    func waitForStop() async -> Bool {
        await Task.detached { [self] in
            for _ in 0..<500 {
                if stopCount > 0 { return true }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return false
        }.value
    }
}

private final class CompactErrorProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: CompactErrorFixture]>([:])

    static func register(_ fixture: CompactErrorFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".compact-provider-error.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        fixtures.withLock { _ = $0.removeValue(forKey: host) }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".compact-provider-error.invalid") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host,
              let fixture = Self.fixtures.withLock({ $0[host] }),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream", "request-id": "synthetic-request"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            try fixture.record(request) { [weak self] in
                guard let self else { return }
                self.client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            }
        } catch { client?.urlProtocol(self, didFailWithError: error); return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for data in fixture.chunks { client?.urlProtocol(self, didLoad: data) }
        if !fixture.suspended { client?.urlProtocolDidFinishLoading(self) }
    }

    override func stopLoading() {
        guard let host = request.url?.host else { return }
        Self.fixtures.withLock { $0[host] }?.stop()
    }
}
