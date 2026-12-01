import AISDKProvider
import AISDKProviderUtils
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

private struct RuntimeProviderCall: Sendable {
    let temperature: Double?
    let maximumOutputTokens: Int?
    let options: ProviderOptions?
    let abortSignal: (@Sendable () -> Bool)?
}

/// Captures options at the original SDK provider boundary and can leave a real
/// stream pending. This fixture makes no external-provider or device claim.
private actor RuntimeModelSource {
    enum Behavior: Sendable { case immediate, held, heldUntilAbort, toolThenText }
    private var behavior: Behavior
    private var streams: [Int: AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation] = [:]
    private(set) var calls: [RuntimeProviderCall] = []
    private(set) var cancelled = Set<Int>()
    private(set) var observedProviderAbort = Set<Int>()
    private var abortWatchers: [Int: Task<Void, Never>] = [:]

    init(_ behavior: Behavior = .immediate) { self.behavior = behavior }

    func setBehavior(_ behavior: Behavior) { self.behavior = behavior }

    func open(_ options: LanguageModelV3CallOptions) -> LanguageModelV3StreamResult {
        calls.append(.init(temperature: options.temperature, maximumOutputTokens: options.maxOutputTokens,
                           options: options.providerOptions, abortSignal: options.abortSignal))
        let id = calls.count
        let pair = AsyncThrowingStream<LanguageModelV3StreamPart, Error>.makeStream()
        streams[id] = pair.continuation
        pair.continuation.onTermination = { [weak self] termination in
            let wasCancelled: Bool
            if case .cancelled = termination { wasCancelled = true } else { wasCancelled = false }
            Task { await self?.recordTermination(id, wasCancelled: wasCancelled) }
        }
        switch behavior {
        case .held: break
        case .heldUntilAbort:
            // A provider owns its native task/transport. Observe the actual SDK
            // call option instead of pretending result.stop() forcibly cancels it.
            if let signal = options.abortSignal {
                abortWatchers[id] = Task { [weak self] in
                    do {
                        while !signal() { try await Task.sleep(for: .milliseconds(10)) }
                        try Task.checkCancellation()
                        await self?.finishAfterProviderAbort(id)
                    } catch {}
                }
            }
        case .toolThenText where id == 1:
            pair.continuation.yield(.toolCall(.init(toolCallId: "runtime/write",
                toolName: "fixture_create", input: #"{"text":"Original effect"}"#)))
            pair.continuation.yield(.finish(finishReason: .init(unified: .toolCalls), usage: .init(), providerMetadata: nil))
            pair.continuation.finish()
        default: finish(pair.continuation)
        }
        return .init(stream: pair.stream)
    }

    func finishAll() {
        for watcher in abortWatchers.values { watcher.cancel() }
        abortWatchers.removeAll()
        for stream in streams.values { finish(stream) }
    }

    func emitLateTool(_ id: Int) -> Bool {
        guard let stream = streams[id] else { return false }
        if case .terminated = stream.yield(.toolCall(.init(toolCallId: "runtime/late",
            toolName: "fixture_create", input: #"{"text":"Must not execute"}"#))) { return true }
        return false
    }

    private func recordTermination(_ id: Int, wasCancelled: Bool) {
        if wasCancelled { cancelled.insert(id) }
        abortWatchers.removeValue(forKey: id)?.cancel()
    }

    private func finishAfterProviderAbort(_ id: Int) {
        observedProviderAbort.insert(id)
        streams[id]?.finish(throwing: CancellationError())
    }

    private func finish(_ stream: AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation) {
        stream.yield(.textStart(id: "answer", providerMetadata: nil))
        stream.yield(.textDelta(id: "answer", delta: "Runtime fixture completed.", providerMetadata: nil))
        stream.yield(.textEnd(id: "answer", providerMetadata: nil))
        stream.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
        stream.finish()
    }
}

private struct RuntimeScriptModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "runtime"
    let source: RuntimeModelSource
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await source.open(options)
    }
}

private actor RuntimeRequestCapture {
    struct Request: Sendable {
        let body: Data?
        let authorization: String?
    }
    private(set) var requests: [Request] = []
    func record(_ request: URLRequest) {
        requests.append(.init(body: request.httpBody, authorization: request.value(forHTTPHeaderField: "Authorization")))
    }
}

/// Simulates an effect which has already entered its native boundary. Cancellation
/// cannot invent its receipt; the test explicitly releases the original return.
private actor RuntimeDeadlineHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
    private let original: HanlinHostContext
    private let base: SyntheticFixtureHost
    private let holdPreparation: Bool
    private let holdExecution: Bool
    private var preparationGate: CheckedContinuation<Void, Never>?
    private var executionGate: CheckedContinuation<Void, Never>?
    private var preparationReleased = false
    private var executionReleased = false
    private(set) var preparationEntered = false
    private(set) var invocations: [HanlinHostInvocation] = []
    private(set) var cancellations: [HanlinToolInvocationID] = []

    init(context: HanlinHostContext, holdPreparation: Bool = false, holdExecution: Bool = false) {
        original = context; base = .init(context: context)
        self.holdPreparation = holdPreparation; self.holdExecution = holdExecution
    }

    func context(for session: HanlinHostSession) -> HanlinHostContext { original }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        preparationEntered = true
        if holdPreparation && !preparationReleased {
            await withCheckedContinuation { preparationGate = $0 }
        }
        let catalog = try await base.catalog(for: context)
        return .init(apiVersion: apiVersion, revision: catalog.revision, context: context, tools: catalog.tools.map {
            .init(route: $0.route, descriptor: $0.descriptor,
                  writeGuarantee: $0.writeGuarantee == .readOnly ? .readOnly : .hostManagedMutation)
        })
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping @Sendable (HanlinToolProgressEvent) async -> Void) async throws -> HanlinHostExecutionResult {
        guard invocation.session.context == original, invocation.writeGuarantee == .hostManagedMutation else {
            throw HanlinHostError.invalidArguments
        }
        invocations.append(invocation)
        if holdExecution && !executionReleased {
            await withCheckedContinuation { executionGate = $0 }
        }
        return .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
            outcome: .completed([.text("Private original effect output")]), completedAt: .now),
            effectState: .confirmedCommitted, context: original,
            reconciliationReference: invocation.request.id.rawValue)
    }

    func cancel(_ invocation: HanlinToolInvocationID) { cancellations.append(invocation) }

    func open(_ destination: HanlinHostDestination) throws -> HanlinHostNavigationResult {
        throw HanlinHostError.unsupportedProviderCapability
    }

    func releasePreparation() {
        preparationReleased = true; preparationGate?.resume(); preparationGate = nil
    }

    func releaseExecution() {
        executionReleased = true; executionGate?.resume(); executionGate = nil
    }
}

private actor RuntimeReceiptStore: HanlinConversationStore {
    private let base = HanlinInMemoryConversationStore()
    private var gate: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var receiptAttempted = false

    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        await base.load(id, namespace: namespace)
    }
    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        if !receiptAttempted, record.entries.contains(where: {
            if case .toolResult = $0.payload { return true }; return false
        }) {
            receiptAttempted = true
            if !released { await withCheckedContinuation { gate = $0 } }
        }
        try await base.save(record, replacing: revision)
    }
    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await base.delete(id, namespace: namespace, replacing: revision)
    }
    func release() { released = true; gate?.resume(); gate = nil }
}

private enum RuntimeFixtureError: Error { case conditionNotReached }

@Suite struct HanlinAgentRuntimeSettingsTests {
    @MainActor private func identity() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "runtime-settings", account: "a", workspace: "w", space: "s")
        return .init(conversationID: UUID(), context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }

    private func profile(temperature: Double? = nil, effort: String? = nil, timeout: Double? = nil) -> HanlinAgentProfile {
        .init(name: "Runtime settings", model: .init(provider: "fixture", modelID: "runtime"),
              defaultToolExposure: .direct,
              runtime: .init(timeoutSeconds: timeout, temperature: temperature, reasoningEffort: effort))
    }

    private func engine(_ source: RuntimeModelSource, kind: HanlinAISDKProviderKind = .openAI,
                        apiType: String = "OpenAI", options: ProviderOptions? = nil) -> HanlinAISDKAgentEngine {
        let configuration = HanlinChatModelConfiguration(modelID: "runtime", apiType: apiType,
            endpoint: URL(filePath: "/fixture"), apiKey: "", temperature: 0.6,
            supportsReasoning: true, reasoningEffort: "medium")
        return .init(configuration: configuration, model: .v3(RuntimeScriptModel(source: source)),
            descriptor: .init(kind: kind, modelID: "runtime", baseURL: URL(filePath: "/fixture")),
            providerOptions: options)
    }

    @MainActor private func eventually(_ condition: @MainActor () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !(await condition()) {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                Issue.record("The original SDK operation did not reach the expected fixture boundary.")
                throw RuntimeFixtureError.conditionNotReached
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor private func consume(_ session: HanlinAgentSession, profile: HanlinAgentProfile? = nil) async throws {
        let stream = try await session.stream(messages: [.init(role: .user, text: "Run the original SDK.")],
            modelReference: .init(provider: "fixture", modelID: "runtime"), agentProfile: profile)
        for try await _ in stream {}
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func profileOverridesReachTheProductionRequestAndNilKeepsConfiguration() async throws {
        let capture = RuntimeRequestCapture()
        let configuration = HanlinChatModelConfiguration(modelID: "fixture-model", company: "Fixture",
            endpoint: "https://fixture.invalid/v1", credential: "fixture-credential",
            temperature: 0.6, supportsReasoning: true, reasoningEffort: "medium")
        let engine = try HanlinAISDKAgentEngine(configuration: configuration, fetch: { request in
            await capture.record(request)
            let stream = AsyncThrowingStream<Data, Error> { continuation in
                continuation.yield(Data(#"data: {"id":"fixture","choices":[{"index":0,"delta":{"content":"Done."},"finish_reason":"stop"}]}"#.utf8))
                continuation.yield(Data("\n\ndata: [DONE]\n\n".utf8))
                continuation.finish()
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream"])!
            return .init(body: .stream(stream), urlResponse: response)
        })
        let identity = try self.identity()
        let session = HanlinAgentSession(identity: identity, host: SyntheticFixtureHost(context: identity.context),
            engine: engine, store: HanlinInMemoryConversationStore())
        try await consume(session, profile: profile(temperature: 0.2, effort: "high"))
        try await consume(session)
        let requests = await capture.requests
        try #require(requests.count == 2)
        let overriddenBody = try #require(requests[0].body), inheritedBody = try #require(requests[1].body)
        let overridden = try #require(JSONSerialization.jsonObject(with: overriddenBody) as? [String: Any])
        let inherited = try #require(JSONSerialization.jsonObject(with: inheritedBody) as? [String: Any])
        #expect(overridden["temperature"] as? Double == 0.2)
        #expect(overridden["reasoning_effort"] as? String == "high")
        #expect(inherited["temperature"] as? Double == 0.6)
        #expect(inherited["reasoning_effort"] as? String == "medium")
        #expect(requests.allSatisfy { $0.authorization == "Bearer fixture-credential" })
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        HanlinAISDKProviderKind.openAI, .openAIResponses, .openAICompatible
    ]) @MainActor
    func concurrentSessionsKeepPerTurnSettingsAndInjectedOptions(kind: HanlinAISDKProviderKind) async throws {
        let namespace = kind == .openAICompatible ? "hanlin-openai-compatible" : "openai"
        let original: ProviderOptions = [namespace: [
            "reasoningEffort": .string("medium"), "store": .bool(false), "promptCacheKey": .string("original-cache")
        ], "fixture": ["marker": .string("preserved")]]
        let source = RuntimeModelSource(.held), engine = self.engine(source, kind: kind, options: original)
        let firstID = try self.identity(), secondID = try self.identity()
        let first = HanlinAgentSession(identity: firstID, host: SyntheticFixtureHost(context: firstID.context),
            engine: engine, store: HanlinInMemoryConversationStore())
        let second = HanlinAgentSession(identity: secondID, host: SyntheticFixtureHost(context: secondID.context),
            engine: engine, store: HanlinInMemoryConversationStore())
        let firstTask = Task { @MainActor in try await consume(first, profile: profile(temperature: 0.2, effort: "high")) }
        let secondTask = Task { @MainActor in try await consume(second, profile: profile(temperature: 0.8, effort: "low")) }
        defer { firstTask.cancel(); secondTask.cancel(); Task { await source.finishAll() } }
        try await eventually { await source.calls.count == 2 }
        let concurrent = await source.calls
        #expect(concurrent.contains { $0.temperature == 0.2 && $0.options?[namespace]?["reasoningEffort"] == .string("high") })
        #expect(concurrent.contains { $0.temperature == 0.8 && $0.options?[namespace]?["reasoningEffort"] == .string("low") })
        #expect(concurrent.allSatisfy {
            $0.options?[namespace]?["store"] == .bool(false)
                && $0.options?[namespace]?["promptCacheKey"] == .string("original-cache")
                && $0.options?["fixture"]?["marker"] == .string("preserved")
        })
        await source.finishAll()
        try await firstTask.value
        try await secondTask.value
        await source.setBehavior(.immediate)
        try await consume(first)
        let inherited = try #require(await source.calls.last)
        #expect(inherited.temperature == 0.6 && inherited.options == original)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func planAuthenticationRetainsTemperatureOmissionWithAnExplicitOverride() async throws {
        let source = RuntimeModelSource()
        let engine = self.engine(source, kind: .openAIResponses, apiType: "openai-chatgpt-plan",
            options: ["openai": ["store": .bool(false)]])
        let stream = try await engine.stream(messages: [.init(role: .user, text: "Plan turn")],
            baseSystemPrompt: nil, tools: [], temperature: 0.3, reasoningEffort: "high",
            prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: []) })
        for try await _ in stream {}
        let call = try #require(await source.calls.first)
        #expect(call.temperature == nil && call.maximumOutputTokens == nil)
        #expect(call.options?["openai"]?["reasoningEffort"] == .string("high"))
        #expect(call.options?["openai"]?["store"] == .bool(false))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinAISDKProviderKind.anthropic, .google]) @MainActor
    func effortDoesNotInventProviderBudgetMappings(kind: HanlinAISDKProviderKind) async throws {
        let source = RuntimeModelSource()
        let original: ProviderOptions = ["fixture": ["originalThinkingPolicy": .number(4096)]]
        let engine = self.engine(source, kind: kind, options: original)
        let stream = try await engine.stream(messages: [.init(role: .user, text: "Preserve native policy")],
            baseSystemPrompt: nil, tools: [], temperature: 0.4, reasoningEffort: "high",
            prepareStep: { () async in HanlinAISDKStepPreparation(activeToolAliases: []) })
        for try await _ in stream {}
        let call = try #require(await source.calls.first)
        #expect(call.temperature == 0.4 && call.options == original)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func primaryDeadlineCancelsTheProviderAndRejectsItsLateTool() async throws {
        let identity = try self.identity(), source = RuntimeModelSource(.heldUntilAbort)
        let host = RuntimeDeadlineHost(context: identity.context), store = HanlinInMemoryConversationStore()
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine(source), store: store)
        var completionError: HanlinHostError?
        session.onRunCompletion = { if case .failed(let error) = $0.outcome { completionError = error } }
        let stream = try await session.stream(messages: [.init(role: .user, text: "Wait past the deadline")],
            modelReference: .init(provider: "fixture", modelID: "runtime"), agentProfile: profile(timeout: 1))
        let consumer = Task { @MainActor () -> HanlinHostError? in
            do { for try await _ in stream {}; return nil } catch { return error as? HanlinHostError }
        }
        defer { consumer.cancel(); Task { await source.finishAll() } }
        try await eventually { await source.calls.count == 1 }
        #expect(await consumer.value == .deadlineExceeded)
        try await eventually { await source.observedProviderAbort.contains(1) }
        let call = try #require(await source.calls.first)
        #expect(call.abortSignal?() == true)
        #expect(await source.emitLateTool(1))
        #expect(completionError == .deadlineExceeded)
        #expect(session.isInvalidated && !session.isRunning && session.currentRunID == nil)
        #expect(await host.invocations.isEmpty)
        let saved = try #require(await store.load(identity.conversationID, namespace: identity.context.namespace))
        #expect(saved.entries.contains { if case .failed(.deadlineExceeded) = $0.payload { return true }; return false })
        do {
            try await consume(session)
            Issue.record("A timed-out identity regained execution authority.")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(await source.calls.count == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func uncooperativeProviderKeepsNoAuthorityAfterDeadline() async throws {
        let identity = try self.identity(), source = RuntimeModelSource(.held)
        let host = RuntimeDeadlineHost(context: identity.context), store = HanlinInMemoryConversationStore()
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine(source), store: store)
        let stream = try await session.stream(messages: [.init(role: .user, text: "Ignore the provider abort")],
            modelReference: .init(provider: "fixture", modelID: "runtime"), agentProfile: profile(timeout: 1))
        let consumer = Task { @MainActor () -> HanlinHostError? in
            do { for try await _ in stream {}; return nil } catch { return error as? HanlinHostError }
        }
        defer { consumer.cancel(); Task { await source.finishAll() } }
        try await eventually { await source.calls.count == 1 }
        #expect(await consumer.value == .deadlineExceeded)
        let call = try #require(await source.calls.first)
        #expect(call.abortSignal?() == true)
        #expect(await source.observedProviderAbort.isEmpty)
        // The uncooperative provider remains able to produce bytes. This is not
        // a claim of physically terminating somebody else's task or transport.
        #expect(await source.emitLateTool(1) == false)
        await source.finishAll()
        try await session.invalidateAndDrain()
        #expect(session.isInvalidated && !session.isRunning && session.currentRunID == nil)
        do {
            try await consume(session)
            Issue.record("An uncooperative provider revived an expired identity.")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(await source.calls.count == 1)
        #expect(await host.invocations.isEmpty)
        let saved = try #require(await store.load(identity.conversationID, namespace: identity.context.namespace))
        #expect(!saved.entries.contains { if case .toolResult = $0.payload { return true }; return false })
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func deadlineDuringAnEnteredEffectRetainsTheOriginalReceiptAndNeverReplays() async throws {
        let identity = try self.identity(), source = RuntimeModelSource(.toolThenText)
        let host = RuntimeDeadlineHost(context: identity.context, holdExecution: true), store = RuntimeReceiptStore()
        let engine = self.engine(source)
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: store)
        var liveResults = 0
        session.onHostResult = { _ in liveResults += 1 }
        let stream = try await session.stream(messages: [.init(role: .user, text: "One original effect")],
            modelReference: .init(provider: "fixture", modelID: "runtime"), agentProfile: profile(timeout: 1))
        let consumer = Task { @MainActor () -> HanlinHostError? in
            do { for try await _ in stream {}; return nil } catch { return error as? HanlinHostError }
        }
        defer { consumer.cancel(); Task { await host.releaseExecution(); await store.release() } }
        try await eventually { await host.invocations.count == 1 }
        let invocation = try #require(await host.invocations.first)
        #expect(await consumer.value == .deadlineExceeded)
        try await eventually { await host.cancellations.contains(invocation.request.id) }
        #expect(session.currentRunID == nil && session.isRunning && liveResults == 0)
        var drained = false
        let drain = Task { @MainActor in try await session.invalidateAndDrain(); drained = true }
        defer { drain.cancel() }
        await Task.yield()
        #expect(!drained)
        await host.releaseExecution()
        try await eventually { await store.receiptAttempted }
        #expect(session.isRunning && !drained && liveResults == 0)
        await store.release()
        try await drain.value
        #expect(drained && !session.isRunning && liveResults == 0)
        let saved = try #require(await store.load(identity.conversationID, namespace: identity.context.namespace))
        let receipts = saved.entries.compactMap { entry -> HanlinHostExecutionResult? in
            if case .toolResult(let id, let receipt) = entry.payload {
                #expect(id == invocation.providerCallID); return receipt
            }
            return nil
        }
        #expect(receipts.count == 1 && receipts.first?.effectState == .confirmedCommitted)
        #expect(saved.entries.contains {
            if case .hostResultIdentity(let id, let call) = $0.payload {
                return id == invocation.resultID && call.runID == invocation.runID && call.invocationID == invocation.request.id
            }
            return false
        })
        #expect(!String(decoding: try JSONEncoder().encode(saved), as: UTF8.self).contains("Private original effect output"))
        await source.setBehavior(.immediate)
        let next = HanlinAgentSession(identity: .init(conversationID: identity.conversationID, context: identity.context),
            host: host, engine: engine, store: store)
        try await consume(next)
        #expect(await host.invocations.count == 1)
        #expect(await source.calls.count == 2)
        #expect(!next.isRunning && liveResults == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func completingARunCancelsItsDeadlineBeforeTheNextRun() async throws {
        let identity = try self.identity(), source = RuntimeModelSource()
        let session = HanlinAgentSession(identity: identity, host: SyntheticFixtureHost(context: identity.context),
            engine: engine(source), store: HanlinInMemoryConversationStore())
        try await consume(session, profile: profile(timeout: 1))
        await source.setBehavior(.held)
        let next = Task { @MainActor in try await consume(session) }
        defer { next.cancel(); Task { await source.finishAll() } }
        try await eventually { await source.calls.count == 2 }
        // Cross the completed run's deadline while the next real provider is pending.
        try await Task.sleep(for: .milliseconds(1200))
        #expect(session.isRunning && !session.isInvalidated)
        #expect(await source.cancelled.isEmpty)
        await source.finishAll()
        try await next.value
        #expect(!session.isRunning && !session.isInvalidated)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func deadlineIncludesPreparationWithoutInventingItsCompletion() async throws {
        let identity = try self.identity(), source = RuntimeModelSource()
        let host = RuntimeDeadlineHost(context: identity.context, holdPreparation: true)
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine(source),
            store: HanlinInMemoryConversationStore())
        let preparation = Task { @MainActor in try await consume(session, profile: profile(timeout: 1)) }
        defer { preparation.cancel(); Task { await host.releasePreparation() } }
        try await eventually { await host.preparationEntered }
        try await eventually { session.isInvalidated }
        #expect(session.isRunning && session.currentRunID != nil)
        #expect(await source.calls.isEmpty)
        await host.releasePreparation()
        do {
            try await preparation.value
            Issue.record("Expired preparation reached a provider.")
        } catch { #expect(error as? HanlinHostError == .deadlineExceeded) }
        #expect(!session.isRunning && session.currentRunID == nil)
        #expect(await source.calls.isEmpty)
        #expect(await host.invocations.isEmpty)
    }
}
