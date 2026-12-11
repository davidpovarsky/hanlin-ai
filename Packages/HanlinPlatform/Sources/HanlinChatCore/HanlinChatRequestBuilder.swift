// HanlinChatRequestBuilder.swift
// HanlinChatCore
//
// Single authoritative remote model request builder for the Hanlin Chat Engine.
// Preserves production APIManager request structure and configured max_tokens
// semantics across the main app and extension surfaces.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct HanlinChatRequestBuilder: Sendable {

    public static func buildRequest(
        messages: [HanlinChatMessage],
        configuration: HanlinChatModelConfiguration,
        systemContext: String? = nil,
        stream: Bool = true,
        tools: [[String: Any]]? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        // Keep the stable instruction prefix separate from per-request context.
        // Providers can reuse the first block even when dynamic context changes.
        var messagePayloads: [[String: Any]] = []
        if let systemPrompt = configuration.systemPrompt, !systemPrompt.isEmpty {
            messagePayloads.append(["role": "system", "content": systemPrompt])
        }
        if let context = systemContext, !context.isEmpty {
            messagePayloads.append(["role": "system", "content": "Context:\n\(context)"])
        }
        for msg in messages {
            messagePayloads.append([
                "role": msg.role,
                "content": msg.content
            ])
        }
        if messagePayloads.isEmpty {
            messagePayloads.append(["role": "user", "content": "Hello"])
        }
        return try buildProviderRequest(
            formattedMessages: messagePayloads,
            configuration: configuration,
            stream: stream,
            tools: tools,
            cacheScope: cacheScope
        )
    }

    /// Builds a streaming provider request from the production app's already-formatted
    /// messages. Message-based callers can choose the response mode through the
    /// overload that accepts `stream`.
    public static func buildRequest(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        tools: [[String: Any]]? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        try buildProviderRequest(
            formattedMessages: formattedMessages,
            configuration: configuration,
            stream: true,
            tools: tools,
            cacheScope: cacheScope
        )
    }

    private static func buildProviderRequest(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        stream: Bool,
        tools: [[String: Any]]?,
        cacheScope: HanlinPromptCacheScope?
    ) throws -> URLRequest {
        if HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .localLLM {
            throw HanlinAISDKError.nativeProviderInjectionRequired
        }
        switch (configuration.apiType ?? "OpenAI").lowercased() {
        case "anthropic":
            return try buildAnthropicRequest(
                formattedMessages: formattedMessages,
                configuration: configuration,
                stream: stream,
                tools: tools,
                cacheScope: cacheScope
            )
        case "gemini":
            return try buildGeminiRequest(
                formattedMessages: formattedMessages,
                configuration: configuration,
                stream: stream,
                tools: tools,
                cacheScope: cacheScope
            )
        default:
            var requestBody = buildOpenAIBody(
                formattedMessages: formattedMessages,
                configuration: configuration,
                tools: tools,
                cacheScope: cacheScope
            )
            requestBody["stream"] = stream
            return try buildOpenAIRequest(
                requestBody: requestBody,
                configuration: configuration,
                cacheScope: cacheScope
            )
        }
    }

    // MARK: - OpenAI / OpenRouter Request Builder

    public static func buildOpenAIBody(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        tools: [[String: Any]]? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) -> [String: Any] {
        let baseName = configuration.baseModelID.isEmpty ? restoreBaseModelName(from: configuration.modelID) : configuration.baseModelID
        let maxTokens = configuration.maxTokens > 0
            ? configuration.maxTokens
            : HanlinChatGenerationDefaults.maxTokens

        var requestBody: [String: Any] = [
            "model": baseName,
            "messages": addOpenAIBreakpoint(to: formattedMessages, configuration: configuration),
            "stream": true,
            "max_tokens": maxTokens
        ]

        if configuration.temperature >= 0 {
            requestBody["temperature"] = configuration.temperature
        }
        if configuration.topP >= 0 {
            requestBody["top_p"] = configuration.topP
        }

        // Tools
        if let tools, !tools.isEmpty, configuration.supportsToolUse {
            requestBody["tools"] = tools
        }

        // Reasoning controls
        let company = (configuration.company ?? "").uppercased()
        if configuration.supportReasoningChange {
            if company == "QWEN" || company == "MODELSCOPE" || company == "SILICONCLOUD" || company == "WENXIN" {
                requestBody["enable_thinking"] = configuration.supportsReasoning
            } else if company == "ANTHROPIC" {
                requestBody["think"] = [
                    "type": configuration.supportsReasoning ? "enabled" : "disabled"
                ]
            } else if company == "ZHIPUAI" || company == "HANLIN" || company == "DOUBAO" || company == "OPENROUTER" {
                requestBody["thinking"] = [
                    "type": configuration.supportsReasoning ? "enabled" : "disabled"
                ]
            }
        }

        // Thinking length / budget
        if configuration.supportsReasoning && configuration.thinkingLength > 0 {
            switch configuration.thinkingLength {
            case 1:
                if company == "OPENAI" || company == "GOOGLE" || company == "XAI" || company == "DOUBAO" || company == "OPENROUTER" {
                    requestBody["reasoning_effort"] = "low"
                } else if company == "QWEN" || company == "MODELSCOPE" || company == "SILICONCLOUD" {
                    requestBody["thinking_budget"] = 1024
                }
            case 2:
                if company == "OPENAI" || company == "GOOGLE" || company == "XAI" || company == "DOUBAO" || company == "OPENROUTER" {
                    requestBody["reasoning_effort"] = "medium"
                } else if company == "QWEN" || company == "MODELSCOPE" || company == "SILICONCLOUD" {
                    requestBody["thinking_budget"] = 8192
                }
            case 3:
                if company == "OPENAI" || company == "GOOGLE" || company == "XAI" {
                    requestBody["reasoning_effort"] = "high"
                } else if company == "QWEN" || company == "MODELSCOPE" || company == "SILICONCLOUD" || company == "OPENROUTER" {
                    requestBody["thinking_budget"] = 16384
                }
            default:
                break
            }
        }

        // Explicit reasoning effort
        if let effort = configuration.reasoningEffort, !effort.isEmpty {
            requestBody["reasoning"] = ["effort": effort]
        }

        // This body-only API remains nonthrowing. The transport builder below
        // revalidates the policy before serialization and rejects unsupported controls.
        if let fields = try? cacheWireFields(configuration: configuration, cacheScope: cacheScope) {
            requestBody.merge(fields) { _, cacheValue in cacheValue }
        }
        return requestBody
    }

    public static func buildOpenAIRequest(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        tools: [[String: Any]]? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        let requestBody = buildOpenAIBody(
            formattedMessages: formattedMessages,
            configuration: configuration,
            tools: tools,
            cacheScope: cacheScope
        )

        return try buildOpenAIRequest(
            requestBody: requestBody,
            configuration: configuration,
            cacheScope: cacheScope
        )
    }

    public static func buildOpenAIRequest(
        requestBody: [String: Any],
        configuration: HanlinChatModelConfiguration,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        guard HanlinAISDKProviderFactory.descriptor(for: configuration).kind != .openAIResponses
                || requestBody["messages"] == nil else {
            throw HanlinChatError.invalidRequest("Responses requests must use the original SDK through HanlinChatEngine or HanlinAISDKAgentEngine.")
        }
        var requestBody = requestBody
        for key in ["prompt_cache_key", "prompt_cache_retention", "prompt_cache_options"] {
            requestBody.removeValue(forKey: key)
        }
        let cacheFields = try cacheWireFields(configuration: configuration, cacheScope: cacheScope)
        requestBody.merge(cacheFields) { _, cacheValue in cacheValue }
        var req = URLRequest(url: configuration.endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("https://hanlin.ai", forHTTPHeaderField: "HTTP-Referer")
        req.setValue("Hanlin", forHTTPHeaderField: "X-Title")
        req.timeoutInterval = 60
        req.httpBody = try JSONSerialization.data(withJSONObject: requestBody, options: [.sortedKeys])
        return req
    }

    // MARK: - Anthropic Request Builder

    private static func buildAnthropicRequest(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        stream: Bool,
        tools: [[String: Any]]?,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        var endpointURL = configuration.endpoint
        if var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: true) {
            let path = components.percentEncodedPath
            var normalizedPath = path
            if path.hasSuffix("/chat/completions") {
                normalizedPath = String(path.dropLast("/chat/completions".count)) + "/messages"
            } else if !path.contains("/messages") {
                let base = path.hasSuffix("/") ? String(path.dropLast()) : path
                let pathSuffix = base.hasSuffix("/v1") ? "/messages" : "/v1/messages"
                normalizedPath = "\(base)\(pathSuffix)"
            }
            if normalizedPath != path {
                components.percentEncodedPath = normalizedPath
                if let newURL = components.url { endpointURL = newURL }
            }
        }

        var systemParts: [String] = []
        var anthropicMessages: [[String: Any]] = []
        for message in formattedMessages {
            let role = message["role"] as? String ?? "user"
            if role == "system" || role == "developer" {
                if let content = message["content"] as? String, !content.isEmpty {
                    systemParts.append(content)
                }
                continue
            }
            let normalizedRole = role == "assistant" ? "assistant" : "user"
            if let content = message["content"] {
                anthropicMessages.append(["role": normalizedRole, "content": content])
            }
        }
        if anthropicMessages.isEmpty {
            anthropicMessages.append(["role": "user", "content": "Hello"])
        }

        let baseName = configuration.baseModelID.isEmpty ? restoreBaseModelName(from: configuration.modelID) : configuration.baseModelID
        let maxTokens = configuration.maxTokens > 0
            ? configuration.maxTokens
            : HanlinChatGenerationDefaults.maxTokens

        var body: [String: Any] = [
            "model": baseName,
            "stream": stream,
            "max_tokens": maxTokens,
            "messages": anthropicMessages
        ]
        if !systemParts.isEmpty {
            let policy = configuration.promptCachePolicy ?? .automatic
            if policy.requestsExplicitControls {
                body["system"] = systemParts.enumerated().map { index, text -> [String: Any] in
                    var block: [String: Any] = ["type": "text", "text": text]
                    if index == 0 {
                        block["cache_control"] = ["type": "ephemeral", "ttl": policy.anthropicTTL.rawValue]
                    }
                    return block
                }
            } else {
                body["system"] = systemParts.joined(separator: "\n\n")
            }
        }
        if configuration.temperature >= 0 {
            body["temperature"] = configuration.temperature
        }
        if configuration.topP >= 0 {
            body["top_p"] = configuration.topP
        }
        if configuration.supportsReasoning {
            let budget: Int = switch configuration.thinkingLength {
            case 1: 1_024
            case 2: 8_192
            case 3: 16_384
            default: 1_024
            }
            body["thinking"] = ["type": "enabled", "budget_tokens": budget]
        }
        if configuration.supportsToolUse, let tools {
            let converted = anthropicTools(from: tools)
            if !converted.isEmpty { body["tools"] = converted }
        }

        body.merge(try cacheWireFields(configuration: configuration, cacheScope: cacheScope)) { _, value in value }
        var req = URLRequest(url: endpointURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(configuration.apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.timeoutInterval = 60
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return req
    }

    // MARK: - Gemini Request Builder

    private static func buildGeminiRequest(
        formattedMessages: [[String: Any]],
        configuration: HanlinChatModelConfiguration,
        stream: Bool,
        tools: [[String: Any]]?,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> URLRequest {
        let baseName = configuration.baseModelID.isEmpty ? restoreBaseModelName(from: configuration.modelID) : configuration.baseModelID
        var endpointURL = configuration.endpoint

        if !stream {
            guard var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: true) else {
                throw HanlinChatError.invalidRequest("Invalid Gemini endpoint.")
            }
            components.scheme = endpointURL.scheme ?? "https"
            components.host = endpointURL.host ?? "generativelanguage.googleapis.com"
            let streamingSuffix = ":streamGenerateContent"
            // Keep encoded route data intact when changing the literal operation suffix.
            if components.percentEncodedPath.hasSuffix(streamingSuffix) {
                components.percentEncodedPath = String(components.percentEncodedPath.dropLast(streamingSuffix.count)) + ":generateContent"
            } else if components.path.hasSuffix(streamingSuffix) {
                components.path = String(components.path.dropLast(streamingSuffix.count)) + ":generateContent"
            } else if !components.path.hasSuffix(":generateContent") {
                components.path = "/v1beta/models/\(baseName):generateContent"
            }
            var items = (components.queryItems ?? []).filter {
                !($0.name == "alt" && $0.value == "sse")
            }
            if !items.contains(where: { $0.name == "key" }) {
                items.append(URLQueryItem(name: "key", value: configuration.apiKey))
            }
            components.queryItems = items
            guard let url = components.url else {
                throw HanlinChatError.invalidRequest("Invalid Gemini endpoint.")
            }
            endpointURL = url
        } else if URLComponents(url: endpointURL, resolvingAgainstBaseURL: true)?.percentEncodedPath
            .hasSuffix(":streamGenerateContent") == true {
            var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: true)
            var items = components?.queryItems ?? []
            if !items.contains(where: { $0.name == "alt" }) {
                items.append(URLQueryItem(name: "alt", value: "sse"))
            }
            if !items.contains(where: { $0.name == "key" }) {
                items.append(URLQueryItem(name: "key", value: configuration.apiKey))
            }
            components?.queryItems = items
            if let u = components?.url { endpointURL = u }
        } else {
            var components = URLComponents()
            components.scheme = endpointURL.scheme ?? "https"
            components.host = endpointURL.host ?? "generativelanguage.googleapis.com"
            components.port = endpointURL.port
            components.path = "/v1beta/models/\(baseName):streamGenerateContent"
            components.queryItems = [
                URLQueryItem(name: "alt", value: "sse"),
                URLQueryItem(name: "key", value: configuration.apiKey)
            ]
            if let u = components.url { endpointURL = u }
        }

        var systemParts: [String] = []
        var contents: [[String: Any]] = []
        for message in formattedMessages {
            let sourceRole = message["role"] as? String ?? "user"
            if sourceRole == "system" || sourceRole == "developer" {
                if let content = message["content"] as? String, !content.isEmpty {
                    systemParts.append(content)
                }
                continue
            }
            let role = sourceRole == "assistant" ? "model" : "user"
            guard let content = message["content"] as? String else { continue }
            contents.append([
                "role": role,
                "parts": [["text": content]]
            ])
        }
        if contents.isEmpty {
            contents.append(["role": "user", "parts": [["text": "Hello"]]])
        }

        var body: [String: Any] = [
            "contents": contents
        ]
        if !systemParts.isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemParts.joined(separator: "\n\n")]]]
        }

        var genConfig: [String: Any] = [:]
        if configuration.maxTokens > 0 {
            genConfig["maxOutputTokens"] = configuration.maxTokens
        }
        if configuration.temperature >= 0 {
            genConfig["temperature"] = configuration.temperature
        }
        if configuration.topP >= 0 {
            genConfig["topP"] = configuration.topP
        }
        if configuration.supportsReasoning {
            var thinkingConfig: [String: Any] = ["includeThoughts": true]
            switch configuration.thinkingLength {
            case 1: thinkingConfig["thinkingBudget"] = 1_024
            case 2: thinkingConfig["thinkingBudget"] = 8_192
            case 3: thinkingConfig["thinkingBudget"] = 16_384
            default: break
            }
            genConfig["thinkingConfig"] = thinkingConfig
        }
        if !genConfig.isEmpty {
            body["generationConfig"] = genConfig
        }
        if configuration.supportsToolUse, let tools {
            let declarations = geminiFunctionDeclarations(from: tools)
            if !declarations.isEmpty {
                body["tools"] = [["functionDeclarations": declarations]]
            }
        }

        try HanlinAISDKProviderFactory.validateCachedContentContext(
            configuration: configuration, kind: .google,
            hasSystemInstructions: !systemParts.isEmpty,
            hasTools: body["tools"] != nil
        )
        body.merge(try cacheWireFields(configuration: configuration, cacheScope: cacheScope)) { _, value in value }
        var req = URLRequest(url: endpointURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(configuration.apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.timeoutInterval = 60
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return req
    }

    private static func cacheWireFields(
        configuration: HanlinChatModelConfiguration,
        cacheScope: HanlinPromptCacheScope?
    ) throws -> [String: Any] {
        // Legacy dispatch follows apiType, while the SDK can select a native
        // provider from company. Cache fields must match this actual wire format.
        let descriptorKind = HanlinAISDKProviderFactory.descriptor(for: configuration).kind
        let kind: HanlinAISDKProviderKind
        switch configuration.apiType?.lowercased() {
        case "anthropic": kind = .anthropic
        case "gemini": kind = .google
        default:
            kind = descriptorKind == .openAI || descriptorKind == .openAIResponses
                ? descriptorKind : .openAICompatible
        }
        let options = try HanlinAISDKProviderFactory.cacheProviderOptions(
            configuration: configuration, kind: kind, cacheScope: cacheScope,
            validateExplicitReference: true
        )
        let data = try JSONEncoder().encode(options)
        let providers = try JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] ?? [:]
        switch kind {
        case .openAI, .openAIResponses:
            let source = providers["openai"] ?? [:]
            var result: [String: Any] = [:]
            result["prompt_cache_key"] = source["promptCacheKey"]
            result["prompt_cache_retention"] = source["promptCacheRetention"]
            if var controls = source["promptCacheOptions"] as? [String: Any] {
                controls["comparison_response_id"] = controls.removeValue(forKey: "comparisonResponseId")
                result["prompt_cache_options"] = controls
            }
            return result
        case .anthropic:
            guard let control = providers["anthropic"]?["cacheControl"] else { return [:] }
            return ["cache_control": control]
        case .google:
            guard let reference = providers["google"]?["cachedContent"] else { return [:] }
            return ["cachedContent": reference]
        case .openAICompatible, .appleOnDevice, .localLLM:
            return [:]
        }
    }

    private static func addOpenAIBreakpoint(
        to messages: [[String: Any]],
        configuration: HanlinChatModelConfiguration
    ) -> [[String: Any]] {
        let descriptor = HanlinAISDKProviderFactory.descriptor(for: configuration)
        guard let options = HanlinAISDKProviderFactory.cacheBreakpointOptions(
            configuration: configuration, kind: descriptor.kind
        )?["openai"]?["promptCacheBreakpoint"],
              let data = try? JSONEncoder().encode(options),
              let marker = try? JSONSerialization.jsonObject(with: data),
              let index = messages.firstIndex(where: {
                  ["system", "developer"].contains($0["role"] as? String ?? "") && $0["content"] is String
              }),
              let text = messages[index]["content"] as? String else { return messages }
        var messages = messages
        messages[index]["content"] = [["type": "text", "text": text, "prompt_cache_breakpoint": marker]]
        return messages
    }

    private static func anthropicTools(from tools: [[String: Any]]) -> [[String: Any]] {
        tools.compactMap { tool in
            guard let function = tool["function"] as? [String: Any],
                  let name = function["name"] as? String else { return nil }
            var result: [String: Any] = [
                "name": name,
                "input_schema": function["parameters"] as? [String: Any] ?? ["type": "object"]
            ]
            if let description = function["description"] as? String {
                result["description"] = description
            }
            return result
        }
    }

    private static func geminiFunctionDeclarations(from tools: [[String: Any]]) -> [[String: Any]] {
        tools.compactMap { tool in
            guard let function = tool["function"] as? [String: Any],
                  function["name"] is String else { return nil }
            return function
        }
    }
}
