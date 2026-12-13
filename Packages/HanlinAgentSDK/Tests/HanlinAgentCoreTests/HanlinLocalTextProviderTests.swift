import AISDKProvider
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinSDKTestFixtures
import Testing
@testable import HanlinAgentCore

@MainActor
private final class ControlledLocalBackend: HanlinLocalTextBackend {
    var requests: [HanlinLocalTextRequest] = []
    var holdsGeneration = false
    var drained = false
    var stops = 0
    var cleanupFired = false
    private var held: CheckedContinuation<Void, Never>?
    private var entered: CheckedContinuation<Void, Never>?
    private var stopped: CheckedContinuation<Void, Never>?

    func generate(_ request: HanlinLocalTextRequest,
                  onDelta: @escaping @MainActor (HanlinLocalTextDelta) throws -> Void) async throws {
        requests.append(request)
        defer { drained = true }
        if holdsGeneration {
            await withCheckedContinuation { continuation in
                held = continuation; entered?.resume(); entered = nil
            }
        }
        // Intentionally try delivery even after stop. The actual provider must
        // enforce cancellation/current-host admission before yielding this token.
        try onDelta(.text("שלום from the controlled driver"))
    }
    func stop() { stops += 1; stopped?.resume(); stopped = nil }
    func waitUntilEntered() async {
        if held == nil, !cleanupFired { await withCheckedContinuation { entered = $0 } }
    }
    func waitUntilStopped() async {
        if stops == 0, !cleanupFired { await withCheckedContinuation { stopped = $0 } }
    }
    func release() { held?.resume(); held = nil }
    func emergencyCleanup() {
        cleanupFired = true; release()
        entered?.resume(); entered = nil; stopped?.resume(); stopped = nil
    }
}

private actor RemoteRounds {
    var count = 0
    func next() -> Int { count += 1; return count }
}
private struct OriginalToolFixtureModel: LanguageModelV3 {
    let provider = "remote-controlled-fixture"
    let modelId = "remote-controlled-fixture"
    let rounds = RemoteRounds()
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let round = await rounds.next()
        return .init(stream: AsyncThrowingStream { continuation in
            if round == 1 {
                continuation.yield(.toolCall(.init(toolCallId: "remote-original-call", toolName: "fixture_create",
                    input: #"{"text":"real dispatcher fixture"}"#)))
                continuation.yield(.finish(finishReason: .init(unified: .toolCalls), usage: .init(), providerMetadata: nil))
            } else {
                continuation.yield(.textStart(id: "answer", providerMetadata: nil))
                continuation.yield(.textDelta(id: "answer", delta: "Remote tool completed", providerMetadata: nil))
                continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
                continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            }
            continuation.finish()
        })
    }
}

private struct UnavailableLocalFallbackPrimary: LanguageModelV3 {
    let provider = "controlled-primary"
    let modelId = "controlled-primary"
    let rounds = RemoteRounds()
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        _ = await rounds.next()
        throw URLError(.timedOut)
    }
}

@Suite("Original local text host adapter")
@MainActor
struct HanlinLocalTextProviderTests {
    private func configuration() -> HanlinChatModelConfiguration {
        .init(modelID: "fixture_agent_original", baseModelID: "fixture", company: "LOCAL", apiType: "local-llm",
              endpoint: URL(filePath: "/controlled-model.gguf"), apiKey: "", supportsToolUse: false)
    }
    private func identity() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "local-adapter", account: "original-account",
                                                        workspace: "original-workspace", space: "original-space")
        return .init(conversationID: UUID(), context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }

    @Test func candidatePreservesOriginalIdentityAndRequiresAdmissionBeforeGeneration() throws {
        let backend = ControlledLocalBackend()
        var admissions = 0
        let candidate = try HanlinLocalTextProvider.makeCandidate(configuration: configuration(),
            backend: backend, requireCurrent: { admissions += 1 })
        #expect(candidate.baseModelID == "fixture" && candidate.providerIdentifier == "LOCAL")
        #expect(candidate.descriptor.kind == .localLLM && admissions == 1)
        #expect(backend.requests.isEmpty)
        #expect(throws: HanlinHostError.staleContext) {
            _ = try HanlinLocalTextProvider.makeCandidate(configuration: configuration(), backend: backend,
                requireCurrent: { throw HanlinHostError.staleContext })
        }
        #expect(backend.requests.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func explicitFallbackPreservesPrimaryControlsOnTheOriginalLocalBackend() async throws {
        let backend = ControlledLocalBackend()
        let target = try HanlinLocalTextProvider.makeCandidate(configuration: configuration(),
            backend: backend, requireCurrent: {})
        let primary = UnavailableLocalFallbackPrimary()
        let config = HanlinChatModelConfiguration(modelID: primary.modelId, company: "OPENAI",
            endpoint: URL(string: "https://controlled.invalid")!, apiKey: "", temperature: 0.4,
            topP: 0.7, maxTokens: 123, supportsToolUse: false)
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(primary))
        let control = HanlinAISDKRunControl()
        var resolutions = 0
        let stream = try await engine.stream(messages: [
            .init(role: .user, text: "Earlier user"), .init(role: .assistant, text: "Earlier assistant"),
            .init(role: .user, text: "שלום 🕎 selected local fallback")
        ], baseSystemPrompt: "Original run instructions", tools: [], maxSteps: 1, runControl: control,
            fallback: { _ in resolutions += 1; return target },
            prepareStep: { _ in .init(activeToolAliases: []) })
        var text = ""
        for try await event in stream {
            if case .textDelta(let value) = event { text += value }
            if case .toolCall = event { Issue.record("Local text acquired tool authority") }
        }
        await control.waitUntilFinished()
        let primaryCalls = await primary.rounds.count
        #expect(resolutions == 1 && primaryCalls == 1)
        #expect(backend.requests.count == 1 && backend.drained)
        let request = try #require(backend.requests.first)
        #expect(request.temperature == 0.4 && request.topP == 0.7 && request.maxOutputTokens == 123)
        #expect(request.systemPrompt == "Original run instructions")
        #expect(request.history.map(\.role) == [.user, .assistant])
        #expect(request.input == "שלום 🕎 selected local fallback")
        #expect(text == "שלום from the controlled driver")
    }

    @Test(.timeLimit(.minutes(1)))
    func stoppingSelectedLocalFallbackJoinsTheOriginalBackendBeforeProducerFinishes() async throws {
        let backend = ControlledLocalBackend(); backend.holdsGeneration = true
        let target = try HanlinLocalTextProvider.makeCandidate(configuration: configuration(),
            backend: backend, requireCurrent: {})
        let primary = UnavailableLocalFallbackPrimary()
        let config = HanlinChatModelConfiguration(modelID: primary.modelId, company: "OPENAI",
            endpoint: URL(string: "https://controlled.invalid")!, apiKey: "", supportsToolUse: false)
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(primary))
        let control = HanlinAISDKRunControl()
        let cleanup = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            backend.emergencyCleanup()
        }
        defer { cleanup.cancel(); backend.release() }
        let stream = try await engine.stream(messages: [.init(role: .user, text: "Hold selected local backend")],
            baseSystemPrompt: nil, tools: [], maxSteps: 1, runControl: control,
            fallback: { _ in target }, prepareStep: { _ in .init(activeToolAliases: []) })
        var finished = false, delivered = ""
        let consumer = Task { @MainActor in
            do { for try await event in stream { if case .textDelta(let value) = event { delivered += value } } }
            catch { /* Original cancellation is expected; native drain is asserted below. */ }
            await control.waitUntilFinished()
            finished = true
        }
        await backend.waitUntilEntered()
        control.cancel()
        await backend.waitUntilStopped()
        try await Task.sleep(for: .milliseconds(20))
        #expect(!finished && !backend.drained)
        backend.release()
        await consumer.value
        #expect(finished && backend.drained && !backend.cleanupFired)
        #expect(backend.requests.count == 1 && delivered.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func defaultAndExplicitNoToolsChoicesReachOriginalLocalBackend() async throws {
        let choices: [LanguageModelV3ToolChoice?] = [nil, .auto, LanguageModelV3ToolChoice.none]
        for choice in choices {
            let backend = ControlledLocalBackend()
            let model = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {})
            let result = try await model.doGenerate(options: .init(
                prompt: [.user(content: [.text(.init(text: "שלום without tool authority"))], providerOptions: nil)],
                toolChoice: choice))
            var text = ""
            for part in result.content {
                guard case .text(let value) = part else {
                    Issue.record("Local text returned non-text content")
                    continue
                }
                text += value.text
            }
            #expect(text == "שלום from the controlled driver")
            #expect(backend.requests.count == 1 && backend.drained)
            #expect(backend.requests.first?.input == "שלום without tool authority")
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func toolRequestsRemainRejectedBeforeOriginalLocalBackendStarts() async throws {
        let tool: LanguageModelV3Tool = .function(.init(name: "fixture_create",
            inputSchema: .object(["type": .string("object")])))
        let requests: [(choice: LanguageModelV3ToolChoice?, tools: [LanguageModelV3Tool])] = [
            (.required, []),
            (.tool(toolName: "fixture_create"), []),
            (nil, [tool]),
            (.auto, [tool]),
            (LanguageModelV3ToolChoice.none, [tool])
        ]
        for request in requests {
            let backend = ControlledLocalBackend()
            let model = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {})
            do {
                let result = try await model.doStream(options: .init(
                    prompt: [.user(content: [.text(.init(text: "No tool authority"))], providerOptions: nil)],
                    tools: request.tools, toolChoice: request.choice))
                for try await _ in result.stream {}
                Issue.record("Local text accepted a tool request")
            } catch {
                #expect(error as? HanlinHostError == .unsupportedProviderCapability)
            }
            await model.waitUntilFinished()
            #expect(backend.requests.isEmpty)
        }
    }

    @Test func localIdentityCannotFallThroughToNetworkAndPreservesMessageRoles() async throws {
        let config = configuration()
        #expect(HanlinAISDKProviderFactory.descriptor(for: config).kind == .localLLM)
        #expect(throws: HanlinAISDKError.self) { _ = try HanlinAISDKAgentEngine(configuration: config) }
        #expect(throws: HanlinAISDKError.self) {
            _ = try HanlinChatRequestBuilder.buildRequest(messages: [], configuration: config)
        }
        let request = try HanlinLocalTextLanguageModel.request(.init(prompt: [
            .system(content: "Original preset instructions", providerOptions: nil),
            .user(content: [.text(.init(text: "Earlier user"))], providerOptions: nil),
            .assistant(content: [.text(.init(text: "Earlier assistant"))], providerOptions: nil),
            .user(content: [.text(.init(text: "שלום 🕎 final"))], providerOptions: nil)
        ]))
        #expect(request.systemPrompt == "Original preset instructions")
        #expect(request.history.map(\.role) == [.user, .assistant])
        #expect(request.history.map(\.text) == ["Earlier user", "Earlier assistant"])
        #expect(request.input == "שלום 🕎 final")
        let backend = ControlledLocalBackend()
        let provider = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {})
        do {
            _ = try await provider.doStream(options: .init(
                prompt: [.user(content: [.text(.init(text: "No tool authority"))], providerOptions: nil)],
                tools: [.function(.init(name: "fixture_create", inputSchema: .object(["type": .string("object")])))]))
            Issue.record("Local text advertised tools")
        } catch { #expect(error as? HanlinHostError == .unsupportedProviderCapability) }
        #expect(backend.requests.isEmpty)
        do {
            _ = try await provider.doStream(options: .init(
                prompt: [.user(content: [.text(.init(text: "No hidden network credentials"))], providerOptions: nil)],
                headers: ["Authorization": "test-only-not-a-credential"]))
            Issue.record("Local text accepted network credential headers")
        } catch { #expect(error as? HanlinHostError == .unsupportedProviderCapability) }
        #expect(backend.requests.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func originalSessionSuppressesLocalToolsThenRetainsRemoteToolContinuation() async throws {
        let identity = try identity()
        let host = SyntheticFixtureHost(context: identity.context)
        let backend = ControlledLocalBackend()
        let local = try HanlinLocalTextProvider.makeEngine(configuration: configuration(), backend: backend, requireCurrent: {})
        let store = HanlinInMemoryConversationStore()
        let session = HanlinAgentSession(identity: identity, host: host, engine: local, store: store)
        let localStream = try await session.stream(messages: [.init(role: .user, text: "Local text")],
            systemPrompt: "Original preset", modelReference: .init(provider: "localLLM", modelID: "fixture"))
        var localText = ""
        for try await event in localStream {
            #expect(event.session == identity)
            if case .textDelta(let text) = event.event { localText += text }
            if case .stepStarted(_, let preparation) = event.event { #expect(preparation.activeToolAliases.isEmpty) }
        }
        #expect(backend.requests.count == 1 && backend.drained)
        #expect(backend.requests.first?.systemPrompt == "Original preset")
        #expect(!localText.isEmpty)
        #expect(await host.executions == 0)
        let remote = HanlinAISDKAgentEngine(configuration: .init(modelID: "remote-controlled-fixture",
            endpoint: URL(filePath: "/remote-fixture"), apiKey: ""), model: .v3(OriginalToolFixtureModel()))
        try session.selectModelEngineForNextRun(remote)
        let remoteStream = try await session.stream(messages: [.init(role: .user, text: "Use the original host tool")],
            modelReference: .init(provider: "remote-controlled-fixture", modelID: "remote-controlled-fixture"))
        var results = 0
        for try await event in remoteStream {
            #expect(event.session == identity)
            if case .toolResult = event.event { results += 1 }
        }
        #expect(results == 1)
        let executions = await host.executions
        let writes = await host.nativeWrites
        #expect(executions == 1 && writes == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelKeepsOriginalRunOwnedUntilLocalDriverActuallyReturns() async throws {
        let identity = try identity()
        let host = SyntheticFixtureHost(context: identity.context)
        let backend = ControlledLocalBackend(); backend.holdsGeneration = true
        let engine = try HanlinLocalTextProvider.makeEngine(configuration: configuration(), backend: backend, requireCurrent: {})
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: HanlinInMemoryConversationStore())
        let cleanup = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            backend.emergencyCleanup()
        }
        defer { cleanup.cancel(); backend.release() }
        let stream = try await session.stream(messages: [.init(role: .user, text: "Hold real adapter boundary")],
            modelReference: .init(provider: "localLLM", modelID: "fixture"))
        var delivered = ""
        let consumer = Task { @MainActor in
            do { for try await event in stream { if case .textDelta(let text) = event.event { delivered += text } } }
            catch { /* Expected cancellation from the original Session. */ }
        }
        await backend.waitUntilEntered()
        var cancellationReturned = false
        let cancellation = Task { @MainActor in
            let result = try await session.cancelCurrentRun()
            cancellationReturned = true
            return result
        }
        await backend.waitUntilStopped()
        try await Task.sleep(for: .milliseconds(20))
        #expect(!cancellationReturned && !backend.drained && session.isRunning)
        #expect(throws: HanlinHostError.duplicateInvocation) { try session.selectModelEngineForNextRun(engine) }
        backend.release()
        let cancelled = try await cancellation.value
        let result = try #require(cancelled)
        await consumer.value
        #expect(result.session == identity)
        #expect(cancellationReturned && backend.drained && !session.isRunning)
        #expect(!backend.cleanupFired && delivered.isEmpty)
        #expect(await host.executions == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func changedHostLeaseRefusesLateLocalOutputAndStillDrains() async throws {
        @MainActor final class Lease { var isCurrent = true }
        let lease = Lease()
        let backend = ControlledLocalBackend(); backend.holdsGeneration = true
        let model = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {
            guard lease.isCurrent else { throw HanlinHostError.staleContext }
        })
        let cleanup = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            backend.emergencyCleanup()
        }
        defer { cleanup.cancel(); backend.release() }
        let stream = try await model.doStream(options: .init(prompt: [
            .user(content: [.text(.init(text: "Captured account and Space"))], providerOptions: nil)
        ])).stream
        let consume = Task { @MainActor () -> Bool in
            do {
                for try await part in stream { if case .textDelta = part { Issue.record("Stale local output escaped") } }
                return false
            } catch { return error as? HanlinHostError == .staleContext }
        }
        await backend.waitUntilEntered()
        lease.isCurrent = false
        backend.release()
        #expect(await consume.value)
        await model.waitUntilFinished()
        #expect(backend.drained && !backend.cleanupFired)
    }

    @Test(.timeLimit(.minutes(1)))
    func nonStreamingGenerationPreservesOrderedReasoningAndEmptyFallback() async throws {
        let reasoning = "מחשבה e\u{301}\n"
        let answer = " שלום\n<visible>"
        let expected: [LanguageModelV3Content] = [
            .reasoning(.init(text: reasoning)), .text(.init(text: answer)),
            .reasoning(.init(text: "later reasoning")), .text(.init(text: "tail"))
        ]
        let scalarChunks: [HanlinLocalTextDelta] =
            reasoning.unicodeScalars.map { .reasoning(String($0)) } +
            answer.unicodeScalars.map { .text(String($0)) } +
            "later reasoning".unicodeScalars.map { .reasoning(String($0)) } +
            "tail".unicodeScalars.map { .text(String($0)) }
        let cases: [(deltas: [HanlinLocalTextDelta], expected: [LanguageModelV3Content])] = [
            ([.reasoning(reasoning), .text(answer), .reasoning("later reasoning"), .text("tail")], expected),
            ([.reasoning("מחשבה "), .reasoning("e"), .reasoning("\u{301}\n"),
              .text(" שלום"), .text("\n"), .text("<visible>"),
              .reasoning("later "), .reasoning("reasoning"), .text("tail")], expected),
            (scalarChunks, expected),
            ([], [.text(.init(text: ""))]),
            ([.text(""), .reasoning("")], [.text(.init(text: ""))]),
            ([.text("plain "), .text("answer")], [.text(.init(text: "plain answer"))]),
            ([.reasoning("only "), .reasoning("reasoning")], [.reasoning(.init(text: "only reasoning"))])
        ]
        for item in cases {
            let backend = GeneratedContentBackend(deltas: item.deltas)
            let model = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {})
            let result = try await model.doGenerate(options: .init(prompt: [
                .user(content: [.text(.init(text: "Preserve the original generated content"))], providerOptions: nil)
            ]))
            #expect(result.content.count == item.expected.count)
            for (actual, expected) in zip(result.content, item.expected) {
                switch (actual, expected) {
                case let (.text(actual), .text(expected)):
                    #expect(actual.text.utf8.elementsEqual(expected.text.utf8))
                case let (.reasoning(actual), .reasoning(expected)):
                    #expect(actual.text.utf8.elementsEqual(expected.text.utf8))
                default:
                    Issue.record("Generated content changed its kind or order")
                }
            }
            #expect(result.finishReason == .init(unified: .stop))
            #expect(backend.requests.count == 1 && backend.drained)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func nonStreamingGenerationStillThrowsAfterPartialContentAndDrains() async throws {
        let backend = GeneratedContentBackend(
            deltas: [.reasoning("partial reasoning"), .text("partial answer")],
            failure: .afterContent)
        let model = HanlinLocalTextLanguageModel(modelID: "fixture", backend: backend, requireCurrent: {})
        do {
            _ = try await model.doGenerate(options: .init(prompt: [
                .user(content: [.text(.init(text: "Do not return partial success"))], providerOptions: nil)
            ]))
            Issue.record("The original backend failure became a generated result")
        } catch {
            #expect(error as? GeneratedContentBackend.Failure == .afterContent)
        }
        #expect(backend.requests.count == 1 && backend.drained)
        await model.waitUntilFinished()
    }

    @MainActor
    private final class GeneratedContentBackend: HanlinLocalTextBackend {
        enum Failure: Error, Equatable { case afterContent }
        let deltas: [HanlinLocalTextDelta]
        let failure: Failure?
        var requests: [HanlinLocalTextRequest] = []
        var drained = false
        var stops = 0

        init(deltas: [HanlinLocalTextDelta], failure: Failure? = nil) {
            self.deltas = deltas
            self.failure = failure
        }

        func generate(_ request: HanlinLocalTextRequest,
                      onDelta: @escaping @MainActor (HanlinLocalTextDelta) throws -> Void) async throws {
            requests.append(request)
            defer { drained = true }
            for delta in deltas { try onDelta(delta) }
            if let failure { throw failure }
        }

        func stop() { stops += 1 }
    }
}
