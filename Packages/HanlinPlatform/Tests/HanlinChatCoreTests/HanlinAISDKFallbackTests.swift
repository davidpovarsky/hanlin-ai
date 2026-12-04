import AISDKProvider
import AISDKProviderUtils
import Foundation
import HanlinPlatformContracts
import SwiftAISDK
import Testing
@testable import HanlinChatCore

/// Controlled original-engine tests. These fixtures do not claim a live cloud/native-model result.
@Suite("Explicit original-engine model fallback", .timeLimit(.minutes(1)))
@MainActor
struct HanlinAISDKFallbackTests {
    private enum FixtureError: Error { case unexpectedGenerate, exhausted, observer, factory }

    private actor Gate {
        private var opened = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if opened { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            opened = true
            let pending = waiters; waiters.removeAll()
            for waiter in pending { waiter.resume() }
        }
    }

    private actor Provider {
        typealias Response = @Sendable (LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult
        let name: String
        var responses: [Response]
        var options: [LanguageModelV3CallOptions] = []
        var capabilities = 0
        init(_ name: String, responses: [Response]) { self.name = name; self.responses = responses }
        func urls() -> [String: [NSRegularExpression]] { capabilities += 1; return [:] }
        func stream(_ options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            self.options.append(options)
            guard !responses.isEmpty else { throw FixtureError.exhausted }
            let response = responses.removeFirst()
            return try await response(options)
        }
    }

    private struct Model: LanguageModelV3 {
        let fixture: Provider
        let modelId: String
        let provider = "controlled-original-provider"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { await fixture.urls() } }
        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw FixtureError.unexpectedGenerate
        }
        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream(options)
        }
    }

    @MainActor private final class Observation {
        var events: [HanlinAISDKStreamEvent] = []
        var attempts: [HanlinModelAttemptEvent] = []
        var preparations: [Int] = []
        var resolutions = 0
        var error: (any Error)?
        var finished = false
        var text: String {
            events.compactMap { if case .textDelta(let value) = $0 { return value }; return nil }.joined()
        }
    }

    private static func configuration(_ id: String, company: String = "OPENAI", apiType: String = "openai",
        temperature: Double = HanlinChatGenerationDefaults.temperature,
        topP: Double = HanlinChatGenerationDefaults.topP, supportsTools: Bool = true,
        supportsReasoning: Bool = false) -> HanlinChatModelConfiguration {
        .init(modelID: id, company: company, apiType: apiType,
            endpoint: URL(string: "https://\(id).invalid/v1")!, apiKey: "\(id)-fixture-key",
            temperature: temperature, topP: topP, maxTokens: 321,
            supportsReasoning: supportsReasoning, supportsToolUse: supportsTools)
    }

    private static func candidate(_ provider: Provider, id: String,
        configuration: HanlinChatModelConfiguration? = nil,
        drain: (@Sendable () async -> Void)? = nil) -> HanlinAISDKModelCandidate {
        .init(configuration: configuration ?? Self.configuration(id), model: .v3(Model(fixture: provider, modelId: id)),
              providerDrain: drain)
    }

    private nonisolated static func failure(_ status: Int = 503) -> APICallError {
        .init(message: "PRIVATE_PROVIDER_DETAIL", url: "https://secret.invalid/private?token=never-copy",
            requestBodyValues: nil, statusCode: status,
            responseHeaders: ["retry-after-ms": "0"], responseBody: "PRIVATE_BODY")
    }

    private nonisolated static func failed(_ error: any Error) -> Provider.Response { { _ in throw error } }

    private nonisolated static func text(_ text: String) -> Provider.Response {
        { _ in
            .init(stream: AsyncThrowingStream { continuation in
                continuation.yield(.streamStart(warnings: []))
                continuation.yield(.textStart(id: "text", providerMetadata: nil))
                continuation.yield(.textDelta(id: "text", delta: text, providerMetadata: nil))
                continuation.yield(.textEnd(id: "text", providerMetadata: nil))
                continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
                continuation.finish()
            })
        }
    }

    private static func collect(_ engine: HanlinAISDKAgentEngine, into observation: Observation,
        control: HanlinAISDKRunControl = HanlinAISDKRunControl(),
        messages: [HanlinAISDKMessage] = [.init(role: .user, text: "Original private context שלום 👋")],
        tools: [HanlinAISDKToolDefinition] = [], responseSchema: Data? = nil,
        reasoningEffort: String? = nil, observe: Bool = true,
        fallback: HanlinAISDKFallbackResolver? = nil,
        observer: HanlinAISDKModelAttemptObserver? = nil) async {
        do {
            let attemptObserver: HanlinAISDKModelAttemptObserver?
            if observe {
                attemptObserver = { event in
                    try await observer?(event)
                    observation.attempts.append(event)
                }
            } else { attemptObserver = nil }
            let prepare: HanlinAISDKAgentEngine.StepPreparation = { step in
                observation.preparations.append(step)
                return .init(activeToolAliases: tools.map(\.name), loadedSkillIDs: ["original-skill"],
                    loadedSkillInstructions: ["Original skill instructions"])
            }
            let stream = try await engine.stream(messages: messages, baseSystemPrompt: "Original instructions",
                tools: tools, maxSteps: 4, reasoningEffort: reasoningEffort,
                responseSchema: responseSchema, runControl: control, fallback: fallback,
                onModelAttempt: attemptObserver, prepareStep: prepare)
            for try await event in stream { observation.events.append(event) }
        } catch { observation.error = error }
        await control.waitUntilFinished()
        observation.finished = true
    }

    @Test func originalRetriesFinishBeforeSingleFallbackAndPreparationIsNotRepeated() async throws {
        let primary = Provider("primary", responses: Array(repeating: Self.failed(Self.failure()), count: 3))
        let target = Provider("fallback", responses: [Self.text("Fallback שלום")])
        let engine = HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary"))
        let observed = Observation()
        await Self.collect(engine, into: observed, fallback: { request in
            observed.resolutions += 1
            #expect(request.failure == .init(kind: .serviceUnavailable, httpStatus: 503))
            #expect(request.requirements.maxOutputTokens == 321)
            #expect(await primary.options.count == 3)
            return Self.candidate(target, id: "fallback")
        })
        #expect(observed.error == nil)
        #expect(observed.resolutions == 1)
        #expect(await primary.options.count == 3)
        #expect(await target.options.count == 1)
        #expect(observed.text == "Fallback שלום")
        #expect(observed.preparations == [0])
        #expect(observed.events.filter { if case .runStarted = $0 { return true }; return false }.count == 1)
        #expect(observed.events.filter { if case .stepStarted(index: 0, preparation: _) = $0 { return true }; return false }.count == 1)
        #expect(observed.attempts.map(\.sequence) == Array(UInt64(1)...UInt64(8)))
        #expect(observed.attempts.map(\.phase) == [.admitted, .failed, .admitted, .failed, .admitted, .failed, .admitted, .streamOpened])
        #expect(observed.attempts.map(\.acquisitionIndex) == [1, 1, 2, 2, 3, 3, 1, 1])
        #expect(Set(observed.attempts.prefix(6).map(\.candidateID)).count == 1)
        #expect(observed.attempts.first?.candidateID != observed.attempts.last?.candidateID)
        #expect(observed.attempts.suffix(2).allSatisfy { $0.selection == .fallback && $0.modelID == "fallback" })
        let serialized = String(decoding: try JSONEncoder().encode(observed.attempts), as: UTF8.self)
        for secret in ["PRIVATE", "secret.invalid", "fixture-key", "Original private"] { #expect(!serialized.contains(secret)) }
    }

    @Test func successfulOriginalRetryNeverResolvesFallback() async {
        let primary = Provider("primary", responses: [Self.failed(Self.failure()), Self.text("Recovered")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, fallback: { _ in observed.resolutions += 1; throw FixtureError.factory })
        #expect(observed.error == nil && observed.text == "Recovered")
        #expect(await primary.options.count == 2)
        #expect(observed.resolutions == 0)
        #expect(observed.attempts.map(\.phase) == [.admitted, .failed, .admitted, .streamOpened])
    }

    @Test func nilOptInPreservesOriginalEventContract() async {
        let primary = Provider("primary", responses: [Self.text("Original")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, observe: false)
        #expect(observed.error == nil && observed.text == "Original")
        #expect(observed.attempts.isEmpty)
        #expect(!observed.events.contains { if case .modelAttempt = $0 { return true }; return false })
    }

    @Test func candidateRetainsConfiguredProviderIdentityRatherThanWireDialect() async {
        let provider = Provider("unused", responses: [])
        let first = Self.candidate(provider, id: "same-model",
            configuration: Self.configuration("same-model", company: "saved-provider-a"))
        let second = Self.candidate(provider, id: "same-model",
            configuration: Self.configuration("same-model", company: "saved-provider-b"))
        let unspecified = Self.candidate(provider, id: "same-model", configuration: .init(modelID: "same-model",
            company: nil, endpoint: URL(string: "https://same-model.invalid/v1")!, apiKey: "unused"))
        #expect(first.baseModelID == second.baseModelID)
        #expect(first.descriptor.kind == second.descriptor.kind)
        #expect(first.providerIdentifier == "saved-provider-a")
        #expect(second.providerIdentifier == "saved-provider-b")
        #expect(unspecified.providerIdentifier == nil)
        #expect(await provider.options.isEmpty)
    }

    @Test func returnedEmptyOrErrorStreamPermanentlyBlocksFallback() async {
        for emitsPartial in [false, true] {
            let primary = Provider("primary", responses: [{ _ in
                .init(stream: AsyncThrowingStream { continuation in
                    continuation.yield(.streamStart(warnings: []))
                    if emitsPartial {
                        continuation.yield(.textStart(id: "partial", providerMetadata: nil))
                        continuation.yield(.textDelta(id: "partial", delta: "Already visible", providerMetadata: nil))
                    }
                    continuation.finish(throwing: Self.failure())
                })
            }])
            let observed = Observation()
            await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
                into: observed, fallback: { _ in observed.resolutions += 1; throw FixtureError.factory })
            #expect(observed.error != nil)
            #expect(observed.resolutions == 0)
            #expect(await primary.options.count == 1)
            #expect(observed.attempts.map(\.phase) == [.admitted, .streamOpened])
        }
    }

    @Test func observerHTTPErrorBeforeAdmissionIsNotRetriedAndCannotInvokeProvider() async {
        let primary = Provider("primary", responses: [Self.text("Must not run")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, fallback: { _ in observed.resolutions += 1; throw FixtureError.factory },
            observer: { _ in throw Self.failure() })
        #expect(observed.error is APICallError)
        #expect((observed.error as? APICallError)?.message == "PRIVATE_PROVIDER_DETAIL")
        #expect((observed.error as? APICallError)?.statusCode == 503)
        #expect(observed.attempts.isEmpty)
        #expect(await primary.options.isEmpty)
        #expect(observed.resolutions == 0)
    }

    @Test func failedAttemptObserverErrorStopsOriginalRetryAndPreservesItsCause() async {
        let primary = Provider("primary", responses: [Self.failed(Self.failure()), Self.text("Must not retry")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, fallback: { _ in observed.resolutions += 1; throw FixtureError.factory },
            observer: { event in if event.phase == .failed { throw FixtureError.observer } })
        #expect(observed.error is FixtureError)
        #expect(await primary.options.count == 1)
        #expect(observed.resolutions == 0)
        #expect(observed.attempts.map(\.phase) == [.admitted])
    }

    @Test func openedObserverFailureDiscardsOriginalStreamAndJoinsNativeDrain() async {
        let returned = Gate(), finishProvider = Gate(), drainEntered = Gate(), finishDrain = Gate()
        let primary = Provider("primary", responses: [{ options in
            .init(stream: AsyncThrowingStream { continuation in
                Task {
                    await returned.open()
                    await finishProvider.wait()
                    continuation.yield(.textDelta(id: "discard", delta: "Must never escape", providerMetadata: nil))
                    continuation.finish()
                }
            })
        }])
        let candidate = Self.candidate(primary, id: "primary", drain: {
            await drainEntered.open(); await finishDrain.wait()
        })
        let observed = Observation()
        let collect = Task { await Self.collect(HanlinAISDKAgentEngine(candidate: candidate), into: observed,
            fallback: { _ in observed.resolutions += 1; throw FixtureError.factory }, observer: { event in
                if event.phase == .streamOpened { await returned.wait(); throw FixtureError.observer }
            }) }
        await returned.wait()
        await finishProvider.open()
        await drainEntered.wait()
        #expect(await primary.options.first?.abortSignal?() == true)
        #expect(!observed.finished)
        #expect(observed.text.isEmpty && observed.resolutions == 0)
        await finishDrain.open()
        await collect.value
        #expect(observed.error is FixtureError)
        #expect(observed.attempts.map(\.phase) == [.admitted])
        #expect(await primary.options.count == 1)
    }

    @Test func nativeDrainMustFinishBeforeTargetResolutionAndCancellationFencesIt() async {
        for cancel in [false, true] {
            let drainEntered = Gate(), finishDrain = Gate()
            let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
            let target = Provider("target", responses: [Self.text("Completed")])
            let control = HanlinAISDKRunControl(), observed = Observation()
            let candidate = Self.candidate(primary, id: "primary", drain: {
                await drainEntered.open(); await finishDrain.wait()
            })
            let collector = Task { await Self.collect(HanlinAISDKAgentEngine(candidate: candidate), into: observed,
                control: control, fallback: { _ in
                    observed.resolutions += 1
                    return Self.candidate(target, id: "target")
                }) }
            await drainEntered.wait()
            #expect(observed.resolutions == 0)
            #expect(await target.options.isEmpty)
            #expect(!observed.finished)
            if cancel { control.cancel() }
            await finishDrain.open()
            await collector.value
            #expect(observed.resolutions == (cancel ? 0 : 1))
            #expect(await target.options.count == (cancel ? 0 : 1))
            #expect(cancel ? observed.error != nil : observed.error == nil)
        }
    }

    @Test func cancellationDuringResolverPreventsTargetAdmission() async {
        let entered = Gate(), release = Gate()
        let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
        let target = Provider("target", responses: [Self.text("Must not run")])
        let observed = Observation(), control = HanlinAISDKRunControl()
        let collector = Task { await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, control: control, fallback: { _ in
                observed.resolutions += 1
                await entered.open(); await release.wait()
                return Self.candidate(target, id: "target")
            }) }
        await entered.wait()
        control.cancel()
        await release.open()
        await collector.value
        #expect(observed.error != nil && observed.resolutions == 1)
        #expect(await target.options.isEmpty)
        #expect(!observed.attempts.contains { $0.selection == .fallback })
    }

    @Test func targetFailureIsTerminalAndSelectedTargetDrainIsJoined() async {
        let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
        let target = Provider("target", responses: Array(repeating: Self.failed(Self.failure()), count: 3))
        let entered = Gate(), release = Gate(), observed = Observation()
        let collector = Task { await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, fallback: { _ in
                observed.resolutions += 1
                return Self.candidate(target, id: "target", drain: { await entered.open(); await release.wait() })
            }) }
        await entered.wait()
        #expect(!observed.finished)
        await release.open()
        await collector.value
        #expect(observed.error != nil && observed.resolutions == 1)
        #expect(await target.options.count == 3)
        #expect(Set(observed.attempts.map(\.candidateID)).count == 2)
    }

    @Test func originalPlanRetryPolicyRemainsZero() async {
        let primary = Provider("primary", responses: [Self.failed(Self.failure()), Self.text("Must not retry")])
        let target = Provider("target", responses: [Self.text("Explicit target")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary",
            configuration: Self.configuration("primary", apiType: "openai-chatgpt-plan"))), into: observed,
            fallback: { request in
                observed.resolutions += 1
                #expect(request.requirements.maxOutputTokens == nil)
                return Self.candidate(target, id: "target")
            })
        #expect(observed.error == nil && observed.resolutions == 1)
        #expect(await primary.options.count == 1)
        #expect(await target.options.first?.maxOutputTokens == nil)
    }

    @Test func incompatibleToolSchemaReasoningAndPlanControlsFailBeforeTargetAdmission() async {
        for feature in ["tools", "schema", "topP", "reasoning", "plan"] {
            let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
            let target = Provider("target", responses: [Self.text("Must not run")])
            let config = Self.configuration("primary", topP: feature == "topP" ? 0.5 : HanlinChatGenerationDefaults.topP,
                supportsReasoning: feature == "reasoning")
            let tool = HanlinAISDKToolDefinition(name: "original_tool", description: "Original capability",
                inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8)) { _, _ in
                    Issue.record("A preflight failure cannot execute a tool")
                    return .init(modelText: "unexpected")
                }
            let schema = Data(#"{"type":"object","properties":{"answer":{"type":"string"}},"required":["answer"],"additionalProperties":false}"#.utf8)
            let observed = Observation()
            await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary", configuration: config)),
                into: observed, tools: feature == "tools" ? [tool] : [], responseSchema: feature == "schema" ? schema : nil,
                reasoningEffort: feature == "reasoning" ? "high" : nil, fallback: { _ in
                    observed.resolutions += 1
                    let targetConfig = Self.configuration("target", company: feature == "plan" ? "OPENAI" : "APPLE",
                        apiType: feature == "plan" ? "openai-chatgpt-plan" : "apple-on-device", supportsTools: false)
                    return Self.candidate(target, id: "target", configuration: targetConfig)
                })
            #expect(observed.error != nil && observed.resolutions == 1)
            #expect(await target.options.isEmpty)
            #expect(await target.capabilities == 0)
            #expect(!observed.attempts.contains { $0.selection == .fallback })
        }
    }

    @Test(arguments: [HanlinAISDKProviderKind.localLLM, .appleOnDevice])
    func nativeFallbackKeepsTopPOnlyForOriginalLocalText(_ kind: HanlinAISDKProviderKind) async throws {
        let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
        let target = Provider("native", responses: [Self.text("Native target preserved the run")])
        let observed = Observation()
        let primaryConfig = Self.configuration("primary", temperature: 0.4, topP: 0.7, supportsTools: false)
        let local = kind == .localLLM
        let targetConfig = HanlinChatModelConfiguration(modelID: "native", company: local ? "LOCAL" : "APPLE",
            apiType: local ? "local-llm" : "apple-on-device", endpoint: URL(filePath: "/controlled-model"),
            apiKey: "", temperature: 0.8, topP: HanlinChatGenerationDefaults.topP, maxTokens: 200,
            supportsToolUse: false)
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary",
            configuration: primaryConfig)), into: observed, fallback: { request in
                observed.resolutions += 1
                #expect(request.requirements.topP == 0.7)
                return Self.candidate(target, id: "native", configuration: targetConfig)
            })
        let calls = await target.options
        #expect(observed.resolutions == 1)
        #expect(await primary.options.count == 1)
        if local {
            #expect(observed.error == nil && observed.text == "Native target preserved the run")
            #expect(calls.count == 1)
            let call = try #require(calls.first)
            #expect(call.temperature == 0.4 && call.topP == 0.7 && call.maxOutputTokens == 321)
        } else {
            #expect(observed.error is HanlinChatError)
            #expect(calls.isEmpty)
            #expect(await target.capabilities == 0)
        }
    }

    @Test(arguments: [408, 429, 500, 502, 503, 504])
    func eligibleHTTPFailuresUseStrictOriginalRetryClassification(_ status: Int) {
        #expect(HanlinProviderAcquisitionFailureClassifier.classify(Self.failure(status))?.httpStatus == status)
        #expect(HanlinProviderAcquisitionFailureClassifier.classify(RetryError(message: "original",
            reason: .maxRetriesExceeded, errors: [Self.failure(status), Self.failure(status)])) != nil)
    }

    @Test(arguments: [400, 401, 403, 404, 409, 422, 501, 505])
    func otherHTTPFailuresCannotAuthorizeFallback(_ status: Int) {
        #expect(HanlinProviderAcquisitionFailureClassifier.classify(Self.failure(status)) == nil)
        #expect(HanlinProviderAcquisitionFailureClassifier.classify(RetryError(message: "mixed",
            reason: .maxRetriesExceeded, errors: [Self.failure(status), Self.failure(503)])) == nil)
    }

    @Test func retryEnvelopeNetworkWrappersAndUnknownCausesFailClosed() {
        for code: URLError.Code in [.cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost,
                                   .cannotFindHost, .dnsLookupFailed, .timedOut] {
            #expect(HanlinProviderAcquisitionFailureClassifier.classify(URLError(code)) != nil)
        }
        for code: URLError.Code in [.cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost] {
            #expect(HanlinProviderAcquisitionFailureClassifier.classify(APICallError(message: "original wrapper",
                url: "", requestBodyValues: nil, cause: URLError(code), isRetryable: true)) != nil)
        }
        let denied: [any Error] = [CancellationError(), URLError(.cancelled), URLError(.badServerResponse),
            RetryError(message: "empty", reason: .maxRetriesExceeded, errors: []),
            RetryError(message: "aborted", reason: .abort, errors: [Self.failure()]),
            RetryError(message: "mixed", reason: .errorNotRetryable, errors: [FixtureError.factory, Self.failure()]),
            APICallError(message: "unknown", url: "", requestBodyValues: nil, isRetryable: true),
            APICallError(message: "unknown cause", url: "", requestBodyValues: nil, statusCode: 503,
                cause: FixtureError.factory, isRetryable: true),
            APICallError(message: "not retryable", url: "", requestBodyValues: nil, statusCode: 503, isRetryable: false)]
        for error in denied { #expect(HanlinProviderAcquisitionFailureClassifier.classify(error) == nil) }
    }

    @Test func incompatibleNativeTargetFailsBeforeCapabilityOrInference() async {
        let primary = Provider("primary", responses: [Self.failed(URLError(.timedOut))])
        let target = Provider("native", responses: [Self.text("Must not run")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary, id: "primary")),
            into: observed, messages: [.init(role: .user, parts: [.imageData(Data([1]), mediaType: "image/png")])],
            fallback: { request in
                observed.resolutions += 1
                #expect(request.requirements.hasImageInput)
                return Self.candidate(target, id: "native", configuration: Self.configuration("native",
                    company: "APPLE", apiType: "apple-on-device", supportsTools: false))
            })
        #expect(observed.error != nil && observed.resolutions == 1)
        #expect(await target.options.isEmpty)
        #expect(await target.capabilities == 0)
        #expect(!observed.attempts.contains { $0.selection == .fallback })
    }

    @Test func fallbackKeepsOriginalScalarsAndRebuildsTargetCredentialAndRequest() async throws {
        let requests = Requests()
        let primaryFetch: FetchFunction = { request in
            await requests.primary(request)
            throw Self.failure()
        }
        let targetFetch: FetchFunction = { request in
            await requests.target(request)
            let json = try JSONSerialization.data(withJSONObject: ["id": "controlled",
                "choices": [["index": 0, "delta": ["content": "Original SDK wire"], "finish_reason": "stop"]]])
            let bytes = Data(("data: " + String(decoding: json, as: UTF8.self) + "\n\ndata: [DONE]\n\n").utf8)
            return FetchResponse(body: .data(bytes), urlResponse: HTTPURLResponse(url: request.url!, statusCode: 200,
                httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!)
        }
        let engine = try HanlinAISDKAgentEngine(candidate: .init(configuration: Self.configuration("primary", temperature: 0.25,
            topP: 0.75), fetch: primaryFetch))
        let observed = Observation()
        await Self.collect(engine, into: observed, fallback: { _ in
            observed.resolutions += 1
            return try .init(configuration: Self.configuration("fallback", temperature: 1.5, topP: 0.5), fetch: targetFetch)
        })
        #expect(observed.error == nil && observed.text == "Original SDK wire")
        let original = await requests.primaryRequests, targets = await requests.targetRequests
        #expect(original.count == 3 && targets.count == 1)
        let request = try #require(targets.first)
        #expect(request.url?.host == "fallback.invalid")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fallback-fixture-key")
        let body = try #require(request.httpBody)
        #expect(!String(decoding: body, as: UTF8.self).contains("primary-fixture-key"))
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "fallback")
        #expect(json["temperature"] as? Double == 0.25 && json["top_p"] as? Double == 0.75)
        #expect(json["max_tokens"] as? Int == 321)
        #expect(observed.preparations == [0])
    }

    @Test func emptyRepairFailureAfterReturnedOriginalStreamDoesNotSelectFallback() async throws {
        let calls = Requests()
        let fetch: FetchFunction = { request in
            await calls.primary(request)
            if await calls.primaryRequests.count > 1 { throw Self.failure() }
            let json = #"{"id":"empty","choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}"#
            return FetchResponse(body: .data(Data(("data: " + json + "\n\ndata: [DONE]\n\n").utf8)),
                urlResponse: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                    headerFields: ["Content-Type": "text/event-stream"])!)
        }
        let observed = Observation()
        await Self.collect(try HanlinAISDKAgentEngine(configuration: Self.configuration("primary"), fetch: fetch),
            into: observed, fallback: { _ in observed.resolutions += 1; throw FixtureError.factory })
        #expect(observed.error != nil && observed.resolutions == 0)
        #expect(await calls.primaryRequests.count == 2)
        #expect(observed.attempts.map(\.phase) == [.admitted, .streamOpened])
    }

    @Test func originalToolEffectAndLaterStepFailureCannotBeReplayed() async throws {
        let calls = Requests()
        let observed = Observation()
        var effects = 0
        let fetch: FetchFunction = { request in
            await calls.primary(request)
            if await calls.primaryRequests.count > 1 { throw Self.failure() }
            let json = #"{"id":"tool-step","choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"id":"original-call","type":"function","function":{"name":"original_tool","arguments":"{}"}}]},"finish_reason":"tool_calls"}]}"#
            return FetchResponse(body: .data(Data(("data: " + json + "\n\ndata: [DONE]\n\n").utf8)),
                urlResponse: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                    headerFields: ["Content-Type": "text/event-stream"])!)
        }
        let tool = HanlinAISDKToolDefinition(name: "original_tool", description: "One original effect",
            inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8)) { _, callID in
                #expect(callID == "original-call")
                effects += 1
                return .init(modelText: "Completed original effect", resultReference: "original-receipt")
            }
        await Self.collect(try HanlinAISDKAgentEngine(configuration: Self.configuration("primary"), fetch: fetch),
            into: observed, tools: [tool], fallback: { _ in observed.resolutions += 1; throw FixtureError.factory })
        #expect(observed.error != nil && observed.resolutions == 0)
        #expect(effects == 1)
        #expect(await calls.primaryRequests.count == 4)
        #expect(observed.preparations == [0, 1])
        #expect(observed.attempts.first { $0.phase == .streamOpened }?.step == 0)
        #expect(observed.attempts.filter { $0.phase == .failed }.allSatisfy { $0.step == 1 })
    }

    private actor Requests {
        var primaryRequests: [URLRequest] = []
        var targetRequests: [URLRequest] = []
        func primary(_ request: URLRequest) { primaryRequests.append(request) }
        func target(_ request: URLRequest) { targetRequests.append(request) }
    }
}
