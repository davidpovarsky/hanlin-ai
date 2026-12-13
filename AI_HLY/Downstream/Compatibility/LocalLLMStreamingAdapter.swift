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
            if let closing = accumulatedOutput.range(of: reasoningFlag) {
                isReasoning = false
                prefixStripped = true
                let afterClose = String(accumulatedOutput[closing.upperBound...])
                // The completed marker's suffix belongs only to the answer.
                let reasoningBytes = delta.utf8.dropLast(afterClose.utf8.count)
                onReasoning(String(decoding: reasoningBytes, as: UTF8.self))
                onText(afterClose)
            } else {
                onReasoning(delta)
            }
        } else {
            if !prefixStripped {
                let deltaContent = delta.trimmingCharacters(in: .whitespacesAndNewlines)
                if buffer.isEmpty && !deltaContent.hasPrefix("<") && !deltaContent.isEmpty {
                    prefixStripped = true
                    onText(delta)
                } else if !buffer.isEmpty || !deltaContent.isEmpty {
                    buffer += delta
                    if let prefixEnd = buffer.range(of: "/>") {
                        prefixStripped = true
                        let remainingText = String(buffer[prefixEnd.upperBound...])
                        buffer = ""
                        if !remainingText.isEmpty { onText(remainingText) }
                    }
                }
            } else {
                onText(delta)
            }
        }
        
        // 检测累积输出中是否出现停止标记
        if accumulatedOutput.contains("<|im_end|>") {
            // 检测到停止标记后调用停止方法，让底层模型尽快结束生成
            return false
        }
        if accumulatedOutput.contains("<|im_start|>") {
            // 检测到停止标记后调用停止方法，让底层模型尽快结束生成
            return false
        }
        return true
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
    }
}
