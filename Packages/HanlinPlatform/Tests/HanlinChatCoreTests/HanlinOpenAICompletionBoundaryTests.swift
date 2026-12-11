import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinOpenAICompletionBoundaryTests {
    private static let answer = "Visible answer — שלום🙂"
    private static let reasoning = "Synthetic reasoning"
    private static let doneLine = Data("data: [DONE]\n".utf8)
    private static var usage: [String: Any] { [
        "prompt_tokens": 17, "completion_tokens": 5, "total_tokens": 22,
        "prompt_tokens_details": ["cached_tokens": 4, "cache_write_tokens": 2],
        "completion_tokens_details": ["reasoning_tokens": 3]
    ] }

    @Test(arguments: ["stop", "length", "tool_calls"])
    func usageTrailerIsDeliveredBeforeTheWireTerminal(_ finishReason: String) async throws {
        var delta: [String: Any] = ["content": Self.answer, "reasoning_content": Self.reasoning]
        if finishReason == "tool_calls" {
            delta["tool_calls"] = [["index": 0, "id": "synthetic-call", "type": "function",
                "function": ["name": "synthetic_lookup", "arguments": "{\"item\":1}"]]]
        }
        let prefix = try Self.dataLine([
            "choices": [["index": 0, "delta": delta, "finish_reason": finishReason]],
            "usage": NSNull()
        ]) + Self.usageLine()
        let consumed = prefix + Self.doneLine
        let wire = consumed + Data("\ndata: {\"choices\":[{\"delta\":{\"content\":\"unread tail\"}}]}\n\n".utf8)
        let fixture = OpenAICompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let configuration = Self.model(endpoint)
        let request = try HanlinChatRequestBuilder.buildOpenAIRequest(requestBody: [
            "model": "synthetic-openai", "stream": true,
            "stream_options": ["include_usage": true],
            "messages": [["role": "user", "content": "Synthetic request"]]
        ], configuration: configuration)
        let trace = OpenAICompletionTrace()
        let result = await Self.collect(await Self.engine().stream(request: request,
            configuration: configuration, transportObserver: { trace.append($0) }))

        #expect(result.error == nil)
        #expect(Data(result.events.compactMap(\.content).joined().utf8) == Data(Self.answer.utf8))
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        #expect(result.events.compactMap(\.finishReason) == [finishReason])
        #expect(result.events.filter(\.isDone).count == 1 && result.events.last?.isDone == true)
        let usageIndex = try #require(result.events.firstIndex { $0.tokenUsage != nil })
        let terminalIndex = try #require(result.events.firstIndex { $0.isDone })
        #expect(usageIndex < terminalIndex)
        try Self.assertUsage(try #require(result.events[usageIndex].tokenUsage))
        #expect(result.events.compactMap(\.tokenUsage).count == 1)
        if finishReason == "tool_calls" {
            let call = try #require(result.events.compactMap(\.toolCalls).flatMap { $0 }.first)
            #expect(call["id"] as? String == "synthetic-call")
            let function = try #require(call["function"] as? [String: Any])
            #expect(function["name"] as? String == "synthetic_lookup")
            #expect(function["arguments"] as? String == "{\"item\":1}")
        } else {
            #expect(result.events.compactMap(\.toolCalls).isEmpty)
        }
        try #require(fixture.requests.count == 1)
        let sent = fixture.requests[0]
        #expect(sent.request.httpMethod == "POST" && sent.request.url?.path == "/v1/chat/completions")
        let bodyData = try #require(sent.body)
        let body = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let options = try #require(body["stream_options"] as? [String: Any])
        #expect(body["stream"] as? Bool == true && options["include_usage"] as? Bool == true)
        #expect(fixture.completionCount == 0)
        try Self.assertTrace(trace, bytes: consumed, failed: false)
    }

    @Test(arguments: ["\n\n", ""])
    func normalEOFDrainsTheHeldStopAfterFinalUsage(_ ending: String) async throws {
        let wire = try Self.stopLine() + Self.usageLine(ending: ending)
        let fixture = OpenAICompletionFixture(bytes: wire)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let trace = OpenAICompletionTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.finishReason) == ["stop"])
        #expect(result.events.filter(\.isDone).count == 1 && result.events.last?.isDone == true)
        let usageIndex = try #require(result.events.firstIndex { $0.tokenUsage != nil })
        let doneIndex = try #require(result.events.firstIndex { $0.isDone })
        #expect(usageIndex < doneIndex)
        try Self.assertUsage(try #require(result.events[usageIndex].tokenUsage))
        #expect(fixture.requests.count == 1 && fixture.completionCount == 1)
        try Self.assertTrace(trace, bytes: wire, failed: false)
    }

    @Test
    func usageOnTheStopChunkIsPreservedWithoutCompletingEarly() async throws {
        let prefix = try Self.stopLine(usage: Self.usage)
        let fixture = OpenAICompletionFixture(bytes: prefix + Self.doneLine + Data("\n".utf8), holdOpen: true)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint)))

        #expect(result.error == nil)
        let event = try #require(result.events.first { $0.content == Self.answer })
        #expect(!event.isDone && event.finishReason == nil)
        try Self.assertUsage(try #require(event.tokenUsage))
        #expect(result.events.compactMap(\.tokenUsage).count == 1)
        #expect(result.events.compactMap(\.finishReason) == ["stop"])
        #expect(result.events.filter(\.isDone).count == 1 && result.events.last?.isDone == true)
        #expect(fixture.requests.count == 1 && fixture.completionCount == 0)
    }

    @Test
    func observedStopContentRemainsLiveUntilNormalEOF() async throws {
        let fixture = OpenAICompletionFixture(bytes: try Self.stopLine(ending: "\n"), holdOpen: true)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint), configuration: Self.model(endpoint))
        var events: [HanlinChatStreamEvent] = []
        var released = false
        for try await event in stream {
            events.append(event)
            if event.content == Self.answer && !released {
                #expect(!event.isDone && event.finishReason == nil)
                #expect(fixture.completionCount == 0)
                released = true
                fixture.complete()
            }
        }
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content).joined() == Self.answer)
        #expect(events.compactMap(\.reasoning).joined() == Self.reasoning)
        #expect(events.compactMap(\.finishReason) == ["stop"])
        #expect(events.filter(\.isDone).count == 1 && events.last?.isDone == true)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func aProviderErrorAfterStopSupersedesTheHeldCompletion() async throws {
        let prefix = try Self.stopLine(usage: Self.usage) + Self.dataLine([
            "error": ["code": "synthetic_failure", "type": "server_error", "message": "Synthetic trailer failure"],
            "choices": [["delta": ["content": "must not publish"], "finish_reason": "stop"]],
            "usage": ["total_tokens": 999]
        ], ending: "\n")
        let fixture = OpenAICompletionFixture(bytes: prefix + Self.doneLine)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let trace = OpenAICompletionTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        let error = try #require(result.error as? HanlinOpenAIStreamError)
        #expect(error.providerErrorCode == .string("synthetic_failure"))
        #expect(error.providerErrorType == "server_error" && error.providerMessage == "Synthetic trailer failure")
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        try Self.assertUsage(try #require(result.events.compactMap(\.tokenUsage).last))
        #expect(result.events.compactMap(\.tokenUsage).count == 1)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertTrace(trace, bytes: prefix, failed: true)
    }

    @Test
    func transportFailureAfterObservedStopRemainsAFailure() async throws {
        let wire = try Self.stopLine(ending: "\n")
        let fixture = OpenAICompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let trace = OpenAICompletionTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        var events: [HanlinChatStreamEvent] = []
        var released = false
        var failure: (any Error)?
        do {
            for try await event in stream {
                events.append(event)
                if event.content == Self.answer && !released {
                    #expect(!event.isDone && event.finishReason == nil)
                    released = true
                    fixture.complete(error: URLError(.networkConnectionLost))
                }
            }
        } catch { failure = error }
        let network = try #require(failure as? URLError)
        #expect(network.code == .networkConnectionLost)
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content).joined() == Self.answer)
        #expect(events.compactMap(\.reasoning).joined() == Self.reasoning)
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertTrace(trace, bytes: wire, failed: true)
    }

    @Test
    func consumerCancellationAfterObservedStopDoesNotPublishCompletion() async throws {
        let wire = try Self.stopLine(usage: Self.usage, ending: "\n")
        let fixture = OpenAICompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let trace = OpenAICompletionTrace()
        let (transportEnded, endContinuation) = AsyncStream<Bool>.makeStream()
        defer { endContinuation.finish() }
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { event in
                trace.append(event)
                if case .end = event { endContinuation.yield(true); endContinuation.finish() }
            })
        let consumer = Task { () -> OpenAICompletionOutcome in
            var events: [HanlinChatStreamEvent] = []
            do {
                for try await event in stream {
                    events.append(event)
                    if event.content == Self.answer {
                        #expect(!event.isDone && event.finishReason == nil)
                        #expect(fixture.completionCount == 0)
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
                return OpenAICompletionOutcome(events: events, error: nil)
            } catch { return OpenAICompletionOutcome(events: events, error: error) }
        }
        defer { consumer.cancel() }
        let result = await consumer.value
        #expect(consumer.isCancelled)
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        try Self.assertUsage(try #require(result.events.compactMap(\.tokenUsage).last))
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        if let error = result.error {
            var isCancellation = error is CancellationError
            if let chatError = error as? HanlinChatError, case .cancelled = chatError { isCancellation = true }
            if let networkError = error as? URLError, networkError.code == .cancelled { isCancellation = true }
            #expect(isCancellation)
        }
        var endIterator = transportEnded.makeAsyncIterator()
        try #require(await endIterator.next() == true)
        #expect(fixture.requests.count == 1 && fixture.completionCount == 0)
        try Self.assertTrace(trace, bytes: wire, failed: true)
    }

    @Test
    func repeatedStopBeforeUsageProducesOneCompletion() async throws {
        let prefix = try Self.stopLine() + Self.dataLine([
            "choices": [["index": 0, "delta": [:], "finish_reason": "stop"]]
        ]) + Self.usageLine()
        let fixture = OpenAICompletionFixture(bytes: prefix + Self.doneLine + Data("\n".utf8))
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint)))
        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.finishReason) == ["stop"])
        #expect(result.events.filter(\.isDone).count == 1 && result.events.last?.isDone == true)
        try Self.assertUsage(try #require(result.events.compactMap(\.tokenUsage).last))
        #expect(fixture.requests.count == 1)
    }

    @Test(arguments: ["openai", "UnlistedCompatible"])
    func originalChatCompletionsFamilyAlsoConsumesTheUsageTrailer(_ apiType: String) async throws {
        let wire = try Self.stopLine() + Self.usageLine() + Self.doneLine + Data("\n".utf8)
        let fixture = OpenAICompletionFixture(bytes: wire)
        let endpoint = OpenAICompletionProtocol.register(fixture)
        defer { OpenAICompletionProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: apiType)))
        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.finishReason) == ["stop"])
        #expect(result.events.filter(\.isDone).count == 1 && result.events.last?.isDone == true)
        try Self.assertUsage(try #require(result.events.compactMap(\.tokenUsage).last))
        #expect(fixture.requests.count == 1)
    }

    private static func stopLine(usage: [String: Any]? = nil, ending: String = "\n\n") throws -> Data {
        var object: [String: Any] = [
            "choices": [["index": 0, "delta": ["content": answer, "reasoning_content": reasoning], "finish_reason": "stop"]]
        ]
        if let usage { object["usage"] = usage }
        else { object["usage"] = NSNull() }
        return try dataLine(object, ending: ending)
    }

    private static func usageLine(ending: String = "\n\n") throws -> Data {
        try dataLine(["choices": [], "usage": usage], ending: ending)
    }

    private static func assertUsage(_ value: HanlinChatTokenUsage) throws {
        #expect(value.inputTokens == 17 && value.outputTokens == 5 && value.totalTokens == 22)
        #expect(value.reasoningTokens == 3 && value.cachedInputTokens == 4 && value.cacheWriteTokens == 2)
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [OpenAICompletionProtocol.self]
        return HanlinChatEngine(sessionConfiguration: session)
    }

    private static func model(_ endpoint: URL, apiType: String = "OpenAI") -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "synthetic-openai", company: "OpenRouter",
            apiType: apiType, endpoint: endpoint, apiKey: "synthetic-key")
    }

    private static func dataLine(_ object: [String: Any], ending: String = "\n\n") throws -> Data {
        Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            + Data(ending.utf8)
    }

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> OpenAICompletionOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return OpenAICompletionOutcome(events: events, error: nil)
        } catch { return OpenAICompletionOutcome(events: events, error: error) }
    }

    private static func assertTrace(_ trace: OpenAICompletionTrace, bytes: Data, failed: Bool) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect((facts.ends[0] != nil) == failed && facts.bytes == bytes)
    }
}

private struct OpenAICompletionOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class OpenAICompletionTrace: Sendable {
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
}

private struct OpenAICompletionRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class OpenAICompletionFixture: Sendable {
    let chunks: [Data]
    let holdOpen: Bool
    private let storage = Mutex<[OpenAICompletionRequest]>([])
    private let terminal = Mutex<(@Sendable ((any Error)?) -> Void)?>(nil)
    private let completions = Mutex(0)

    init(bytes: Data, bytewise: Bool = false, holdOpen: Bool = false) {
        chunks = bytewise ? bytes.map { Data([$0]) } : [bytes]
        self.holdOpen = holdOpen
    }

    func installTerminal(_ action: @escaping @Sendable ((any Error)?) -> Void) {
        terminal.withLock { $0 = action }
    }

    func complete(error: (any Error)? = nil) {
        let action = terminal.withLock { stored in
            let action = stored
            stored = nil
            return action
        }
        if let action {
            completions.withLock { $0 += 1 }
            action(error)
        }
    }

    func stop() { terminal.withLock { $0 = nil } }
    var completionCount: Int { completions.withLock { $0 } }

    func record(_ request: URLRequest) throws {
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
        storage.withLock { $0.append(OpenAICompletionRequest(request: request, body: body)) }
    }
    var requests: [OpenAICompletionRequest] { storage.withLock { $0 } }
}

private final class OpenAICompletionProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: OpenAICompletionFixture]>([:])

    static func register(_ fixture: OpenAICompletionFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".openai-completion.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1/chat/completions")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        fixtures.withLock { $0.removeValue(forKey: host) }?.stop()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".openai-completion.invalid") == true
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
        do { try fixture.record(request) }
        catch { client?.urlProtocol(self, didFailWithError: error); return }
        fixture.installTerminal { [self] error in
            if let error {
                client?.urlProtocol(self, didFailWithError: error)
            } else {
                client?.urlProtocolDidFinishLoading(self)
            }
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for data in fixture.chunks { client?.urlProtocol(self, didLoad: data) }
        if !fixture.holdOpen { fixture.complete() }
    }

    override func stopLoading() {
        guard let host = request.url?.host else { return }
        Self.fixtures.withLock { $0[host] }?.stop()
    }
}
