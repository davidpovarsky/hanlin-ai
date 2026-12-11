import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Gemini streaming fallback configuration values")
struct HanlinGeminiFallbackValuePreservationTests {
    enum OpaqueValue: CaseIterable, Sendable {
        case apiKey
        case model
    }

    @Test("Streaming fallback preserves opaque configured key and model values",
          arguments: OpaqueValue.allCases)
    func fallbackPreservesOpaqueConfigurationValues(_ fixture: OpaqueValue) throws {
        let endpoint: URL
        let apiKey: String
        let baseModelID: String
        let expectedPort: Int
        let expectedPath: String
        let expectedEncodedPath: String
        switch fixture {
        case .apiKey:
            endpoint = try #require(URL(
                string: "https://gemini.example.test:8443/gateway/v1?trace=discard#inspect"
            ))
            apiKey = "synthetic&part=two#tail%25"
            baseModelID = "gemini-2.5-flash"
            expectedPort = 8443
            expectedPath = "/v1beta/models/gemini-2.5-flash:streamGenerateContent"
            expectedEncodedPath = "/v1beta/models/gemini-2.5-flash:streamGenerateContent"
        case .model:
            let base = try #require(URL(string: "https://gemini.example.test:9443/gateway/"))
            endpoint = try #require(URL(string: "v1?trace=discard#inspect", relativeTo: base))
            #expect(endpoint.baseURL == base)
            apiKey = "synthetic-fallback-key"
            baseModelID = "opaque?edition#literal%2F"
            expectedPort = 9443
            expectedPath = "/v1beta/models/opaque?edition#literal%2F:streamGenerateContent"
            expectedEncodedPath = "/v1beta/models/opaque%3Fedition%23literal%252F:streamGenerateContent"
        }

        let originalEndpoint = endpoint.absoluteString
        let configuration = HanlinChatModelConfiguration(
            modelID: "gemini-2.5-flash", baseModelID: baseModelID,
            company: "Google", apiType: "gemini", endpoint: endpoint, apiKey: apiKey,
            temperature: 0.4, topP: 0.8, maxTokens: 900,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
        #expect(configuration.apiKey == apiKey)
        #expect(configuration.baseModelID == baseModelID)
        let messageRequest = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Preserve these values")], configuration: configuration, stream: true
        )
        let formattedRequest = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: [["role": "user", "content": "Preserve these values"]],
            configuration: configuration
        )

        for request in [messageRequest, formattedRequest] {
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.path == expectedPath)
            #expect(components.percentEncodedPath == expectedEncodedPath)
            #expect(components.queryItems?.map(\.name) == ["alt", "key"])
            #expect(components.queryItems?.map(\.value) == ["sse", apiKey])
            #expect(components.fragment == nil)
            #expect(url.baseURL == nil)
            #expect(components.scheme == "https")
            #expect(components.host == "gemini.example.test")
            #expect(components.port == expectedPort)
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 60)
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == apiKey)
            _ = try #require(request.httpBody)
        }
        #expect(messageRequest.httpBody == formattedRequest.httpBody)
        #expect(messageRequest.allHTTPHeaderFields == formattedRequest.allHTTPHeaderFields)
        #expect(configuration.endpoint.absoluteString == originalEndpoint)
        #expect((configuration.endpoint.baseURL != nil) == (fixture == .model))
    }
}
