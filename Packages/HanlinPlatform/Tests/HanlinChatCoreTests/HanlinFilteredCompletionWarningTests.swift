import AISDKProvider
import Foundation
import HanlinChatCore
import Testing

@Suite("Filtered completion warnings preserve original provider diagnostics")
struct HanlinFilteredCompletionWarningTests {
    struct Scenario: Sendable {
        let unified: LanguageModelV3FinishReason.Unified
        let raw: String?
        let filtered: Bool
    }

    static let scenarios: [Scenario] = [
        .init(unified: .contentFilter, raw: "vendor-policy-stop", filtered: true),
        .init(unified: .contentFilter, raw: "length", filtered: true),
        .init(unified: .stop, raw: "content-filter", filtered: false),
        .init(unified: .length, raw: "length", filtered: false),
        .init(unified: .contentFilter, raw: nil, filtered: true),
        .init(unified: .contentFilter, raw: "error", filtered: true),
        .init(unified: .contentFilter, raw: "", filtered: true)
    ]

    @Test(arguments: scenarios)
    func typedFilteringRetainsThePartialAnswerAndRawReasons(_ scenario: Scenario) async throws {
        let partial = "Original partial שלום🙂"
        let expectedReason = scenario.raw ?? scenario.unified.rawValue
        let fixture = Fixture(parts: [
            .streamStart(warnings: []),
            .textStart(id: "answer", providerMetadata: nil),
            .textDelta(id: "answer", delta: partial, providerMetadata: nil),
            .textEnd(id: "answer", providerMetadata: nil),
            .finish(finishReason: .init(unified: scenario.unified, raw: scenario.raw),
                    usage: .init(), providerMetadata: nil)
        ])
        let configuration = HanlinChatModelConfiguration(
            modelID: "filtered-completion-fixture", company: "OPENAI",
            endpoint: URL(string: "https://completion.invalid/v1")!, apiKey: "fixture-unused")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(Model(fixture: fixture)))
        let stream = try await engine.stream(
            messages: [.init(role: .user, text: "Original filtered completion fixture")],
            baseSystemPrompt: nil, tools: [], prepareStep: { .init(activeToolAliases: []) })
        var text = ""
        var stepReasons: [String] = []
        var finalReasons: [String] = []
        var terminalOrder: [String] = []
        for try await event in stream {
            switch event {
            case .textDelta(let value):
                text += value
            case .stepFinished(_, let reason, _, _):
                stepReasons.append(reason)
            case .responseFiltered:
                terminalOrder.append("filtered")
            case .finished(let reason, _):
                finalReasons.append(reason)
                terminalOrder.append("finished")
            case .cancelled:
                Issue.record("The original completion fixture unexpectedly cancelled")
            default:
                break
            }
        }
        let calls = await fixture.callCount
        #expect(calls == 1)
        #expect(text == partial)
        #expect(stepReasons == [expectedReason])
        #expect(finalReasons == [expectedReason])
        #expect(terminalOrder == (scenario.filtered ? ["filtered", "finished"] : ["finished"]))
    }

    private actor Fixture {
        let parts: [LanguageModelV3StreamPart]
        private(set) var callCount = 0

        init(parts: [LanguageModelV3StreamPart]) { self.parts = parts }

        func stream() throws -> LanguageModelV3StreamResult {
            callCount += 1
            guard callCount == 1 else { throw URLError(.resourceUnavailable) }
            let parts = parts
            return .init(stream: AsyncThrowingStream { continuation in
                for part in parts { continuation.yield(part) }
                continuation.finish()
            })
        }
    }

    private struct Model: LanguageModelV3 {
        let fixture: Fixture
        let provider = "original-filtered-completion-fixture"
        let modelId = "filtered-completion-fixture"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { [:] } }

        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw URLError(.unsupportedURL)
        }

        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream()
        }
    }
}
