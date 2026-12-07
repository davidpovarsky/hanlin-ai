import AISDKProvider
import AISDKProviderUtils
import Foundation
import SwiftAISDK
import Testing
@testable import HanlinChatCore

/// Terminal provider errors must survive an earlier semantic event unchanged.
/// The wire cases use the pinned original SDK and the existing local emulator.
@Suite("Original typed terminal-error boundaries", .serialized, .timeLimit(.minutes(1)))
struct HanlinNonEmptyTerminalErrorTests {
    private static let originalError: LanguageModelV3StreamPart = .error(error: .object([
        "code": .string("original-terminal"),
        "message": .string("  Provider failed שלום🙂 e\u{301}\r\n"),
        "details": .array([.number(17), .bool(false), .null])
    ]))

    @Test(arguments: [false, true])
    func typedErrorAfterReasoningCannotRestartTheProvider(_ captures: Bool) async throws {
        let prefix: [LanguageModelV3StreamPart] = [
            .streamStart(warnings: []),
            .responseMetadata(id: "original-request", modelId: "original-model", timestamp: nil),
            .reasoningStart(id: "reasoning", providerMetadata: nil),
            .reasoningDelta(id: "reasoning", delta: "Visible reasoning", providerMetadata: nil)
        ]
        let fixture = ModelFixture(responses: [
            prefix + [Self.originalError, Self.finish(.error)],
            Self.unexpectedRetry
        ])
        let parts = try await Self.collect(HanlinNonEmptyLanguageModel(
            base: Model(fixture: fixture), capturesChatRefusal: captures
        ))
        let count = await fixture.callCount
        #expect(parts == prefix + [Self.originalError])
        #expect(count == 1)
    }

    @Test(arguments: ["text/plain", "text/capture", "tool/plain", "tool/capture"])
    func typedErrorStopsLaterTextToolAndFinish(_ scenario: String) async throws {
        let captures = scenario.hasSuffix("/capture")
        let prefix: [LanguageModelV3StreamPart]
        if scenario.hasPrefix("text/") {
            prefix = [
                .textStart(id: "visible", providerMetadata: nil),
                .textDelta(id: "visible", delta: "Already visible שלום", providerMetadata: nil)
            ]
        } else {
            prefix = [
                .toolInputStart(id: "original-call", toolName: "original_tool", providerMetadata: nil,
                                providerExecuted: false, dynamic: nil, title: nil)
            ]
        }
        let later: [LanguageModelV3StreamPart] = [
            .textDelta(id: "visible", delta: "MUST NOT FOLLOW ERROR", providerMetadata: nil),
            .toolCall(.init(toolCallId: "late-call", toolName: "late_tool", input: "{}")),
            Self.finish(.toolCalls)
        ]
        let fixture = ModelFixture(responses: [prefix + [Self.originalError] + later, Self.unexpectedRetry])
        let parts = try await Self.collect(HanlinNonEmptyLanguageModel(
            base: Model(fixture: fixture), capturesChatRefusal: captures
        ))
        let count = await fixture.callCount
        #expect(parts == prefix + [Self.originalError])
        #expect(count == 1)
    }

    @Test(arguments: ["length/plain", "length/capture", "content-filter/plain", "content-filter/capture"])
    func typedErrorKeepsPrecedenceOverAnEarlierHeldFinish(_ scenario: String) async throws {
        let captures = scenario.hasSuffix("/capture")
        let reason: LanguageModelV3FinishReason.Unified =
            scenario.hasPrefix("length/") ? .length : .contentFilter
        let prefix: [LanguageModelV3StreamPart] = [
            .reasoningDelta(id: "reasoning", delta: "Original reasoning", providerMetadata: nil)
        ]
        let fixture = ModelFixture(responses: [
            prefix + [Self.finish(reason), Self.originalError],
            Self.unexpectedRetry
        ])
        let parts = try await Self.collect(HanlinNonEmptyLanguageModel(
            base: Model(fixture: fixture), capturesChatRefusal: captures
        ))
        let count = await fixture.callCount
        #expect(parts == prefix + [Self.originalError])
        #expect(count == 1)
    }

    @Test(arguments: [false, true])
    func originalChatAdaptersStopAtTheTypedTerminalError(_ native: Bool) async throws {
        let prefixText = "Original wire prefix שלום🙂"
        let errorPayload: JSONValue = .object([
            "message": .string("Provider terminal failure e\u{301}"),
            "type": .string("server_error"),
            "code": .string("terminal_fixture")
        ])
        let errorFrame: JSONValue = .object(["error": errorPayload])
        let delta = native ? ["role": "assistant", "content": prefixText]
                           : ["role": "assistant", "reasoning_content": prefixText]
        var chunks = [
            try Self.line(delta: delta),
            "data: " + String(decoding: try JSONEncoder().encode(errorFrame), as: UTF8.self) + "\n\n"
        ]
        if native {
            chunks.append(try Self.line(delta: [
                "tool_calls": [[
                    "index": 0, "id": "late-wire-call", "type": "function",
                    "function": ["name": "late_tool", "arguments": "{}"]
                ]]
            ], finish: "tool_calls"))
        }
        chunks.append("data: [DONE]\n\n")
        let retry = [
            try Self.line(delta: ["content": "MUST NOT RESTART"], finish: "stop"),
            "data: [DONE]\n\n"
        ]
        let fixture = StatefulProviderEmulator(
            profile: native ? .openAINativeChat : .openAICompatiblePlain,
            scenarioName: "original-typed-terminal-error",
            roundExpectations: [
                0: .init(urlPathSuffix: "/chat/completions",
                         requiredHeaders: ["Authorization": "Bearer local-fixture"]),
                1: .init(urlPathSuffix: "/chat/completions",
                         requiredHeaders: ["Authorization": "Bearer local-fixture"])
            ],
            roundResponses: [0: .sseChunks(chunks), 1: .sseChunks(retry)]
        )
        let configuration = HanlinChatModelConfiguration(
            modelID: "gpt-4o-mini", company: native ? "OPENAI" : "COMPATIBLE", apiType: "OpenAI",
            endpoint: URL(string: native ? "https://api.openai.com/v1" : "https://terminal.invalid/v1")!,
            apiKey: "local-fixture", supportsToolUse: true
        )
        let resolved = try HanlinAISDKProviderFactory.resolve(
            configuration: configuration, fetch: fixture.makeFetchFunction()
        )
        guard case .v3(let model) = resolved.model else {
            Issue.record("The original Chat factory must return its original V3 wrapper")
            return
        }
        let parts = try await Self.collect(model)
        let errors = parts.compactMap { part -> JSONValue? in
            if case .error(let value) = part { return value }
            return nil
        }
        let text = parts.compactMap { part -> String? in
            if case .textDelta(_, let value, _) = part { return value }
            return nil
        }.joined()
        let reasoning = parts.compactMap { part -> String? in
            if case .reasoningDelta(_, let value, _) = part { return value }
            return nil
        }.joined()
        #expect(fixture.requestCount == 1)
        #expect(errors == [native ? errorPayload : errorFrame])
        #expect(parts.last == .error(error: native ? errorPayload : errorFrame))
        #expect(text == (native ? prefixText : ""))
        #expect(reasoning == (native ? "" : prefixText))
        #expect(!parts.contains { part in
            switch part {
            case .toolInputStart, .toolInputDelta, .toolInputEnd, .toolCall, .toolApprovalRequest, .finish:
                return true
            default:
                return false
            }
        })
    }

    private static var unexpectedRetry: [LanguageModelV3StreamPart] {
        [.textDelta(id: "retry", delta: "MUST NOT RESTART", providerMetadata: nil), finish(.stop)]
    }

    private static func finish(_ reason: LanguageModelV3FinishReason.Unified) -> LanguageModelV3StreamPart {
        .finish(finishReason: .init(unified: reason, raw: reason.rawValue),
                usage: .init(), providerMetadata: nil)
    }

    private static func collect(_ model: any LanguageModelV3) async throws -> [LanguageModelV3StreamPart] {
        let options = LanguageModelV3CallOptions(prompt: [
            .user(content: [.text(.init(text: "Original terminal-error fixture"))], providerOptions: nil)
        ])
        let response = try await model.doStream(options: options)
        var parts: [LanguageModelV3StreamPart] = []
        for try await part in response.stream { parts.append(part) }
        return parts
    }

    private static func line(delta: [String: Any], finish: String? = nil) throws -> String {
        let payload: [String: Any] = [
            "id": "original-terminal", "object": "chat.completion.chunk", "created": 1,
            "model": "gpt-4o-mini",
            "choices": [["index": 0, "delta": delta, "finish_reason": finish as Any? ?? NSNull()]]
        ]
        return "data: " + String(decoding: try JSONSerialization.data(withJSONObject: payload),
                                 as: UTF8.self) + "\n\n"
    }

    private actor ModelFixture {
        private var responses: [[LanguageModelV3StreamPart]]
        private(set) var callCount = 0

        init(responses: [[LanguageModelV3StreamPart]]) {
            self.responses = responses
        }

        func stream() throws -> LanguageModelV3StreamResult {
            callCount += 1
            guard !responses.isEmpty else { throw URLError(.resourceUnavailable) }
            let parts = responses.removeFirst()
            return .init(stream: AsyncThrowingStream { continuation in
                for part in parts { continuation.yield(part) }
                continuation.finish()
            })
        }
    }

    private struct Model: LanguageModelV3 {
        let fixture: ModelFixture
        let provider = "original-terminal-fixture", modelId = "original-model"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { [:] } }

        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw URLError(.unsupportedURL)
        }

        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream()
        }
    }
}
