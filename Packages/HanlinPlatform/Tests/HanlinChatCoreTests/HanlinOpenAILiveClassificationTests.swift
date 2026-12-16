import Testing
@testable import HanlinChatCore

@Suite("OpenAI live response classification")
struct HanlinOpenAILiveClassificationTests {
    @Test func anErrorAfterChoiceStopWinsOverProvisionalCompletion() throws {
        let parser = HanlinChatStreamParser()
        let lines = [
            #"data: {"choices":[{"delta":{"content":"The word error is answer text<th","reasoning_content":"Reasoning mentions refusal"},"finish_reason":"stop"}]}"#,
            #"data: {"error":{"code":502,"type":"server_error","message":"Synthetic late failure"},"choices":[{"delta":{"content":"Unpublished error payload"},"finish_reason":"stop"}]}"#,
        ]
        var events: [HanlinChatStreamEvent] = []
        var failure: HanlinOpenAIStreamError?
        do {
            for line in lines {
                let parsed = try parser.parseLive(line: line)
                if let event = parsed {
                    events.append(event)
                    if event.isDone { break }
                }
            }
        } catch let error as HanlinOpenAIStreamError {
            failure = error
        }

        #expect(events.compactMap(\.content) == ["The word error is answer text"])
        #expect(events.compactMap(\.reasoning) == ["Reasoning mentions refusal"])
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil && $0.refusal == nil })
        let failureEvent = try #require(failure)
        #expect(failureEvent.providerErrorCode == .integer(502))
        #expect(failureEvent.providerErrorType == "server_error")
        #expect(failureEvent.providerMessage == "Synthetic late failure")
    }

    @Test(arguments: [true, false])
    func usageArrivesBeforeTheSingleWireCompletion(_ sendsDone: Bool) throws {
        let parser = HanlinChatStreamParser()
        let stop = try parser.parseLive(
            line: #"data: {"choices":[{"delta":{"content":"Visible answer"},"finish_reason":"stop"}]}"#
        )
        #expect(stop?.content == "Visible answer")
        #expect(stop?.isDone == false && stop?.finishReason == nil)

        let trailer = try parser.parseLive(
            line: #"data: {"choices":[],"usage":{"prompt_tokens":4,"completion_tokens":2,"total_tokens":6}}"#
        )
        #expect(trailer?.tokenUsage?.totalTokens == 6)
        #expect(trailer?.isDone == false && trailer?.finishReason == nil)

        let terminal = try terminalEvent(parser, sendsDone: sendsDone)
        #expect(terminal?.isDone == true && terminal?.finishReason == "stop")
        #expect(parser.finishLive() == nil)
    }

    @Test(arguments: [true, false], ["Visible<th", "<think>Reason</th"])
    func unfinishedDelimiterDrainsAtSuccessfulCompletion(_ sendsDone: Bool, _ text: String) throws {
        let parser = HanlinChatStreamParser()
        let opening = text.hasPrefix("Visible")
        let firstPart = String(text.dropLast(2))
        let lastPart = String(text.suffix(2))
        let delta = try parser.parseLive(
            line: #"data: {"choices":[{"delta":{"content":"\#(firstPart)"}}]}"#
        )
        #expect(delta?.content == (opening ? "Visible" : nil))
        #expect(delta?.reasoning == (opening ? nil : "Reason"))

        let stop = try parser.parseLive(
            line: #"data: {"choices":[{"delta":{"content":"\#(lastPart)"},"finish_reason":"stop"}]}"#
        )
        #expect(stop?.content == nil && stop?.reasoning == nil)
        #expect(stop?.isDone == false && stop?.finishReason == nil)

        let terminal = try terminalEvent(parser, sendsDone: sendsDone)
        #expect(terminal?.content == (opening ? "<th" : nil))
        #expect(terminal?.reasoning == (opening ? nil : "</th"))
        #expect(terminal?.isDone == true && terminal?.finishReason == "stop")
        #expect(parser.finishLive() == nil)
    }

    @Test func naturalEOFDrainsAnUnfinishedDelimiterWithoutClaimingCompletion() throws {
        let parser = HanlinChatStreamParser()
        let delta = try parser.parseLive(
            line: #"data: {"choices":[{"delta":{"content":"Visible<th"}}]}"#
        )
        #expect(delta?.content == "Visible")

        let tail = parser.finishLive()
        #expect(tail?.content == "<th")
        #expect(tail?.isDone == false && tail?.finishReason == nil)
        #expect(parser.finishLive() == nil)
    }

    @Test(arguments: [true, false])
    func anExplicitRefusalKeepsItsOwnTextAndRawFinishReason(_ sendsDone: Bool) throws {
        let parser = HanlinChatStreamParser()
        var refusal = HanlinProviderRefusalState()
        let parsed = try parser.parseLive(
            line: #"data: {"choices":[{"delta":{"refusal":"  הבקשה נדחתה 🙂  "},"finish_reason":"stop"}]}"#
        )
        let event = try #require(parsed)
        #expect(event.content == nil && event.reasoning == nil && !event.isDone)
        refusal.observe(fragment: event.refusal, finishReason: event.finishReason)

        let parsedTerminal = try terminalEvent(parser, sendsDone: sendsDone)
        let terminal = try #require(parsedTerminal)
        refusal.observe(fragment: terminal.refusal, finishReason: terminal.finishReason)
        let failure = try #require(refusal.error)
        #expect(failure.message.utf8.elementsEqual("  הבקשה נדחתה 🙂  ".utf8))
        #expect(failure.providerFinishReason == "stop")
    }

    private func terminalEvent(
        _ parser: HanlinChatStreamParser, sendsDone: Bool
    ) throws -> HanlinChatStreamEvent? {
        if sendsDone { return try parser.parseLive(line: "data: [DONE]") }
        return parser.finishLive()
    }
}
