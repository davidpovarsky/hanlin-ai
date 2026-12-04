import AISDKProvider
import AISDKProviderUtils
import Foundation
import HanlinPlatformContracts
import SwiftAISDK
import Testing
@testable import HanlinChatCore

/// Actual original Engine/SwiftAISDK path with controlled providers. No live inference.
@Suite("Original user input at native step boundaries", .timeLimit(.minutes(1)))
@MainActor
struct HanlinStepUserInputTests {
    private enum FixtureError: Error { case unexpectedGenerate, exhausted }

    private actor Provider {
        typealias Response = @Sendable (LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult
        var responses: [Response]
        var prompts: [LanguageModelV3Prompt] = []
        var drains = 0
        init(_ responses: [Response]) { self.responses = responses }
        func stream(_ options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            prompts.append(options.prompt)
            guard !responses.isEmpty else { throw FixtureError.exhausted }
            return try await responses.removeFirst()(options)
        }
        func drained() { drains += 1 }
    }

    private struct Model: LanguageModelV3 {
        let fixture: Provider
        let modelId: String
        let provider = "controlled-original-step-input"
        var supportedUrls: [String: [NSRegularExpression]] { [:] }
        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw FixtureError.unexpectedGenerate
        }
        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream(options)
        }
    }

    @MainActor private final class Observation {
        var error: (any Error)?
        var events: [HanlinAISDKStreamEvent] = []
        var steps: [Int] = []
        var admissions: [(Int, [UUID])] = []
        var resolutions = 0
        var activeTool = "first"
    }

    private static func candidate(_ provider: Provider, id: String = "fixture",
                                  native: Bool = false) -> HanlinAISDKModelCandidate {
        .init(configuration: .init(modelID: id, company: native ? "APPLE" : "OPENAI",
            apiType: native ? "apple-on-device" : "openai",
            endpoint: native ? URL(filePath: "/local") : URL(string: "https://fixture.invalid/v1")!,
            apiKey: "", supportsToolUse: true), model: .v3(Model(fixture: provider, modelId: id)),
            providerDrain: { await provider.drained() })
    }

    private nonisolated static func text(_ value: String) -> Provider.Response {
        { _ in .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "text", providerMetadata: nil))
            continuation.yield(.textDelta(id: "text", delta: value, providerMetadata: nil))
            continuation.yield(.textEnd(id: "text", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        }) }
    }

    private nonisolated static func tool(_ name: String) -> Provider.Response {
        { _ in .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.toolCall(.init(toolCallId: "call_" + name, toolName: name, input: "{}")))
            continuation.yield(.finish(finishReason: .init(unified: .toolCalls), usage: .init(), providerMetadata: nil))
            continuation.finish()
        }) }
    }

    private nonisolated static func unavailable() -> Provider.Response {
        { _ in throw URLError(.cannotConnectToHost) }
    }

    private static func collect(_ engine: HanlinAISDKAgentEngine, into observed: Observation,
        tools: [HanlinAISDKToolDefinition] = [],
        dynamicTools: (@MainActor @Sendable () async -> [HanlinAISDKToolDefinition])? = nil,
        control: HanlinAISDKRunControl = .init(), fallback: HanlinAISDKFallbackResolver? = nil,
        admission: HanlinAISDKAgentEngine.StepInputAdmission? = nil,
        prepare: @escaping HanlinAISDKAgentEngine.StepPreparation) async {
        do {
            let stream = try await engine.stream(messages: [.init(role: .user, text: "original")],
                baseSystemPrompt: "frozen system", tools: tools, maxSteps: 4,
                dynamicTools: dynamicTools, runControl: control, fallback: fallback,
                onStepInputAdmission: { step, ids in
                    try await admission?(step, ids)
                    observed.admissions.append((step, ids))
                }, prepareStep: { step in
                    observed.steps.append(step)
                    return await prepare(step)
                })
            for try await event in stream { observed.events.append(event) }
        } catch { observed.error = error }
        await control.waitUntilFinished()
    }

    private static func trace(_ prompt: LanguageModelV3Prompt) -> [String] {
        prompt.map { message in
            switch message {
            case .system(let text, _): return "system:" + text
            case .user(let parts, _): return "user:" + parts.compactMap {
                if case .text(let part) = $0 { return part.text }; return "[image]"
            }.joined(separator: "|")
            case .assistant(let parts, _): return "assistant:" + parts.compactMap {
                if case .toolCall(let call) = $0 { return call.toolCallId }; return nil
            }.joined(separator: "|")
            case .tool(let parts, _): return "tool:" + parts.compactMap {
                if case .toolResult(let result) = $0 { return result.toolCallId }; return nil
            }.joined(separator: "|")
            }
        }
    }

    @Test(arguments: [false, true], [0, 1])
    func retainsUserInputOnceInChronologicalPositionAcrossNativeAndReloadedSteps(reload: Bool, inputStep: Int) async {
        let provider = Provider([Self.tool("first"), Self.tool("second"), Self.text("done")])
        let observed = Observation(), inputID = UUID()
        let first = HanlinAISDKToolDefinition(name: "first", description: "original first tool",
            inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8)) { _, _ in
                observed.activeTool = "second"
                return .init(modelText: "first result", resultReference: nil, isError: false)
            }
        let second = HanlinAISDKToolDefinition(name: "second", description: "original second tool",
            inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8)) { _, _ in
                .init(modelText: "second result", resultReference: nil, isError: false)
            }
        let reloadTools: @MainActor @Sendable () async -> [HanlinAISDKToolDefinition] = {
            observed.activeTool == "first" ? [first] : [second]
        }
        let dynamic: (@MainActor @Sendable () async -> [HanlinAISDKToolDefinition])? = reload ? reloadTools : nil
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(provider)), into: observed,
            tools: reload ? [first] : [first, second], dynamicTools: dynamic,
            prepare: { step in
                .init(activeToolAliases: [observed.activeTool], userInputs: step == inputStep
                    ? [.init(id: inputID, messages: [.init(role: .user, text: "instruction שלום 👋")])] : [])
            })
        #expect(observed.error == nil)
        #expect(observed.steps == [0, 1, 2])
        #expect(observed.admissions.map(\.0) == [0, 1, 2])
        #expect(observed.admissions.map(\.1) == [inputStep == 0 ? [inputID] : [], [inputID], [inputID]])
        let prompts = await provider.prompts
        #expect(prompts.count == 3)
        guard prompts.count == 3 else { return }
        let original = ["system:frozen system", "user:original"]
        let instruction = ["user:instruction שלום 👋"]
        let firstResponse = ["assistant:call_first", "tool:call_first"]
        let afterFirst = original + (inputStep == 0 ? instruction + firstResponse : firstResponse + instruction)
        #expect(Self.trace(prompts[0]) == original + (inputStep == 0 ? instruction : []))
        #expect(Self.trace(prompts[1]) == afterFirst)
        #expect(Self.trace(prompts[2]) == afterFirst + ["assistant:call_second", "tool:call_second"])
        #expect(await provider.drains == 1)
    }

    @Test(arguments: [false, true])
    func memoizedFallbackRechecksSameInputWithoutDuplicatingPreparationOrReceipt(revoke: Bool) async {
        let primary = Provider([Self.unavailable()]), target = Provider([Self.text("fallback")])
        let observed = Observation(), inputID = UUID()
        var checks = 0
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary)), into: observed,
            fallback: { _ in observed.resolutions += 1; return Self.candidate(target, id: "target") },
            admission: { step, ids in
                #expect(step == 0 && ids == [inputID])
                checks += 1
                if revoke && checks == 2 { throw HanlinChatError.invalidRequest("revoked scope") }
            }, prepare: { _ in
                .init(activeToolAliases: [], userInputs: [.init(id: inputID,
                    messages: [.init(role: .user, text: "one actual instruction")])])
            })
        #expect(checks == 2 && observed.resolutions == 1)
        #expect(observed.steps == [0])
        #expect(await primary.prompts.count == 1)
        let prompts = await target.prompts
        #expect(prompts.count == (revoke ? 0 : 1))
        #expect((observed.error != nil) == revoke)
        if let prompt = prompts.first {
            #expect(Self.trace(prompt) == ["system:frozen system", "user:original", "user:one actual instruction"])
        }
        #expect(await primary.drains == 1)
        #expect(await target.drains == 1)
    }

    @Test func retryableAdmissionErrorWithEmptyInputsNeverReachesProviderOrFallback() async {
        let primary = Provider([Self.text("must not run")])
        let observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary)), into: observed,
            fallback: { _ in observed.resolutions += 1; throw FixtureError.exhausted },
            admission: { _, ids in
                #expect(ids.isEmpty)
                throw APICallError(message: "PRIVATE_ADMISSION_DETAIL", url: "https://private.invalid/key",
                    requestBodyValues: nil, statusCode: 503)
            }, prepare: { _ in .init(activeToolAliases: []) })
        #expect(await primary.prompts.isEmpty)
        #expect(observed.resolutions == 0)
        #expect((observed.error as? APICallError)?.message == "PRIVATE_ADMISSION_DETAIL")
        #expect((observed.error as? APICallError)?.statusCode == 503)
        #expect(await primary.drains == 1)
    }

    @Test(arguments: ["system", "assistant", "cache", "url", "empty", "nativeImage"])
    func inadmissibleUserInputFailsBeforeProviderOrAdmission(kind: String) async {
        let provider = Provider([Self.text("must not run")]), observed = Observation()
        let message: HanlinAISDKMessage
        switch kind {
        case "system": message = .init(role: .system, text: "instruction")
        case "assistant": message = .init(role: .assistant, text: "instruction")
        case "cache": message = .init(role: .user, text: "instruction", cacheBreakpoint: true)
        case "url": message = .init(role: .user, parts: [.imageURL(URL(string: "https://private.invalid/file")!)])
        case "nativeImage": message = .init(role: .user, parts: [.imageData(Data([1]), mediaType: "image/png")])
        default: message = .init(role: .user, parts: [])
        }
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(provider, native: kind == "nativeImage")),
            into: observed, prepare: { _ in .init(activeToolAliases: [], userInputs: [.init(id: UUID(), messages: [message])]) })
        #expect(observed.error is HanlinAISDKError)
        #expect(observed.admissions.isEmpty)
        #expect(await provider.prompts.isEmpty)
        #expect(await provider.drains == 1)
    }

    @Test func canonicallyEquivalentUnicodeCannotChangeAnAdmittedInputID() async {
        let provider = Provider([Self.tool("continue"), Self.text("must not run")])
        let observed = Observation(), inputID = UUID()
        let tool = HanlinAISDKToolDefinition(name: "continue", description: "original continuation",
            inputSchemaData: Data(#"{"type":"object","properties":{}}"#.utf8)) { _, _ in
                .init(modelText: "continue", resultReference: nil, isError: false)
            }
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(provider)), into: observed,
            tools: [tool], prepare: { step in
                .init(activeToolAliases: ["continue"], userInputs: [.init(id: inputID,
                    messages: [.init(role: .user, text: step == 0 ? "\u{00e9}" : "e\u{0301}")])])
            })
        #expect(observed.error is HanlinAISDKError)
        #expect(await provider.prompts.count == 1)
        #expect(observed.admissions.map(\.0) == [0])
        #expect(await provider.drains == 1)
    }

    @Test func cancellationAfterInputAdmissionDoesNotClaimProviderExecution() async {
        let provider = Provider([Self.text("must not run")]), observed = Observation()
        let control = HanlinAISDKRunControl(), inputID = UUID()
        var admitted = false
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(provider)), into: observed,
            control: control, admission: { _, ids in
                #expect(ids == [inputID]); admitted = true; control.cancel()
            }, prepare: { _ in .init(activeToolAliases: [], userInputs: [.init(id: inputID,
                messages: [.init(role: .user, text: "admitted context only")])]) })
        #expect(admitted)
        #expect(await provider.prompts.isEmpty)
        #expect(await provider.drains == 1)
        #expect(observed.events.contains { if case .cancelled = $0 { return true }; return false })
    }

    @Test func admittedImageParticipatesInOriginalFallbackCapabilityAdmission() async {
        let primary = Provider([Self.unavailable()]), target = Provider([Self.text("must not run")])
        let observed = Observation()
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aL1sAAAAASUVORK5CYII=")!
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(primary)), into: observed,
            fallback: { request in
                observed.resolutions += 1
                #expect(request.requirements.hasImageInput)
                return Self.candidate(target, id: "native", native: true)
            }, prepare: { _ in .init(activeToolAliases: [], userInputs: [.init(id: UUID(),
                messages: [.init(role: .user, parts: [.imageData(png, mediaType: "image/png")])])]) })
        #expect(observed.resolutions == 1)
        #expect(await primary.prompts.count == 1)
        #expect(await target.prompts.isEmpty)
        #expect(observed.error is HanlinAISDKError)
        #expect(await primary.drains == 1)
        #expect(await target.drains == 1)
    }

    @Test func terminalStepDoesNotManufactureAnExtraGenerationForUserInput() async {
        let provider = Provider([Self.text("done")]), observed = Observation()
        await Self.collect(HanlinAISDKAgentEngine(candidate: Self.candidate(provider)), into: observed,
            prepare: { step in .init(activeToolAliases: [], userInputs: step == 0 ? [] : [
                .init(id: UUID(), messages: [.init(role: .user, text: "must wait for a real next step")])]) })
        #expect(observed.error == nil)
        #expect(observed.steps == [0])
        #expect(await provider.prompts.count == 1)
        #expect(observed.admissions.map(\.1) == [[]])
    }
}
