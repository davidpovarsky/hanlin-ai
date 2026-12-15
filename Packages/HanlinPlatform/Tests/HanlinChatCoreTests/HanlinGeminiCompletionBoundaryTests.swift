import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinGeminiCompletionBoundaryTests {
    private static let answer = "final answer שלום🙂"
    private static let reasoning = "last thought בדיקה"

    @Test(arguments: ["\n", "\r\n", ""])
    func trailingProviderErrorAfterSTOPCannotBecomeSuccess(_ ending: String) async throws {
        let errorLine = try Self.dataLine([
            "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"]
        ], ending: ending)
        let wire = try Self.stopLine() + errorLine
        let fixture = GeminiCompletionFixture(bytes: wire, bytewise: true)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let trace = GeminiCompletionTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        let failure = try #require(result.error as? HanlinGeminiStreamError)
        #expect(failure.providerErrorCode == 503 && failure.providerErrorStatus == "UNAVAILABLE")
        #expect(failure.providerMessage == "Service unavailable")
        #expect(result.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 7 && usage.outputTokens == 3
            && usage.reasoningTokens == 1 && usage.totalTokens == 10)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertFailureTrace(trace, bytes: wire)
    }

    enum EOFShape: String, CaseIterable, Sendable {
        case terminatedSTOP, unterminatedSTOP, usageAfterSTOP, doneAfterSTOP
    }

    @Test(arguments: EOFShape.allCases)
    func normalEOFPublishesOneCompletionAfterAllGeminiData(_ shape: EOFShape) async throws {
        var wire = try Self.stopLine(ending: shape == .unterminatedSTOP ? "" : "\n\n")
        if shape == .usageAfterSTOP {
            wire += try Self.dataLine([
                "usageMetadata": ["promptTokenCount": 9, "candidatesTokenCount": 4,
                    "thoughtsTokenCount": 1, "totalTokenCount": 14]
            ])
        }
        if shape == .doneAfterSTOP { wire += Data("data: [DONE]\n\n".utf8) }
        let fixture = GeminiCompletionFixture(bytes: wire)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let trace = GeminiCompletionTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        #expect(result.events.filter(\.isDone).count == 1)
        #expect(result.events.compactMap(\.finishReason) == ["stop"])
        let last = try #require(result.events.last)
        #expect(last.isDone && last.finishReason == "stop")
        #expect(last.content == nil && last.reasoning == nil && last.toolCalls == nil)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == (shape == .usageAfterSTOP ? 9 : 7))
        #expect(usage.outputTokens == (shape == .usageAfterSTOP ? 5 : 3))
        #expect(usage.totalTokens == (shape == .usageAfterSTOP ? 14 : 10))
        let facts = trace.facts()
        #expect(facts.bytes == wire && facts.requests == 1 && facts.responses == 1)
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] == nil && fixture.requests.count == 1)
    }

    @Test(arguments: [false, true])
    func toolCallDeltasDoNotFinalizeBeforeTheGeminiTransport(_ trailingError: Bool) async throws {
        var wire = try Self.dataLine([
            "candidates": [["content": ["parts": [
                ["functionCall": ["name": "sum", "args": ["value": 2]]]
            ]], "finishReason": "STOP"]]
        ])
        if trailingError {
            wire += try Self.dataLine([
                "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"]
            ], ending: "")
        } else {
            wire += Data("data: [DONE]\n\n".utf8)
        }
        let fixture = GeminiCompletionFixture(bytes: wire)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let result = await Self.collect(try await Self.engine().stream(messages: [.user("Synthetic tool request")],
            configuration: Self.model(endpoint)))

        let calls = result.events.flatMap { $0.toolCalls ?? [] }
        try #require(calls.count == 1)
        let function = try #require(calls[0]["function"] as? [String: Any])
        #expect(function["name"] as? String == "sum")
        let arguments = try #require((function["arguments"] as? String)?.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: arguments) as? [String: Int])
        #expect(decoded == ["value": 2])
        if trailingError {
            #expect(result.error is HanlinGeminiStreamError)
            #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        } else {
            #expect(result.error == nil)
            #expect(result.events.filter(\.isDone).count == 1)
            #expect(result.events.compactMap(\.finishReason) == ["tool_calls"])
            #expect(result.events.last?.isDone == true)
        }
        #expect(fixture.requests.count == 1)
    }

    @Test(arguments: ["OpenAI", "Anthropic"])
    func otherProvidersKeepTheirOriginalTerminalBoundary(_ apiType: String) async throws {
        let wire: Data
        if apiType == "OpenAI" {
            wire = try Self.dataLine([
                "choices": [["delta": ["content": "ordinary"], "finish_reason": "stop"]]
            ], ending: "\n") + Data("data: [DONE]\n".utf8)
        } else {
            wire = try Self.dataLine([
                "type": "content_block_delta", "delta": ["type": "text_delta", "text": "ordinary"]
            ]) + Self.dataLine(["type": "message_stop"], ending: "\n")
        }
        let fixture = GeminiCompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: apiType)))

        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == "ordinary")
        #expect(result.events.filter(\.isDone).count == 1)
        // This fixture never reports EOF. Existing provider markers still finish.
        #expect(fixture.completionCount == 0 && fixture.requests.count == 1)
    }

    @Test
    func publicParserRetainsItsImmediateSTOPContract() throws {
        let parser = HanlinChatStreamParser(apiType: "Gemini")
        let line = String(decoding: try Self.stopLine(), as: UTF8.self)
        let event = try #require(parser.parse(line: line))
        #expect(event.isDone && event.finishReason == "stop")
        #expect(event.content == Self.answer && event.reasoning == Self.reasoning)
        #expect(parser.finish() == nil)
    }

    @Test
    func observedSTOPContentDoesNotCompleteUntilTheFixtureReleasesEOF() async throws {
        let fixture = GeminiCompletionFixture(bytes: try Self.stopLine(ending: "\n"), holdOpen: true)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let stream = try await Self.engine().stream(messages: [.user("Synthetic request")],
            configuration: Self.model(endpoint))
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
        #expect(events.filter(\.isDone).count == 1 && events.last?.isDone == true)
        #expect(events.compactMap(\.finishReason) == ["stop"])
        #expect(fixture.requests.count == 1)
    }

    @Test
    func transportFailureAfterObservedSTOPRemainsAFailure() async throws {
        let wire = try Self.stopLine(ending: "\n")
        let fixture = GeminiCompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let trace = GeminiCompletionTrace()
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
        } catch {
            failure = error
        }
        let network = try #require(failure as? URLError)
        #expect(network.code == .networkConnectionLost)
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content).joined() == Self.answer)
        #expect(events.compactMap(\.reasoning).joined() == Self.reasoning)
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertFailureTrace(trace, bytes: wire)
    }

    @Test
    func consumerCancellationAfterObservedSTOPDoesNotPublishCompletion() async throws {
        let wire = try Self.stopLine(ending: "\n")
        let fixture = GeminiCompletionFixture(bytes: wire, holdOpen: true)
        let endpoint = GeminiCompletionProtocol.register(fixture)
        defer { GeminiCompletionProtocol.remove(endpoint) }
        let trace = GeminiCompletionTrace()
        let (transportEnded, endContinuation) = AsyncStream<Bool>.makeStream()
        defer { endContinuation.finish() }
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { event in
                trace.append(event)
                if case .end = event {
                    endContinuation.yield(true)
                    endContinuation.finish()
                }
            })

        // Cancel the actual consumer without cancelling the test's trace waiter.
        let consumer = Task { () -> GeminiCompletionOutcome in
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
                return GeminiCompletionOutcome(events: events, error: nil)
            } catch {
                return GeminiCompletionOutcome(events: events, error: error)
            }
        }
        defer { consumer.cancel() }
        let result = await consumer.value
        #expect(consumer.isCancelled)
        #expect(result.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(result.events.compactMap(\.content).joined() == Self.answer)
        #expect(result.events.compactMap(\.reasoning).joined() == Self.reasoning)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 7 && usage.outputTokens == 3
            && usage.reasoningTokens == 1 && usage.totalTokens == 10)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        if let error = result.error {
            var isCancellation = error is CancellationError
            if let chatError = error as? HanlinChatError, case .cancelled = chatError {
                isCancellation = true
            }
            if let networkError = error as? URLError, networkError.code == .cancelled {
                isCancellation = true
            }
            #expect(isCancellation)
        }

        var endIterator = transportEnded.makeAsyncIterator()
        try #require(await endIterator.next() == true)
        #expect(fixture.requests.count == 1 && fixture.completionCount == 0)
        try Self.assertFailureTrace(trace, bytes: wire)
    }

    private static func stopLine(ending: String = "\n\n") throws -> Data {
        try dataLine([
            "candidates": [["content": ["parts": [
                ["text": answer], ["text": reasoning, "thought": true]
            ]], "finishReason": "STOP"]],
            "usageMetadata": ["promptTokenCount": 7, "candidatesTokenCount": 2,
                "thoughtsTokenCount": 1, "totalTokenCount": 10]
        ], ending: ending)
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [GeminiCompletionProtocol.self]
        return HanlinChatEngine(sessionConfiguration: session)
    }

    private static func model(_ endpoint: URL, apiType: String = "Gemini") -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "synthetic-gemini", company: "Google",
            apiType: apiType, endpoint: endpoint, apiKey: "synthetic-key")
    }

    private static func dataLine(_ object: [String: Any], ending: String = "\n\n") throws -> Data {
        Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            + Data(ending.utf8)
    }

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> GeminiCompletionOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return GeminiCompletionOutcome(events: events, error: nil)
        } catch {
            return GeminiCompletionOutcome(events: events, error: error)
        }
    }

    private static func assertFailureTrace(_ trace: GeminiCompletionTrace, bytes: Data) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] != nil && facts.bytes == bytes)
    }
}

private struct GeminiCompletionOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class GeminiCompletionTrace: Sendable {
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

private struct GeminiCompletionRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class GeminiCompletionFixture: Sendable {
    let chunks: [Data]
    let holdOpen: Bool
    private let storage = Mutex<[GeminiCompletionRequest]>([])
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
        storage.withLock { $0.append(GeminiCompletionRequest(request: request, body: body)) }
    }
    var requests: [GeminiCompletionRequest] { storage.withLock { $0 } }
}

private final class GeminiCompletionProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: GeminiCompletionFixture]>([:])

    static func register(_ fixture: GeminiCompletionFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".gemini-completion.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1beta")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        fixtures.withLock { $0.removeValue(forKey: host) }?.stop()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".gemini-completion.invalid") == true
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
