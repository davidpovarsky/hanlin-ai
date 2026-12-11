import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Gemini encoded endpoint operation rewriting")
struct HanlinGeminiEncodedEndpointRewriteTests {
    enum EndpointForm: String, CaseIterable, Sendable {
        case absolute
        case relative
    }

    @Test("Nonstreaming conversion preserves encoded route components",
          arguments: EndpointForm.allCases)
    func nonstreamingConversionPreservesEncodedPathComponents(_ form: EndpointForm) throws {
        let origin = "https://gemini.example.test:8443"
        let route = "models/custom%2Falias:streamGenerateContent"
        let suffix = "?alt=sse&alt=json&trace=a%2Bb&key=configured%2Bkey#finish%2Ftail"
        let endpoint: URL
        switch form {
        case .absolute:
            endpoint = try #require(URL(string: origin + "/gateway%2Ftenant/" + route + suffix))
        case .relative:
            let base = try #require(URL(string: origin + "/gateway%2Ftenant/"))
            endpoint = try #require(URL(string: route + suffix, relativeTo: base))
        }
        let originalURL = endpoint.absoluteString
        let configuration = HanlinChatModelConfiguration(
            modelID: "gemini-2.5-flash", company: "Google", apiType: "gemini",
            endpoint: endpoint, apiKey: "synthetic-encoded-endpoint-key",
            temperature: 0.4, topP: 0.8, maxTokens: 900,
            systemPrompt: "Stable instructions", promptCachePolicy: .automatic,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
        let messages: [HanlinChatMessage] = [.user("Preserve this payload")]
        let streaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: configuration, stream: true
        )
        let nonstreaming = try HanlinChatRequestBuilder.buildRequest(
            messages: messages, configuration: configuration, stream: false
        )
        let url = try #require(nonstreaming.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.percentEncodedPath == "/gateway%2Ftenant/models/custom%2Falias:generateContent")
        #expect(components.scheme == "https")
        #expect(components.host == "gemini.example.test")
        #expect(components.port == 8443)
        #expect(components.percentEncodedFragment == "finish%2Ftail")
        #expect(url.baseURL == nil)
        let items = components.queryItems ?? []
        #expect(items.filter { $0.name == "alt" }.map(\.value) == ["json"])
        #expect(items.filter { $0.name == "trace" }.map(\.value) == ["a+b"])
        #expect(items.filter { $0.name == "key" }.map(\.value) == ["configured+key"])
        #expect(items.count == 3)
        let streamingURL = try #require(streaming.url)
        let streamingComponents = try #require(URLComponents(url: streamingURL, resolvingAgainstBaseURL: false))
        #expect(streamingComponents.percentEncodedPath == "/gateway%2Ftenant/models/custom%2Falias:streamGenerateContent")
        #expect(nonstreaming.httpMethod == "POST")
        #expect(nonstreaming.timeoutInterval == 60)
        #expect(nonstreaming.allHTTPHeaderFields == streaming.allHTTPHeaderFields)
        _ = try #require(nonstreaming.httpBody)
        #expect(nonstreaming.httpBody == streaming.httpBody)
        #expect(Array(configuration.endpoint.absoluteString.utf8) == Array(originalURL.utf8))
        #expect((configuration.endpoint.baseURL != nil) == (form == .relative))
    }
}
