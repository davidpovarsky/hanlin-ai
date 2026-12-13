import AISDKProvider
import AISDKProviderUtils
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HanlinChatCore

/// Exercises the original parser, model wrapper, provider adapters and transport.
/// All response bytes are local fixtures; no external provider endpoint is called.
@Suite("Original provider refusal boundaries", .serialized, .timeLimit(.minutes(1)))
struct HanlinProviderRefusalTests {
    private static let refusalText = "  לא אוכל🙂 العربية 漢字 e\u{301}\r\n"
    private static let partialText = "Already visible שלום🙂"

    @Test func parserPreservesEveryRefusalScalarAndOriginalFinishReason() throws {
        let parser = HanlinChatStreamParser()
        var state = HanlinProviderRefusalState()
        var fragments: [String] = []
        for scalar in Self.refusalText.unicodeScalars {
            let original = String(scalar)
            let event = try #require(parser.parse(line: try Self.line(delta: ["refusal": original])))
            #expect(event.content == nil && event.reasoning == nil)
            fragments.append(try #require(event.refusal))
            state.observe(fragment: event.refusal, finishReason: event.finishReason)
        }
        let terminal = try #require(parser.parse(line: try Self.line(delta: [:], finish: "content_filter")))
        state.observe(fragment: terminal.refusal, finishReason: terminal.finishReason)
        let refusal = try #require(state.error)
        #expect(fragments.joined().utf8.elementsEqual(Self.refusalText.utf8))
        #expect(refusal.message.utf8.elementsEqual(Self.refusalText.utf8))
        #expect(refusal.errorDescription == Self.refusalText)
        #expect(refusal.providerFinishReason == "content_filter")
        #expect(parser.finish() == nil)
    }

    @Test(arguments: ["null", "empty", "number", "bool", "object", "array"])
    func placeholdersAndWrongTypedRefusalRetainTheOrdinaryAnswer(_ representation: String) async throws {
        let raw: Any
        switch representation {
        case "null": raw = NSNull()
        case "empty": raw = ""
        case "number": raw = 17
        case "bool": raw = false
        case "object": raw = ["text": "not a refusal string"]
        default: raw = ["not a refusal string"]
        }
        let chunk = try Self.line(delta: ["content": Self.partialText, "refusal": raw], finish: "stop")
        let event = try #require(HanlinChatStreamParser().parse(line: chunk))
        var state = HanlinProviderRefusalState()
        state.observe(fragment: event.refusal, finishReason: event.finishReason)
        #expect(state.error == nil)
        #expect(event.content == Self.partialText && event.isDone)

        let fixture = Self.emulator(native: false, chunks: [chunk + "\n\n"])
        let observed = try await Self.collectSDK(fixture, native: false)
        #expect(observed.error == nil && observed.text == Self.partialText)
        #expect(observed.finished == 1 && fixture.requestCount == 1)
    }

    @Test(arguments: [
        "native/stop", "native/length", "native/content_filter", "native/done", "native/eof",
        "compatible/stop", "compatible/length", "compatible/content_filter", "compatible/done", "compatible/eof"
    ])
    func originalSDKAdaptersPreserveRefusalAndNeverRetryAnExplicitRefusal(_ scenario: String) async throws {
        let parts = scenario.split(separator: "/"), native = parts[0] == "native", ending = String(parts[1])
        let fixture = Self.emulator(native: native, chunks: try Self.refusalChunks(ending: ending, partial: true))
        let observed = try await Self.collectSDK(fixture, native: native)
        let error = try #require(observed.error as? HanlinProviderRefusalError)
        #expect(error.message.utf8.elementsEqual(Self.refusalText.utf8))
        #expect(error.providerFinishReason == Self.rawFinish(ending))
        #expect(observed.text == Self.partialText && observed.finished == 0)
        #expect(fixture.requestCount == 1)
        #expect(fixture.allRequests.first?.httpMethod == "POST")
    }

    @Test(arguments: [false, true])
    func refusalOnlyDoesNotBecomeBlankSuccessOrAnEmptyResponseRetry(_ native: Bool) async throws {
        let fixture = Self.emulator(native: native, chunks: try Self.refusalChunks(ending: "stop", partial: false))
        let observed = try await Self.collectSDK(fixture, native: native)
        #expect(observed.error as? HanlinProviderRefusalError == .init(message: Self.refusalText, providerFinishReason: "stop"))
        #expect(observed.text.isEmpty && observed.finished == 0)
        #expect(fixture.requestCount == 1)
    }

    @Test(arguments: [false, true])
    func originalOfflineReplayReportsBothRefusalsWithoutReplayingTheCapturedResponse(_ native: Bool) async throws {
        let wire = Data(try Self.refusalChunks(ending: "length", partial: true).joined().utf8)
        let result = try await HanlinCapturedStreamReplay.replay(
            chunks: wire.map { .init(bytes: Data([$0])) }, configuration: Self.model(native: native))
        let direct = try #require(result.directRefusal), sdk = try #require(result.sdkRefusal)
        #expect(direct == sdk && direct.providerFinishReason == "length")
        #expect(direct.message.utf8.elementsEqual(Self.refusalText.utf8))
        #expect(result.directContent == Self.partialText && result.sdkContent == Self.partialText)
        #expect(result.sdkFinishReason == nil && result.sdkError != nil)
        #expect(result.directFinishReason == "length" && result.fetchCount == 1)
        #expect(result.firstContentMismatchByteOffset == nil)
    }

    @Test(arguments: ["default", "off", "on"])
    func privateRawCapturePreservesEveryOriginalOptionAndCallerVisibility(_ setting: String) async throws {
        let raw = try Self.raw(delta: ["content": "Visible"])
        let fixture = ModelFixture(responses: [Self.response([
            .raw(rawValue: raw), .textStart(id: "t", providerMetadata: nil),
            .textDelta(id: "t", delta: "Visible", providerMetadata: nil),
            .textEnd(id: "t", providerMetadata: nil), Self.finish("stop")
        ])])
        let includeRaw: Bool? = setting == "default" ? nil : setting == "on"
        let options = LanguageModelV3CallOptions(
            prompt: [.user(content: [.text(.init(text: "Original prompt"))], providerOptions: nil)],
            maxOutputTokens: 321, temperature: 0.2, stopSequences: ["END"], topP: 0.8, topK: 7,
            presencePenalty: 0.3, frequencyPenalty: 0.4,
            responseFormat: .json(schema: ["type": .string("object")], name: "original", description: "kept"),
            seed: 23, tools: [.function(.init(name: "original_tool", inputSchema: ["type": .string("object")],
                                               description: "Original tool"))],
            toolChoice: .required, includeRawChunks: includeRaw,
            abortSignal: { false }, headers: ["X-Original": "kept"],
            providerOptions: ["original": ["flag": .bool(true)]])
        let observed = await Self.collectModel(fixture, captures: true, options: options)
        let received = try #require(await fixture.options.first)
        #expect(observed.error == nil)
        #expect(received.includeRawChunks == true && received.abortSignal?() == false)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let receivedPrompt = try encoder.encode(received.prompt)
        let originalPrompt = try encoder.encode(options.prompt)
        #expect(receivedPrompt == originalPrompt)
        #expect(received.maxOutputTokens == 321 && received.temperature == 0.2 && received.stopSequences == ["END"])
        #expect(received.topP == 0.8 && received.topK == 7 && received.presencePenalty == 0.3 && received.frequencyPenalty == 0.4)
        #expect(received.responseFormat == options.responseFormat && received.seed == 23)
        #expect(received.tools?.count == 1 && received.toolChoice == options.toolChoice)
        let receivedTools = try encoder.encode(received.tools)
        let originalTools = try encoder.encode(options.tools)
        #expect(receivedTools == originalTools)
        #expect(received.headers == options.headers && received.providerOptions == options.providerOptions)
        #expect(observed.parts.filter { if case .raw = $0 { true } else { false } }.count == (setting == "on" ? 1 : 0))
        #expect(observed.parts.last == Self.finish("stop"))
        #expect(await fixture.options.count == 1)
    }

    @Test func nonChatWrapperPreservesItsOriginalRawPolicyAndMeaning() async throws {
        let raw = try Self.raw(delta: ["refusal": Self.refusalText])
        let fixture = ModelFixture(responses: [Self.response([
            .raw(rawValue: raw), .textDelta(id: "t", delta: "Original non-chat output", providerMetadata: nil),
            Self.finish("stop")
        ])])
        let observed = await Self.collectModel(fixture, captures: false)
        #expect(observed.error == nil && observed.parts.last == Self.finish("stop"))
        #expect(observed.parts.contains(.raw(rawValue: raw)))
        #expect(await fixture.options.first?.includeRawChunks == nil)
        #expect(await fixture.options.count == 1)
    }

    @Test func privateRawChunksDoNotTurnTheOriginalEmptyRetryIntoVisibleOutput() async throws {
        let fixture = ModelFixture(responses: [
            Self.response([.raw(rawValue: try Self.raw(delta: ["refusal": NSNull()])), Self.finish("stop")]),
            Self.response([.raw(rawValue: try Self.raw(delta: ["refusal": ""])),
                           .textDelta(id: "t", delta: "Recovered", providerMetadata: nil), Self.finish("stop")])
        ])
        let observed = await Self.collectModel(fixture, captures: true)
        #expect(observed.error == nil)
        #expect(observed.parts.contains(.textDelta(id: "t", delta: "Recovered", providerMetadata: nil)))
        #expect(await fixture.options.count == 2)
        #expect(await fixture.options.allSatisfy { $0.includeRawChunks == true })
        #expect(!observed.parts.contains { if case .raw = $0 { true } else { false } })
    }

    @Test func priorToolActivityIsNotReplayedOrCompletedAfterRefusal() async throws {
        let start = LanguageModelV3StreamPart.toolInputStart(id: "old", toolName: "original",
            providerMetadata: nil, providerExecuted: false, dynamic: nil, title: nil)
        let end = LanguageModelV3StreamPart.toolInputEnd(id: "old", providerMetadata: nil)
        let call = LanguageModelV3StreamPart.toolCall(.init(toolCallId: "old", toolName: "original", input: "{}"))
        let fixture = ModelFixture(responses: [Self.response([
            start, .toolInputDelta(id: "old", delta: "{", providerMetadata: nil),
            .raw(rawValue: try Self.raw(delta: ["refusal": Self.refusalText])),
            .toolInputDelta(id: "old", delta: "}", providerMetadata: nil), end, call, Self.finish("tool_calls")
        ])])
        let observed = await Self.collectModel(fixture, captures: true)
        #expect(observed.error as? HanlinProviderRefusalError == .init(message: Self.refusalText, providerFinishReason: "tool_calls"))
        #expect(observed.parts == [start, .toolInputDelta(id: "old", delta: "{", providerMetadata: nil)])
        #expect(await fixture.options.count == 1)
    }

    @Test(arguments: [false, true])
    func originalSDKCannotDispatchAToolFromTheSameRefusedChunk(_ native: Bool) async throws {
        let calls: [[String: Any]] = [["index": 0, "id": "refused-call", "type": "function",
                                      "function": ["name": "original_tool", "arguments": "{}"]]]
        let fixture = Self.emulator(native: native, chunks: [
            try Self.line(delta: ["refusal": Self.refusalText, "tool_calls": calls], finish: "tool_calls") + "\n\n",
            "data: [DONE]\n\n"
        ])
        let counter = Counter()
        let tool = HanlinAISDKToolDefinition(name: "original_tool", description: "Fixture tool",
            inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8),
            execute: { _, _ in await counter.increment(); return .init(modelText: "Must not dispatch") })
        let observed = try await Self.collectSDK(fixture, native: native, tools: [tool])
        #expect(observed.error is HanlinProviderRefusalError && observed.finished == 0)
        #expect(await counter.value == 0)
        #expect(fixture.requestCount == 1)
        #expect(!observed.events.contains { if case .toolCall = $0 { true } else { false } })
    }

    @Test func originalSDKErrorPartIsNotReplacedByARefusal() async throws {
        let original = LanguageModelV3StreamPart.error(error: ["code": .string("original-error")])
        let fixture = ModelFixture(responses: [Self.response([
            .raw(rawValue: try Self.raw(delta: ["refusal": Self.refusalText])), original
        ])])
        let observed = await Self.collectModel(fixture, captures: true)
        #expect(observed.error == nil && observed.parts.last == original)
        #expect(await fixture.options.count == 1)
        #expect(!observed.parts.contains { if case .finish = $0 { true } else { false } })
    }

    @Test func thrownNetworkFailureIsNotReplacedByARefusal() async throws {
        let fixture = ModelFixture(responses: [Self.response([
            .raw(rawValue: try Self.raw(delta: ["refusal": Self.refusalText]))
        ], error: URLError(.networkConnectionLost))])
        let observed = await Self.collectModel(fixture, captures: true)
        #expect((observed.error as? URLError)?.code == .networkConnectionLost)
        #expect(!(observed.error is HanlinProviderRefusalError))
        #expect(await fixture.options.count == 1)
    }

    @Test func cancelledSDKConsumerDrainsItsOriginalStreamWithoutRefusalCompletion() async throws {
        let pair = AsyncThrowingStream<LanguageModelV3StreamPart, Error>.makeStream()
        let observation = ModelObservation()
        pair.continuation.onTermination = { _ in Task { await observation.terminated() } }
        let fixture = ModelFixture(responses: [{ _ in .init(stream: pair.stream) }])
        let model = HanlinNonEmptyLanguageModel(base: Model(fixture: fixture), capturesChatRefusal: true)
        let stream = try await model.doStream(options: .init(prompt: [])).stream
        let consumer = Task {
            do { for try await part in stream { await observation.append(part) } }
            catch { await observation.failed(error) }
        }
        do {
            pair.continuation.yield(.raw(rawValue: try Self.raw(delta: ["refusal": Self.refusalText])))
            pair.continuation.yield(.textDelta(id: "t", delta: "Observed after refusal", providerMetadata: nil))
            try await Self.eventually { await observation.hasText }
            consumer.cancel()
            await consumer.value
            try await Self.eventually { await observation.ended }
            #expect(await observation.refusalFailure == false)
            #expect(await observation.finished == false)
            #expect(await fixture.options.count == 1)
        } catch {
            consumer.cancel()
            pair.continuation.finish(throwing: CancellationError())
            await consumer.value
            throw error
        }
    }

    #if os(iOS) || os(macOS) || os(watchOS) || os(tvOS) || os(visionOS)
    @Test(arguments: ["stop", "length", "content_filter", "done", "eof"])
    func originalDirectTransportCannotPublishRefusedCompletionOrToolDispatch(_ ending: String) async throws {
        let calls: [[String: Any]] = [["index": 0, "id": "refused-call", "type": "function",
                                      "function": ["name": "original_tool", "arguments": "{}"]]]
        var chunks = try Self.refusalChunks(ending: "eof", partial: true)
        chunks.append(try Self.line(delta: ["tool_calls": calls]) + "\n\n")
        chunks += try Self.endingChunks(ending)
        let source = RefusalWireSource(wire: Data(chunks.joined().utf8), holdOpen: false)
        try await withWire(source) { engine, request, model in
            var failure: (any Error)?
            do {
                for try await event in await engine.stream(request: request, configuration: model,
                                                           transportObserver: source.observe) { source.consume(event) }
            } catch { failure = error }
            let refusal = try #require(failure as? HanlinProviderRefusalError)
            #expect(refusal.message.utf8.elementsEqual(Self.refusalText.utf8))
            #expect(refusal.providerFinishReason == Self.rawFinish(ending))
            #expect(source.visible == Self.partialText && !source.sawDone && !source.sawTool)
            #expect(source.finishReasons.isEmpty && source.endCount == 1 && source.endError != nil)
            #expect(source.refusalText.utf8.elementsEqual(Self.refusalText.utf8))
            #expect(source.wire.starts(with: source.captured))
        }
    }

    @Test func directNetworkFailureKeepsItsOriginalCauseAfterRefusal() async throws {
        let source = RefusalWireSource(wire: Data(try Self.refusalChunks(ending: "eof", partial: true).joined().utf8),
                                       holdOpen: true)
        try await withWire(source) { engine, request, model in
            let consumer = Self.consume(engine, request: request, model: model, source: source)
            do {
                try await Self.eventually { source.bodyDelivered && source.refusalText == Self.refusalText }
                source.fail(URLError(.networkConnectionLost))
                await consumer.value
                try await Self.eventually { source.endCount == 1 }
                #expect(source.consumerErrorCode == URLError.networkConnectionLost.rawValue)
                #expect(!source.consumerIsRefusal && !source.sawDone && source.finishReasons.isEmpty)
                #expect(source.visible == Self.partialText && source.endError != nil)
            } catch {
                consumer.cancel()
                await consumer.value
                await source.finishFailedObservation()
                throw error
            }
        }
    }

    @Test func directCancellationDoesNotPublishARefusalOrSuccessfulCompletion() async throws {
        let source = RefusalWireSource(wire: Data(try Self.refusalChunks(ending: "eof", partial: true).joined().utf8),
                                       holdOpen: true)
        try await withWire(source) { engine, request, model in
            let consumer = Self.consume(engine, request: request, model: model, source: source)
            do {
                try await Self.eventually { source.bodyDelivered && source.refusalText == Self.refusalText }
                consumer.cancel()
                await consumer.value
                try await Self.eventually { source.stopped && source.endCount == 1 }
                #expect(!source.consumerIsRefusal && !source.sawDone && source.finishReasons.isEmpty)
                #expect(source.visible == Self.partialText && source.endError != nil)
            } catch {
                consumer.cancel()
                await consumer.value
                await source.finishFailedObservation()
                throw error
            }
        }
    }
    #endif

    private actor Counter {
        private(set) var value = 0
        func increment() { value += 1 }
    }

    private actor ModelFixture {
        typealias Response = @Sendable (LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult
        var responses: [Response]
        private(set) var options: [LanguageModelV3CallOptions] = []
        init(responses: [Response]) { self.responses = responses }
        func stream(_ options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            self.options.append(options)
            guard !responses.isEmpty else { throw URLError(.resourceUnavailable) }
            return try await responses.removeFirst()(options)
        }
    }

    private struct Model: LanguageModelV3 {
        let fixture: ModelFixture
        let provider = "original-refusal-fixture", modelId = "original-model"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { [:] } }
        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw URLError(.unsupportedURL)
        }
        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream(options)
        }
    }

    private actor ModelObservation {
        private(set) var ended = false, hasText = false, finished = false, refusalFailure = false
        func append(_ part: LanguageModelV3StreamPart) {
            if case .textDelta = part { hasText = true }
            if case .finish = part { finished = true }
        }
        func failed(_ error: any Error) { refusalFailure = error is HanlinProviderRefusalError }
        func terminated() { ended = true }
    }

    private struct ModelResult {
        var parts: [LanguageModelV3StreamPart] = []
        var error: (any Error)?
    }

    private static func response(_ parts: [LanguageModelV3StreamPart], error: URLError? = nil) -> ModelFixture.Response {
        { _ in .init(stream: AsyncThrowingStream { continuation in
            for part in parts { continuation.yield(part) }
            if let error { continuation.finish(throwing: error) } else { continuation.finish() }
        }) }
    }

    private static func collectModel(_ fixture: ModelFixture, captures: Bool,
                                     options: LanguageModelV3CallOptions = .init(prompt: [])) async -> ModelResult {
        var result = ModelResult()
        do {
            let stream = try await HanlinNonEmptyLanguageModel(base: Model(fixture: fixture),
                capturesChatRefusal: captures).doStream(options: options).stream
            for try await part in stream { result.parts.append(part) }
        } catch { result.error = error }
        return result
    }

    private struct SDKResult {
        var events: [HanlinAISDKStreamEvent] = []
        var error: (any Error)?
        var text: String { events.compactMap { if case .textDelta(let text) = $0 { text } else { nil } }.joined() }
        var finished: Int { events.filter { if case .finished = $0 { true } else { false } }.count }
    }

    @MainActor
    private static func collectSDK(_ fixture: StatefulProviderEmulator, native: Bool,
                                   tools: [HanlinAISDKToolDefinition] = []) async throws -> SDKResult {
        let engine = try HanlinAISDKAgentEngine(configuration: Self.model(native: native),
                                                fetch: fixture.makeFetchFunction())
        let control = HanlinAISDKRunControl()
        var result = SDKResult()
        do {
            let stream = try await engine.stream(messages: [.init(role: .user, text: "Original refusal fixture")],
                baseSystemPrompt: nil, tools: tools, maxSteps: 1, runControl: control,
                prepareStep: { _ in .init(activeToolAliases: tools.map(\.name)) })
            for try await event in stream { result.events.append(event) }
        } catch { result.error = error }
        await control.waitUntilFinished()
        return result
    }

    private static func emulator(native: Bool, chunks: [String]) -> StatefulProviderEmulator {
        StatefulProviderEmulator(profile: native ? .openAINativeChat : .openAICompatiblePlain,
            scenarioName: "original-provider-refusal", roundExpectations: [
                0: .init(urlPathSuffix: "/chat/completions", requiredHeaders: ["Authorization": "Bearer local-fixture"])
            ], roundResponses: [0: .sseChunks(chunks)])
    }

    private static func model(native: Bool = false) -> HanlinChatModelConfiguration {
        .init(modelID: "gpt-4o-mini", company: native ? "OPENAI" : "COMPATIBLE", apiType: "OpenAI",
              endpoint: URL(string: native ? "https://api.openai.com/v1" : "https://refusal.invalid/v1")!,
              apiKey: "local-fixture", supportsToolUse: true)
    }

    private static func finish(_ raw: String) -> LanguageModelV3StreamPart {
        let unified: LanguageModelV3FinishReason.Unified
        switch raw {
        case "tool_calls": unified = .toolCalls
        case "length": unified = .length
        case "content_filter": unified = .contentFilter
        default: unified = .stop
        }
        return .finish(finishReason: .init(unified: unified, raw: raw), usage: .init(), providerMetadata: nil)
    }

    private static func raw(delta: [String: Any], finish: String? = nil) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: payload(delta: delta, finish: finish)))
    }

    private static func line(delta: [String: Any], finish: String? = nil) throws -> String {
        "data: " + String(decoding: try JSONSerialization.data(withJSONObject: payload(delta: delta, finish: finish)),
                          as: UTF8.self)
    }

    private static func payload(delta: [String: Any], finish: String?) -> [String: Any] {
        ["id": "original-refusal", "object": "chat.completion.chunk", "created": 1, "model": "gpt-4o-mini",
         "choices": [["index": 0, "delta": delta, "finish_reason": finish as Any? ?? NSNull()]]]
    }

    private static func rawFinish(_ ending: String) -> String? {
        ["done", "eof"].contains(ending) ? nil : ending
    }

    private static func endingChunks(_ ending: String) throws -> [String] {
        if ending == "eof" { return [] }
        if ending == "done" { return ["data: [DONE]\n\n"] }
        return [try line(delta: [:], finish: ending) + "\n\n", "data: [DONE]\n\n"]
    }

    private static func refusalChunks(ending: String, partial: Bool) throws -> [String] {
        var chunks: [String] = []
        if partial { chunks.append(try line(delta: ["role": "assistant", "content": partialText]) + "\n\n") }
        for scalar in refusalText.unicodeScalars { chunks.append(try line(delta: ["refusal": String(scalar)]) + "\n\n") }
        return chunks + (try endingChunks(ending))
    }

    private static func eventually(_ condition: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !(await condition()), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(await condition(), "The original owned producer did not reach its required state")
    }

    private static func consume(_ engine: HanlinChatEngine, request: URLRequest,
                                model: HanlinChatModelConfiguration, source: RefusalWireSource) -> Task<Void, Never> {
        Task {
            do {
                for try await event in await engine.stream(request: request, configuration: model,
                                                           transportObserver: source.observe) { source.consume(event) }
                source.consumerEnded(error: nil)
            } catch { source.consumerEnded(error: error) }
        }
    }

    private func withWire(_ source: RefusalWireSource,
        operation: (HanlinChatEngine, URLRequest, HanlinChatModelConfiguration) async throws -> Void) async throws {
        RefusalWireProtocol.install(source)
        defer { RefusalWireProtocol.remove(source) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RefusalWireProtocol.self]
        let engine = HanlinChatEngine(sessionConfiguration: configuration)
        let request = URLRequest(url: URL(string: "https://refusal.invalid/" + source.id.uuidString)!)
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

// The original inline-boundary URLProtocol fixture lifecycle is retained below.
private final class RefusalWireProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var sources: [UUID: RefusalWireSource] = [:]
    private let stateLock = NSLock()
    private var source: RefusalWireSource?
    private var isStopped = false

    static func install(_ source: RefusalWireSource) {
        lock.lock(); defer { lock.unlock() }
        precondition(sources[source.id] == nil)
        sources[source.id] = source
    }
    static func remove(_ source: RefusalWireSource) {
        lock.lock(); defer { lock.unlock() }
        if sources[source.id] === source { sources.removeValue(forKey: source.id) }
    }
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "refusal.invalid"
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

private final class RefusalWireSource: @unchecked Sendable {
    let id = UUID()
    let wire: Data
    private let holdOpen: Bool
    private let queue = DispatchQueue(label: "hanlin.original.refusal-fixture")
    private let lock = NSLock()
    private weak var loader: RefusalWireProtocol?
    private var stoppedValue = false, deliveredValue = false, finishedValue = false
    private var requestStartedValue = false
    private var capturedValue = Data(), visibleValue = ""
    private var endCountValue = 0, endErrorValue: String?
    private var sawDoneValue = false, consumerErrorCodeValue: Int?
    private var sawToolValue = false, consumerIsRefusalValue = false
    private var refusalValue = "", finishReasonsValue: [String] = []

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
    var sawTool: Bool { locked { sawToolValue } }
    var consumerIsRefusal: Bool { locked { consumerIsRefusalValue } }
    var refusalText: String { locked { refusalValue } }
    var finishReasons: [String] { locked { finishReasonsValue } }

    func start(_ loader: RefusalWireProtocol) {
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
            let current = locked { () -> RefusalWireProtocol? in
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
        locked {
            visibleValue += event.content ?? ""
            refusalValue += event.refusal ?? ""
            sawDoneValue = sawDoneValue || event.isDone
            sawToolValue = sawToolValue || event.toolCalls != nil
            if let reason = event.finishReason { finishReasonsValue.append(reason) }
        }
    }

    func consumerEnded(error: Error?) {
        locked {
            consumerErrorCodeValue = error.map { ($0 as NSError).code }
            consumerIsRefusalValue = error is HanlinProviderRefusalError
        }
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
