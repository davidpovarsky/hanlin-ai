import Foundation
import AISDKProvider
import HanlinChatCore
import HanlinHostContracts

/// Role-preserving text input to the original application's local model driver.
/// The provider supplies no tools, attachment downloader, catalog or transcript store.
public struct HanlinLocalTextRequest: Sendable {
    public enum Role: Equatable, Sendable { case user, assistant }
    public struct Message: Sendable {
        public let role: Role
        public let text: String
    }
    public let systemPrompt: String
    public let history: [Message]
    public let input: String
    public let temperature: Double?
    public let topP: Double?
    public let maxOutputTokens: Int?
}

public enum HanlinLocalTextDelta: Sendable {
    case text(String)
    case reasoning(String)
}

/// This boundary is implemented by AI_Hanlin's genuine LocalLLMStreamDriver.
/// generate must not return until that driver has returned, including after stop.
/// Tests may supply a controlled driver; doing so makes no native-model claim.
@MainActor
public protocol HanlinLocalTextBackend: AnyObject, Sendable {
    func generate(_ request: HanlinLocalTextRequest,
                  onDelta: @escaping @MainActor (HanlinLocalTextDelta) throws -> Void) async throws
    func stop()
}

public enum HanlinLocalTextProvider {
    @MainActor
    public static func makeEngine(configuration: HanlinChatModelConfiguration,
                                  backend: any HanlinLocalTextBackend,
                                  requireCurrent: @escaping @MainActor @Sendable () throws -> Void) throws -> HanlinAISDKAgentEngine {
        HanlinAISDKAgentEngine(candidate: try makeCandidate(configuration: configuration,
            backend: backend, requireCurrent: requireCurrent))
    }

    /// Reuses the original local provider and its real generation join for an explicitly selected model.
    @MainActor
    public static func makeCandidate(configuration: HanlinChatModelConfiguration,
                                     backend: any HanlinLocalTextBackend,
                                     requireCurrent: @escaping @MainActor @Sendable () throws -> Void) throws -> HanlinAISDKModelCandidate {
        let descriptor = HanlinAISDKProviderFactory.descriptor(for: configuration)
        guard descriptor.kind == .localLLM, configuration.endpoint.isFileURL,
              !configuration.supportsToolUse, configuration.supportsTextGen else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        try requireCurrent()
        let model = HanlinLocalTextLanguageModel(modelID: configuration.baseModelID,
                                                backend: backend, requireCurrent: requireCurrent)
        return HanlinAISDKModelCandidate(configuration: configuration, model: .v3(model),
            descriptor: descriptor, providerDrain: { await model.waitUntilFinished() })
    }
}

/// Only converts text into the pinned SDK's stream events. It is not an agent
/// loop or a network fallback. Original Host/AgentSession owns every run.
@MainActor
final class HanlinLocalTextLanguageModel: LanguageModelV3 {
    nonisolated let provider = "local-llm"
    nonisolated let modelId: String
    private let backend: any HanlinLocalTextBackend
    private let requireCurrent: @MainActor @Sendable () throws -> Void
    private var activeID: UUID?
    private var activeGeneration: Task<Void, Never>?

    init(modelID: String, backend: any HanlinLocalTextBackend,
         requireCurrent: @escaping @MainActor @Sendable () throws -> Void) {
        modelId = modelID; self.backend = backend; self.requireCurrent = requireCurrent
    }

    func waitUntilFinished() async {
        while let generation = activeGeneration { await generation.value }
    }

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        let stream = try await doStream(options: options).stream
        var content: [LanguageModelV3Content] = []
        var text = ""
        var reasoning = ""
        var reason = LanguageModelV3FinishReason(unified: .stop)
        do {
            for try await part in stream {
                switch part {
                case .textDelta(_, let delta, _):
                    if !reasoning.isEmpty {
                        content.append(.reasoning(.init(text: reasoning)))
                        reasoning = ""
                    }
                    text += delta
                case .reasoningDelta(_, let delta, _):
                    if !text.isEmpty {
                        content.append(.text(.init(text: text)))
                        text = ""
                    }
                    reasoning += delta
                case .finish(let finishReason, _, _): reason = finishReason
                default: break
                }
            }
        } catch {
            await waitUntilFinished()
            throw error
        }
        await waitUntilFinished()
        if !reasoning.isEmpty { content.append(.reasoning(.init(text: reasoning))) }
        if !text.isEmpty || content.isEmpty { content.append(.text(.init(text: text))) }
        // The original driver exposes no provider token-usage measurements.
        return .init(content: content, finishReason: reason, usage: .init())
    }

    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let request = try Self.request(options)
        try Task.checkCancellation()
        if options.abortSignal?() == true { throw CancellationError() }
        try requireCurrent()
        guard activeGeneration == nil, activeID == nil else { throw HanlinHostError.duplicateInvocation }
        let id = UUID()
        activeID = id
        let stream = AsyncThrowingStream<LanguageModelV3StreamPart, Error> { continuation in
            let task = Task { @MainActor [self] in
                defer {
                    if activeID == id { activeGeneration = nil; activeID = nil }
                }
                // The engine's native abort signal can be set while its provider
                // consumer is awaiting a token. Request the real driver's stop;
                // this watchdog never claims completion or replaces the drain.
                let abort = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                        guard let self, self.activeID == id else { return }
                        if options.abortSignal?() == true { self.backend.stop(); return }
                    }
                }
                defer { abort.cancel() }
                do {
                    try Task.checkCancellation()
                    if options.abortSignal?() == true { throw CancellationError() }
                    try requireCurrent()
                    let textID = id.uuidString
                    let reasoningID = textID + "-reasoning"
                    continuation.yield(.streamStart(warnings: []))
                    continuation.yield(.textStart(id: textID, providerMetadata: nil))
                    var startedReasoning = false
                    try await withTaskCancellationHandler {
                        try await backend.generate(request) { [self] delta in
                            try Task.checkCancellation()
                            if options.abortSignal?() == true { throw CancellationError() }
                            try requireCurrent()
                            switch delta {
                            case .text(let value):
                                if !value.isEmpty { continuation.yield(.textDelta(id: textID, delta: value, providerMetadata: nil)) }
                            case .reasoning(let value):
                                if !startedReasoning {
                                    startedReasoning = true
                                    continuation.yield(.reasoningStart(id: reasoningID, providerMetadata: nil))
                                }
                                if !value.isEmpty { continuation.yield(.reasoningDelta(id: reasoningID, delta: value, providerMetadata: nil)) }
                            }
                        }
                    } onCancel: {
                        Task { @MainActor [weak self] in
                            guard let self, self.activeID == id else { return }
                            self.backend.stop()
                        }
                    }
                    try Task.checkCancellation()
                    if options.abortSignal?() == true { throw CancellationError() }
                    try requireCurrent()
                    if startedReasoning { continuation.yield(.reasoningEnd(id: reasoningID, providerMetadata: nil)) }
                    continuation.yield(.textEnd(id: textID, providerMetadata: nil))
                    continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            activeGeneration = task
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.activeID == id else { return }
                    self.activeGeneration?.cancel()
                    self.backend.stop()
                }
            }
        }
        return .init(stream: stream, request: nil, response: nil)
    }

    static func request(_ options: LanguageModelV3CallOptions) throws -> HanlinLocalTextRequest {
        guard (options.tools ?? []).isEmpty,
              options.toolChoice == nil || options.toolChoice == .auto || options.toolChoice == LanguageModelV3ToolChoice.none else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        guard options.topK == nil, options.presencePenalty == nil, options.frequencyPenalty == nil,
              options.seed == nil, (options.stopSequences ?? []).isEmpty,
              options.responseFormat == nil || options.responseFormat == .text,
              options.providerOptions == nil || options.providerOptions?.isEmpty == true,
              options.includeRawChunks != true else { throw HanlinHostError.unsupportedProviderCapability }
        guard options.headers?.keys.allSatisfy({ $0.lowercased() == "user-agent" }) ?? true else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        var instructions: [String] = []
        var messages: [HanlinLocalTextRequest.Message] = []
        for message in options.prompt {
            switch message {
            case .system(let text, _):
                guard messages.isEmpty else { throw HanlinHostError.invalidArguments }
                instructions.append(text)
            case .user(let parts, _):
                var texts: [String] = []
                for part in parts {
                    guard case .text(let text) = part else { throw HanlinAISDKError.nativeUnsupportedContent }
                    texts.append(text.text)
                }
                messages.append(.init(role: .user, text: texts.joined(separator: "\n")))
            case .assistant(let parts, _):
                var texts: [String] = []
                for part in parts {
                    guard case .text(let text) = part else { throw HanlinAISDKError.nativeUnsupportedContent }
                    texts.append(text.text)
                }
                messages.append(.init(role: .assistant, text: texts.joined(separator: "\n")))
            case .tool: throw HanlinHostError.unsupportedProviderCapability
            }
        }
        guard let last = messages.popLast(), case .user = last.role else { throw HanlinHostError.invalidArguments }
        return .init(systemPrompt: instructions.joined(separator: "\n\n"), history: messages, input: last.text,
                     temperature: options.temperature, topP: options.topP, maxOutputTokens: options.maxOutputTokens)
    }
}
