import Foundation
import Dispatch
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HanlinScriptExtensions
import HanlinChatCore

private final class CompactRunHTTPState: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private var active: [String: CompactRunHTTPProtocol] = [:]
    private var stopped: [String] = []

    func reset() { lock.withLock { recorded = []; active = [:]; stopped = [] } }
    func start(_ request: URLRequest, prompt: String, owner: CompactRunHTTPProtocol) {
        lock.withLock { recorded.append(request); active[prompt] = owner }
    }
    func stop(_ prompt: String) { lock.withLock { stopped.append(prompt); active[prompt] = nil } }
    var requests: [URLRequest] { lock.withLock { recorded } }
    func stopCount(_ prompt: String) -> Int { lock.withLock { stopped.filter { $0 == prompt }.count } }
    func emit(_ prompt: String, text: String, finish: Bool = false) {
        let owner = lock.withLock { active[prompt] }
        owner?.emit(text, finish: finish)
    }
}

private final class CompactRunHTTPProtocol: URLProtocol, @unchecked Sendable {
    static let state = CompactRunHTTPState()
    private var prompt = ""
    private var responses = false

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "compact-fixture.invalid"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var captured = request
        var bytes = request.httpBody ?? Data()
        if bytes.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                bytes.append(contentsOf: buffer.prefix(count))
            }
        }
        captured.httpBody = bytes
        let body = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] ?? [:]
        responses = request.url?.path.hasSuffix("/responses") == true
        let messages = (body[responses ? "input" : "messages"] as? [[String: Any]]) ?? []
        if let last = messages.last(where: { $0["role"] as? String == "user" }) {
            if let text = last["content"] as? String { prompt = text }
            else { prompt = (last["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? "" }
        }
        Self.state.start(captured, prompt: prompt, owner: self)
        let response = HTTPURLResponse(url: request.url!, statusCode: prompt == "error" ? 503 : 200,
            httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": "text/event-stream", "x-request-id": "compact-original-fixture"
            ])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if prompt == "error" {
            client?.urlProtocol(self, didLoad: Data("fixture unavailable".utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if responses {
            event(["type": "response.output_item.added", "output_index": 0,
                   "item": ["id": "msg_fixture", "type": "message", "status": "in_progress",
                            "role": "assistant", "content": []]])
        }
        emit(prompt.hasPrefix("hold-") ? "partial-" + prompt : "שלום🙂",
             finish: !prompt.hasPrefix("hold-"))
    }

    func emit(_ text: String, finish: Bool) {
        if responses {
            event(["type": "response.output_text.delta", "item_id": "msg_fixture",
                   "output_index": 0, "content_index": 0, "delta": text])
            if finish {
                event(["type": "response.output_item.done", "output_index": 0,
                       "item": ["id": "msg_fixture", "type": "message", "status": "completed",
                                "role": "assistant", "content": [["type": "output_text", "text": text, "annotations": []]]]])
                event(["type": "response.completed", "response": ["id": "resp_fixture", "status": "completed",
                    "usage": ["input_tokens": 4, "output_tokens": 2]]])
            }
        } else {
            event(["choices": [["index": 0, "delta": ["content": text]]]])
            if finish {
                event(["choices": [["index": 0, "delta": [:], "finish_reason": "stop"]],
                       "usage": ["prompt_tokens": 4, "completion_tokens": 2, "total_tokens": 6]])
                client?.urlProtocol(self, didLoad: Data("data: [DONE]\n\n".utf8))
            }
        }
        if finish { client?.urlProtocolDidFinishLoading(self) }
    }

    private func event(_ value: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: value) else { return }
        var frame = Data("data: ".utf8)
        frame.append(data)
        frame.append(Data("\n\n".utf8))
        client?.urlProtocol(self, didLoad: frame)
    }

    override func stopLoading() { Self.state.stop(prompt) }
}

private final class CompactRunObservedEvents: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [HanlinChatStreamEvent] = []
    private var terminal = false
    private var wasCancelled = false
    func append(_ event: HanlinChatStreamEvent) { lock.withLock { values.append(event) } }
    func finish(_ error: (any Error)?) {
        lock.withLock {
            if let error = error as? HanlinCompactAgentError, case .cancelled = error { wasCancelled = true }
            terminal = true
        }
    }
    var events: [HanlinChatStreamEvent] { lock.withLock { values } }
    var text: String { lock.withLock { values.compactMap(\.content).joined() } }
    var finished: Bool { lock.withLock { terminal } }
    var cancelled: Bool { lock.withLock { wasCancelled } }
}

private final class CompactRunConfigurationState: @unchecked Sendable {
    private let lock = NSLock()
    private var current: HanlinCompactAgentConfiguration?
    private var loads = 0
    private var references: [String] = []
    init(_ current: HanlinCompactAgentConfiguration?) { self.current = current }
    func load() -> HanlinCompactAgentConfiguration? { lock.withLock { loads += 1; return current } }
    func replace(_ value: HanlinCompactAgentConfiguration) { lock.withLock { current = value } }
    func credential(_ reference: String) -> String {
        lock.withLock { references.append(reference) }
        return reference == "second-reference" ? "fixture-second" : "fixture-first"
    }
    var loadCount: Int { lock.withLock { loads } }
    var resolvedReferences: [String] { lock.withLock { references } }
}

private final class CompactPreparationGate: @unchecked Sendable {
    private let lock = NSLock()
    private let signal = DispatchSemaphore(value: 0)
    private var entered = false
    var hasEntered: Bool { lock.withLock { entered } }
    func wait() throws {
        lock.withLock { entered = true }
        if signal.wait(timeout: .now() + 5) != .success {
            throw NSError(domain: "CompactFixturePreparationDeadline", code: 1)
        }
    }
    func release() { signal.signal() }
}

@Suite("Original compact producer lifetime and compatibility", .serialized)
struct HanlinCompactAgentRunTests {
    private func configuration(_ apiType: String = "OpenAI",
                               reference: String? = nil, model: String = "fixture-model") -> HanlinCompactAgentConfiguration {
        .init(endpoint: URL(string: "https://compact-fixture.invalid/v1/" +
            (apiType == "OpenAI-Response" ? "responses" : "chat/completions"))!,
            apiKey: "fixture-only", credentialReference: reference, modelID: model,
            company: "OpenAI", systemPrompt: "Stable fixture instructions", apiType: apiType)
    }

    private func engine() -> HanlinChatEngine {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CompactRunHTTPProtocol.self]
        return HanlinChatEngine(sessionConfiguration: configuration)
    }

    private func makeClient(_ configuration: HanlinCompactAgentConfiguration) -> HanlinCompactAgentClient {
        HanlinCompactAgentClient(configurationLoader: { configuration }, engine: engine())
    }

    private func consume(_ run: HanlinCompactAgentRun, into observed: CompactRunObservedEvents) -> Task<Void, Never> {
        Task {
            do {
                for try await event in run.events { observed.append(event) }
                observed.finish(nil)
            } catch { observed.finish(error) }
        }
    }

    private func waitUntil(_ condition: @escaping @Sendable () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test(arguments: ["OpenAI", "OpenAI-Response"])
    func structuredEventsAndLegacyTextUseTheOriginalProvider(apiType: String) async throws {
        CompactRunHTTPProtocol.state.reset()
        let client = makeClient(configuration(apiType))
        let id = UUID()
        let run = try await client.start(messages: [.user("question")], systemContext: "selected context", runID: id)
        #expect(run.id == id)
        var events: [HanlinChatStreamEvent] = []
        for try await event in run.events { events.append(event) }
        #expect(events.compactMap(\.content).joined() == "שלום🙂")
        #expect(events.compactMap(\.responseMetadata).first?.providerRequestID == "compact-original-fixture")
        #expect(events.contains { $0.isDone })
        let usage = try #require(events.compactMap(\.tokenUsage).last)
        #expect(usage.inputTokens == 4 && usage.outputTokens == 2)
        #expect(events.allSatisfy { $0.toolCalls == nil && $0.audioDelta == nil })

        let text = try await client.stream(messages: [.user("legacy")], systemContext: "selected context")
        var actual = ""
        for try await delta in text { actual += delta }
        #expect(actual == "שלום🙂")
        let requests = CompactRunHTTPProtocol.state.requests
        #expect(requests.count == 2)
        for request in requests {
            let body = try #require(request.httpBody)
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(object["tools"] == nil)
            #expect(String(decoding: body, as: UTF8.self).contains("selected context"))
            #expect(String(decoding: body, as: UTF8.self).contains("Stable fixture instructions"))
        }
    }

    @Test(arguments: ["OpenAI", "OpenAI-Response"])
    func cancellationIsPerHandleAndOtherOriginalTransportContinues(apiType: String) async throws {
        CompactRunHTTPProtocol.state.reset()
        let client = makeClient(configuration(apiType))
        let first = try await client.start(messages: [.user("hold-first")])
        let second = try await client.start(messages: [.user("hold-second")])
        #expect(first.id != second.id)
        let firstEvents = CompactRunObservedEvents(), secondEvents = CompactRunObservedEvents()
        let firstReader = consume(first, into: firstEvents), secondReader = consume(second, into: secondEvents)
        defer { first.cancel(); second.cancel(); firstReader.cancel(); secondReader.cancel() }
        try await waitUntil { firstEvents.text == "partial-hold-first" && secondEvents.text == "partial-hold-second" }
        await first.cancelAndWait()
        try await waitUntil { firstEvents.finished && CompactRunHTTPProtocol.state.stopCount("hold-first") > 0 }
        await firstReader.value
        #expect(firstEvents.cancelled)
        #expect(!secondEvents.finished && CompactRunHTTPProtocol.state.stopCount("hold-second") == 0)
        CompactRunHTTPProtocol.state.emit("hold-second", text: "-still-active", finish: true)
        try await waitUntil { secondEvents.finished }
        await secondReader.value
        #expect(secondEvents.text == "partial-hold-second-still-active")
        #expect(!secondEvents.cancelled)
    }

    @Test
    func eachTurnReloadsConfigurationAndResolvesOnlyItsCredential() async throws {
        CompactRunHTTPProtocol.state.reset()
        let state = CompactRunConfigurationState(configuration(reference: "first-reference", model: "first-model"))
        let client = HanlinCompactAgentClient(configurationLoader: { state.load() },
            credentialResolver: { state.credential($0) }, engine: engine())
        for index in 0..<2 {
            if index == 1 { state.replace(configuration(reference: "second-reference", model: "second-model")) }
            let run = try await client.start(messages: [.user("question")])
            for try await _ in run.events {}
        }
        let requests = CompactRunHTTPProtocol.state.requests
        try #require(requests.count == 2)
        #expect(requests.map { $0.value(forHTTPHeaderField: "Authorization") } ==
                ["Bearer fixture-first", "Bearer fixture-second"])
        let models = try requests.map { request in
            let body = try #require(request.httpBody)
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            return object["model"] as? String
        }
        #expect(models == ["first-model", "second-model"])
        #expect(state.loadCount == 2 && state.resolvedReferences == ["first-reference", "second-reference"])
    }

    @Test
    func cancelledCallerDoesNotLoadConfigurationOrStartTransport() async throws {
        CompactRunHTTPProtocol.state.reset()
        let state = CompactRunConfigurationState(configuration())
        let client = HanlinCompactAgentClient(configurationLoader: { state.load() }, engine: engine())
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.start(messages: [.user("question")])
        }
        do {
            let run = try await task.value
            await run.cancelAndWait()
            Issue.record("An already-cancelled caller created a producer.")
        } catch HanlinCompactAgentError.cancelled {}
        #expect(state.loadCount == 0 && CompactRunHTTPProtocol.state.requests.isEmpty)
    }

    @Test
    func cancellationDuringOriginalConfigurationLoadDoesNotStartTransport() async throws {
        CompactRunHTTPProtocol.state.reset()
        let gate = CompactPreparationGate()
        let config = configuration()
        let client = HanlinCompactAgentClient(configurationLoader: {
            try gate.wait()
            return config
        }, engine: engine())
        let task = Task { try await client.start(messages: [.user("question")]) }
        defer { gate.release(); task.cancel() }
        try await waitUntil { gate.hasEntered }
        task.cancel()
        gate.release()
        do {
            let run = try await task.value
            await run.cancelAndWait()
            Issue.record("Cancelled preparation created a native request.")
        } catch HanlinCompactAgentError.cancelled {}
        #expect(CompactRunHTTPProtocol.state.requests.isEmpty)
    }

    @Test
    func originalProviderFailureRetainsCompactErrorMapping() async throws {
        CompactRunHTTPProtocol.state.reset()
        let run = try await makeClient(configuration()).start(messages: [.user("error")])
        do {
            for try await _ in run.events {}
            Issue.record("The original provider failure was hidden.")
        } catch HanlinCompactAgentError.serverError(let status, let message) {
            #expect(status == 503 && message == "fixture unavailable")
        }
        #expect(CompactRunHTTPProtocol.state.requests.count == 1)
    }

    @Test
    func cancellingLegacyConsumptionStopsTheOriginalTransport() async throws {
        CompactRunHTTPProtocol.state.reset()
        let client = makeClient(configuration())
        let source = try await client.stream(messages: [.user("hold-legacy")])
        let observed = CompactRunObservedEvents()
        let reader = Task {
            do {
                for try await text in source { observed.append(.init(content: text)) }
                observed.finish(nil)
            } catch { observed.finish(error) }
        }
        defer { reader.cancel() }
        try await waitUntil { observed.text == "partial-hold-legacy" }
        reader.cancel()
        try await waitUntil { observed.finished && CompactRunHTTPProtocol.state.stopCount("hold-legacy") > 0 }
        await reader.value
        #expect(observed.text == "partial-hold-legacy")
    }
}
