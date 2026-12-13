// HanlinChatEngine.swift
// HanlinChatCore
//
// Production streaming chat engine.
// Executes network requests using ephemeral URLSession, validates HTTP status,
// parses streaming SSE chunks, and supports clean cancellation.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import AISDKProviderUtils

public actor HanlinChatEngine {
    public let sessionConfiguration: URLSessionConfiguration

    public init(sessionConfiguration: URLSessionConfiguration = .ephemeral) {
        self.sessionConfiguration = sessionConfiguration
    }

    public func makeAISDKFetch(
        onRequest: (@Sendable (URLRequest) async -> Void)? = nil,
        onResponse: (@Sendable (URLRequest, HTTPURLResponse) async -> Void)? = nil,
        transportObserver: HanlinChatTransportObserver? = nil,
        requestAdmission: HanlinChatRequestAdmission? = nil
    ) -> FetchFunction {
        HanlinAISDKProviderFactory.makeFetch(
            sessionConfiguration: sessionConfiguration,
            onRequest: onRequest,
            onResponse: onResponse,
            transportObserver: transportObserver,
            requestAdmission: requestAdmission
        )
    }

    public func stream(
        messages: [HanlinChatMessage],
        configuration: HanlinChatModelConfiguration,
        systemContext: String? = nil,
        tools: [[String: Any]]? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> AsyncThrowingStream<HanlinChatStreamEvent, Error> {
        if HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .openAIResponses {
            return try streamResponses(messages: messages, configuration: configuration,
                systemContext: systemContext, tools: tools, cacheScope: cacheScope)
        }
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: messages,
            configuration: configuration,
            systemContext: systemContext,
            tools: tools,
            cacheScope: cacheScope
        )

        return stream(request: request, configuration: configuration)
    }


    /// Routes Responses through the same original SDK as the application agent.
    /// This compact message contract contains text only; preserve every supplied
    /// instruction/message instead of translating a Chat Completions wire body.
    private func streamResponses(
        messages: [HanlinChatMessage],
        configuration: HanlinChatModelConfiguration,
        systemContext: String?,
        tools: [[String: Any]]?,
        cacheScope: HanlinPromptCacheScope?
    ) throws -> AsyncThrowingStream<HanlinChatStreamEvent, Error> {
        guard tools?.isEmpty ?? true else {
            throw HanlinChatError.invalidRequest(
                "Responses tools require the canonical agent's execution and approval callbacks."
            )
        }
        var sdkMessages: [HanlinAISDKMessage] = []
        if let stable = configuration.systemPrompt, !stable.isEmpty {
            sdkMessages.append(.init(role: .system, text: stable, cacheBreakpoint: true))
        }
        if let context = systemContext, !context.isEmpty {
            sdkMessages.append(.init(role: .system, text: "Context:\n\(context)"))
        }
        for message in messages {
            let role: HanlinAISDKMessage.Role
            switch message.role {
            case "system", "developer": role = .system
            case "assistant": role = .assistant
            case "user": role = .user
            default:
                throw HanlinChatError.invalidRequest(
                    "This compact Responses message role requires the canonical typed agent interface."
                )
            }
            sdkMessages.append(.init(role: role, text: message.content,
                cacheBreakpoint: role == .system && sdkMessages.isEmpty))
        }
        let (stream, continuation) = AsyncThrowingStream<HanlinChatStreamEvent, Error>.makeStream()
        let fetch = makeAISDKFetch(onResponse: { _, response in
            continuation.yield(.init(responseMetadata: .init(
                statusCode: response.statusCode,
                providerRequestID: response.value(forHTTPHeaderField: "x-request-id")
                    ?? response.value(forHTTPHeaderField: "request-id")
            )))
        })
        let sdkEngine = try HanlinAISDKAgentEngine(configuration: configuration, fetch: fetch)
        let originalMessages = sdkMessages
        let task = Task {
            do {
                try Task.checkCancellation()
                let source = try await sdkEngine.stream(
                    messages: originalMessages, baseSystemPrompt: nil, tools: [],
                    cacheScope: cacheScope, prepareStep: { .init(activeToolAliases: []) }
                )
                for try await event in source {
                    try Task.checkCancellation()
                    switch event {
                    case .textDelta(let text):
                        continuation.yield(.init(content: text))
                    case .reasoningDelta(let text):
                        continuation.yield(.init(reasoning: text))
                    case .finished(let reason, let usage):
                        continuation.yield(.init(tokenUsage: usage, finishReason: reason, isDone: true))
                    case .cancelled:
                        throw HanlinChatError.cancelled
                    default:
                        break
                    }
                }
                try Task.checkCancellation()
                continuation.finish()
            } catch is CancellationError {
                continuation.finish(throwing: HanlinChatError.cancelled)
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { @Sendable _ in task.cancel() }
        return stream
    }

    /// Executes a prebuilt request through the same production transport and
    /// stream parser used by every Hanlin chat surface. App-only orchestration
    /// can customize the shared request body before calling this entry point.
    public func stream(
        request: URLRequest,
        configuration: HanlinChatModelConfiguration,
        transportObserver: HanlinChatTransportObserver? = nil,
        requestAdmission: HanlinChatRequestAdmission? = nil
    ) -> AsyncThrowingStream<HanlinChatStreamEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<HanlinChatStreamEvent, Error>.makeStream()

#if os(iOS) || os(macOS) || os(watchOS) || os(tvOS) || os(visionOS)
        let owner = HanlinChatProviderSession(configuration: sessionConfiguration)
        let traceID = UUID()
        let task = Task.detached(priority: .userInitiated) {
            let session = owner.session
            defer { session.invalidateAndCancel() }
            var transportStarted = false
            var tracePending = Data()

            do {
                try Task.checkCancellation()
                try await requestAdmission?(request)
                try Task.checkCancellation()
                transportObserver?(.request(id: traceID, request: request))
                transportStarted = true
                let (bytes, response) = try await session.bytes(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    transportObserver?(.end(id: traceID, error: "invalid_response"))
                    continuation.finish(throwing: HanlinChatError.networkFailure("Invalid server response"))
                    return
                }
                transportObserver?(.response(id: traceID, response: httpResponse))

                guard (200...299).contains(httpResponse.statusCode) else {
                    var errorDetail = ""
                    for try await byte in bytes {
                        tracePending.append(byte)
                        if tracePending.count >= 2048 { break }
                    }
                    transportObserver?(.bytes(id: traceID, data: tracePending))
                    errorDetail = String(decoding: tracePending, as: UTF8.self)
                    tracePending.removeAll()
                    transportObserver?(.end(id: traceID, error: "http_\(httpResponse.statusCode)_body_preview_capped_at_2048_bytes"))
                    continuation.finish(throwing: HanlinChatError.serverError(
                        statusCode: httpResponse.statusCode,
                        message: errorDetail.isEmpty ? "Request rejected" : errorDetail
                    ))
                    return
                }

                continuation.yield(HanlinChatStreamEvent(
                    responseMetadata: HanlinChatResponseMetadata(
                        statusCode: httpResponse.statusCode,
                        providerRequestID: httpResponse.value(forHTTPHeaderField: "x-request-id")
                            ?? httpResponse.value(forHTTPHeaderField: "request-id")
                    )
                ))

                let parser = HanlinChatStreamParser(apiType: configuration.apiType)
                var refusal = HanlinProviderRefusalState()
                func publish(_ event: HanlinChatStreamEvent) {
                    refusal.observe(fragment: event.refusal, finishReason: event.finishReason)
                    var admitted = event
                    if refusal.hasRefusal {
                        // Keep partial answer/reasoning and diagnostics, but a refusal
                        // must not finalize a tool call or report ordinary success.
                        admitted.toolCalls = nil
                        admitted.audioDelta = nil
                        admitted.finishReason = nil
                        admitted.isDone = false
                    }
                    continuation.yield(admitted)
                }

                // Frame UTF-8 only after a complete line. Capture the very same
                // bytes once, before decoding, including a trailing fragment.
                var pending = Data()
                var isFirstLine = true
                func decodeLine(_ data: Data) -> String {
                    defer { isFirstLine = false }
                    // SSE ignores exactly one UTF-8 BOM at the stream start.
                    // Raw transport tracing above the call sites retains it.
                    if isFirstLine && data.starts(with: [0xEF, 0xBB, 0xBF]) {
                        return String(decoding: data.dropFirst(3), as: UTF8.self)
                    }
                    return String(decoding: data, as: UTF8.self)
                }
                var previousWasCarriageReturn = false
                for try await byte in bytes {
                    try Task.checkCancellation()
                    tracePending.append(byte)
                    if byte == 0x0A || byte == 0x0D || tracePending.count >= 1024 {
                        transportObserver?(.bytes(id: traceID, data: tracePending))
                        tracePending.removeAll(keepingCapacity: true)
                    }
                    // SSE permits CR, LF, and CRLF. A CR completes its line
                    // immediately; a following LF belongs to that same ending.
                    if previousWasCarriageReturn && byte == 0x0A {
                        previousWasCarriageReturn = false
                        continue
                    }
                    pending.append(byte)
                    previousWasCarriageReturn = byte == 0x0D
                    guard byte == 0x0A || previousWasCarriageReturn else { continue }
                    let line = decodeLine(pending)
                    pending.removeAll(keepingCapacity: true)
                    if let event = try parser.parseLive(line: line) {
                        publish(event)
                        if event.isDone { break }
                    }
                }
                if !pending.isEmpty {
                    if let event = try parser.parseLive(line: decodeLine(pending)) {
                        publish(event)
                    }
                }
                if let tail = parser.finishLive() {
                    try Task.checkCancellation()
                    publish(tail)
                }
                if let error = refusal.error {
                    try Task.checkCancellation()
                    throw error
                }
                if !tracePending.isEmpty { transportObserver?(.bytes(id: traceID, data: tracePending)) }
                transportObserver?(.end(id: traceID, error: nil))
                continuation.finish()
            } catch is CancellationError {
                if !tracePending.isEmpty { transportObserver?(.bytes(id: traceID, data: tracePending)) }
                if transportStarted { transportObserver?(.end(id: traceID, error: "cancelled")) }
                continuation.finish(throwing: HanlinChatError.cancelled)
            } catch {
                if !tracePending.isEmpty { transportObserver?(.bytes(id: traceID, data: tracePending)) }
                if transportStarted { transportObserver?(.end(id: traceID, error: String(describing: error))) }
                continuation.finish(throwing: error)
            }
        }

        continuation.onTermination = { @Sendable _ in
            task.cancel()
        }
#else
        continuation.finish(throwing: HanlinChatError.networkFailure("Streaming network execution is supported on Apple platforms"))
#endif

        return stream
    }
}
