import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinGeminiStreamErrorTests {
    @Test(arguments: ["\n\n", "\r\n\r\n", ""])
    func prebuiltStreamRejectsDocumentedErrorAfterHTTP200(_ ending: String) async throws {
        let message = "Service unavailable — שירות🙂"
        let errorLine = try Self.dataLine([
            "error": ["code": 503, "message": message, "status": "UNAVAILABLE"]
        ], ending: ending)
        let wire = Data("event: error\n".utf8) + errorLine
        let fixture = GeminiErrorFixture(bytes: wire, bytewise: true)
        let endpoint = GeminiErrorProtocol.register(fixture)
        defer { GeminiErrorProtocol.remove(endpoint) }
        let trace = GeminiErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        let failure = try #require(result.error as? HanlinGeminiStreamError)
        #expect(failure.providerErrorCode == 503)
        #expect(failure.providerErrorStatus == "UNAVAILABLE")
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
    func errorOnlyEnvelopeFailsThroughOriginalMessageEntry(_ qualifiedEndpoint: Bool) async throws {
        let fixture = GeminiErrorFixture(bytes: try Self.dataLine([
            "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"]
        ], ending: ""))
        let endpoint = GeminiErrorProtocol.register(fixture)
        defer { GeminiErrorProtocol.remove(endpoint) }
        let configuredEndpoint = qualifiedEndpoint
            ? endpoint.appendingPathComponent("models/synthetic-gemini:streamGenerateContent") : endpoint
        let stream = try await Self.engine().stream(messages: [.user("Synthetic request")],
            configuration: Self.model(configuredEndpoint))
        let result = await Self.collect(stream)

        let failure = try #require(result.error as? HanlinGeminiStreamError)
        #expect(failure.providerErrorCode == 503 && failure.providerErrorStatus == "UNAVAILABLE")
        #expect(failure.providerMessage == "Service unavailable")
        #expect(result.events.compactMap(\.responseMetadata).map(\.statusCode) == [200])
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        let requests = fixture.requests
        try #require(requests.count == 1)
        let request = requests[0].request
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1beta/models/synthetic-gemini:streamGenerateContent")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-key")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let url = try #require(request.url)
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(query.count == 2)
        #expect(query.filter { $0.name == "alt" }.map(\.value) == ["sse"])
        #expect(query.filter { $0.name == "key" }.map(\.value) == ["synthetic-key"])
        let data = try #require(requests[0].body)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let contents = try #require(body["contents"] as? [[String: Any]])
        #expect(contents.count == 1 && contents.first?["role"] as? String == "user")
        let parts = try #require(contents.first?["parts"] as? [[String: Any]])
        #expect(parts.count == 1 && parts.first?["text"] as? String == "Synthetic request")
    }

    @Test(arguments: ["gemini", "GEMINI"])
    func partialReasoningContentAndUsageSurviveButErrorTailDoesNot(_ apiType: String) async throws {
        let partial = "שלום🙂"
        let reasoning = "בדיקה جزئية"
        var prefix = try Self.dataLine([
            "candidates": [["content": ["parts": [
                ["text": partial], ["text": reasoning, "thought": true]
            ]]]],
            "usageMetadata": ["promptTokenCount": 7, "candidatesTokenCount": 2,
                "thoughtsTokenCount": 1, "totalTokenCount": 10]
        ])
        prefix += try Self.dataLine([
            "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"],
            "candidates": [["content": ["parts": [
                ["text": "must not be published"],
                ["functionCall": ["name": "must_not_run", "args": [:]]]
            ]], "finishReason": "STOP"]],
            "usageMetadata": ["candidatesTokenCount": 999]
        ], ending: "\n")
        let tail = try Self.dataLine([
            "candidates": [["content": ["parts": [["text": "late text"]]], "finishReason": "STOP"]]
        ])
        let fixture = GeminiErrorFixture(bytes: prefix + tail)
        let endpoint = GeminiErrorProtocol.register(fixture)
        defer { GeminiErrorProtocol.remove(endpoint) }
        let trace = GeminiErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint, apiType: apiType), transportObserver: { trace.append($0) }))

        #expect(result.error is HanlinGeminiStreamError)
        #expect(result.events.compactMap(\.content).joined() == partial)
        #expect(result.events.compactMap(\.reasoning).joined() == reasoning)
        let usage = try #require(result.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 7 && usage.outputTokens == 3 && usage.reasoningTokens == 1 && usage.totalTokens == 10)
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
        case .wrongTypes: error = ["code": true, "status": 7, "message": false]
        case .blankStrings: error = ["code": "503", "status": "", "message": " \t"]
        case .unsupportedCode: error = ["code": [503], "message": "Preserve the provider message"]
        }
        let fixture = GeminiErrorFixture(bytes: try Self.dataLine(["error": error], ending: ""))
        let endpoint = GeminiErrorProtocol.register(fixture)
        defer { GeminiErrorProtocol.remove(endpoint) }
        let result = await Self.collect(await Self.engine().stream(
            request: URLRequest(url: endpoint), configuration: Self.model(endpoint)))

        let failure = try #require(result.error as? HanlinGeminiStreamError)
        #expect(failure.providerErrorCode == nil)
        #expect(failure.providerErrorStatus == (detail == .blankStrings ? "" : nil))
        let expectedMessage: String? = detail == .blankStrings ? " \t"
            : detail == .unsupportedCode ? "Preserve the provider message" : nil
        #expect(failure.providerMessage == expectedMessage)
        #expect(failure.errorDescription == (detail == .unsupportedCode
            ? "Preserve the provider message" : "Gemini reported a streaming error."))
        #expect(result.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        #expect(fixture.requests.count == 1)
    }

    enum OrdinaryData: String, CaseIterable, Sendable {
        case nullError, literalErrorText, nestedErrorObject, nonobjectError, malformedData, ordinaryEOF
    }

    @Test(arguments: OrdinaryData.allCases)
    func ordinaryGeminiDataIsNotMisclassifiedAsProviderError(_ data: OrdinaryData) async throws {
        let content = #"literal {"error":{"message":"quoted"}} text"#
        var object: [String: Any] = [
            "candidates": [["content": ["parts": [["text": content]]]]]
        ]
        switch data {
        case .nullError: object["error"] = NSNull()
        case .literalErrorText, .malformedData, .ordinaryEOF: break
        case .nestedErrorObject: object["extra"] = ["error": ["message": "nested"]]
        case .nonobjectError: object["error"] = "not an error object"
        }
        var wire = data == .malformedData ? Data("data: {not-json}\n\n".utf8) : Data()
        wire += try Self.dataLine(object, ending: data == .ordinaryEOF ? "" : "\n\n")
        if data != .ordinaryEOF {
            wire += try Self.dataLine(["candidates": [["finishReason": "STOP"]]])
        }
        let fixture = GeminiErrorFixture(bytes: wire)
        let endpoint = GeminiErrorProtocol.register(fixture)
        defer { GeminiErrorProtocol.remove(endpoint) }
        let trace = GeminiErrorTrace()
        let result = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(result.error == nil)
        #expect(result.events.compactMap(\.content).joined() == content)
        #expect(result.events.filter(\.isDone).count == (data == .ordinaryEOF ? 0 : 1))
        if data == .ordinaryEOF { #expect(result.events.allSatisfy { $0.finishReason == nil }) }
        let facts = trace.facts()
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] == nil && fixture.requests.count == 1)
    }

    @Test
    func capturedReplayKeepsItsOriginalNonthrowingBoundary() throws {
        let data = try Self.dataLine([
            "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"]
        ])
        let parser = HanlinChatStreamParser(apiType: "Gemini")
        let event = try #require(parser.parse(line: String(decoding: data, as: UTF8.self)))
        #expect(event.content == nil && event.reasoning == nil && event.tokenUsage == nil)
        #expect(event.finishReason == nil && !event.isDone)
    }

    @Test
    func cancellationPrecedesProviderFailureAtLiveBoundary() async throws {
        let data = try Self.dataLine([
            "error": ["code": 503, "message": "Service unavailable", "status": "UNAVAILABLE"]
        ])
        let line = String(decoding: data, as: UTF8.self)
        let outcome = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try HanlinChatStreamParser(apiType: "Gemini").parseLive(line: line)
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
        session.protocolClasses = [GeminiErrorProtocol.self]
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

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> GeminiErrorOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return GeminiErrorOutcome(events: events, error: nil)
        } catch {
            return GeminiErrorOutcome(events: events, error: error)
        }
    }

    private static func assertFailureTrace(_ trace: GeminiErrorTrace, bytes: Data) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect(facts.ends[0] != nil && facts.bytes == bytes)
    }
}

private struct GeminiErrorOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class GeminiErrorTrace: Sendable {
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

private struct GeminiErrorRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class GeminiErrorFixture: Sendable {
    let chunks: [Data]
    private let storage = Mutex<[GeminiErrorRequest]>([])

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
        storage.withLock { $0.append(GeminiErrorRequest(request: request, body: body)) }
    }
    var requests: [GeminiErrorRequest] { storage.withLock { $0 } }
}

private final class GeminiErrorProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: GeminiErrorFixture]>([:])

    static func register(_ fixture: GeminiErrorFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".gemini-stream-error.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1beta")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        fixtures.withLock { _ = $0.removeValue(forKey: host) }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".gemini-stream-error.invalid") == true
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
