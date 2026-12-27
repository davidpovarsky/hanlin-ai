// HanlinChatStreamParser.swift
// HanlinChatCore
//
// Authoritative stream parser for multi-provider SSE responses.
// Parses content, reasoning, tool call chunks, audio, and token usage.

import Foundation

public final class HanlinChatStreamParser: @unchecked Sendable {
    private let apiType: String
    private var thinking = InlineThinking()
    private var anthropicToolBlocks: [Int: (id: String, name: String)] = [:]
    private var anthropicUsageSnapshot: [String: Any] = [:]

    public init(apiType: String? = "OpenAI") {
        self.apiType = (apiType ?? "OpenAI").lowercased()
    }

    /// Parses a single SSE line into an optional HanlinChatStreamEvent.
    public func parse(line: String) -> HanlinChatStreamEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else {
            return nil
        }

        let payloadText = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payloadText == "[DONE]" {
            return finishing(HanlinChatStreamEvent(isDone: true))
        }

        guard let data = payloadText.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        switch apiType {
        case "anthropic":
            return parseAnthropic(json: json)
        case "gemini":
            return parseGemini(json: json)
        default:
            let event = parseOpenAI(json: json)
            return event.finishReason == nil ? event : finishing(event)
        }
    }

    /// Parses a multi-line SSE chunk into an array of events.
    public func parse(chunk: String) -> [HanlinChatStreamEvent] {
        var events: [HanlinChatStreamEvent] = []
        let lines = chunk.components(separatedBy: "\n")
        for line in lines {
            if let event = parse(line: line) {
                events.append(event)
            }
        }
        return events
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

        // Dedicated reasoning content
        if let reasoning = delta["reasoning_content"] as? String ?? delta["reasoning"] as? String, !reasoning.isEmpty {
            event.reasoning = reasoning
        }

        // Content (handles potential inline <think>...</think> tags)
        if let rawContent = delta["content"] as? String, !rawContent.isEmpty {
            let processed = thinking.consume(rawContent)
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

    // A provider can end the transport without a final SSE marker.
    func finish() -> HanlinChatStreamEvent? {
        guard !thinking.pending.isEmpty else { return nil }
        return finishing(HanlinChatStreamEvent())
    }

    private func finishing(_ event: HanlinChatStreamEvent) -> HanlinChatStreamEvent {
        var result = event
        if !thinking.pending.isEmpty {
            if thinking.inReasoning {
                result.reasoning = (result.reasoning ?? "") + thinking.pending
            } else {
                result.content = (result.content ?? "") + thinking.pending
            }
        }
        thinking = InlineThinking()
        return result
    }
}

private struct InlineThinking {
    var inReasoning = false
    var pending = ""

    mutating func consume(_ piece: String) -> (content: String?, reasoning: String?) {
        var remaining = (pending + piece)[...]
        pending = ""
        var content = "", reasoning = ""
        while !remaining.isEmpty {
            let tag = inReasoning ? "</think>" : "<think>"
            if remaining.hasPrefix(tag) {
                remaining = remaining.dropFirst(tag.count)
                inReasoning.toggle()
            } else if tag.hasPrefix(remaining) {
                // Only a possible tag suffix waits. An unrelated '<' is text immediately.
                pending = String(remaining)
                break
            } else {
                let next = remaining.dropFirst().firstIndex(of: "<") ?? remaining.endIndex
                if inReasoning { reasoning += remaining[..<next] }
                else { content += remaining[..<next] }
                remaining = remaining[next...]
            }
        }
        return (content.isEmpty ? nil : content, reasoning.isEmpty ? nil : reasoning)
    }
}
