import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HanlinChatCore

/// New boundary cases for the original parser/transport, without an external provider.
@Suite("Original inline reasoning boundaries", .serialized)
struct HanlinChatInlineThinkingBoundaryTests {
    @Test(arguments: [1, 2, 3, 4, 5, 6])
    func openingDelimiterSurvivesEveryDeltaBoundary(_ split: Int) throws {
        let parser = HanlinChatStreamParser(), marker = "<think>"
        let boundary = marker.index(marker.startIndex, offsetBy: split)
        var output = Output()
        output.append(try parse(parser, content: "Before" + String(marker[..<boundary])))
        output.append(try parse(parser, content: String(marker[boundary...]) + "Reason</think>After"))
        #expect(output.content == "BeforeAfter")
        #expect(output.reasoning == "Reason")
        #expect(parser.finish() == nil)
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7])
    func closingDelimiterSurvivesEveryDeltaBoundary(_ split: Int) throws {
        let parser = HanlinChatStreamParser(), marker = "</think>"
        let boundary = marker.index(marker.startIndex, offsetBy: split)
        var output = Output()
        output.append(try parse(parser, content: "<think>Reason" + String(marker[..<boundary])))
        output.append(try parse(parser, content: String(marker[boundary...]) + "Visible"))
        #expect(output.content == "Visible")
        #expect(output.reasoning == "Reason")
        #expect(parser.finish() == nil)
    }

    @Test func everyScalarDeltaPreservesTheOriginalUnicodeBytesAndChannels() throws {
        let visible = "שָׁלוֹם / العربية / 漢字 / 👩🏽‍💻 / e\u{301}\r\n\u{0600}"
        let reasoning = "מחשבה🙂漢字a\u{301}"
        let wireText = visible + "<think>" + reasoning + "</think>" + visible
        for chunks in [wireText.unicodeScalars.map { String($0) }, [wireText]] {
            let parser = HanlinChatStreamParser()
            var output = Output()
            for chunk in chunks { output.append(try parse(parser, content: chunk)) }
            if let tail = parser.finish() { output.append(tail) }
            #expect(output.content.utf8.elementsEqual((visible + visible).utf8))
            #expect(output.reasoning.utf8.elementsEqual(reasoning.utf8))
            #expect(!output.content.contains("\u{FFFD}") && !output.reasoning.contains("\u{FFFD}"))
        }
    }

    @Test(arguments: ["\u{0301}", "\u{FE0F}", "\u{200D}"])
    func delimiterMatchingIsIndependentOfTheFollowingUnicodeScalar(_ scalar: String) throws {
        let reasoning = scalar + "Reason"
        let visible = scalar + "After"
        let wireText = "Before<think>" + reasoning + "</think>" + visible
        let partitions = [
            [wireText],
            ["Before<th", "ink>" + reasoning + "</th", "ink>" + visible],
            wireText.unicodeScalars.map { String($0) },
        ]
        for chunks in partitions {
            let parser = HanlinChatStreamParser()
            var output = Output()
            for chunk in chunks {
                let line = try Self.line(content: chunk)
                let event = try parser.parseLive(line: line)
                output.append(try #require(event))
            }
            if let tail = parser.finishLive() { output.append(tail) }

            #expect(output.content.utf8.elementsEqual(("Before" + visible).utf8))
            #expect(output.reasoning.utf8.elementsEqual(reasoning.utf8))
            #expect(!output.done && output.finishReasons.isEmpty)
        }
    }

    @Test func consecutiveSegmentsAndLiteralNearPrefixesKeepTheirOriginalOrder() throws {
        let parser = HanlinChatStreamParser()
        var output = Output()
        for part in ["A<th", "inx>B<", "think>", "</think><thi", "nk>R1</th",
                     "ink>C<think>R2</think>D</thinX><th", "ink>E</think>F"] {
            output.append(try parse(parser, content: part))
        }
        if let tail = parser.finish() { output.append(tail) }
        #expect(output.content == "A<thinx>BCD</thinX>F")
        #expect(output.reasoning == "R1R2E")
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6])
    func unfinishedOpeningPrefixDrainsOnceAtEachRealTerminal(_ count: Int) throws {
        let prefix = String("<think>".prefix(count))
        for end in Ending.allCases {
            let parser = HanlinChatStreamParser()
            var output = Output()
            output.append(try parse(parser, content: "Visible" + prefix))
            #expect(output.content == "Visible")
            let terminal = try end.finish(parser)
            output.append(try #require(terminal))
            #expect(output.content == "Visible" + prefix && output.reasoning.isEmpty)
            #expect(terminal?.isDone == end.isDone)
            #expect(terminal?.finishReason == end.finishReason)
            #expect(parser.finish() == nil)
            #expect(parser.parse(line: "data: [DONE]")?.content == nil)
        }
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7])
    func unfinishedClosingPrefixRemainsReasoningAtEachRealTerminal(_ count: Int) throws {
        let prefix = String("</think>".prefix(count))
        for end in Ending.allCases {
            let parser = HanlinChatStreamParser()
            var output = Output()
            output.append(try parse(parser, content: "<think>Reason" + prefix))
            #expect(output.reasoning == "Reason")
            let terminal = try end.finish(parser)
            output.append(try #require(terminal))
            #expect(output.reasoning == "Reason" + prefix && output.content.isEmpty)
            #expect(terminal?.isDone == end.isDone)
            #expect(terminal?.finishReason == end.finishReason)
            #expect(parser.finish() == nil)
        }
    }

    @Test func dedicatedReasoningKeepsItsOrderWhileAClosingDelimiterResolves() throws {
        let parser = HanlinChatStreamParser()
        var output = Output()
        output.append(try parse(parser, content: "<think>A</"))
        output.append(try parse(parser, reasoning: "B"))
        output.append(try parse(parser, content: "th", reasoning: "C"))
        output.append(try parse(parser, content: "ink>Visible", reasoning: "D"))
        #expect(output.reasoning == "ABCD")
        #expect(output.content == "Visible")
        #expect(parser.finish() == nil)
    }

    @Test func dedicatedReasoningKeepsLiteralPrefixOrderWhenTheCandidateDoesNotClose() throws {
        let parser = HanlinChatStreamParser()
        var output = Output()
        output.append(try parse(parser, content: "<think>A</"))
        output.append(try parse(parser, reasoning: "B"))
        output.append(try parse(parser, content: "th", reasoning: "C"))
        output.append(try parse(parser, content: "iX</think>Visible", reasoning: "D"))
        #expect(output.reasoning == "A</BCthDiX")
        #expect(output.content == "Visible")
        #expect(parser.finish() == nil)
    }

    @Test func terminalWithoutDeltaDrainsInterleavedReasoningWithoutInventingSuccess() throws {
        let parser = HanlinChatStreamParser()
        var output = Output()
        output.append(try parse(parser, content: "<think>A</th"))
        output.append(try parse(parser, reasoning: "B"))
        let terminal = try #require(parser.parse(line: try Self.finishLine("tool_calls")))
        output.append(terminal)
        #expect(output.reasoning == "A</thB" && output.content.isEmpty)
        #expect(terminal.finishReason == "tool_calls" && !terminal.isDone)
        #expect(parser.finish() == nil)
    }

    @Test func aLargeDeltaAndManySegmentsKeepExactPayloadBytes() throws {
        let visible = String(repeating: "אב🙂", count: 16_000)
        let parser = HanlinChatStreamParser()
        var output = Output()
        output.append(try parse(parser, content: visible))
        output.append(try parse(parser, content: String(repeating: "<think>R</think>V", count: 1_000)))
        #expect(output.content.utf8.elementsEqual((visible + String(repeating: "V", count: 1_000)).utf8))
        #expect(output.reasoning == String(repeating: "R", count: 1_000))
        #expect(parser.finish() == nil)
    }

    @Test(.timeLimit(.minutes(1))) func originalOfflineReplayDrainsNaturalEOFWithoutClaimingAProviderCompletion() async throws {
        let line = try Self.line(content: "Visible<th") + "\n\n"
        let result = try await HanlinCapturedStreamReplay.replay(
            chunks: [.init(bytes: Data(line.utf8))], configuration: Self.model())
        #expect(result.directContent == "Visible<th" && result.directReasoning.isEmpty)
        #expect(result.directFinishReason == nil)
        #expect(result.warnings.contains("Source has no observed completion boundary."))
        #expect(result.fetchCount == 1)
    }

    #if os(iOS) || os(macOS) || os(watchOS) || os(tvOS) || os(visionOS)
    @Test(.timeLimit(.minutes(1))) func originalTransportPreservesOneByteUnicodeAndNaturalEOFTail() async throws {
        let text = "שָׁלוֹם🙂العربية漢字e\u{301}<th"
        let source = InlineBoundaryWireSource(wire: Data((try Self.line(content: text) + "\r\n\r\n").utf8),
                                             holdOpen: false)
        try await withWire(source) { engine, request, model in
            var output = Output()
            for try await event in await engine.stream(request: request, configuration: model,
                                                       transportObserver: source.observe) {
                output.append(event)
            }
            #expect(output.content.utf8.elementsEqual(text.utf8))
            #expect(output.reasoning.isEmpty && !output.done && output.finishReasons.isEmpty)
            #expect(source.captured == source.wire)
            #expect(source.endCount == 1 && source.endError == nil)
        }
    }

    @Test(.timeLimit(.minutes(1))) func originalTransportCancellationDoesNotPublishABufferedEOFOrManufactureCompletion() async throws {
        let source = InlineBoundaryWireSource(wire: Data((try Self.line(content: "Visible<th") + "\n\n").utf8),
                                             holdOpen: true)
        try await withWire(source) { engine, request, model in
            let consumer = Task {
                do {
                    for try await event in await engine.stream(request: request, configuration: model,
                                                               transportObserver: source.observe) {
                        source.consume(event)
                    }
                    source.consumerEnded(error: nil)
                } catch { source.consumerEnded(error: error) }
            }
            do {
                try await eventually { source.bodyDelivered && source.visible == "Visible" }
                #expect(source.endCount == 0)
                consumer.cancel()
                await join(consumer)
                try await eventually { source.stopped && source.endCount == 1 }
                #expect(source.visible == "Visible" && !source.sawDone)
                #expect(source.endError != nil)
                #expect(source.captured == source.wire)
            } catch {
                consumer.cancel()
                await join(consumer)
                await source.finishFailedObservation()
                throw error
            }
        }
    }

    @Test(.timeLimit(.minutes(1))) func originalTransportFailureRetainsItsFailureAndDoesNotFlushALateLiteralTail() async throws {
        let source = InlineBoundaryWireSource(wire: Data((try Self.line(content: "Visible<th") + "\n\n").utf8),
                                             holdOpen: true)
        try await withWire(source) { engine, request, model in
            let consumer = Task {
                do {
                    for try await event in await engine.stream(request: request, configuration: model,
                                                               transportObserver: source.observe) {
                        source.consume(event)
                    }
                    source.consumerEnded(error: nil)
                } catch { source.consumerEnded(error: error) }
            }
            do {
                try await eventually { source.bodyDelivered && source.visible == "Visible" }
                source.fail(URLError(.networkConnectionLost))
                await join(consumer)
                try await eventually { source.endCount == 1 }
                #expect(source.consumerErrorCode == URLError.networkConnectionLost.rawValue)
                #expect(source.endError != nil && !source.sawDone)
                #expect(source.visible == "Visible" && source.captured == source.wire)
            } catch {
                consumer.cancel()
                await join(consumer)
                await source.finishFailedObservation()
                throw error
            }
        }
    }
    #endif

    private struct Output {
        var content = "", reasoning = ""
        var done = false
        var finishReasons: [String] = []
        mutating func append(_ event: HanlinChatStreamEvent) {
            content += event.content ?? ""
            reasoning += event.reasoning ?? ""
            done = done || event.isDone
            if let reason = event.finishReason { finishReasons.append(reason) }
        }
    }

    private enum Ending: CaseIterable {
        case done, stop, length, eof
        var isDone: Bool { self == .done || self == .stop }
        var finishReason: String? {
            switch self { case .stop: "stop"; case .length: "length"; default: nil }
        }
        func finish(_ parser: HanlinChatStreamParser) throws -> HanlinChatStreamEvent? {
            switch self {
            case .done: parser.parse(line: "data: [DONE]")
            case .stop: try parser.parse(line: HanlinChatInlineThinkingBoundaryTests.finishLine("stop"))
            case .length: try parser.parse(line: HanlinChatInlineThinkingBoundaryTests.finishLine("length"))
            case .eof: parser.finish()
            }
        }
    }

    private func parse(_ parser: HanlinChatStreamParser, content: String? = nil,
                       reasoning: String? = nil) throws -> HanlinChatStreamEvent {
        try #require(parser.parse(line: try Self.line(content: content, reasoning: reasoning)))
    }

    private static func line(content: String? = nil, reasoning: String? = nil) throws -> String {
        var delta: [String: String] = [:]
        if let content { delta["content"] = content }
        if let reasoning { delta["reasoning_content"] = reasoning }
        let data = try JSONSerialization.data(withJSONObject: ["choices": [["delta": delta]]])
        return "data: " + String(decoding: data, as: UTF8.self)
    }

    private static func finishLine(_ reason: String) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: ["choices": [["finish_reason": reason]]])
        return "data: " + String(decoding: data, as: UTF8.self)
    }

    private static func model() -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(modelID: "original-inline-boundary", company: "OpenAI", apiType: "OpenAI",
            endpoint: "https://inline-boundary.invalid/chat", credential: "local-fixture")
    }

    private func eventually(_ condition: @Sendable () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition(), "The original owned transport did not reach its required state")
    }

    private func join(_ consumer: Task<Void, Never>) async {
        await withTaskCancellationHandler {
            await consumer.value
        } onCancel: {
            consumer.cancel()
        }
    }

    private func withWire(_ source: InlineBoundaryWireSource,
        operation: (HanlinChatEngine, URLRequest, HanlinChatModelConfiguration) async throws -> Void) async throws {
        InlineBoundaryWireProtocol.install(source)
        defer { InlineBoundaryWireProtocol.remove(source) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [InlineBoundaryWireProtocol.self]
        let engine = HanlinChatEngine(sessionConfiguration: configuration)
        let request = URLRequest(url: URL(string: "https://inline-boundary.invalid/" + source.id.uuidString)!)
        do {
            try await operation(engine, request, Self.model())
            let closed = await source.waitForOriginalTransportEnd()
            try #require(closed, "The original transport must close before fixture removal")
        } catch {
            await source.finishFailedObservation()
            throw error
        }
    }
}

private final class InlineBoundaryWireProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var sources: [UUID: InlineBoundaryWireSource] = [:]
    private let stateLock = NSLock()
    private var source: InlineBoundaryWireSource?
    private var isStopped = false

    static func install(_ source: InlineBoundaryWireSource) {
        lock.lock(); defer { lock.unlock() }
        precondition(sources[source.id] == nil)
        sources[source.id] = source
    }
    static func remove(_ source: InlineBoundaryWireSource) {
        lock.lock(); defer { lock.unlock() }
        if sources[source.id] === source { sources.removeValue(forKey: source.id) }
    }
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "inline-boundary.invalid"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let id = request.url.flatMap({ UUID(uuidString: $0.lastPathComponent) }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        Self.lock.lock()
        let selected = Self.sources[id]
        Self.lock.unlock()
        guard let selected else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable)); return
        }
        stateLock.lock()
        guard !isStopped else { stateLock.unlock(); selected.didStop(); return }
        source = selected
        stateLock.unlock()
        selected.start(self)
    }
    override func stopLoading() {
        stateLock.lock()
        isStopped = true
        let original = source
        stateLock.unlock()
        original?.didStop()
    }
}

private final class InlineBoundaryWireSource: @unchecked Sendable {
    let id = UUID()
    let wire: Data
    private let holdOpen: Bool
    private let queue = DispatchQueue(label: "hanlin.original.inline-boundary-fixture")
    private let lock = NSLock()
    private weak var loader: InlineBoundaryWireProtocol?
    private var stoppedValue = false, deliveredValue = false, finishedValue = false
    private var requestStartedValue = false
    private var capturedValue = Data(), visibleValue = ""
    private var endCountValue = 0, endErrorValue: String?
    private var sawDoneValue = false, consumerErrorCodeValue: Int?

    init(wire: Data, holdOpen: Bool) { self.wire = wire; self.holdOpen = holdOpen }

    private func locked<T>(_ operation: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }; return operation()
    }
    var stopped: Bool { locked { stoppedValue } }
    var bodyDelivered: Bool { locked { deliveredValue } }
    var captured: Data { locked { capturedValue } }
    var visible: String { locked { visibleValue } }
    var endCount: Int { locked { endCountValue } }
    var endError: String? { locked { endErrorValue } }
    var sawDone: Bool { locked { sawDoneValue } }
    var consumerErrorCode: Int? { locked { consumerErrorCodeValue } }

    func start(_ loader: InlineBoundaryWireProtocol) {
        locked { self.loader = loader }
        queue.async { [self, weak loader] in
            guard let loader, !stopped else { return }
            let response = HTTPURLResponse(url: loader.request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "text/event-stream"])!
            loader.client?.urlProtocol(loader, didReceive: response, cacheStoragePolicy: .notAllowed)
            for byte in wire {
                guard !stopped else { return }
                loader.client?.urlProtocol(loader, didLoad: Data([byte]))
            }
            locked { deliveredValue = true }
            if !holdOpen, !stopped {
                locked { finishedValue = true }
                loader.client?.urlProtocolDidFinishLoading(loader)
            }
        }
    }

    func didStop() { locked { stoppedValue = true; loader = nil } }

    func fail(_ error: URLError) {
        queue.async { [self] in
            let current = locked { () -> InlineBoundaryWireProtocol? in
                guard !stoppedValue && !finishedValue else { return nil }
                finishedValue = true
                return loader
            }
            if let current { current.client?.urlProtocol(current, didFailWithError: error) }
        }
    }

    func observe(_ event: HanlinChatTransportEvent) {
        locked {
            switch event {
            case .request: requestStartedValue = true
            case .bytes(_, let bytes): capturedValue.append(bytes)
            case .end(_, let error): endCountValue += 1; endErrorValue = error
            default: break
            }
        }
    }

    func consume(_ event: HanlinChatStreamEvent) {
        locked { visibleValue += event.content ?? ""; sawDoneValue = sawDoneValue || event.isDone }
    }

    func consumerEnded(error: Error?) {
        locked { consumerErrorCodeValue = error.map { ($0 as NSError).code } }
    }

    func waitForOriginalTransportEnd() async -> Bool {
        await Task.detached { [self] in
            for _ in 0..<500 {
                if locked({ !requestStartedValue || endCountValue == 1 }) { return true }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return false
        }.value
    }

    /// Used only after an already-failed observation, never to satisfy a successful
    /// cancellation/EOF assertion. Join the original transport before removing its
    /// unique registry entry, even if the test task itself was cancelled.
    func finishFailedObservation() async {
        fail(URLError(.cancelled))
        let closed = await waitForOriginalTransportEnd()
        if !closed { Issue.record("The failed observation did not close its original transport") }
    }
}
