import Foundation
import Testing
@testable import HanlinPresentationKit

private let message = PresentationMessageIdentity(appID: "hanlin", conversationID: UUID(), messageID: UUID())

@Test func mixedRenderersKeepOriginalChronologyAndStablePartIdentity() {
    let prefix = "Before.\n```openui-lang renderTarget=react\nroot = Stack([]);\n```\nBetween.\n"
    let suffix = "```openui-lang renderTarget=swiftui\nroot = Stack([TextContent(\"Hi\")]);\n```\nAfter."
    let first = OpenUIInlineParts.split(prefix, identity: message, catalogs: [.init("original")], isStreaming: true)
    let last = OpenUIInlineParts.split(prefix + suffix, identity: message, catalogs: [.init("original")], isStreaming: false)
    #expect(last.count == 5)
    #expect(first.prefix(2).map(\.id) == last.prefix(2).map(\.id))
    #expect(last[1].payload == .openUI(program: "root = Stack([]);\n", target: .react))
    #expect(last[3].payload == .openUI(program: "root = Stack([TextContent(\"Hi\")]);\n", target: .swiftui))
}

@Test func codeExamplesAndPartialTargetHeadersAreNotExecuted() {
    let quoted = "````markdown\n```openui-lang renderTarget=react\nroot = Stack([]);\n```\n````"
    #expect(OpenUIInlineParts.split(quoted, identity: message, catalogs: [], isStreaming: false).map(\.payload) == [.markdown(quoted)])
    let partial = OpenUIInlineParts.split("Before\n```openui-lang renderTarget=swi", identity: message, catalogs: [], isStreaming: true)
    #expect(partial.map(\.payload) == [.markdown("Before\n")])
}

@Test func crlfAndMixedLinesPreservePayloadBytesAndPartIdentity() {
    let catalogs: [PresentationReference] = [.init("original")]
    let reactProgram = "root = Stack([]);\r\n\r\n"
    let nativeProgram = "root = Stack([TextContent(\"א e\u{301} 👩🏽‍💻\")]);\r\n"
    let cases = [
        ("Before.\r\n```openui-lang renderTarget=react\r\n" + reactProgram +
         "```\r\nBetween.\r\n```openui-lang renderTarget=swiftui\r\n" + nativeProgram +
         "```\r\nAfter.\r\n", "Between.\r\n"),
        ("Before.\r\n```openui-lang renderTarget=react\n" + reactProgram +
         "```\r\nBetween.\n```openui-lang renderTarget=swiftui\r\n" + nativeProgram +
         "```\nAfter.\r\n", "Between.\n")
    ]
    for (text, between) in cases {
        let parts = OpenUIInlineParts.split(text, identity: message, catalogs: catalogs, isStreaming: false)
        let expected: [MessageRichPart.Payload] = [
            .markdown("Before.\r\n"), .openUI(program: reactProgram, target: .react),
            .markdown(between), .openUI(program: nativeProgram, target: .swiftui),
            .markdown("After.\r\n")
        ]
        #expect(parts.map(\.payload) == expected)
        #expect(parts.map(\.streamOrder) == [0, 1, 2, 3, 4])
        #expect(parts.map(\.id) == (0..<5).map { "\(message.messageID.uuidString.lowercased())/part-\($0)" })
        #expect(parts.allSatisfy { $0.identity == message && $0.catalogVersions == catalogs && $0.isComplete })
        for (part, payload) in zip(parts, expected) {
            switch (part.payload, payload) {
            case let (.markdown(actual), .markdown(wanted)):
                #expect(actual.utf8.elementsEqual(wanted.utf8))
            case let (.openUI(actual, actualTarget), .openUI(wanted, wantedTarget)):
                #expect(actualTarget == wantedTarget)
                #expect(actual.utf8.elementsEqual(wanted.utf8))
            default:
                Issue.record("CRLF framing changed the expected payload kind")
            }
        }
    }
}

@Test func crlfOrdinaryFencesAndBareCarriageReturnsRemainMarkdown() {
    let examples = [
        "````markdown\r\n```openui-lang renderTarget=swiftui\r\nroot = Stack([]);\r\n```\r\n````\r\n",
        "~~~markdown\r\n```openui-lang renderTarget=react\r\nroot = Stack([]);\r\n```\r\n~~~\r\n",
        "Before\rafter",
        "\r\n\r\n"
    ]
    for text in examples {
        let parts = OpenUIInlineParts.split(text, identity: message, catalogs: [], isStreaming: false)
        #expect(parts.map(\.payload) == [.markdown(text)])
        if let first = parts.first, case .markdown(let actual) = first.payload {
            #expect(actual.utf8.elementsEqual(text.utf8))
        } else {
            Issue.record("Ordinary content must remain one Markdown part")
        }
    }
    #expect(OpenUIInlineParts.split("", identity: message, catalogs: [], isStreaming: false).isEmpty)
}

@Test func crlfStreamingKeepsPartialHeadersAndClosingFencesOutOfPrograms() {
    let before = "Before.\r\n"
    let header = before + "```openui-lang renderTarget=swiftui\r\n"
    let program = "root = Stack([TextContent(\"Hi\")]);\r\n"
    for fragment in ["```openui-lang renderTarget=swi", "```openui-lang renderTarget=swiftui\r"] {
        let partial = OpenUIInlineParts.split(before + fragment, identity: message, catalogs: [], isStreaming: true)
        #expect(partial.map(\.payload) == [.markdown(before)])
    }
    let first = OpenUIInlineParts.split(header + "root = Sta", identity: message, catalogs: [], isStreaming: true)
    let growing = OpenUIInlineParts.split(header + program, identity: message, catalogs: [], isStreaming: true)
    #expect(first.map(\.payload) == [.markdown(before), .openUI(program: "root = Sta", target: .swiftui)])
    #expect(growing.map(\.payload) == [.markdown(before), .openUI(program: program, target: .swiftui)])
    guard first.count == 2, growing.count == 2 else { return }
    #expect(first[0].isComplete && growing[0].isComplete)
    #expect(!first[1].isComplete && !growing[1].isComplete)
    #expect(first.map(\.id) == growing.map(\.id))
    #expect(OpenUIStreamContinuity.retainsRenderer(from: first[1], to: growing[1]))
    for fragment in ["\u{60}", "\u{60}\u{60}", "```", "```\r"] {
        let pending = OpenUIInlineParts.split(header + program + fragment, identity: message, catalogs: [], isStreaming: true)
        #expect(pending.map(\.payload) == growing.map(\.payload))
        #expect(pending.map(\.id) == growing.map(\.id))
        guard pending.count == 2 else { continue }
        #expect(!pending[1].isComplete)
        #expect(OpenUIStreamContinuity.retainsRenderer(from: growing[1], to: pending[1]))
        if case .openUI(let actual, _) = pending[1].payload {
            #expect(actual.utf8.elementsEqual(program.utf8))
        }
    }
    let complete = OpenUIInlineParts.split(header + program + "```\r\nAfter.", identity: message, catalogs: [], isStreaming: false)
    #expect(complete.map(\.payload) == [.markdown(before), .openUI(program: program, target: .swiftui), .markdown("After.")])
    guard complete.count == 3 else { return }
    #expect(Array(complete.prefix(2).map(\.id)) == growing.map(\.id))
    #expect(complete.allSatisfy { $0.isComplete })
    #expect(OpenUIStreamContinuity.retainsRenderer(from: growing[1], to: complete[1]))
}
