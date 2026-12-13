import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import Testing
@testable import HanlinChatCore

@Suite(.serialized, .timeLimit(.minutes(1)))
struct HanlinChatLeadingBOMTests {
    private static let bom = Data([0xEF, 0xBB, 0xBF])
    private static let text = "first שָׁלוֹם🙂e\u{301}"

    enum Delivery: String, CaseIterable, Sendable {
        case whole, afterFirstBOMByte, afterSecondBOMByte, bytewise

        func chunks(_ wire: Data) -> [Data] {
            switch self {
            case .whole: [wire]
            case .afterFirstBOMByte: [Data(wire.prefix(1)), Data(wire.dropFirst(1))]
            case .afterSecondBOMByte: [Data(wire.prefix(2)), Data(wire.dropFirst(2))]
            case .bytewise: wire.map { Data([$0]) }
            }
        }
    }

    @Test(arguments: Delivery.allCases)
    func leadingBOMSurvivesTransportChunkBoundaries(_ delivery: Delivery) async throws {
        let wire = Self.bom + (try Self.contentLine(Self.text, ending: "\n\n"))
            + (try Self.dataLine(["usage": ["prompt_tokens": 2, "completion_tokens": 3,
                "total_tokens": 5]], ending: "\n\n"))
        let fixture = LeadingBOMFixture(chunks: delivery.chunks(wire))
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) } == [Data(Self.text.utf8)])
        let usage = try #require(outcome.events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 2 && usage.outputTokens == 3 && usage.totalTokens == 5)
        try Self.assertMetadata(outcome.events)
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    enum LineEnding: String, CaseIterable, Sendable {
        case lf, cr, crlf
        var text: String {
            switch self {
            case .lf: "\n"
            case .cr: "\r"
            case .crlf: "\r\n"
            }
        }
    }

    @Test(arguments: LineEnding.allCases)
    func leadingBOMUsesOriginalLineEndings(_ ending: LineEnding) async throws {
        let separator = ending.text + ending.text
        let wire = Self.bom + (try Self.contentLine(Self.text, ending: separator))
            + (try Self.contentLine("later", ending: separator))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) }
            == [Data(Self.text.utf8), Data("later".utf8)])
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func onlyOneLeadingBOMIsIgnoredAndContentBOMIsPreserved() async throws {
        let content = "\u{FEFF}inside\u{FEFF}text"
        let wire = Self.bom + Self.bom + (try Self.contentLine("not a data field", ending: "\n"))
            + (try Self.contentLine(content, ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) } == [Data(content.utf8)])
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    enum InitialLine: String, CaseIterable, Sendable {
        case empty, comment
        var text: String {
            switch self {
            case .empty: "\n"
            case .comment: ": original comment\r\n"
            }
        }
    }

    @Test(arguments: InitialLine.allCases)
    func bomAfterInitialLineIsNotStripped(_ initial: InitialLine) async throws {
        let wire = Data(initial.text.utf8) + Self.bom
            + (try Self.contentLine("not a data field", ending: "\n"))
            + (try Self.contentLine(Self.text, ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) } == [Data(Self.text.utf8)])
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    enum Prefix: String, CaseIterable, Sendable {
        case absent, firstByteMismatch, secondByteMismatch, thirdByteMismatch
        var bytes: Data {
            switch self {
            case .absent: Data()
            case .firstByteMismatch: Data([0xEE, 0xBB, 0xBF])
            case .secondByteMismatch: Data([0xEF, 0xBA, 0xBF])
            case .thirdByteMismatch: Data([0xEF, 0xBB, 0xBE])
            }
        }
    }

    @Test(arguments: Prefix.allCases)
    func onlyExactBOMPrefixIsRemoved(_ prefix: Prefix) async throws {
        let wire = prefix.bytes + (try Self.contentLine("first", ending: "\n"))
            + (try Self.contentLine("later", ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content) == (prefix == .absent ? ["first", "later"] : ["later"]))
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    enum EmptyBody: String, CaseIterable, Sendable {
        case empty, bomOnly, bomThenCRLF
        var bytes: Data {
            switch self {
            case .empty: Data()
            case .bomOnly: Data([0xEF, 0xBB, 0xBF])
            case .bomThenCRLF: Data([0xEF, 0xBB, 0xBF, 0x0D, 0x0A])
            }
        }
    }

    @Test(arguments: EmptyBody.allCases)
    func emptyAndBOMOnlyTransportsPublishOnlyHTTPMetadata(_ body: EmptyBody) async throws {
        let wire = body.bytes
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.count == 1 && outcome.events.compactMap(\.content).isEmpty)
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func leadingBOMTailKeepsCompactEOFBehavior() async throws {
        let wire = Self.bom + (try Self.contentLine(Self.text, ending: ""))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        // Preserve this compact engine's existing unterminated-line contract.
        // This does not assert browser EventSource's incomplete-event behavior.
        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) } == [Data(Self.text.utf8)])
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func leadingBOMContentArrivesBeforeEOF() async throws {
        let wire = Self.bom + (try Self.contentLine(Self.text, ending: "\r"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true, holdOpen: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let stream = await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) })
        var events: [HanlinChatStreamEvent] = []
        var released = false
        for try await event in stream {
            events.append(event)
            if event.content == Self.text && !released {
                #expect(fixture.completionCount == 0 && trace.facts().ends.isEmpty)
                released = true
                fixture.complete()
            }
        }
        #expect(released && fixture.completionCount == 1)
        #expect(events.compactMap(\.content).map { Data($0.utf8) } == [Data(Self.text.utf8)])
        try Self.assertMetadata(events)
        try Self.assertTrace(trace, consumed: wire, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func leadingBOMProviderErrorCannotBecomeSuccess() async throws {
        let wire = Self.bom + (try Self.dataLine(["error": ["code": "synthetic",
            "type": "upstream_error", "message": "Synthetic BOM stream failure"]], ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        let failure = try #require(outcome.error as? HanlinOpenAIStreamError)
        #expect(failure.providerErrorCode == .string("synthetic"))
        #expect(failure.providerErrorType == "upstream_error")
        #expect(failure.providerMessage == "Synthetic BOM stream failure")
        #expect(outcome.events.compactMap(\.content).isEmpty)
        #expect(outcome.events.allSatisfy { !$0.isDone && $0.finishReason == nil })
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: wire, failed: true)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func leadingBOMTerminalStopsAtTheConsumedPrefix() async throws {
        let consumed = Self.bom + Data("data: [DONE]\r".utf8)
        let wire = consumed + Data("\n\r\n".utf8)
            + (try Self.contentLine("after terminal", ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let trace = LeadingBOMTrace()
        let outcome = await Self.collect(await Self.engine().stream(request: URLRequest(url: endpoint),
            configuration: Self.model(endpoint), transportObserver: { trace.append($0) }))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).isEmpty)
        #expect(outcome.events.filter(\.isDone).count == 1 && outcome.events.last?.isDone == true)
        try Self.assertMetadata(outcome.events)
        try Self.assertTrace(trace, consumed: consumed, failed: false)
        #expect(fixture.requests.count == 1)
    }

    @Test
    func messageEntryPreservesLeadingBOMContentAndRequest() async throws {
        let wire = Self.bom + (try Self.contentLine(Self.text, ending: "\n"))
        let fixture = LeadingBOMFixture(bytes: wire, bytewise: true)
        let endpoint = LeadingBOMProtocol.register(fixture)
        defer { LeadingBOMProtocol.remove(endpoint) }
        let outcome = await Self.collect(try await Self.engine().stream(
            messages: [.user("Synthetic BOM request")], configuration: Self.model(endpoint)))

        #expect(outcome.error == nil)
        #expect(outcome.events.compactMap(\.content).map { Data($0.utf8) } == [Data(Self.text.utf8)])
        try Self.assertMetadata(outcome.events)
        try #require(fixture.requests.count == 1)
        let request = fixture.requests[0]
        #expect(request.request.url?.path == "/v1/chat/completions")
        let body = try #require(request.body)
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(object["messages"] as? [[String: Any]])
        #expect(messages.last?["content"] as? String == "Synthetic BOM request")
        #expect(object["stream"] as? Bool == true)
    }

    private static func engine() -> HanlinChatEngine {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [LeadingBOMProtocol.self]
        return HanlinChatEngine(sessionConfiguration: session)
    }

    private static func model(_ endpoint: URL) -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "synthetic-leading-bom", company: "OpenAI",
            apiType: "OpenAI", endpoint: endpoint, apiKey: "synthetic-key")
    }

    private static func contentLine(_ content: String, ending: String) throws -> Data {
        try dataLine(["choices": [["delta": ["content": content]]]], ending: ending)
    }

    private static func dataLine(_ object: [String: Any], ending: String) throws -> Data {
        Data("data: ".utf8) + (try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            + Data(ending.utf8)
    }

    private static func collect(_ stream: AsyncThrowingStream<HanlinChatStreamEvent, Error>) async -> LeadingBOMOutcome {
        var events: [HanlinChatStreamEvent] = []
        do {
            for try await event in stream { events.append(event) }
            return LeadingBOMOutcome(events: events, error: nil)
        } catch { return LeadingBOMOutcome(events: events, error: error) }
    }

    private static func assertMetadata(_ events: [HanlinChatStreamEvent]) throws {
        let metadata = events.compactMap(\.responseMetadata)
        try #require(metadata.count == 1)
        #expect(metadata[0].statusCode == 200 && metadata[0].providerRequestID == "synthetic-request")
    }

    private static func assertTrace(_ trace: LeadingBOMTrace, consumed: Data, failed: Bool) throws {
        let facts = trace.facts()
        #expect(facts.requests == 1 && facts.responses == 1 && facts.identities.count == 1)
        try #require(facts.ends.count == 1)
        #expect((facts.ends[0] != nil) == failed && facts.bytes == consumed)
    }
}

private struct LeadingBOMOutcome: Sendable {
    let events: [HanlinChatStreamEvent]
    let error: (any Error)?
}

private final class LeadingBOMTrace: Sendable {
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

private struct LeadingBOMRequest: Sendable {
    let request: URLRequest
    let body: Data?
}

private final class LeadingBOMFixture: Sendable {
    let chunks: [Data]
    let holdOpen: Bool
    private let storage = Mutex<[LeadingBOMRequest]>([])
    private let terminal = Mutex<(@Sendable ((any Error)?) -> Void)?>(nil)
    private let completions = Mutex(0)

    init(bytes: Data, bytewise: Bool = false, holdOpen: Bool = false) {
        chunks = bytewise ? bytes.map { Data([$0]) } : [bytes]
        self.holdOpen = holdOpen
    }

    init(chunks: [Data], holdOpen: Bool = false) {
        self.chunks = chunks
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
        storage.withLock { $0.append(LeadingBOMRequest(request: request, body: body)) }
    }
    var requests: [LeadingBOMRequest] { storage.withLock { $0 } }
}

private final class LeadingBOMProtocol: URLProtocol, @unchecked Sendable {
    private static let fixtures = Mutex<[String: LeadingBOMFixture]>([:])

    static func register(_ fixture: LeadingBOMFixture) -> URL {
        let host = UUID().uuidString.lowercased() + ".leading-bom.invalid"
        fixtures.withLock { $0[host] = fixture }
        return URL(string: "https://" + host + "/v1/chat/completions")!
    }

    static func remove(_ endpoint: URL) {
        guard let host = endpoint.host else { return }
        Self.fixtures.withLock { $0.removeValue(forKey: host) }?.stop()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".leading-bom.invalid") == true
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
