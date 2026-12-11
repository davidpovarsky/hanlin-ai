import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HanlinChatCore
import Testing

struct HanlinGeminiEndpointRoutingTests {
    @Test(arguments: ["query", "fragment", "nested-query-url"])
    func streamingOperationTextOutsidePathDoesNotSelectThatPath(_ fixture: String) throws {
        let suffix: String
        switch fixture {
        case "query": suffix = "/v1beta?hint=:streamGenerateContent"
        case "fragment": suffix = "/v1beta#hint=:streamGenerateContent"
        case "nested-query-url":
            suffix = "/v1beta?next=https://mirror.invalid/:streamGenerateContent#finish"
        default: throw FixtureError.unknownFixture
        }
        let config = try configuration(endpoint: "https://gemini-routing.invalid" + suffix)
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("preserve this exact payload")], configuration: config, stream: true
        )
        try expectOriginalFallbackRequest(request)
    }

    @Test(arguments: ["/extra", "Extra", "%2Fextra"])
    func streamingOperationMustEndTheEncodedPath(_ suffix: String) throws {
        let config = try configuration(
            endpoint: "https://gemini-routing.invalid/v1beta/models/wrong:streamGenerateContent" + suffix
        )
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("preserve this exact payload")], configuration: config, stream: true
        )
        try expectOriginalFallbackRequest(request)
    }

    @Test
    func formattedEntryDoesNotTreatQueryValueAsStreamingOperation() throws {
        let config = try configuration(
            endpoint: "https://gemini-routing.invalid/v1beta?hint=:streamGenerateContent"
        )
        let request = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: [["role": "user", "content": "preserve this exact payload"]],
            configuration: config
        )
        try expectOriginalFallbackRequest(request)
    }

    @Test(arguments: ["query", "fragment"])
    func relativeEndpointMarkersDoNotReplaceTheResolvedPath(_ fixture: String) throws {
        let relative: String
        switch fixture {
        case "query": relative = "v1beta?hint=:streamGenerateContent"
        case "fragment": relative = "v1beta#hint=:streamGenerateContent"
        default: throw FixtureError.unknownFixture
        }
        let base = try #require(URL(string: "https://gemini-routing.invalid/base/"))
        let endpoint = try #require(URL(string: relative, relativeTo: base))
        let config = configuration(endpoint: endpoint)
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("preserve this exact payload")], configuration: config, stream: true
        )
        try expectOriginalFallbackRequest(request)
    }

    @Test
    func defaultMessageEntryUsesTheOperationPath() throws {
        let config = try configuration(
            endpoint: "https://gemini-routing.invalid/v1beta#hint=:streamGenerateContent"
        )
        let request = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("preserve this exact payload")], configuration: config
        )
        try expectOriginalFallbackRequest(request)
    }

    private func configuration(endpoint: String) throws -> HanlinChatModelConfiguration {
        configuration(endpoint: try #require(URL(string: endpoint)))
    }

    private func configuration(endpoint: URL) -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(
            modelID: "route-selected", company: "Google", apiType: "Gemini",
            endpoint: endpoint, apiKey: "synthetic-route-key", maxTokens: 321
        )
    }

    private func expectOriginalFallbackRequest(_ request: URLRequest) throws {
        // This leaf changes only which branch handles a path. It preserves the
        // original fallback URL, including its existing query/fragment policy.
        let url = try #require(request.url)
        #expect(url.absoluteString == "https://gemini-routing.invalid/v1beta/models/route-selected:streamGenerateContent?alt=sse&key=synthetic-route-key")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "synthetic-route-key")
        let bodyData = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let contents = try #require(body["contents"] as? [[String: Any]])
        #expect(contents.count == 1)
        let firstContent = try #require(contents.first)
        #expect(firstContent["role"] as? String == "user")
        let parts = try #require(firstContent["parts"] as? [[String: Any]])
        #expect(parts.count == 1)
        let firstPart = try #require(parts.first)
        #expect(firstPart["text"] as? String == "preserve this exact payload")
        let generation = try #require(body["generationConfig"] as? [String: Any])
        #expect(generation["maxOutputTokens"] as? Int == 321)
        #expect(body["stream"] == nil)
    }

    private enum FixtureError: Error {
        case unknownFixture
    }
}
