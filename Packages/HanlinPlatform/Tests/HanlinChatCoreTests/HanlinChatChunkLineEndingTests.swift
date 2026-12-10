import Foundation
import Testing
import HanlinChatCore

struct HanlinChatChunkLineEndingTests {
    enum LineEnding: String, CaseIterable, Sendable {
        case lf, crlf, cr

        var text: String {
            switch self {
            case .lf: "\n"
            case .crlf: "\r\n"
            case .cr: "\r"
            }
        }
    }

    @Test(arguments: LineEnding.allCases)
    func replayLineEndingsDeliverEachRecordOnce(_ ending: LineEnding) throws {
        let first = "first שלום🙂"
        let second = "escaped CR\rLF\nTAB\te\u{301}"
        let records = [
            try Self.textLine(first),
            try Self.textLine(second),
            try Self.dataLine(["usage": ["prompt_tokens": 3,
                "completion_tokens": 4, "total_tokens": 7]]),
            "data: [DONE]"
        ]
        let chunk = records.joined(separator: ending.text + ending.text)
            + ending.text + ending.text
        let events = HanlinChatStreamParser(apiType: "OpenAI").parse(chunk: chunk)

        #expect(events.count == 4)
        #expect(events.compactMap(\.content).map { Data($0.utf8) }
            == [Data(first.utf8), Data(second.utf8)])
        let usages = events.compactMap(\.tokenUsage)
        #expect(usages.count == 1)
        let usage = try #require(usages.first)
        #expect(usage.inputTokens == 3 && usage.outputTokens == 4 && usage.totalTokens == 7)
        #expect(events.filter(\.isDone).count == 1 && events.last?.isDone == true)
        #expect(events.compactMap(\.finishReason).isEmpty)
    }

    @Test(arguments: [LineEnding.lf, LineEnding.cr])
    func recordsAfterDoneRemainVisibleInDiagnosticReplay(_ ending: LineEnding) throws {
        // The standalone replay method keeps records after a terminal marker.
        // Do not import the live engine's stop-reading boundary into this API.
        let records = [try Self.textLine("before"), "data: [DONE]",
            try Self.textLine("after")]
        let chunk = records.joined(separator: ending.text + ending.text)
        let events = HanlinChatStreamParser(apiType: "OpenAI").parse(chunk: chunk)

        try #require(events.count == 3)
        #expect(events.compactMap(\.content) == ["before", "after"])
        #expect(events[1].isDone && !events[2].isDone)
        #expect(events.filter(\.isDone).count == 1)
        #expect(events.compactMap(\.finishReason).isEmpty)
    }

    enum UnicodeSeparator: String, CaseIterable, Sendable {
        case nel, lineSeparator, paragraphSeparator

        var text: String {
            switch self {
            case .nel: "\u{0085}"
            case .lineSeparator: "\u{2028}"
            case .paragraphSeparator: "\u{2029}"
            }
        }
    }

    @Test(arguments: UnicodeSeparator.allCases)
    func unicodeLineSeparatorsInsideJSONStringsRemainData(_ separator: UnicodeSeparator) throws {
        let content = "before" + separator.text + "after"
        // These valid JSON scalars are deliberately literal, not JSON escapes.
        // Only ASCII CR/LF delimit SSE lines; a broad .newlines split loses data.
        let literal = "data: {\"choices\":[{\"delta\":{\"content\":\"" + content + "\"}}]}"
        let chunk = literal + "\r\r" + (try Self.textLine("tail")) + "\r\r"
        let events = HanlinChatStreamParser(apiType: "OpenAI").parse(chunk: chunk)

        #expect(events.count == 2)
        #expect(events.compactMap(\.content).map { Data($0.utf8) }
            == [Data(content.utf8), Data("tail".utf8)])
        #expect(events.allSatisfy { !$0.isDone && $0.finishReason == nil })
    }

    private static func textLine(_ text: String) throws -> String {
        try dataLine(["choices": [["delta": ["content": text]]]])
    }

    private static func dataLine(_ object: [String: Any]) throws -> String {
        "data: " + String(decoding: try JSONSerialization.data(
            withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }
}
