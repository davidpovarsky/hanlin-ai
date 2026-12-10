import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Chat request response mode")
struct HanlinChatRequestModeTests {
    @Test("Explicit nonstreaming JSON requests preserve payload, cache, and streaming defaults",
          arguments: ["OpenAI", "Compatible", "Anthropic"])
    func jsonProviderFalseModePreservesRequest(provider: String) throws {
        let config = try configuration(provider)
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            stream: false, tools: tools, cacheScope: scope
        )
        let streaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            stream: true, tools: tools, cacheScope: scope
        )
        let defaultMode = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            tools: tools, cacheScope: scope
        )
        let formatted = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: formattedMessages, configuration: config,
            tools: tools, cacheScope: scope
        )
        var body = try jsonBody(request)
        let streamingBody = try jsonBody(streaming)
        #expect(body["stream"] as? Bool == false)
        #expect(streamingBody["stream"] as? Bool == true)
        body["stream"] = true
        #expect(try canonicalJSON(body) == canonicalJSON(streamingBody))
        expectSameMetadata(request, streaming)
        expectSameRequest(defaultMode, streaming)
        expectSameRequest(formatted, streaming)

        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == 60)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(body["model"] as? String == config.baseModelID)
        #expect(body["max_tokens"] as? Int == 4_096)
        #expect(body["temperature"] as? Double == 0.4)
        #expect(body["top_p"] as? Double == 0.8)
        let payloadMessages = try #require(body["messages"] as? [[String: Any]])
        #expect(payloadMessages.suffix(2).compactMap { $0["role"] as? String } == ["user", "assistant"])
        #expect(payloadMessages.suffix(2).compactMap { $0["content"] as? String } == ["Question", "Earlier answer"])

        if provider == "Anthropic" {
            #expect(request.url?.absoluteString == "https://anthropic.example.test/v1/messages")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "synthetic-request-key")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
            #expect(payloadMessages.count == 2)
            let system = try #require(body["system"] as? [[String: Any]])
            #expect(system.compactMap { $0["text"] as? String } == ["Stable instructions", "Context:\nCurrent context"])
            #expect(body["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
            #expect(system.first?["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
            let tool = try #require((body["tools"] as? [[String: Any]])?.first)
            #expect(tool["name"] as? String == "lookup")
            #expect(tool["description"] as? String == "Synthetic lookup")
            let schema = try #require(tool["input_schema"] as? [String: Any])
            #expect(try canonicalJSON(schema) == canonicalJSON(parameters))
        } else {
            #expect(request.url == config.endpoint)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-request-key")
            #expect(request.value(forHTTPHeaderField: "HTTP-Referer") == "https://hanlin.ai")
            #expect(request.value(forHTTPHeaderField: "X-Title") == "Hanlin")
            try #require(payloadMessages.count == 4)
            #expect(payloadMessages.prefix(2).compactMap { $0["role"] as? String } == ["system", "system"])
            #expect(payloadMessages[1]["content"] as? String == "Context:\nCurrent context")
            if provider == "OpenAI" {
                let prefix = try #require(payloadMessages[0]["content"] as? [[String: Any]])
                #expect(prefix.first?["text"] as? String == "Stable instructions")
                #expect(body["prompt_cache_key"] as? String == scope.key(configuration: config))
                #expect(body["prompt_cache_retention"] as? String == "in_memory")
                #expect(body["prompt_cache_options"] as? [String: String] == ["mode": "implicit", "ttl": "30m"])
            } else {
                #expect(payloadMessages[0]["content"] as? String == "Stable instructions")
                #expect(body["prompt_cache_key"] == nil)
            }
            let encodedTools = try #require(body["tools"] as? [[String: Any]])
            #expect(try JSONSerialization.data(withJSONObject: encodedTools, options: [.sortedKeys]) ==
                    JSONSerialization.data(withJSONObject: tools, options: [.sortedKeys]))
        }
    }

    @Test("Nonstreaming Gemini selects JSON generation and preserves configured URL and payload fields",
          arguments: ["root", "stream", "generate"])
    func geminiFalseModeSelectsGenerationEndpoint(endpointKind: String) throws {
        let endpoint: String
        let expectedPath: String
        let expectedKey: String
        switch endpointKind {
        case "root":
            endpoint = "https://gemini.example.test:8443/v1beta?trace=keep"
            expectedPath = "/v1beta/models/request-mode-gemini:generateContent"
            expectedKey = "synthetic-request-key"
        case "stream":
            endpoint = "https://gemini.example.test:8443/proxy/models/endpoint-model:streamGenerateContent?alt=sse&trace=keep&key=configured-query"
            expectedPath = "/proxy/models/endpoint-model:generateContent"
            expectedKey = "configured-query"
        case "generate":
            endpoint = "https://gemini.example.test:8443/proxy/models/endpoint-model:generateContent?trace=keep&key=configured-query"
            expectedPath = "/proxy/models/endpoint-model:generateContent"
            expectedKey = "configured-query"
        default:
            throw FixtureError.unknownCase
        }
        let config = try configuration("Gemini", endpoint: endpoint)
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            stream: false, tools: tools, cacheScope: scope
        )
        let streaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            stream: true, tools: tools, cacheScope: scope
        )
        let defaultMode = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            tools: tools, cacheScope: scope
        )
        let formatted = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: formattedMessages, configuration: config,
            tools: tools, cacheScope: scope
        )
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "gemini.example.test")
        #expect(components.port == 8443)
        #expect(components.path == expectedPath)
        let query = components.queryItems ?? []
        #expect(query.filter { $0.name == "key" }.map(\.value) == [expectedKey])
        #expect(query.filter { $0.name == "trace" }.map(\.value) == ["keep"])
        #expect(!query.contains { $0.name == "alt" && $0.value == "sse" })
        #expect(streaming.url?.path.hasSuffix(":streamGenerateContent") == true)
        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == 60)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-request-key")
        #expect(request.allHTTPHeaderFields == streaming.allHTTPHeaderFields)
        #expect(request.httpBody == streaming.httpBody)
        expectSameRequest(defaultMode, streaming)
        expectSameRequest(formatted, streaming)

        let body = try jsonBody(request)
        #expect(body["stream"] == nil)
        let contents = try #require(body["contents"] as? [[String: Any]])
        #expect(contents.compactMap { $0["role"] as? String } == ["user", "model"])
        let firstParts = try #require(contents.first?["parts"] as? [[String: Any]])
        #expect(firstParts.first?["text"] as? String == "Question")
        let lastParts = try #require(contents.last?["parts"] as? [[String: Any]])
        #expect(lastParts.first?["text"] as? String == "Earlier answer")
        let system = try #require(body["systemInstruction"] as? [String: Any])
        let systemParts = try #require(system["parts"] as? [[String: Any]])
        #expect(systemParts.first?["text"] as? String == "Stable instructions\n\nContext:\nCurrent context")
        let generation = try #require(body["generationConfig"] as? [String: Any])
        #expect(generation["maxOutputTokens"] as? Int == 4_096)
        #expect(generation["temperature"] as? Double == 0.4)
        #expect(generation["topP"] as? Double == 0.8)
        let tool = try #require((body["tools"] as? [[String: Any]])?.first)
        let declaration = try #require((tool["functionDeclarations"] as? [[String: Any]])?.first)
        #expect(declaration["name"] as? String == "lookup")
        #expect(declaration["description"] as? String == "Synthetic lookup")
        let schema = try #require(declaration["parameters"] as? [String: Any])
        #expect(try canonicalJSON(schema) == canonicalJSON(parameters))
    }

    @Test("Gemini JSON mode removes only SSE query choices and recognizes the operation in the path",
          arguments: ["sse-and-json", "operation-in-query"])
    func geminiFalseModePreservesNonSSEQueryValues(variant: String) throws {
        let endpoint: String
        let expectedPath: String
        let expectedAlt: [String?]
        let expectedTrace: String
        switch variant {
        case "sse-and-json":
            endpoint = "https://gemini.example.test/proxy/models/selected:streamGenerateContent?alt=sse&alt=json&alt=sse&trace=a%2Bb&key=kept%2Bkey"
            expectedPath = "/proxy/models/selected:generateContent"
            expectedAlt = ["json"]
            expectedTrace = "a+b"
        case "operation-in-query":
            endpoint = "https://gemini.example.test/v1beta?trace=:streamGenerateContent&key=kept%2Bkey"
            expectedPath = "/v1beta/models/request-mode-gemini:generateContent"
            expectedAlt = []
            expectedTrace = ":streamGenerateContent"
        default:
            throw FixtureError.unknownCase
        }
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: configuration("Gemini", endpoint: endpoint),
            stream: false
        )
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == expectedPath)
        let query = components.queryItems ?? []
        #expect(query.filter { $0.name == "alt" }.map(\.value) == expectedAlt)
        #expect(query.filter { $0.name == "trace" }.map(\.value) == [expectedTrace])
        #expect(query.filter { $0.name == "key" }.map(\.value) == ["kept+key"])
    }

    @Test("Nonstreaming Gemini keeps a valid explicitly supplied cached-content reference")
    func geminiFalseModeRetainsExplicitCachedContent() throws {
        let base = try configuration("Gemini", modelID: "gemini-2.5-flash", systemPrompt: nil)
        let reference = HanlinGoogleCachedContentReference(
            name: "cachedContents/request-mode", modelID: base.baseModelID,
            expiresAt: Date().addingTimeInterval(3_600), scopeKey: scope.key(configuration: base)
        )
        let config = try configuration("Gemini", modelID: "gemini-2.5-flash", systemPrompt: nil,
                                       policy: .init(googleCachedContent: reference))
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: config,
            stream: false, cacheScope: scope
        )
        #expect(request.url?.path.hasSuffix(":generateContent") == true)
        let body = try jsonBody(request)
        #expect(body["cachedContent"] as? String == reference.name)
        #expect(body["systemInstruction"] == nil)
        #expect(body["tools"] == nil)
    }

    private enum FixtureError: Error { case unknownCase }

    private var messages: [HanlinChatMessage] { [.user("Question"), .assistant("Earlier answer")] }

    private var formattedMessages: [[String: Any]] {
        [
            ["role": "system", "content": "Stable instructions"],
            ["role": "system", "content": "Context:\nCurrent context"],
            ["role": "user", "content": "Question"],
            ["role": "assistant", "content": "Earlier answer"]
        ]
    }

    private var parameters: [String: Any] {
        ["type": "object", "properties": ["query": ["type": "string"]], "required": ["query"]]
    }

    private var tools: [[String: Any]] {
        [["type": "function", "function": [
            "name": "lookup", "description": "Synthetic lookup", "parameters": parameters
        ]]]
    }

    private var scope: HanlinPromptCacheScope {
        .init(namespace: ["request-mode-tests"], conversationID: "synthetic-conversation", promptVersion: "v1")
    }

    private func configuration(
        _ provider: String,
        endpoint: String? = nil,
        modelID: String? = nil,
        systemPrompt: String? = "Stable instructions",
        policy: HanlinPromptCachePolicy? = nil
    ) throws -> HanlinChatModelConfiguration {
        let company: String
        let apiType: String
        let model: String
        let defaultEndpoint: String
        let defaultPolicy: HanlinPromptCachePolicy
        switch provider {
        case "OpenAI":
            company = "OpenAI"; apiType = "openai"; model = "gpt-5.6"
            defaultEndpoint = "https://api.openai.com/v1/chat/completions"
            defaultPolicy = .init(openAI: .init(mode: .implicit, ttl: .thirtyMinutes, retention: .inMemory))
        case "Compatible":
            company = "Custom"; apiType = "openai"; model = "request-mode-compatible"
            defaultEndpoint = "https://compatible.example.test/v1/chat/completions"
            defaultPolicy = .providerDefault
        case "Anthropic":
            company = "Anthropic"; apiType = "anthropic"; model = "request-mode-anthropic"
            defaultEndpoint = "https://anthropic.example.test/v1"
            defaultPolicy = .init(anthropicTTL: .oneHour)
        case "Gemini":
            company = "Google"; apiType = "gemini"; model = "request-mode-gemini"
            defaultEndpoint = "https://gemini.example.test/v1beta"
            defaultPolicy = .automatic
        default:
            throw FixtureError.unknownCase
        }
        return HanlinChatModelConfiguration(
            modelID: modelID ?? model, company: company, apiType: apiType,
            endpoint: try #require(URL(string: endpoint ?? defaultEndpoint)),
            apiKey: "synthetic-request-key", temperature: 0.4, topP: 0.8,
            maxTokens: 4_096, supportsToolUse: true, systemPrompt: systemPrompt,
            promptCachePolicy: policy ?? defaultPolicy, updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: #require(request.httpBody)) as? [String: Any])
    }

    private func canonicalJSON(_ body: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    private func expectSameMetadata(_ lhs: URLRequest, _ rhs: URLRequest) {
        #expect(lhs.url == rhs.url)
        #expect(lhs.httpMethod == rhs.httpMethod)
        #expect(lhs.allHTTPHeaderFields == rhs.allHTTPHeaderFields)
        #expect(lhs.timeoutInterval == rhs.timeoutInterval)
    }

    private func expectSameRequest(_ lhs: URLRequest, _ rhs: URLRequest) {
        expectSameMetadata(lhs, rhs)
        #expect(lhs.httpBody == rhs.httpBody)
    }
}
