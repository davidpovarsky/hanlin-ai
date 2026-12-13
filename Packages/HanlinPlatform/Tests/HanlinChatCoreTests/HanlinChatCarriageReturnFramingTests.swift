import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinChatCarriageReturnFramingTests {
    private static let first = "first שָׁלוֹם🙂e\u{301}"
    private static let second = "escaped CR\rLF\n字"

    @Test(arguments: [false, true])
    func crDelimitedContentUsageAndEscapesSurviveOriginalTransport(_ bytewise: Bool) async throws {
        let wire = try Self.contentLine(Self.first, ending: "\r\r")
            + Self.contentLine(Self.second, ending: "\r\r")
            + Self.dataLine(["usage": ["prompt_tokens": 3, "completion_tokens": 4,
                "total_tokens": 7]], ending: "\r\r")
        let fixture = CRFramingFixture(bytes: wire, bytewise: bytewise)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let outcome = await Self.collect(try await Self.engine().stream(
            messages: [.user("Synthetic carriage-return request")],
            configuration: Self.model(endpoint)))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) }
            == [Data(Self.first.utf8), Data(Self.second.utf8)])
        #expect(outcome.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let usage = try #require(outcome.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 3 && usage.outputTokens == 4 && usage.totalTokens == 7)
        try #require(fixture.requests.count == 1)
        let request = fixture.requests[0]
        #expect(request.request.url?.path == "/v1/chat/completions")
        let body = try #require(request.body)
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(object["messages"] as? [[String: Any]])
        #expect(messages.last?["content"] as? String == "Synthetic carriage-return request")
        #expect(object["stream"] as? Bool == true)
    }

    enum LineEnding: String, CaseIterable, Sendable {
        case lf, crlf, cr

        var text: String {
            switch self {
            case .lf: "\n"
            case .crlf: "\r\n"
            case .cr: "\r"
            }
        }
    }

    @Test(arguments: LineEnding.allCases)
    func lineEndingVariantsPreserveOneRecordPerDelimiter(_ ending: LineEnding) async throws {
        let separator = ending.text + ending.text
        let wire = try Self.contentLine(Self.first, ending: separator)
            + Self.contentLine(Self.second, ending: separator)
        let fixture = CRFramingFixture(bytes: wire, bytewise: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) }
            == [Data(Self.first.utf8), Data(Self.second.utf8)])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func mixedCRLFFollowsCRWithoutJoiningAdjacentRecords() async throws {
        let wire = Data(": comment\r\r".utf8)
            + (try Self.contentLine("one🙂", ending: "\r\r"))
            + Data("event: message\r\n".utf8)
            + (try Self.contentLine("twoש", ending: "\r\n\r\n"))
            + (try Self.contentLine("three字", ending: "\n\n"))
        let fixture = CRFramingFixture(bytes: wire, bytewise: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content) == ["one🙂", "twoש", "three字"])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func carriageReturnDeliversContentBeforeEOF() async throws {
        let wire = try Self.contentLine(Self.first, ending: "\r\r")
        let fixture = CRFramingFixture(bytes: wire, bytewise: true, holdOpen: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        var events: [HanlinChatStreamEvent] = []
        var released = false
        for try await event in stream {
            events.append(event)
            if event.content == Self.first && !released {
                #expect(fixture.completionCount == 0 && trace.facts().ends.isEmpty)
                released = true
                fixture.complete()
            }
        }
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content) == [Self.first])
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    enum Provider: String, CaseIterable, Sendable {
        case openAI = "OpenAI", anthropic = "Anthropic", gemini = "Gemini"
    }

    @Test(arguments: Provider.allCases)
    func providerErrorAfterCRContentCannotBecomeSuccess(_ provider: Provider) async throws {
        let content: [String: Any]
        let error: [String: Any]
        switch provider {
        case .openAI:
            content = ["choices": [["delta": ["content": Self.first]]]]
            error = ["error": ["code": "synthetic", "type": "upstream_error",
                "message": "Synthetic stream failure"]]
        case .anthropic:
            content = ["type": "content_block_delta", "delta": ["type": "text_delta", "text": Self.first]]
            error = ["type": "error", "error": ["type": "overloaded_error",
                "message": "Synthetic stream failure"]]
        case .gemini:
            content = ["candidates": [["content": ["parts": [["text": Self.first]]]]]]
            error = ["error": ["code": 503, "status": "UNAVAILABLE", "message": "Synthetic stream failure"]]
        }
        let consumed = try Self.dataLine(content, ending: "\r\r") + Self.dataLine(error, ending: "\r")
        // The original provider-error boundary stops at the completed data line.
        // Bytes supplied after it are not claimed to have been consumed.
        let wire = consumed + Data("\r".utf8)
        let fixture = CRFramingFixture(bytes: wire, bytewise: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: provider.rawValue),
            transportObserver: { trace.append($0) }))

        switch provider {
        case .openAI:
            let failure = try #require(outcome.error as? HanlinOpenAIStreamError)
            #expect(failure.providerErrorCode == .string("synthetic"))
            #expect(failure.providerErrorType == "upstream_error")
            #expect(failure.providerMessage == "Synthetic stream failure")
        case .anthropic:
            let failure = try #require(outcome.error as? HanlinAnthropicStreamError)
            #expect(failure.providerErrorType == "overloaded_error")
            #expect(failure.providerMessage == "Synthetic stream failure")
        case .gemini:
            let failure = try #require(outcome.error as? HanlinGeminiStreamError)
            #expect(failure.providerErrorCode == 503 && failure.providerErrorStatus == "UNAVAILABLE")
            #expect(failure.providerMessage == "Synthetic stream failure")
        }
        #expect(outcome.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(outcome.events.compactMap(\.content) == [Self.first])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: consumed, failed: true)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func unterminatedTailAfterCRKeepsOriginalEOFSemantics() async throws {
        let wire = try Self.contentLine(Self.first, ending: "\r\r")
            + Self.contentLine(Self.second, ending: "")
        let fixture = CRFramingFixture(bytes: wire, bytewise: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        // Preserve the compact engine's existing trailing-line contract. This
        // test does not claim browser EventSource's incomplete-event behavior.
        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content) == [Self.first, Self.second])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func transportFailureAfterCRKeepsAlreadyPublishedContent() async throws {
        let wire = try Self.contentLine(Self.first, ending: "\r")
        let fixture = CRFramingFixture(bytes: wire, holdOpen: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        var events: [HanlinChatStreamEvent] = []
        var released = false
        var error: (any Error)?
        do {
            for try await event in stream {
                events.append(event)
                if event.content == Self.first && !released {
                    released = true
                    fixture.complete(error: URLError(.networkConnectionLost))
                }
            }
        } catch let failure { error = failure }
        let failure = try #require(error as? URLError)
        #expect(failure.code == .networkConnectionLost)
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content) == [Self.first])
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: true)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func consumerCancellationAfterCRContentEndsProducerWithoutSuccess() async throws {
        let wire = try Self.contentLine(Self.first, ending: "\r")
        let fixture = CRFramingFixture(bytes: wire, holdOpen: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let (ended, endContinuation) = AsyncStream<Bool>.makeStream()
        defer { endContinuation.finish() }
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { event in
                trace.append(event)
                if case .end = event {
                    endContinuation.yield(true)
                    endContinuation.finish()
                }
            })
        let consumer = Task { () -> CRFramingOutcome in
            var events: [HanlinChatStreamEvent] = []
            do {
                for try await event in stream {
                    events.append(event)
                    if event.content == Self.first {
                        #expect(fixture.completionCount == 0)
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
                return CRFramingOutcome(events: events, error: nil)
            } catch { return CRFramingOutcome(events: events, error: error) }
        }
        defer { consumer.cancel() }
        let outcome = await consumer.value
        #expect(consumer.isCancelled)
        #expect(outcome.events.compactMap(\.content) == [Self.first])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        if let error = outcome.error {
            var cancelled = error is CancellationError
            if let chat = error as? HanlinChatError, case .cancelled = chat { cancelled = true }
            if let network = error as? URLError, network.code == .cancelled { cancelled = true }
            #expect(cancelled)
        }
        var iterator = ended.makeAsyncIterator()
        try #require(await iterator.next() == true)
        try Self.assertTrace(trace, consumed: wire, failed: true)
        #expect(fixture.requests.count == 1 && fixture.completionCount == 0)
    }

    @Test
    func crTerminalStopsAtTheExactConsumedPrefix() async throws {
        let consumed = try Self.contentLine(Self.first, ending: "\r\r") + Data("data: [DONE]\r".utf8)
        let wire = consumed + Data("\n\r\n".utf8)
            + (try Self.contentLine("after terminal", ending: "\r\r"))
        let fixture = CRFramingFixture(bytes: wire, bytewise: true)
        let endpoint = CRFramingProtocol.register(fixture)
        defer { CRFramingProtocol.remove(endpoint) }
        let trace = CRFramingTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content) == [Self.first])
        #expect(outcome.events.filter(\.isDone).count == 1 && outcome.events.last?.isDone == true)
        #expect(outcome.events.compactMap(\.finishReason).isEmpty)
        try Self.assertTrace(trace, consumed: consumed, failed: false)
        #expect(fixture.requests.count == 1)
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [CRFramingProtocol.self]
        return HanlinChatEngine(sessionConfiguration: session)
    }

    private static func model(_ endpoint: URL, apiType: String = "OpenAI") -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "synthetic-cr-framing", company: "OpenAI",
            apiType: apiType, endpoint: endpoint, apiKey: "synthetic-key")
    }

    private static func contentLine(_ content: String, ending: String) throws -> Data {
        try dataLine(["choices": [["delta": ["content": content]]]], ending: ending)
    }

    private static func dataLine(_ object: [String: Any], ending: String) throws -> Data {
        Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            + Data(ending.utf8)
    }

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> CRFramingOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return CRFramingOutcome(events: events, error: nil)
        } catch { return CRFramingOutcome(events: events, error: error) }
    }

    private static func assertTrace(_ trace: CRFramingTrace, consumed: Data, failed: Bool) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect((facts.ends[0] != nil) == failed && facts.bytes == consumed)
    }
}

private struct CRFramingOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class CRFramingTrace: Sendable {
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

private struct CRFramingRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class CRFramingFixture: Sendable {
    let chunks: [Data]
    let holdOpen: Bool
    private let storage = Mutex<[CRFramingRequest]>([])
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
        storage.withLock { $0.append(CRFramingRequest(request: request, body: body)) }
    }
    var requests: [CRFramingRequest] { storage.withLock { $0 } }
}

private final class CRFramingProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: CRFramingFixture]>([:])

    static func register(_ fixture: CRFramingFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".cr-framing.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1/chat/completions")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        Self.fixtures.withLock { $0.removeValue(forKey: host) }?.stop()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".cr-framing.invalid") == true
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
