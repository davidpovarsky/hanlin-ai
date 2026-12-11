import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Gemini streaming fallback endpoint port")
struct HanlinGeminiEndpointPortTests {
    enum EndpointForm: CaseIterable, Sendable {
        case absolute
        case relative
    }

    @Test("Fallback streaming requests preserve the configured endpoint port",
          arguments: EndpointForm.allCases)
    func fallbackStreamingPreservesConfiguredPort(_ form: EndpointForm) throws {
        let endpoint: URL
        let expectedPort: Int
        switch form {
        case .absolute:
            expectedPort = 8443
            endpoint = try #require(URL(
                string: "https://gemini.example.test:8443/gateway/v1?trace=source#inspect"
            ))
        case .relative:
            expectedPort = 9443
            let base = try #require(URL(
                string: "https://gemini.example.test:9443/gateway/"
            ))
            endpoint = try #require(URL(string: "v1?trace=source#inspect", relativeTo: base))
            #expect(endpoint.baseURL == base)
        }
        #expect(endpoint.port == expectedPort)
        let originalEndpoint = endpoint.absoluteString
        let configuration = HanlinChatModelConfiguration(
            modelID: "gemini-2.5-flash", company: "Google", apiType: "gemini",
            endpoint: endpoint, apiKey: "synthetic-endpoint-port-key",
            temperature: 0.4, topP: 0.8, maxTokens: 900,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
        let messageRequest = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Keep this request")], configuration: configuration, stream: true
        )
        let formattedRequest = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: [["role": "user", "content": "Keep this request"]],
            configuration: configuration
        )
        let expectedURL = "https://gemini.example.test:\(expectedPort)/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse&key=synthetic-endpoint-port-key"

        for request in [messageRequest, formattedRequest] {
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(url.absoluteString == expectedURL)
            #expect(components.port == expectedPort)
            #expect(components.scheme == "https")
            #expect(components.host == "gemini.example.test")
            #expect(components.path == "/v1beta/models/gemini-2.5-flash:streamGenerateContent")
            #expect(components.fragment == nil)
            #expect(url.baseURL == nil)
            #expect(components.queryItems?.map(\.name) == ["alt", "key"])
            #expect(components.queryItems?.map(\.value) == ["sse", "synthetic-endpoint-port-key"])
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 60)
            #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-endpoint-port-key")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            _ = try #require(request.httpBody)
        }
        #expect(messageRequest.httpBody == formattedRequest.httpBody)
        #expect(messageRequest.allHTTPHeaderFields == formattedRequest.allHTTPHeaderFields)
        #expect(configuration.endpoint.absoluteString == originalEndpoint)
        #expect((configuration.endpoint.baseURL != nil) == (form == .relative))
    }
}
