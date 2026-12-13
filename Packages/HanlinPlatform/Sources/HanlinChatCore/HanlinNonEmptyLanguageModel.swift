import AISDKProvider
import Foundation

/// Retries only an empty provider stream. Tool execution happens above the model layer,
/// so a completed Hanlin tool can never be executed again by this retry.
final class HanlinNonEmptyLanguageModel: LanguageModelV3, @unchecked Sendable {
    let base: any LanguageModelV3
    private let capturesChatRefusal: Bool

    init(base: any LanguageModelV3, capturesChatRefusal: Bool = false) {
        self.base = base
        self.capturesChatRefusal = capturesChatRefusal
    }

    var provider: String { base.provider }
    var modelId: String { base.modelId }
    var supportedUrls: [String: [NSRegularExpression]] {
        get async throws { try await base.supportedUrls }
    }

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        try await base.doGenerate(options: options)
    }

    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let originalOptions = capturesChatRefusal ? Self.capturingRawChunks(options) : options
        let first = try await base.doStream(options: originalOptions)
        return LanguageModelV3StreamResult(
            stream: retryingEmptyStream(first.stream, options: originalOptions,
                                        emitsRawChunks: options.includeRawChunks == true),
            request: first.request,
            response: first.response
        )
    }

    private func retryingEmptyStream(
        _ first: AsyncThrowingStream<LanguageModelV3StreamPart, Error>,
        options: LanguageModelV3CallOptions,
        emitsRawChunks: Bool
    ) -> AsyncThrowingStream<LanguageModelV3StreamPart, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var attempt = 0
                    var current = first
                    while attempt < 2 {
                        attempt += 1
                        var buffer: [LanguageModelV3StreamPart] = []
                        var hasEmittedSemanticEvent = false
                        var hasVisibleOutputOrToolActivity = false
                        var heldFinish: LanguageModelV3StreamPart?
                        var terminalReason: String?
                        var refusal = HanlinProviderRefusalState()

                        for try await part in current {
                            try Task.checkCancellation()
                            if capturesChatRefusal, case .raw(let value) = part {
                                refusal.observe(rawValue: value)
                                // Raw capture is private unless the original caller opted in.
                                if !emitsRawChunks { continue }
                            }
                            if case .finish(let reason, _, _) = part {
                                if capturesChatRefusal {
                                    refusal.observe(fragment: nil, finishReason: reason.raw)
                                }
                                heldFinish = part
                                terminalReason = reason.unified.rawValue
                                continue
                            }
                            if refusal.hasRefusal {
                                switch part {
                                case .toolInputStart, .toolInputDelta, .toolInputEnd, .toolCall, .toolApprovalRequest:
                                    // The raw refusal precedes the original SDK's typed
                                    // chunks. Never authorize a later call from that response.
                                    continue
                                case .error:
                                    for buffered in buffer { continuation.yield(buffered) }
                                    continuation.yield(part)
                                    continuation.finish()
                                    return
                                default:
                                    break
                                }
                            }
                            hasVisibleOutputOrToolActivity = hasVisibleOutputOrToolActivity || Self.preventsReplay(part)
                            if case .error = part {
                                for buffered in buffer {
                                    continuation.yield(buffered)
                                }
                                buffer.removeAll()
                                continuation.yield(part)
                                continuation.finish()
                                return
                            } else if hasEmittedSemanticEvent {
                                continuation.yield(part)
                            } else if Self.isSemantic(part) {
                                hasEmittedSemanticEvent = true
                                for buffered in buffer {
                                    continuation.yield(buffered)
                                }
                                buffer.removeAll()
                                continuation.yield(part)
                            } else {
                                buffer.append(part)
                            }
                        }

                        if let error = refusal.error {
                            try Task.checkCancellation()
                            throw error
                        }

                        if hasVisibleOutputOrToolActivity {
                            if let heldFinish { continuation.yield(heldFinish) }
                            continuation.finish()
                            return
                        }

                        // Reasoning is streamed live but is not a final answer.
                        // A length/refusal boundary is actionable and must not
                        // silently cause another request with the same limits.
                        if let terminalReason, terminalReason == "length" || terminalReason == "content-filter" {
                            throw HanlinAISDKError.incompleteProviderResponse(reason: terminalReason)
                        }

                        guard attempt < 2 else {
                            throw HanlinAISDKError.emptyProviderResponse(attempts: attempt)
                        }

                        buffer.removeAll()
                        try Task.checkCancellation()
                        current = try await base.doStream(options: options).stream
                    }
                } catch is CancellationError {
                    continuation.finish(throwing: HanlinChatError.cancelled)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The pinned original Chat Completions SDK exposes refusal only in raw chunks.
    /// Copy every original option, including cancellation and provider authority.
    private static func capturingRawChunks(_ options: LanguageModelV3CallOptions) -> LanguageModelV3CallOptions {
        LanguageModelV3CallOptions(
            prompt: options.prompt,
            maxOutputTokens: options.maxOutputTokens,
            temperature: options.temperature,
            stopSequences: options.stopSequences,
            topP: options.topP,
            topK: options.topK,
            presencePenalty: options.presencePenalty,
            frequencyPenalty: options.frequencyPenalty,
            responseFormat: options.responseFormat,
            seed: options.seed,
            tools: options.tools,
            toolChoice: options.toolChoice,
            includeRawChunks: true,
            abortSignal: options.abortSignal,
            headers: options.headers,
            providerOptions: options.providerOptions
        )
    }

    private static func isSemantic(_ part: LanguageModelV3StreamPart) -> Bool {
        switch part {
        case .textDelta(_, let text, _), .reasoningDelta(_, let text, _):
            return !text.isEmpty
        case .toolInputStart, .toolCall, .toolResult, .custom, .file, .source, .toolApprovalRequest:
            return true
        case .toolInputDelta(_, let delta, _):
            return !delta.isEmpty
        default:
            return false
        }
    }

    private static func preventsReplay(_ part: LanguageModelV3StreamPart) -> Bool {
        switch part {
        case .textDelta(_, let text, _):
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // Any tool-input activity can lead to a side effect above this layer;
        // even an incomplete call must not be automatically replayed.
        case .toolInputStart, .toolInputDelta, .toolCall, .toolResult, .toolApprovalRequest, .file:
            return true
        default:
            return false
        }
    }
}
