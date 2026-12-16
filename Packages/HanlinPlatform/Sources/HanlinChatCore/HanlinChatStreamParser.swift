// HanlinChatStreamParser.swift
// HanlinChatCore
//
// Authoritative stream parser for multi-provider SSE responses.
// Parses content, reasoning, tool call chunks, audio, and token usage.

import Foundation

/// A provider error delivered inside an otherwise successful HTTP stream.
/// HTTP response metadata remains separate; no status code is inferred here.
public struct HanlinAnthropicStreamError: LocalizedError, Sendable, Equatable {
    public let providerErrorType: String?
    public let providerMessage: String?

    public init(providerErrorType: String?, providerMessage: String?) {
        self.providerErrorType = providerErrorType
        self.providerMessage = providerMessage
    }

    public var errorDescription: String? {
        guard let providerMessage,
              !providerMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Anthropic reported a streaming error."
        }
        return providerMessage
    }
}

/// A Chat Completions provider error carried by a successful HTTP stream.
/// The provider code is wire data, not an inferred HTTP response status.
public struct HanlinOpenAIStreamError: LocalizedError, Sendable, Equatable {
    public enum Code: Decodable, Sendable, Equatable {
        case string(String)
        case integer(Int)

        public init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let text = try? value.decode(String.self) {
                self = .string(text)
            } else {
                self = .integer(try value.decode(Int.self))
            }
        }
    }

    public let providerErrorCode: Code?
    public let providerErrorType: String?
    public let providerMessage: String?

    public init(providerErrorCode: Code?, providerErrorType: String?, providerMessage: String?) {
        self.providerErrorCode = providerErrorCode
        self.providerErrorType = providerErrorType
        self.providerMessage = providerMessage
    }

    public var errorDescription: String? {
        guard let providerMessage,
              !providerMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "The provider reported a streaming error."
        }
        return providerMessage
    }
}

/// A Gemini provider error carried inside an otherwise successful HTTP stream.
/// Its wire code and status remain separate from HTTP response metadata.
public struct HanlinGeminiStreamError: LocalizedError, Sendable, Equatable {
    public let providerErrorCode: Int?
    public let providerErrorStatus: String?
    public let providerMessage: String?

    public init(providerErrorCode: Int?, providerErrorStatus: String?, providerMessage: String?) {
        self.providerErrorCode = providerErrorCode
        self.providerErrorStatus = providerErrorStatus
        self.providerMessage = providerMessage
    }

    public var errorDescription: String? {
        guard let providerMessage,
              !providerMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Gemini reported a streaming error."
        }
        return providerMessage
    }
}

public final class HanlinChatStreamParser: @unchecked Sendable {
    private let apiType: String
    private var inThinkTag: Bool = false
    // Only a possible ASCII delimiter prefix is retained between content deltas.
    private var buffer: String = ""
    private final class PendingReasoningFragment {
        let isDelimiter: Bool
        var text: String
        init(_ text: String, isDelimiter: Bool) {
            self.text = text
            self.isDelimiter = isDelimiter
        }
    }
    // Dedicated reasoning may arrive while a closing delimiter is unresolved.
    // Coalesce adjacent fragments, preserving their order if the prefix is literal.
    private var pendingReasoning: [PendingReasoningFragment] = []
    private var anthropicToolBlocks: [Int: (id: String, name: String)] = [:]
    private var anthropicUsageSnapshot: [String: Any] = [:]
    // A Gemini candidate can be followed by usage or a provider error.
    // Only the live transport defers its success marker until normal EOF.
    private var pendingGeminiCompletion: HanlinChatStreamEvent?
    // A Chat Completions choice can stop before the final usage chunk.
    // The live stream completes at [DONE], or at its original normal EOF.
    private var pendingOpenAICompletion: HanlinChatStreamEvent?

    public init(apiType: String? = "OpenAI") {
        self.apiType = (apiType ?? "OpenAI").lowercased()
    }

    /// Live transport rejects explicit provider errors before ordinary decoding.
    /// The public nonthrowing parser also serves response-only diagnostic replay.
    func parseLive(line: String) throws -> HanlinChatStreamEvent? {
        // Match the same default Chat Completions family as parse(line:).
        // A documented top-level error must win over any choices in that chunk.
        if apiType != "anthropic", apiType != "gemini" {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("data:"),
               let data = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces).data(using: .utf8),
               let json = try? Self.jsonObjectPreservingStrings(from: data),
               let detail = json["error"] as? [String: Any] {
                try Task.checkCancellation()
                let codeData: Data? = detail["code"].flatMap {
                    try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed)
                }
                let code = codeData.flatMap {
                    try? JSONDecoder().decode(HanlinOpenAIStreamError.Code.self, from: $0)
                }
                throw HanlinOpenAIStreamError(
                    providerErrorCode: code,
                    providerErrorType: detail["type"] as? String,
                    providerMessage: detail["message"] as? String
                )
            }
        }
        if apiType == "gemini" {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("data:"),
               let data = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces).data(using: .utf8),
               let json = try? Self.jsonObjectPreservingStrings(from: data),
               let detail = json["error"] as? [String: Any] {
                try Task.checkCancellation()
                let codeData: Data? = detail["code"].flatMap {
                    try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed)
                }
                let code = codeData.flatMap { try? JSONDecoder().decode(Int.self, from: $0) }
                throw HanlinGeminiStreamError(
                    providerErrorCode: code,
                    providerErrorStatus: detail["status"] as? String,
                    providerMessage: detail["message"] as? String
                )
            }
            guard var event = parse(line: line) else { return nil }
            if event.isDone {
                if pendingGeminiCompletion == nil {
                    pendingGeminiCompletion = HanlinChatStreamEvent(
                        finishReason: event.finishReason, isDone: true
                    )
                }
                event.finishReason = nil
                event.isDone = false
            }
            return event
        }
        guard apiType == "anthropic" else {
            guard var event = parse(line: line, deferringOpenAIStop: true) else { return nil }
            if event.isDone && event.finishReason == "stop" {
                if pendingOpenAICompletion == nil {
                    pendingOpenAICompletion = HanlinChatStreamEvent(
                        finishReason: event.finishReason, isDone: true
                    )
                }
                event.finishReason = nil
                event.isDone = false
            } else if event.isDone, let completion = pendingOpenAICompletion {
                // [DONE] is the wire boundary, after any usage-only chunk.
                pendingOpenAICompletion = nil
                event.finishReason = completion.finishReason
            }
            return event
        }
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("data:"),
           let data = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces).data(using: .utf8),
           let json = try? Self.jsonObjectPreservingStrings(from: data),
           json["type"] as? String == "error" {
            let detail = json["error"] as? [String: Any]
            try Task.checkCancellation()
            throw HanlinAnthropicStreamError(
                providerErrorType: detail?["type"] as? String,
                providerMessage: detail?["message"] as? String
            )
        }
        return parse(line: line)
    }

    /// Drains a live parser and publishes any deferred Chat Completions or Gemini completion.
    /// Pending success reaches this boundary only after a normal transport EOF.
    func finishLive() -> HanlinChatStreamEvent? {
        if var completion = pendingOpenAICompletion {
            pendingOpenAICompletion = nil
            if let tail = finish() {
                completion.content = tail.content
                completion.reasoning = tail.reasoning
            }
            return completion
        }
        guard var completion = pendingGeminiCompletion else { return finish() }
        pendingGeminiCompletion = nil
        if let tail = finish() {
            completion.content = tail.content
            completion.reasoning = tail.reasoning
        }
        return completion
    }

    /// Parses a single SSE line into an optional HanlinChatStreamEvent.
    public func parse(line: String) -> HanlinChatStreamEvent? {
        parse(line: line, deferringOpenAIStop: false)
    }

    private func parse(line: String, deferringOpenAIStop: Bool) -> HanlinChatStreamEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else {
            return nil
        }

        let payloadText = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payloadText == "[DONE]" {
            var event = finish() ?? HanlinChatStreamEvent()
            event.isDone = true
            return event
        }

        guard let data = payloadText.data(using: .utf8),
              let json = try? Self.jsonObjectPreservingStrings(from: data) else {
            return nil
        }

        var event: HanlinChatStreamEvent
        switch apiType {
        case "anthropic":
            event = parseAnthropic(json: json)
        case "gemini":
            event = parseGemini(json: json)
        default:
            event = parseOpenAI(json: json)
        }
        // Keep an unresolved delimiter buffered until the live transport
        // reaches [DONE] or normal EOF. A provider error may still follow stop.
        if deferringOpenAIStop && event.isDone && event.finishReason == "stop" {
            return event
        }
        if event.isDone || event.finishReason != nil, let tail = finish() {
            if let content = tail.content { event.content = (event.content ?? "") + content }
            if let reasoning = tail.reasoning { event.reasoning = (event.reasoning ?? "") + reasoning }
        }
        return event
    }

    /// Parses a multi-line SSE chunk into an array of events.
    public func parse(chunk: String) -> [HanlinChatStreamEvent] {
        var events: [HanlinChatStreamEvent] = []
        let lines = chunk.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
        for line in lines {
            if let event = parse(line: line) {
                events.append(event)
            }
        }
        return events
    }

    /// Drains a literal unfinished delimiter at a normal transport EOF.
    /// This does not invent a provider finish reason or a successful completion.
    /// Callers must retain their original cancellation/error handling.
    public func finish() -> HanlinChatStreamEvent? {
        let wasThinking = inThinkTag
        let tail = wasThinking ? drainPendingReasoning(keepingDelimiter: true) : buffer
        buffer.removeAll(keepingCapacity: true)
        pendingReasoning.removeAll(keepingCapacity: true)
        inThinkTag = false
        guard !tail.isEmpty else { return nil }
        return HanlinChatStreamEvent(
            content: wasThinking ? nil : tail,
            reasoning: wasThinking ? tail : nil
        )
    }

    private static let utf8BOM = Data([0xEF, 0xBB, 0xBF])
    private static let jsonUnicodeEscape = Data([0x5C, 0x75])

    /// Keep Foundation's original number, Boolean, null and container decoding,
    /// while protecting every JSON string from leading-BOM interpretation.
    /// All callers supply UTF-8 made from the already-framed SSE payload.
    private static func jsonObjectPreservingStrings(from data: Data) throws -> [String: Any]? {
        // Most chunks contain neither a literal BOM nor a JSON Unicode escape.
        // Foundation can decode those directly without rewriting every token.
        guard data.range(of: utf8BOM) != nil || data.range(of: jsonUnicodeEscape) != nil else {
            return try JSONSerialization.jsonObject(with: data) as? [String: Any]
        }

        // Insert one ASCII byte inside each string token, including keys. This
        // places an original U+FEFF after a real character even when its wire
        // spelling is a JSON escape. Escaped quotes are not token boundaries.
        var protected = Data()
        protected.reserveCapacity(data.count)
        var insideString = false
        var escaped = false
        for byte in data {
            protected.append(byte)
            if insideString {
                if escaped {
                    escaped = false
                } else if byte == 0x5C {
                    escaped = true
                } else if byte == 0x22 {
                    insideString = false
                }
            } else if byte == 0x22 {
                insideString = true
                protected.append(0x61)
            }
        }

        let decoded = try JSONSerialization.jsonObject(with: protected)
        func restoreString(_ value: String) throws -> String {
            guard value.utf8.first == 0x61 else {
                throw DecodingError.dataCorrupted(.init(codingPath: [],
                    debugDescription: "Missing protected JSON string prefix"))
            }
            // Remove exactly our ASCII byte, not a Swift Character. A leading
            // combining scalar can share a grapheme with the added prefix.
            return String(decoding: value.utf8.dropFirst(), as: UTF8.self)
        }
        func restore(_ value: Any) throws -> Any {
            if let text = value as? String {
                return try restoreString(text)
            }
            if let object = value as? [String: Any] {
                var result: [String: Any] = [:]
                result.reserveCapacity(object.count)
                for (key, child) in object {
                    result[try restoreString(key)] = try restore(child)
                }
                return result
            }
            if let array = value as? [Any] {
                return try array.map(restore)
            }
            // Return Foundation's original NSNumber/CFBoolean and NSNull
            // instances without integer, decimal or floating-point coercion.
            return value
        }
        return try restore(decoded) as? [String: Any]
    }


    // MARK: - OpenAI Parser

    private func parseOpenAI(json: [String: Any]) -> HanlinChatStreamEvent {
        var event = HanlinChatStreamEvent()

        if let usage = json["usage"] as? [String: Any] {
            let promptDetails = usage["prompt_tokens_details"] as? [String: Any]
            let completionDetails = usage["completion_tokens_details"] as? [String: Any]
            event.tokenUsage = HanlinChatTokenUsage(
                inputTokens: usage["prompt_tokens"] as? Int,
                outputTokens: usage["completion_tokens"] as? Int,
                reasoningTokens: completionDetails?["reasoning_tokens"] as? Int,
                cachedInputTokens: promptDetails?["cached_tokens"] as? Int,
                cacheWriteTokens: promptDetails?["cache_write_tokens"] as? Int,
                totalTokens: usage["total_tokens"] as? Int
            )
        }

        guard let choices = json["choices"] as? [[String: Any]],
              let firstChoice = choices.first else {
            return event
        }

        if let finishReason = firstChoice["finish_reason"] as? String {
            event.finishReason = finishReason
            if finishReason == "stop" {
                event.isDone = true
            }
        }

        guard let delta = firstChoice["delta"] as? [String: Any] else {
            return event
        }

        // The provider's refusal is a separate String/null wire field. Preserve
        // its bytes; the original engine owns terminal failure and retry policy.
        event.refusal = delta["refusal"] as? String

        // Dedicated reasoning content
        if let reasoning = delta["reasoning_content"] as? String ?? delta["reasoning"] as? String, !reasoning.isEmpty {
            if inThinkTag && !buffer.isEmpty {
                appendPendingReasoning(reasoning, isDelimiter: false)
            } else {
                event.reasoning = reasoning
            }
        }

        // Content (handles potential inline <think>...</think> tags)
        if let rawContent = delta["content"] as? String, !rawContent.isEmpty {
            let processed = processInlineThinking(rawContent)
            if let text = processed.content, !text.isEmpty {
                event.content = text
            }
            if let reason = processed.reasoning, !reason.isEmpty {
                event.reasoning = (event.reasoning ?? "") + reason
            }
        }

        // Tool calls chunk
        if let toolCalls = delta["tool_calls"] as? [[String: Any]], !toolCalls.isEmpty {
            event.toolCalls = toolCalls
        }

        // Audio delta
        if let audio = delta["audio"] as? [String: Any] {
            event.audioDelta = audio
        }

        return event
    }

    // MARK: - Anthropic Parser

    private func parseAnthropic(json: [String: Any]) -> HanlinChatStreamEvent {
        var event = HanlinChatStreamEvent()
        let type = json["type"] as? String ?? ""

        if type == "message_start" {
            anthropicUsageSnapshot.removeAll(keepingCapacity: true)
            anthropicToolBlocks.removeAll(keepingCapacity: true)
        }

        if type == "message_stop" {
            event.isDone = true
            return event
        }

        if type == "content_block_start",
           let index = json["index"] as? Int,
           let block = json["content_block"] as? [String: Any],
           block["type"] as? String == "tool_use",
           let id = block["id"] as? String,
           let name = block["name"] as? String {
            anthropicToolBlocks[index] = (id, name)
            event.toolCalls = [[
                "index": index,
                "id": id,
                "type": "function",
                "function": ["name": name, "arguments": ""]
            ]]
        } else if type == "content_block_delta",
           let delta = json["delta"] as? [String: Any] {
            let deltaType = delta["type"] as? String
            if deltaType == "text_delta", let text = delta["text"] as? String, !text.isEmpty {
                event.content = text
            } else if deltaType == "thinking_delta", let thinking = delta["thinking"] as? String, !thinking.isEmpty {
                event.reasoning = thinking
            } else if deltaType == "input_json_delta",
                      let index = json["index"] as? Int,
                      let partialJSON = delta["partial_json"] as? String,
                      let tool = anthropicToolBlocks[index] {
                event.toolCalls = [[
                    "index": index,
                    "id": tool.id,
                    "type": "function",
                    "function": ["name": tool.name, "arguments": partialJSON]
                ]]
            } else if let text = delta["text"] as? String, !text.isEmpty {
                event.content = text
            }
        }

        if type == "message_delta",
           let delta = json["delta"] as? [String: Any],
           let stopReason = delta["stop_reason"] as? String {
            event.finishReason = stopReason == "tool_use" ? "tool_calls" : Self.anthropicFinishReason(stopReason)
        }

        if type == "message_start",
           let message = json["message"] as? [String: Any],
           let usage = message["usage"] as? [String: Any] {
            event.tokenUsage = anthropicUsage(usage)
        }

        if let usage = json["usage"] as? [String: Any] {
            event.tokenUsage = anthropicUsage(usage)
        }

        return event
    }

    // MARK: - Gemini Parser

    private func parseGemini(json: [String: Any]) -> HanlinChatStreamEvent {
        var event = HanlinChatStreamEvent()

        if let candidates = json["candidates"] as? [[String: Any]],
           let first = candidates.first {
            if let finishReason = first["finishReason"] as? String {
                event.finishReason = Self.geminiFinishReason(finishReason)
                if finishReason == "STOP" {
                    event.isDone = true
                }
            }

            if let content = first["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                var visibleText = ""
                var reasoningText = ""
                var toolCalls: [[String: Any]] = []
                for (index, part) in parts.enumerated() {
                    if let text = part["text"] as? String, !text.isEmpty {
                        if part["thought"] as? Bool == true {
                            reasoningText += text
                        } else {
                            visibleText += text
                        }
                    }
                    if let functionCall = part["functionCall"] as? [String: Any],
                       let name = functionCall["name"] as? String {
                        let arguments = functionCall["args"]
                            .flatMap { try? JSONSerialization.data(withJSONObject: $0) }
                            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                        toolCalls.append([
                            "index": index,
                            "id": "gemini-\(index)",
                            "type": "function",
                            "function": ["name": name, "arguments": arguments]
                        ])
                    }
                }
                if !visibleText.isEmpty { event.content = visibleText }
                if !reasoningText.isEmpty { event.reasoning = reasoningText }
                if !toolCalls.isEmpty {
                    event.toolCalls = toolCalls
                    event.finishReason = "tool_calls"
                }
            }
        }

        if let usageMetadata = json["usageMetadata"] as? [String: Any] {
            event.tokenUsage = HanlinChatTokenUsage(
                inputTokens: usageMetadata["promptTokenCount"] as? Int,
                outputTokens: (usageMetadata["candidatesTokenCount"] as? Int).map {
                    $0 + (usageMetadata["thoughtsTokenCount"] as? Int ?? 0)
                },
                reasoningTokens: usageMetadata["thoughtsTokenCount"] as? Int,
                cachedInputTokens: usageMetadata["cachedContentTokenCount"] as? Int,
                totalTokens: usageMetadata["totalTokenCount"] as? Int
            )
        }

        return event
    }

    private func anthropicUsage(_ usage: [String: Any]) -> HanlinChatTokenUsage {
        // Anthropic's message_delta contains cumulative output usage and may omit
        // all input fields. Keep the current message snapshot instead of replacing
        // its cache accounting with nil or summing repeated cumulative values.
        for key in ["input_tokens", "output_tokens", "cache_read_input_tokens",
                    "cache_creation_input_tokens", "output_tokens_details"] {
            if let value = usage[key] { anthropicUsageSnapshot[key] = value }
        }
        let uncached = anthropicUsageSnapshot["input_tokens"] as? Int
        let read = anthropicUsageSnapshot["cache_read_input_tokens"] as? Int
        let written = anthropicUsageSnapshot["cache_creation_input_tokens"] as? Int
        let input = uncached.map { $0 + (read ?? 0) + (written ?? 0) }
        let output = anthropicUsageSnapshot["output_tokens"] as? Int
        let outputDetails = anthropicUsageSnapshot["output_tokens_details"] as? [String: Any]
        return HanlinChatTokenUsage(
            inputTokens: input,
            outputTokens: output,
            reasoningTokens: outputDetails?["thinking_tokens"] as? Int,
            cachedInputTokens: read,
            cacheWriteTokens: written,
            totalTokens: input.flatMap { input in output.map { input + $0 } }
        )
    }

    static func anthropicFinishReason(_ reason: String) -> String {
        switch reason {
        case "end_turn", "stop_sequence": "stop"
        case "max_tokens": "length"
        default: reason
        }
    }

    static func geminiFinishReason(_ reason: String) -> String {
        switch reason {
        case "STOP": "stop"
        case "MAX_TOKENS": "length"
        default: reason.lowercased()
        }
    }

    // MARK: - Helper: Inline <think> tags

    private func processInlineThinking(_ text: String) -> (content: String?, reasoning: String?) {
        var contentResult = ""
        var reasoningResult = ""
        var remaining = text[...]

        if !buffer.isEmpty {
            let delimiter = inThinkTag ? "</think>" : "<think>"
            let combined = buffer + text
            // An adjacent Unicode scalar can share a grapheme with the final ">".
            let delimiterBytes = delimiter.utf8
            let combinedBytes = combined.utf8
            if combinedBytes.count < delimiterBytes.count && delimiterBytes.starts(with: combinedBytes) {
                buffer = combined
                if inThinkTag { appendPendingReasoning(text, isDelimiter: true) }
                return (nil, nil)
            }
            if combinedBytes.starts(with: delimiterBytes) {
                if inThinkTag {
                    reasoningResult += drainPendingReasoning(keepingDelimiter: false)
                }
                let end = combinedBytes.index(combinedBytes.startIndex, offsetBy: delimiterBytes.count)
                remaining = combined[end...]
                inThinkTag.toggle()
            } else {
                if inThinkTag {
                    reasoningResult += drainPendingReasoning(keepingDelimiter: true)
                } else {
                    contentResult += buffer
                }
            }
            buffer.removeAll(keepingCapacity: true)
        }

        while !remaining.isEmpty {
            let delimiter = inThinkTag ? "</think>" : "<think>"
            if let range = remaining.range(of: delimiter, options: .literal) {
                if inThinkTag {
                    reasoningResult += remaining[..<range.lowerBound]
                } else {
                    contentResult += remaining[..<range.lowerBound]
                }
                remaining = remaining[range.upperBound...]
                inThinkTag.toggle()
            } else {
                let boundary = Self.partialDelimiterStart(in: remaining, delimiter: delimiter)
                if inThinkTag {
                    reasoningResult += remaining[..<boundary]
                } else {
                    contentResult += remaining[..<boundary]
                }
                buffer = String(remaining[boundary...])
                if inThinkTag && !buffer.isEmpty {
                    appendPendingReasoning(buffer, isDelimiter: true)
                }
                break
            }
        }

        return (
            contentResult.isEmpty ? nil : contentResult,
            reasoningResult.isEmpty ? nil : reasoningResult
        )
    }

    private static func partialDelimiterStart(in text: Substring, delimiter: String) -> String.Index {
        // At most seven ASCII bytes are inspected/retained; payload Unicode is
        // neither normalized nor iterated byte-by-byte by this delimiter matcher.
        for count in (1..<delimiter.utf8.count).reversed() {
            if text.utf8.suffix(count).elementsEqual(delimiter.utf8.prefix(count)) {
                return text.utf8.index(text.utf8.endIndex, offsetBy: -count)
            }
        }
        return text.endIndex
    }

    private func appendPendingReasoning(_ text: String, isDelimiter: Bool) {
        if let last = pendingReasoning.last, last.isDelimiter == isDelimiter {
            last.text += text
        } else {
            pendingReasoning.append(PendingReasoningFragment(text, isDelimiter: isDelimiter))
        }
    }

    private func drainPendingReasoning(keepingDelimiter: Bool) -> String {
        var text = ""
        for fragment in pendingReasoning where keepingDelimiter || !fragment.isDelimiter {
            text += fragment.text
        }
        pendingReasoning.removeAll(keepingCapacity: true)
        return text
    }
}
