import Foundation
@preconcurrency import LLM

@MainActor
struct LocalLLMStreamDriver {
    let setUpdate: (@escaping @Sendable (String?) -> Void) -> Void
    let respond: @MainActor (String) async -> Void
    let stop: @MainActor () -> Void

    init(_ llm: LLM) {
        self.setUpdate = { callback in
            llm.update = callback
        }
        self.respond = { prompt in
            await llm.respond(to: prompt)
        }
        self.stop = {
            llm.stop()
        }
    }

    init(
        setUpdate: @escaping (@escaping @Sendable (String?) -> Void) -> Void,
        respond: @escaping @MainActor (String) async -> Void,
        stop: @escaping @MainActor () -> Void
    ) {
        self.setUpdate = setUpdate
        self.respond = respond
        self.stop = stop
    }
}

/// Keeps the legacy LLM.swift 1.x callback at a Sendable boundary while all
/// mutable stream processing remains serialized on the app's main actor.
@MainActor
enum LocalLLMStreamingAdapter {
    static func consume(
        _ llm: LLM,
        prompt: String,
        onDelta: (String) -> Bool
    ) async {
        await consume(driver: LocalLLMStreamDriver(llm), prompt: prompt, onDelta: onDelta)
    }

    static func consume(
        driver: LocalLLMStreamDriver,
        prompt: String,
        onDelta: (String) -> Bool
    ) async {
        let (stream, continuation) = AsyncStream.makeStream(of: String.self)
        driver.setUpdate { @Sendable delta in
            if let delta {
                continuation.yield(delta)
            } else {
                continuation.finish()
            }
        }

        let generation = Task { @MainActor in
            await driver.respond(prompt)
            continuation.finish()
        }
        for await delta in stream where !onDelta(delta) {
            driver.stop()
            break
        }
        await generation.value
        driver.setUpdate { _ in }
    }
}


/// The original LocalLLM text/reasoning/stop-marker projection. Both application
/// entrypoints use this same state machine; it grants no tool-call authority.
struct HanlinLocalOutputProjection {
    private(set) var accumulatedOutput = ""
    private let reasoningFlag = "</think>"
    private var isReasoning: Bool
    private var prefixStripped = false
    private var buffer = ""
    init(supportsReasoning: Bool) { isReasoning = supportsReasoning }

    mutating func consume(_ delta: String, onText: (String) -> Void,
                          onReasoning: (String) -> Void) -> Bool {
        accumulatedOutput += delta
        
        if isReasoning {
            onReasoning(delta)
            if accumulatedOutput.contains(reasoningFlag) {
                isReasoning = false
                let afterClose = accumulatedOutput.components(separatedBy: "</think>").last ?? ""
                prefixStripped = !afterClose.isEmpty
                onText(afterClose)
            }
        } else if prefixStripped {
            onText(delta)
        } else {
            // A callback can contain both a self-closing prefix and part of the
            // answer. Only inspect a leading tag, never markup later in prose.
            buffer += delta
            let candidate = buffer.drop(while: { $0.isWhitespace })
            if !candidate.isEmpty {
                if candidate.first != "<" || candidate.dropFirst().first?.isWhitespace == true {
                    prefixStripped = true
                    onText(buffer)
                    buffer = ""
                } else if let close = candidate.firstIndex(of: ">") {
                    prefixStripped = true
                    let answer = candidate[..<close].hasSuffix("/")
                        ? String(candidate[candidate.index(after: close)...])
                        : buffer
                    if !answer.isEmpty { onText(answer) }
                    buffer = ""
                }
            }
        }

        if accumulatedOutput.contains("im_end") || accumulatedOutput.contains("im_start") {
            // A split stop token must not become literal output at EOF.
            buffer = ""
            return false
        }
        return true
    }

    /// An unterminated leading "<" can be literal text, e.g. "<3".
    mutating func finish() -> String? {
        defer { buffer = "" }
        return buffer.isEmpty ? nil : buffer
    }
}

import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts

/// Uses the same LLM initializer, chatML template, original stream driver and
/// output projection as the application. It owns one generation, not a chat
/// runtime, store, model catalog or host tool dispatcher.
@MainActor
final class HanlinApplicationLocalTextBackend: HanlinLocalTextBackend {
    private let modelURL: URL
    private let supportsReasoning: Bool
    private let requireCurrent: @MainActor @Sendable () throws -> Void
    private let driverFactory: ((String, String, [Chat], Float, Float, Int32) -> LocalLLMStreamDriver?)?
    private var driver: LocalLLMStreamDriver?

    init(modelURL: URL, supportsReasoning: Bool,
         requireCurrent: @escaping @MainActor @Sendable () throws -> Void,
         driverFactory: ((String, String, [Chat], Float, Float, Int32) -> LocalLLMStreamDriver?)? = nil) {
        self.modelURL = modelURL; self.supportsReasoning = supportsReasoning
        self.requireCurrent = requireCurrent
        self.driverFactory = driverFactory
    }

    func stop() { driver?.stop() }

    func generate(_ request: HanlinLocalTextRequest,
                  onDelta: @escaping @MainActor (HanlinLocalTextDelta) throws -> Void) async throws {
        try Task.checkCancellation()
        try requireCurrent()
        guard driver == nil else { throw HanlinHostError.duplicateInvocation }
        // Defaults apply only to omitted controls; explicit zero is a real
        // generation setting. Loading still uses the original LLM factory.
        let temperature = request.temperature ?? 0.8
        let topP = request.topP ?? 0.9
        let maxTokens = request.maxOutputTokens ?? 1024
        let nativeTemperature = Float(temperature), nativeTopP = Float(topP)
        guard temperature.isFinite, temperature >= 0,
              topP.isFinite, (0...1).contains(topP),
              nativeTemperature.isFinite, nativeTopP.isFinite,
              let tokenCount = Int32(exactly: maxTokens), tokenCount > 0 else {
            throw HanlinHostError.invalidArguments
        }
        let history: [Chat] = request.history.map { message in
            (message.role == .user ? .user : .bot, message.text)
        }
        let current: LocalLLMStreamDriver
        if let driverFactory,
           let originalDriver = driverFactory(modelURL.path, request.systemPrompt, history,
                                               nativeTopP, nativeTemperature, tokenCount) {
            current = originalDriver
        } else {
            guard let llm = LLM(from: modelURL, template: .chatML(request.systemPrompt), history: history,
                                topP: nativeTopP, temp: nativeTemperature, maxTokenCount: tokenCount) else {
                throw HanlinHostError.unsupportedProviderCapability
            }
            current = LocalLLMStreamDriver(llm)
        }
        try Task.checkCancellation()
        try requireCurrent()
        driver = current
        defer { driver = nil }
        var projection = HanlinLocalOutputProjection(supportsReasoning: supportsReasoning)
        var failure: (any Error)?
        await withTaskCancellationHandler {
            await LocalLLMStreamingAdapter.consume(driver: current, prompt: request.input) { delta in
                do {
                    try Task.checkCancellation()
                    try requireCurrent()
                    var deliveryFailure: (any Error)?
                    let keepGoing = projection.consume(delta,
                        onText: { text in
                            guard deliveryFailure == nil else { return }
                            do { try onDelta(.text(text)) } catch { deliveryFailure = error }
                        },
                        onReasoning: { text in
                            guard deliveryFailure == nil else { return }
                            do { try onDelta(.reasoning(text)) } catch { deliveryFailure = error }
                        })
                    if let deliveryFailure { throw deliveryFailure }
                    return keepGoing
                } catch { failure = error; return false }
            }
        } onCancel: {
            // stop is a request. The original consume still awaits respond;
            // the session's providerDrain cannot complete before it returns.
            Task { @MainActor in current.stop() }
        }
        if let failure { throw failure }
        try Task.checkCancellation()
        try requireCurrent()
        if let tail = projection.finish() {
            try onDelta(.text(tail))
        }
    }
}
