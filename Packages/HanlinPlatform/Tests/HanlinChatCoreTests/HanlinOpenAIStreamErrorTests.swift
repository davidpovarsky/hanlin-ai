import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinOpenAIStreamErrorTests {
    @Test(arguments: ["\n\n", "\r\n\r\n", ""])
    func prebuiltStreamRejectsDocumentedErrorAfterHTTP200(_ ending: String) async throws {
        let message = "Disconnected — שירות🙂"
        let errorLine = try Self.dataLine([
            "id": "synthetic-generation",
            "object": "chat.completion.chunk",
            "error": ["code": 502, "type": "server_error", "message": message],
            "choices": [["index": 0, "delta": [:], "finish_reason": "error"]]
        ], ending: ending)
        let wire = Data("event: error\n".utf8) + errorLine
        let fixture = OpenAIErrorFixture(bytes: wire, bytewise: true)
        let endpoint = OpenAIErrorProtocol.register(fixture)
        defer { OpenAIErrorProtocol.remove(endpoint) }
        let trace = OpenAIErrorTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        let result = await Self.collect(stream)

        let failure = try #require(result.error as? HanlinOpenAIStreamError)
        #expect(failure.providerErrorCode == .integer(502))
        #expect(failure.providerErrorType == "server_error")
        #expect(failure.providerMessage == message && failure.errorDescription == message)
        #expect(result.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(result.events.compactMap(\.responseMetadata).map(\.providerRequestID) == ["synthetic-request"])
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(result.events.compactMap(\.content).isEmpty)
        #expect(fixture.requests.count == 1)
        let consumed = ending.isEmpty ? wire : Data(wire.dropLast(ending == "\n\n" ? 1 : 2))
        try Self.assertFailureTrace(trace, bytes: consumed)
    }

    @Test(arguments: [false, true])
    func errorOnlyEnvelopeFailsThroughOriginalMessageEntry(_ numericCode: Bool) async throws {
        var detail: [String: Any] = [
            "type": "rate_limit_error", "message": "Synthetic rate limit"
        ]
        if numericCode { detail["code"] = 429 }
        else { detail["code"] = "rate_limit_exceeded" }
        let fixture = OpenAIErrorFixture(bytes: try Self.dataLine(["error": detail], ending: ""))
        let endpoint = OpenAIErrorProtocol.register(fixture)
        defer { OpenAIErrorProtocol.remove(endpoint) }
        let stream = try await Self.engine().stream(messages: [.user("Synthetic request")],
            configuration: Self.model(endpoint.appendingPathComponent("chat/completions")))
        let result = await Self.collect(stream)

        let failure = try #require(result.error as? HanlinOpenAIStreamError)
        let expectedCode: HanlinOpenAIStreamError.Code = numericCode
            ? .integer(429) : .string("rate_limit_exceeded")
        #expect(failure.providerErrorCode == expectedCode)
        #expect(failure.providerErrorType == "rate_limit_error")
        #expect(failure.providerMessage == "Synthetic rate limit")
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let requests = fixture.requests
        try #require(requests.count == 1)
        let request = requests[0].request
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1/chat/completions")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-key")
        let data = try #require(requests[0].body)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "synthetic-openai")
        #expect(body["stream"] as? Bool == true)
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 1 && messages.first?["role"] as? String == "user")
        #expect(messages.first?["content"] as? String == "Synthetic request")
    }

    @Test(arguments: ["openai", "OPENAI"])
    func partialReasoningContentAndUsageSurviveButErrorTailDoesNot(_ apiType: String) async throws {
        let partial = "שלום🙂"
        let reasoning = "בדיקה جزئية"
        var prefix = try Self.dataLine([
            "choices": [["index": 0, "delta": ["content": partial, "reasoning_content": reasoning]]],
            "usage": ["prompt_tokens": 7, "completion_tokens": 2, "total_tokens": 9]
        ])
        prefix += try Self.dataLine([
            "error": ["code": 502, "message": "Synthetic upstream failure"],
            "choices": [[
                "index": 0,
                "delta": [
                    "content": "must not be published",
                    "tool_calls": [["index": 0, "id": "error-tool",
                        "type": "function", "function": ["name": "must_not_run", "arguments": "{}"]]]
                ],
                "finish_reason": "error"
            ]],
            "usage": ["completion_tokens": 999]
        ], ending: "\n")
        var tail = try Self.dataLine([
            "choices": [["index": 0, "delta": ["content": "late text"]]]
        ])
        tail += try Self.dataLine([
            "choices": [["index": 0, "delta": [:], "finish_reason": "stop"]]
        ])
        tail += Data("data: [DONE]\n\n".utf8)
        let fixture = OpenAIErrorFixture(bytes: prefix + tail)
        let endpoint = OpenAIErrorProtocol.register(fixture)
        defer { OpenAIErrorProtocol.remove(endpoint) }
        let trace = OpenAIErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: apiType), transportObserver: { trace.append($0) }))

        #expect(result.error is HanlinOpenAIStreamError)
        #expect(result.events.compactMap(\.content).joined() == partial)
        #expect(result.events.compactMap(\.reasoning).joined() == reasoning)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 7 && usage.outputTokens == 2 && usage.totalTokens == 9)
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil && $0.toolCalls == nil })
        #expect(fixture.requests.count == 1)
        try Self.assertFailureTrace(trace, bytes: prefix)
    }

    enum MissingDetail: String, CaseIterable, Sendable {
        case emptyObject, wrongTypes, blankStrings, unsupportedCode
    }

    @Test(arguments: MissingDetail.allCases)
    func explicitErrorObjectCannotBecomeNormalEOF(_ detail: MissingDetail) async throws {
        var error: [String: Any] = [:]
        switch detail {
        case .emptyObject: break
        case .wrongTypes: error = ["code": true, "type": 7, "message": false]
        case .blankStrings: error = ["code": "", "type": "", "message": " \t"]
        case .unsupportedCode: error = ["code": [1, 2], "message": "Preserve the provider message"]
        }
        let fixture = OpenAIErrorFixture(bytes: try Self.dataLine(["error": error], ending: ""))
        let endpoint = OpenAIErrorProtocol.register(fixture)
        defer { OpenAIErrorProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(
            request: URLRequest(url: endpoint), configuration: Self.model(endpoint)))

        let failure = try #require(result.error as? HanlinOpenAIStreamError)
        #expect(failure.providerErrorCode == (detail == .blankStrings ? .string("") : nil))
        #expect(failure.providerErrorType == (detail == .blankStrings ? "" : nil))
        let expectedMessage: String? = detail == .blankStrings ? " \t"
            : detail == .unsupportedCode ? "Preserve the provider message" : nil
        #expect(failure.providerMessage == expectedMessage)
        #expect(failure.errorDescription == (detail == .unsupportedCode
            ? "Preserve the provider message" : "The provider reported a streaming error."))
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
    }

    enum OrdinaryData: String, CaseIterable, Sendable {
        case nullError, literalErrorText, nestedErrorObject
    }

    @Test(arguments: OrdinaryData.allCases)
    func ordinaryOpenAIDataIsNotMisclassifiedAsProviderError(_ data: OrdinaryData) async throws {
        let content = #"literal {"error":{"message":"quoted"}} text"#
        var object: [String: Any] = [
            "choices": [["index": 0, "delta": ["content": content]]]
        ]
        switch data {
        case .nullError: object["error"] = NSNull()
        case .literalErrorText: break
        case .nestedErrorObject: object["extra"] = ["error": ["message": "nested"]]
        }
        let wire = try Self.dataLine(object) + Self.dataLine([
            "choices": [["index": 0, "delta": [:], "finish_reason": "stop"]]
        ])
        let fixture = OpenAIErrorFixture(bytes: wire)
        let endpoint = OpenAIErrorProtocol.register(fixture)
        defer { OpenAIErrorProtocol.remove(endpoint) }
        let trace = OpenAIErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == content)
        #expect(result.events.filter(\.isDone).count == 1)
        let facts = trace.facts()
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] == nil && fixture.requests.count == 1)
    }

    @Test
    func capturedReplayKeepsItsOriginalNonthrowingBoundary() throws {
        let data = try Self.dataLine([
            "error": ["code": 502, "message": "Synthetic replay error"],
            "choices": [["index": 0, "delta": [:], "finish_reason": "error"]]
        ])
        let parser = HanlinChatStreamParser(apiType: "OpenAI")
        let event = try #require(parser.parse(line: String(decoding: data, as: UTF8.self)))
        #expect(event.finishReason == "error" && !event.isDone)
        #expect(event.content == nil && event.toolCalls == nil)
    }

    @Test
    func cancellationPrecedesProviderFailureAtLiveBoundary() async throws {
        let data = try Self.dataLine(["error": ["code": "server_error", "message": "Synthetic error"]])
        let line = String(decoding: data, as: UTF8.self)
        let outcome = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try HanlinChatStreamParser(apiType: "OpenAI").parseLive(line: line)
                return "normal completion"
            } catch is CancellationError {
                return "cancelled"
            } catch {
                return String(reflecting: type(of: error))
            }
        }.value
        #expect(outcome == "cancelled")
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [OpenAIErrorProtocol.self]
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

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> OpenAIErrorOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return OpenAIErrorOutcome(events: events, error: nil)
        } catch {
            return OpenAIErrorOutcome(events: events, error: error)
        }
    }

    private static func assertFailureTrace(_ trace: OpenAIErrorTrace, bytes: Data) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] != nil && facts.bytes == bytes)
    }
}

private struct OpenAIErrorOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class OpenAIErrorTrace: Sendable {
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

private struct OpenAIErrorRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class OpenAIErrorFixture: Sendable {
    let chunks: [Data]
    private let storage = Mutex<[OpenAIErrorRequest]>([])

    init(bytes: Data, bytewise: Bool = false) {
        chunks = bytewise ? bytes.map { Data([$0]) } : [bytes]
    }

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
        storage.withLock { $0.append(OpenAIErrorRequest(request: request, body: body)) }
    }
    var requests: [OpenAIErrorRequest] { storage.withLock { $0 } }
}

private final class OpenAIErrorProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: OpenAIErrorFixture]>([:])

    static func register(_ fixture: OpenAIErrorFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".openai-stream-error.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        fixtures.withLock { _ = $0.removeValue(forKey: host) }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".openai-stream-error.invalid") == true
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
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for data in fixture.chunks { client?.urlProtocol(self, didLoad: data) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
