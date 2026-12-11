import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

@Suite("Anthropic terminal endpoint conversion")
struct HanlinAnthropicTerminalEndpointRewriteTests {
    enum EndpointKind: CaseIterable, Sendable {
        case absolute
        case relative
    }

    @Test("Only the terminal completion endpoint changes; an earlier proxy route stays intact",
          arguments: EndpointKind.allCases)
    func terminalRewritePreservesEarlierProxyRoute(_ kind: EndpointKind) throws {
        let endpoint: URL
        switch kind {
        case .absolute:
            endpoint = try #require(URL(string:
                "https://claude.example.test:8443/proxy/chat/completions/tenant%2Fzone/v1/chat/completions?next=/chat/completions&flag#inspect%2Ftail"
            ))
        case .relative:
            let base = try #require(URL(string:
                "https://claude.example.test:8443/proxy/chat/completions/tenant%2Fzone/"
            ))
            endpoint = try #require(URL(
                string: "v1/chat/completions?next=/chat/completions&flag#inspect%2Ftail",
                relativeTo: base
            ))
            #expect(endpoint.baseURL == base)
        }

        let original = try #require(URLComponents(url: endpoint, resolvingAgainstBaseURL: true))
        #expect(Array(original.percentEncodedPath.utf8) ==
                Array("/proxy/chat/completions/tenant%2Fzone/v1/chat/completions".utf8))
        let expected = "https://claude.example.test:8443/proxy/chat/completions/tenant%2Fzone/v1/messages?next=/chat/completions&flag#inspect%2Ftail"
        let configuration = HanlinChatModelConfiguration(
            modelID: "anthropic-terminal-endpoint-fixture", company: "Anthropic", apiType: "anthropic",
            endpoint: endpoint, apiKey: "synthetic-terminal-endpoint-key",
            updatedAt: Date(timeIntervalSince1970: 0)
        )
        let messageRequest = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("Question")], configuration: configuration, stream: false
        )
        let formattedRequest = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: [["role": "user", "content": "Question"]], configuration: configuration
        )

        for request in [messageRequest, formattedRequest] {
            let url = try #require(request.url)
            let result = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(Array(url.absoluteString.utf8) == Array(expected.utf8))
            #expect(Array(result.percentEncodedPath.utf8) ==
                    Array("/proxy/chat/completions/tenant%2Fzone/v1/messages".utf8))
            #expect(result.percentEncodedQuery == original.percentEncodedQuery)
            #expect(result.percentEncodedFragment == original.percentEncodedFragment)
        }
    }
}
