import Foundation
@preconcurrency import LLM

@MainActor
final class LocalLLMStreamDriver {
    let setUpdate: (@escaping @Sendable (String?) -> Void) -> Void
    let respond: @MainActor (String) async -> Void
    private let stopGeneration: @MainActor () -> Void
    private(set) var stopped = false
    private var drained = false

    // One driver per generation. Explicit owner stops, a rejected delta and
    // task cancellation can race, but must reach LLM.stop() only once.
    func stop() {
        guard !stopped, !drained else { return }
        stopped = true
        stopGeneration()
    }

    fileprivate func finish() {
        drained = true
        setUpdate { _ in }
    }

    init(_ llm: LLM) {
        self.setUpdate = { callback in
            llm.update = callback
        }
        self.respond = { prompt in
            await llm.respond(to: prompt)
        }
        self.stopGeneration = {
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
        self.stopGeneration = stop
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
        guard !Task.isCancelled, !driver.stopped else { return }
        let (stream, continuation) = AsyncStream.makeStream(of: String.self)
        driver.setUpdate { @Sendable delta in
            if let delta {
                continuation.yield(delta)
            } else {
                continuation.finish()
            }
        }
        defer {
            continuation.finish()
            driver.finish()
        }

        let generation = Task { @MainActor in
            defer { continuation.finish() }
            guard !Task.isCancelled, !driver.stopped else { return }
            await driver.respond(prompt)
        }
        await withTaskCancellationHandler {
            for await delta in stream {
                guard !Task.isCancelled, !driver.stopped, onDelta(delta) else {
                    driver.stop()
                    break
                }
            }
            if Task.isCancelled { driver.stop() }
            // A stop request is not a drain. Await the original response even
            // if the stream ended or the consumer was cancelled first.
            await generation.value
        } onCancel: {
            generation.cancel()
            Task { @MainActor in driver.stop() }
        }
    }
}


@MainActor
func makeLocalTextDriver(modelName: String, systemInfo: String, temperature: Float) throws -> LocalLLMStreamDriver {
    guard let modelPath = getLocalModelPath(for: modelName) else {
        throw NSError(domain: "LocalModelError", code: -1, userInfo: [NSLocalizedDescriptionKey: "未找到本地模型路径"])
    }
    guard let llm = LLM(from: URL(fileURLWithPath: modelPath), template: .chatML(systemInfo), temp: temperature) else {
        throw NSError(domain: "LocalLLMInit", code: -1, userInfo: [NSLocalizedDescriptionKey: "本地 LLM 初始化失败"])
    }
    return LocalLLMStreamDriver(llm)
}

/// Local text tools and Canvas own one fresh driver per prompt. Only the
/// adapter stops it and waits for its response to drain.
@MainActor
func localToolTextStream(
    prompt: String,
    makeDriver: @escaping @MainActor () throws -> LocalLLMStreamDriver
) -> AsyncThrowingStream<String, Error> {
    AsyncThrowingStream { continuation in
        let producer = Task(priority: .userInitiated) { @MainActor in
            do {
                try Task.checkCancellation()
                let driver = try makeDriver()
                // Local replies may contain literal markup. Only strip complete ChatML
                // boundaries, withholding possible partial markers until resolved.
                let markers = ["<|im_end|>", "<|im_start|>"]
                var pending = ""
                await LocalLLMStreamingAdapter.consume(driver: driver, prompt: prompt) { delta in
                    let text = pending + delta
                    if let stop = markers.compactMap({ text.range(of: $0)?.lowerBound }).min() {
                        if stop != text.startIndex { continuation.yield(String(text[..<stop])) }
                        pending = ""
                        return false
                    }
                    let overlap = markers.map { marker in
                        (1..<marker.count).reversed().first { text.hasSuffix(marker.prefix($0)) } ?? 0
                    }.max() ?? 0
                    pending = String(text.suffix(overlap))
                    let visible = text.dropLast(overlap)
                    if !visible.isEmpty { continuation.yield(String(visible)) }
                    return true
                }
                try Task.checkCancellation()
                if !pending.isEmpty { continuation.yield(pending) }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in producer.cancel() }
    }
}

/// The original LocalLLM text/reasoning/stop-marker projection. Both application
/// entrypoints use this same state machine; it grants no tool-call authority.
struct HanlinLocalOutputProjection {
    private(set) var accumulatedOutput = ""
    private static let stopMarkers = ["<|im_end", "<|im_start", "im_end", "im_start"]
    private let reasoningFlag = "</think>"
    private var pending = ""
    private var isReasoning: Bool
    private var prefixStripped = false
    private var buffer = ""
    init(supportsReasoning: Bool) { isReasoning = supportsReasoning }

    mutating func consume(_ delta: String, onText: (String) -> Void,
                          onReasoning: (String) -> Void) -> Bool {
        accumulatedOutput += delta
        var chunk = pending + delta
        pending = ""

        // Never emit a partial stop token. The driver stops as soon as the
        // original bare marker completes, even before a closing "|>" arrives.
        let stop = Self.stopMarkers.compactMap { chunk.range(of: $0)?.lowerBound }.min()
        if let stop {
            chunk = String(chunk[..<stop])
        } else {
            let markers = isReasoning ? Self.stopMarkers + [reasoningFlag] : Self.stopMarkers
            let overlap = markers.map { marker in
                (1..<marker.count).reversed().first { chunk.hasSuffix(marker.prefix($0)) } ?? 0
            }.max() ?? 0
            pending = String(chunk.suffix(overlap))
            chunk = String(chunk.dropLast(overlap))
        }

        if isReasoning {
            guard let close = chunk.range(of: reasoningFlag) else {
                if !chunk.isEmpty { onReasoning(chunk) }
                return stop == nil
            }
            isReasoning = false
            onReasoning(String(chunk[..<close.upperBound]))
            chunk = String(chunk[close.upperBound...])
        }
        if prefixStripped {
            if !chunk.isEmpty { onText(chunk) }
        } else {
            // A callback can contain both a self-closing prefix and part of the
            // answer. Only inspect a leading tag, never markup later in prose.
            buffer += chunk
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

        return stop == nil
    }

    /// An incomplete marker at EOF is literal text on its original channel.
    mutating func finish() -> String? {
        finish(onReasoning: { _ in })
    }

    mutating func finish(onReasoning: (String) throws -> Void) rethrows -> String? {
        defer {
            buffer = ""
            pending = ""
        }
        if isReasoning {
            if !pending.isEmpty { try onReasoning(pending) }
            return nil
        }
        let tail = buffer + pending
        return tail.isEmpty ? nil : tail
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
        await LocalLLMStreamingAdapter.consume(driver: current, prompt: request.input) { delta in
            do {
                try Task.checkCancellation()
                try requireCurrent()
                var deliveryFailure: (any Error)?
                let keepGoing = projection.consume(delta,
                    onText: { text in
                        guard deliveryFailure == nil, !current.stopped, !Task.isCancelled else { return }
                        do { try onDelta(.text(text)) } catch { deliveryFailure = error }
                    },
                    onReasoning: { text in
                        guard deliveryFailure == nil, !current.stopped, !Task.isCancelled else { return }
                        do { try onDelta(.reasoning(text)) } catch { deliveryFailure = error }
                    })
                if let deliveryFailure { throw deliveryFailure }
                return keepGoing
            } catch { failure = error; return false }
        }
        if let failure { throw failure }
        try Task.checkCancellation()
        try requireCurrent()
        if !current.stopped, let tail = try projection.finish(onReasoning: { try onDelta(.reasoning($0)) }) {
            try onDelta(.text(tail))
        }
    }
}
