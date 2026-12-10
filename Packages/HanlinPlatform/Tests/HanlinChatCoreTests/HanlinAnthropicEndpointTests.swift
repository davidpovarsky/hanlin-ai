import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Anthropic endpoint URL components")
struct HanlinAnthropicEndpointTests {
    @Test("Query and fragment data do not prevent Anthropic path normalization",
          arguments: ["chat-query", "chat-fragment", "version-query", "version-slash-query", "root-query"])
    func normalizesPathWithQueryOrFragment(fixture: String) throws {
        let pair = try endpointFixture(fixture)
        let request = try makeRequest(pair.input)
        try expectEndpoint(request, original: pair.input, expected: pair.expected)
    }

    @Test("Messages and completion words inside URL metadata do not select the endpoint path",
          arguments: ["query-messages", "fragment-messages", "query-chat-suffix", "fragment-chat-suffix"])
    func queryAndFragmentDataCannotChooseEndpoint(fixture: String) throws {
        let pair = try endpointFixture(fixture)
        let request = try makeRequest(pair.input)
        try expectEndpoint(request, original: pair.input, expected: pair.expected)
    }

    @Test("Encoded path separators stay encoded while query and fragment spelling is preserved",
          arguments: ["encoded-prefix", "encoded-messages"])
    func encodedComponentsRemainEncoded(fixture: String) throws {
        let pair = try endpointFixture(fixture)
        let request = try makeRequest(pair.input)
        try expectEndpoint(request, original: pair.input, expected: pair.expected)
    }

    @Test("Existing messages routes retain their complete URL even when metadata resembles a completion suffix",
          arguments: ["messages-query-suffix", "messages-fragment-suffix", "custom-messages-route"])
    func configuredMessagesRoutesKeepTheirURL(fixture: String) throws {
        let pair = try endpointFixture(fixture)
        let request = try makeRequest(pair.input)
        try expectEndpoint(request, original: pair.input, expected: pair.expected)
        let originalURL = try #require(URL(string: pair.input))
        #expect(request.url == originalURL)
    }

    @Test("Both public builder entry points preserve the body, headers, cache controls, and response mode")
    func publicEntryPointsPreservePayloadAndMode() throws {
        let input = "https://claude.example.test:8443/proxy/v1/chat/completions?trace=first&trace=second&next=/messages#inspect"
        let expected = "https://claude.example.test:8443/proxy/v1/messages?trace=first&trace=second&next=/messages#inspect"
        let config = try configuration(input)
        let normalizedConfig = try configuration(expected)
        let nonstreaming = try makeRequest(input, stream: false)
        let streaming = try makeRequest(input, stream: true)
        let defaultMode = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context",
            tools: tools, cacheScope: scope
        )
        let formatted = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: formattedMessages, configuration: config,
            tools: tools, cacheScope: scope
        )
        let reference = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: normalizedConfig, systemContext: "Current context",
            stream: true, tools: tools, cacheScope: scope
        )
        for request in [nonstreaming, streaming, defaultMode, formatted] {
            try expectEndpoint(request, original: input, expected: expected)
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 60)
            #expect(request.allHTTPHeaderFields == reference.allHTTPHeaderFields)
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "synthetic-anthropic-endpoint-key")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        }
        #expect(streaming.httpBody == reference.httpBody)
        #expect(defaultMode.httpBody == streaming.httpBody)
        #expect(formatted.httpBody == streaming.httpBody)
        var nonstreamingBody = try jsonBody(nonstreaming)
        let streamingBody = try jsonBody(streaming)
        #expect(nonstreamingBody["stream"] as? Bool == false)
        #expect(streamingBody["stream"] as? Bool == true)
        nonstreamingBody["stream"] = true
        #expect(try JSONSerialization.data(withJSONObject: nonstreamingBody, options: [.sortedKeys]) ==
                JSONSerialization.data(withJSONObject: streamingBody, options: [.sortedKeys]))
        #expect(streamingBody["model"] as? String == "anthropic-endpoint-fixture")
        #expect(streamingBody["max_tokens"] as? Int == 4_096)
        #expect(streamingBody["temperature"] as? Double == 0.4)
        #expect(streamingBody["top_p"] as? Double == 0.8)
        #expect(streamingBody["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
        let system = try #require(streamingBody["system"] as? [[String: Any]])
        #expect(system.compactMap { $0["text"] as? String } == ["Stable instructions", "Context:\nCurrent context"])
        #expect(system.first?["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
        let payloadMessages = try #require(streamingBody["messages"] as? [[String: Any]])
        #expect(payloadMessages.compactMap { $0["role"] as? String } == ["user", "assistant"])
        #expect(payloadMessages.compactMap { $0["content"] as? String } == ["Question", "Earlier answer"])
        let tool = try #require((streamingBody["tools"] as? [[String: Any]])?.first)
        #expect(tool["name"] as? String == "lookup")
        #expect(tool["description"] as? String == "Synthetic lookup")
        let schema = try #require(tool["input_schema"] as? [String: Any])
        #expect(try JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]) ==
                JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys]))
    }

    @Test("A configured relative URL resolves its base prefix before the Anthropic path rewrite")
    func relativeEndpointRetainsResolvedOriginAndPrefix() throws {
        let base = try #require(URL(string: "https://claude.example.test:8443/gateway/region/"))
        let endpoint = try #require(URL(
            string: "v1/chat/completions?trace=keep&next=/messages#inspect%2Ftail",
            relativeTo: base
        ))
        let config = HanlinChatModelConfiguration(
            modelID: "anthropic-relative-endpoint", company: "Anthropic", apiType: "anthropic",
            endpoint: endpoint, apiKey: "synthetic-relative-key", updatedAt: Date(timeIntervalSince1970: 0)
        )
        #expect(config.endpoint.baseURL == base)
        let original = "https://claude.example.test:8443/gateway/region/v1/chat/completions?trace=keep&next=/messages#inspect%2Ftail"
        let expected = "https://claude.example.test:8443/gateway/region/v1/messages?trace=keep&next=/messages#inspect%2Ftail"
        #expect(Array(config.endpoint.absoluteString.utf8) == Array(original.utf8))
        let request = try HanlinChatRequestBuilder.buildRequest(messages: [.user("Question")], configuration: config)
        let formatted = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: [["role": "user", "content": "Question"]], configuration: config
        )
        try expectEndpoint(request, original: original, expected: expected)
        try expectEndpoint(formatted, original: original, expected: expected)
        #expect(request.httpBody == formatted.httpBody)
        #expect(request.allHTTPHeaderFields == formatted.allHTTPHeaderFields)
        #expect(try jsonBody(request)["stream"] as? Bool == true)
    }

    private enum FixtureError: Error { case unknownEndpoint }

    private func endpointFixture(_ name: String) throws -> (input: String, expected: String) {
        let origin = "https://claude.example.test:8443"
        let input: String
        let expected: String
        switch name {
        case "chat-query":
            input = "/v1/chat/completions?trace=a%2fb+z&trace=b&empty=&flag"
            expected = "/v1/messages?trace=a%2fb+z&trace=b&empty=&flag"
        case "chat-fragment":
            input = "/v1/chat/completions#inspect%2Fsection"
            expected = "/v1/messages#inspect%2Fsection"
        case "version-query":
            input = "/v1?trace=keep#inspect"
            expected = "/v1/messages?trace=keep#inspect"
        case "version-slash-query":
            input = "/v1/?trace=keep"
            expected = "/v1/messages?trace=keep"
        case "root-query":
            input = "?trace=keep#inspect"
            expected = "/v1/messages?trace=keep#inspect"
        case "query-messages":
            input = "/v1?next=/messages&trace=keep"
            expected = "/v1/messages?next=/messages&trace=keep"
        case "fragment-messages":
            input = "/v1#next=/messages"
            expected = "/v1/messages#next=/messages"
        case "query-chat-suffix":
            input = "/proxy?next=/chat/completions"
            expected = "/proxy/v1/messages?next=/chat/completions"
        case "fragment-chat-suffix":
            input = "/proxy#next=/chat/completions"
            expected = "/proxy/v1/messages#next=/chat/completions"
        case "encoded-prefix":
            input = "/tenant%2fzone/name%3Fpart%23tail/v1/chat/completions?route=%2Fmessages&flag#inspect%2fpart"
            expected = "/tenant%2fzone/name%3Fpart%23tail/v1/messages?route=%2Fmessages&flag#inspect%2fpart"
        case "encoded-messages":
            input = "/tenant%2Fmessages/v1?trace=keep"
            expected = "/tenant%2Fmessages/v1/messages?trace=keep"
        case "messages-query-suffix":
            input = "/proxy/messages?next=/chat/completions"
            expected = input
        case "messages-fragment-suffix":
            input = "/proxy/messages#next=/chat/completions"
            expected = input
        case "custom-messages-route":
            input = "/proxy/messages/stream?trace=keep#inspect"
            expected = input
        default:
            throw FixtureError.unknownEndpoint
        }
        return (origin + input, origin + expected)
    }

    private func expectEndpoint(_ request: URLRequest, original: String, expected: String) throws {
        let url = try #require(request.url)
        #expect(Array(url.absoluteString.utf8) == Array(expected.utf8))
        let before = try #require(URLComponents(string: original))
        let after = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(after.scheme == before.scheme)
        #expect(after.percentEncodedUser == before.percentEncodedUser)
        #expect(after.percentEncodedPassword == before.percentEncodedPassword)
        #expect(after.host == before.host)
        #expect(after.port == before.port)
        #expect(after.percentEncodedQuery == before.percentEncodedQuery)
        #expect(after.percentEncodedFragment == before.percentEncodedFragment)
    }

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
        .init(namespace: ["anthropic-endpoint-tests"], conversationID: "synthetic-conversation", promptVersion: "v1")
    }

    private func configuration(_ endpoint: String) throws -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(
            modelID: "anthropic-endpoint-fixture", company: "Anthropic", apiType: "anthropic",
            endpoint: try #require(URL(string: endpoint)), apiKey: "synthetic-anthropic-endpoint-key",
            temperature: 0.4, topP: 0.8, maxTokens: 4_096, supportsToolUse: true,
            systemPrompt: "Stable instructions", promptCachePolicy: .init(anthropicTTL: .oneHour),
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func makeRequest(_ endpoint: String, stream: Bool = true) throws -> URLRequest {
        try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: configuration(endpoint), systemContext: "Current context",
            stream: stream, tools: tools, cacheScope: scope
        )
    }

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: #require(request.httpBody)) as? [String: Any])
    }
}
