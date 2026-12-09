import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Gemini relative endpoint resolution")
struct HanlinGeminiRelativeEndpointTests {
    @Test("Streaming relative endpoints resolve their configured base before query edits",
          arguments: ["child", "parent", "root", "query-only", "fragment-only"])
    func streamingRelativeEndpointsResolveBase(fixture: String) throws {
        let value = try streamingFixture(fixture)
        let config = try configuration(relative: value.relative, base: value.base)
        let original = config.endpoint.absoluteString
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: config, stream: true
        )
        try expectEndpoint(request, expected: value.expected)
        #expect(config.endpoint.absoluteString == original)
        #expect(config.endpoint.baseURL != nil)
    }

    @Test("Nonstreaming relative endpoints retain the resolved origin and route prefix",
          arguments: ["child-stream", "parent-stream", "root-generate", "query-only"])
    func nonstreamingRelativeEndpointsResolveBase(fixture: String) throws {
        let value = try nonstreamingFixture(fixture)
        let config = try configuration(relative: value.relative, base: value.base)
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: config, stream: false
        )
        try expectEndpoint(request, expected: value.expected)
        #expect(config.endpoint.baseURL != nil)
    }

    @Test("Relative endpoints retain the existing mode-specific query policy",
          arguments: [false, true])
    func relativeQueryPolicyIsPreserved(stream: Bool) throws {
        let config = try configuration(
            relative: "models/custom:streamGenerateContent?alt=sse&alt=json&trace=a%2Bb&key=kept%2Bkey#finish",
            base: "https://gemini.example.test:8443/gateway/"
        )
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: config, stream: stream
        )
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "gemini.example.test")
        #expect(components.port == 8443)
        #expect(components.path == "/gateway/models/custom:" + (stream ? "streamGenerateContent" : "generateContent"))
        #expect(components.fragment == "finish")
        let items = components.queryItems ?? []
        #expect(items.filter { $0.name == "alt" }.map(\.value) == (stream ? ["sse", "json"] : ["json"]))
        #expect(items.filter { $0.name == "trace" }.map(\.value) == ["a+b"])
        #expect(items.filter { $0.name == "key" }.map(\.value) == ["kept+key"])
        #expect(items.count == (stream ? 4 : 3))
    }

    @Test("Both public entry points and the default mode resolve the same relative streaming endpoint")
    func publicEntryPointsRetainRelativeStreamingEndpoint() throws {
        let config = try configuration(
            relative: "models/custom:streamGenerateContent?trace=keep#finish",
            base: "https://gemini.example.test:8443/gateway/"
        )
        let explicit = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context", stream: true
        )
        let defaultMode = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context"
        )
        let formatted = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: formattedMessages, configuration: config
        )
        let expected = "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?trace=keep&alt=sse&key=synthetic-relative-key#finish"
        for request in [explicit, defaultMode, formatted] {
            try expectEndpoint(request, expected: expected)
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 60)
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-relative-key")
            #expect(request.allHTTPHeaderFields == explicit.allHTTPHeaderFields)
            #expect(request.httpBody == explicit.httpBody)
        }
        let body = try jsonBody(explicit)
        #expect(body["stream"] == nil)
        let contents = try #require(body["contents"] as? [[String: Any]])
        #expect(contents.compactMap { $0["role"] as? String } == ["user", "model"])
        let firstParts = try #require(contents.first?["parts"] as? [[String: Any]])
        #expect(firstParts.first?["text"] as? String == "Question")
        let lastParts = try #require(contents.last?["parts"] as? [[String: Any]])
        #expect(lastParts.first?["text"] as? String == "Earlier answer")
        let system = try #require(body["systemInstruction"] as? [String: Any])
        let parts = try #require(system["parts"] as? [[String: Any]])
        #expect(parts.first?["text"] as? String == "Stable instructions\n\nContext:\nCurrent context")
    }

    @Test("Switching response mode on a relative route preserves the request body and headers")
    func relativeNonstreamingRequestPreservesPayload() throws {
        let config = try configuration(
            relative: "models/custom:streamGenerateContent?trace=keep&alt=sse&key=configured#finish",
            base: "https://gemini.example.test:8443/gateway/"
        )
        let streaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context", stream: true
        )
        let nonstreaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: config, systemContext: "Current context", stream: false
        )
        try expectEndpoint(streaming, expected: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?trace=keep&alt=sse&key=configured#finish")
        try expectEndpoint(nonstreaming, expected: "https://gemini.example.test:8443/gateway/models/custom:generateContent?trace=keep&key=configured#finish")
        #expect(nonstreaming.httpBody == streaming.httpBody)
        #expect(nonstreaming.allHTTPHeaderFields == streaming.allHTTPHeaderFields)
        #expect(nonstreaming.httpMethod == streaming.httpMethod)
        #expect(nonstreaming.timeoutInterval == streaming.timeoutInterval)
        let body = try jsonBody(nonstreaming)
        #expect(body["stream"] == nil)
        let generation = try #require(body["generationConfig"] as? [String: Any])
        #expect(generation["maxOutputTokens"] as? Int == 3_072)
        #expect(generation["temperature"] as? Double == 0.4)
        #expect(generation["topP"] as? Double == 0.8)
    }

    @Test("Relative configured operation URLs preserve encoded components when no path rewrite is needed",
          arguments: ["stream", "generate"])
    func relativeEncodedComponentsArePreserved(mode: String) throws {
        let stream = mode == "stream"
        let operation = stream ? "streamGenerateContent" : "generateContent"
        let config = try configuration(
            relative: "models/custom%2Falias:" + operation + "?key=configured#finish%2Ftail",
            base: "https://gemini.example.test:8443/gateway%2Ftenant/"
        )
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: config, stream: stream
        )
        let expected = "https://gemini.example.test:8443/gateway%2Ftenant/models/custom%2Falias:" + operation
            + (stream ? "?key=configured&alt=sse#finish%2Ftail" : "?key=configured#finish%2Ftail")
        try expectEndpoint(request, expected: expected)
        let components = try #require(URLComponents(url: #require(request.url), resolvingAgainstBaseURL: false))
        #expect(components.percentEncodedPath == "/gateway%2Ftenant/models/custom%2Falias:" + operation)
        #expect(components.percentEncodedFragment == "finish%2Ftail")
    }

    private struct EndpointFixture {
        let relative: String
        let base: String
        let expected: String
    }

    private enum FixtureError: Error { case unknownCase }

    private func streamingFixture(_ name: String) throws -> EndpointFixture {
        switch name {
        case "child":
            return EndpointFixture(
                relative: "models/custom:streamGenerateContent?trace=keep#finish",
                base: "https://gemini.example.test:8443/gateway/",
                expected: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?trace=keep&alt=sse&key=synthetic-relative-key#finish"
            )
        case "parent":
            return EndpointFixture(
                relative: "../models/custom:streamGenerateContent?alt=json&key=existing&trace=keep#result",
                base: "https://gemini.example.test:8443/gateway/v1/",
                expected: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?alt=json&key=existing&trace=keep#result"
            )
        case "root":
            return EndpointFixture(
                relative: "/region/models/custom:streamGenerateContent?trace=keep&key=configured#finish",
                base: "https://gemini.example.test:8443/gateway/",
                expected: "https://gemini.example.test:8443/region/models/custom:streamGenerateContent?trace=keep&key=configured&alt=sse#finish"
            )
        case "query-only":
            return EndpointFixture(
                relative: "?trace=keep#finish",
                base: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?base=unused",
                expected: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?trace=keep&alt=sse&key=synthetic-relative-key#finish"
            )
        case "fragment-only":
            return EndpointFixture(
                relative: "#finish",
                base: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?key=configured&alt=json",
                expected: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?key=configured&alt=json#finish"
            )
        default:
            throw FixtureError.unknownCase
        }
    }

    private func nonstreamingFixture(_ name: String) throws -> EndpointFixture {
        switch name {
        case "child-stream":
            return EndpointFixture(
                relative: "models/custom:streamGenerateContent?alt=sse&trace=keep&key=configured#finish",
                base: "https://gemini.example.test:8443/gateway/",
                expected: "https://gemini.example.test:8443/gateway/models/custom:generateContent?trace=keep&key=configured#finish"
            )
        case "parent-stream":
            return EndpointFixture(
                relative: "../models/custom:streamGenerateContent?trace=keep#result",
                base: "http://gemini.example.test:8080/gateway/v1/",
                expected: "http://gemini.example.test:8080/gateway/models/custom:generateContent?trace=keep&key=synthetic-relative-key#result"
            )
        case "root-generate":
            return EndpointFixture(
                relative: "/region/models/custom:generateContent?trace=keep&key=kept#result",
                base: "https://gemini.example.test:8443/gateway/",
                expected: "https://gemini.example.test:8443/region/models/custom:generateContent?trace=keep&key=kept#result"
            )
        case "query-only":
            return EndpointFixture(
                relative: "?trace=keep#finish",
                base: "https://gemini.example.test:8443/gateway/models/custom:streamGenerateContent?base=unused",
                expected: "https://gemini.example.test:8443/gateway/models/custom:generateContent?trace=keep&key=synthetic-relative-key#finish"
            )
        default:
            throw FixtureError.unknownCase
        }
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

    private func configuration(relative: String, base: String) throws -> HanlinChatModelConfiguration {
        let baseURL = try #require(URL(string: base))
        let endpoint = try #require(URL(string: relative, relativeTo: baseURL))
        return HanlinChatModelConfiguration(
            modelID: "gemini-2.5-flash", company: "Google", apiType: "gemini",
            endpoint: endpoint, apiKey: "synthetic-relative-key", temperature: 0.4, topP: 0.8,
            maxTokens: 3_072, systemPrompt: "Stable instructions", promptCachePolicy: .automatic,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func expectEndpoint(_ request: URLRequest, expected: String) throws {
        let url = try #require(request.url)
        #expect(Array(url.absoluteString.utf8) == Array(expected.utf8))
        #expect(url.baseURL == nil)
    }

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: #require(request.httpBody)) as? [String: Any])
    }
}
