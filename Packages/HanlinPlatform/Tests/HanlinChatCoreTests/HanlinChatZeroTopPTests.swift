import Foundation
import CoreFoundation
import Testing
@testable import HanlinChatCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("Explicit zero top-p reaches provider requests")
struct HanlinChatZeroTopPTests {
    @Test("Message requests distinguish explicit zero from unset and negative values",
          arguments: ["openai-stream", "openai-single", "anthropic-stream", "anthropic-single", "gemini-stream", "gemini-single"])
    func messageRequestsTransmitExplicitZero(_ caseName: String) throws {
        let (provider, stream) = try messageCase(caseName)
        let zero = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("TopP zero must reach the provider")],
            configuration: configuration(provider, topP: 0),
            stream: stream
        )
        let zeroBody = try body(zero)
        try expectZero(zeroBody, provider: provider)
        try expectMessage(zeroBody, provider: provider, text: "TopP zero must reach the provider")
        try expectMode(zero, body: zeroBody, provider: provider, stream: stream)

        let unset = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("TopP zero must reach the provider")],
            configuration: configuration(provider),
            stream: stream
        )
        let negative = try HanlinChatRequestBuilder.buildRequest(
            messages: [.user("TopP zero must reach the provider")],
            configuration: configuration(provider, topP: -1),
            stream: stream
        )
        #expect(try topP(in: body(unset), provider: provider) == nil)
        #expect(try topP(in: body(negative), provider: provider) == nil)
        #expect(unset.httpBody == negative.httpBody)
    }

    @Test("Formatted-message requests retain zero in every supported provider format",
          arguments: ["openai", "anthropic", "gemini"])
    func formattedRequestsTransmitExplicitZero(_ providerName: String) throws {
        let provider = try #require(Provider(rawValue: providerName))
        let messages: [[String: Any]] = [["role": "user", "content": "Formatted zero request"]]
        let zero = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: messages,
            configuration: configuration(provider, topP: 0)
        )
        let zeroBody = try body(zero)
        try expectZero(zeroBody, provider: provider)
        try expectMessage(zeroBody, provider: provider, text: "Formatted zero request")
        try expectMode(zero, body: zeroBody, provider: provider, stream: true)

        let unset = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: messages,
            configuration: configuration(provider)
        )
        let negative = try HanlinChatRequestBuilder.buildRequest(
            formattedMessages: messages,
            configuration: configuration(provider, topP: -0.5)
        )
        #expect(try topP(in: body(unset), provider: provider) == nil)
        #expect(try topP(in: body(negative), provider: provider) == nil)
        #expect(unset.httpBody == negative.httpBody)
    }

    @Test("The public OpenAI body and direct transport entry points serialize zero")
    func directOpenAIEntryPointsTransmitExplicitZero() throws {
        let messages: [[String: Any]] = [["role": "user", "content": "Direct zero request"]]
        let zeroConfig = try configuration(.openai, topP: 0)
        let zeroBody = HanlinChatRequestBuilder.buildOpenAIBody(
            formattedMessages: messages, configuration: zeroConfig
        )
        try expectZero(zeroBody, provider: .openai)
        let fromBody = try HanlinChatRequestBuilder.buildOpenAIRequest(
            requestBody: zeroBody, configuration: zeroConfig
        )
        let fromMessages = try HanlinChatRequestBuilder.buildOpenAIRequest(
            formattedMessages: messages, configuration: zeroConfig
        )
        try expectZero(body(fromBody), provider: .openai)
        try expectZero(body(fromMessages), provider: .openai)
        try expectMessage(body(fromMessages), provider: .openai, text: "Direct zero request")
        #expect(fromBody.httpBody == fromMessages.httpBody)

        let unsetConfig = try configuration(.openai)
        let unsetBody = HanlinChatRequestBuilder.buildOpenAIBody(
            formattedMessages: messages, configuration: unsetConfig
        )
        #expect(unsetBody["top_p"] == nil)
        let unsetFromBody = try HanlinChatRequestBuilder.buildOpenAIRequest(
            requestBody: unsetBody, configuration: unsetConfig
        )
        let unsetFromMessages = try HanlinChatRequestBuilder.buildOpenAIRequest(
            formattedMessages: messages, configuration: unsetConfig
        )
        #expect(try body(unsetFromBody)["top_p"] == nil)
        #expect(try body(unsetFromMessages)["top_p"] == nil)
        #expect(unsetFromBody.httpBody == unsetFromMessages.httpBody)
    }

    private enum Provider: String { case openai, anthropic, gemini }
    private enum FixtureError: Error { case unknownCase }

    private func messageCase(_ name: String) throws -> (Provider, Bool) {
        switch name {
        case "openai-stream": return (.openai, true)
        case "openai-single": return (.openai, false)
        case "anthropic-stream": return (.anthropic, true)
        case "anthropic-single": return (.anthropic, false)
        case "gemini-stream": return (.gemini, true)
        case "gemini-single": return (.gemini, false)
        default: throw FixtureError.unknownCase
        }
    }

    private func configuration(
        _ provider: Provider,
        topP: Double = HanlinChatGenerationDefaults.topP
    ) throws -> HanlinChatModelConfiguration {
        let model: String
        let company: String
        let endpoint: String
        switch provider {
        case .openai:
            model = "gpt-4.1-mini"
            company = "OpenAI"
            endpoint = "https://openai.example.test/v1/chat/completions"
        case .anthropic:
            // This existing request builder uses the 2023-06-01 API and an
            // eligible model without extended thinking. No capability policy
            // for newer API versions or restricted models is asserted here.
            model = "claude-sonnet-4-6"
            company = "Anthropic"
            endpoint = "https://anthropic.example.test/v1/messages"
        case .gemini:
            model = "gemini-2.5-flash"
            company = "Google"
            endpoint = "https://gemini.example.test/v1beta/models/gemini-2.5-flash:streamGenerateContent?key=synthetic-zero-topp-key"
        }
        return HanlinChatModelConfiguration(
            modelID: model, company: company, apiType: provider.rawValue,
            endpoint: try #require(URL(string: endpoint)), apiKey: "synthetic-zero-topp-key",
            topP: topP, maxTokens: 37, promptCachePolicy: .automatic,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func body(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func topP(in body: [String: Any], provider: Provider) throws -> Any? {
        if provider == .gemini {
            let generation = try #require(body["generationConfig"] as? [String: Any])
            return generation["topP"]
        }
        return body["top_p"]
    }

    private func expectZero(_ body: [String: Any], provider: Provider) throws {
        let number = try #require(topP(in: body, provider: provider) as? NSNumber)
        #expect(CFGetTypeID(number) != CFBooleanGetTypeID())
        #expect(number.doubleValue == 0)
        if provider == .gemini {
            let generation = try #require(body["generationConfig"] as? [String: Any])
            #expect(generation["temperature"] == nil)
        } else {
            #expect(body["temperature"] == nil)
        }
    }

    private func expectMessage(_ body: [String: Any], provider: Provider, text: String) throws {
        if provider == .gemini {
            let contents = try #require(body["contents"] as? [[String: Any]])
            let first = try #require(contents.first)
            let parts = try #require(first["parts"] as? [[String: Any]])
            #expect(first["role"] as? String == "user")
            #expect(parts.first?["text"] as? String == text)
        } else {
            let messages = try #require(body["messages"] as? [[String: Any]])
            #expect(messages.first?["role"] as? String == "user")
            #expect(messages.first?["content"] as? String == text)
        }
    }

    private func expectMode(_ request: URLRequest, body: [String: Any], provider: Provider, stream: Bool) throws {
        #expect(request.httpMethod == "POST")
        if provider == .gemini {
            let url = try #require(request.url)
            #expect(url.path.hasSuffix(stream ? ":streamGenerateContent" : ":generateContent"))
            #expect(body["stream"] == nil)
        } else {
            #expect(body["stream"] as? Bool == stream)
            if provider == .anthropic {
                #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
            }
        }
    }
}
