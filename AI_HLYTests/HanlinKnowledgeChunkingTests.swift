import Foundation
import Testing

#if !HANLIN_KNOWLEDGE_CHUNKING_COMPONENT
@testable import AI_Hanlin
#endif

@Suite("Knowledge chunk preparation")
struct HanlinKnowledgeChunkingTests {
    struct OverlapCase: Sendable {
        let first: Int
        let retained: Int
        let next: Int
    }

    @Test(arguments: [1, 999, 1000, 1001, 4096])
    func oneCompleteLineIsPreservedAcrossTheOriginalTarget(length: Int) {
        let line = String(repeating: "a", count: length)
        #expect(HanlinKnowledgeChunking.chunks(from: line) == [line])
    }

    @Test
    func successiveOversizedLinesDoNotLoseTheFollowingLine() {
        let first = String(repeating: "a", count: 1200)
        let second = String(repeating: "b", count: 1300)
        let tail = "last line"
        let source = [first, second, tail].joined(separator: "\n")
        #expect(HanlinKnowledgeChunking.chunks(from: source) == [first, second, tail])
    }

    @Test
    func blockingWholeLineOverlapMakesProgress() {
        let first = String(repeating: "a", count: 700)
        let second = String(repeating: "b", count: 400)
        #expect(HanlinKnowledgeChunking.chunks(from: first + "\n" + second) == [first, second])
    }

    @Test
    func blankOverlapDoesNotPreventProgressOrCreateAnEmptyChunk() {
        let first = String(repeating: "a", count: 700)
        let second = String(repeating: "b", count: 400)
        #expect(HanlinKnowledgeChunking.chunks(from: first + "\n\n" + second) == [first, second])
    }

    @Test(arguments: [
        OverlapCase(first: 600, retained: 250, next: 300),
        OverlapCase(first: 700, retained: 199, next: 400)
    ])
    func fittingOriginalOverlapIsKept(example: OverlapCase) {
        let first = String(repeating: "a", count: example.first)
        let retained = String(repeating: "b", count: example.retained)
        let next = String(repeating: "c", count: example.next)
        let source = [first, retained, next].joined(separator: "\n")
        #expect(HanlinKnowledgeChunking.chunks(from: source) == [
            first + "\n" + retained,
            retained + "\n" + next
        ])
    }

    @Test
    func originalHeadingContextAndHeadingOnlyFilteringAreKept() {
        let source = "# Title\n## Section\nFirst paragraph\n### Detail\nSecond paragraph"
        #expect(HanlinKnowledgeChunking.chunks(from: source) == [
            "# Title\n## Section\nFirst paragraph",
            "# Title\n## Section\n### Detail\nSecond paragraph"
        ])
    }

    @Test
    func oversizedBodyKeepsItsRTLHeadingContextInEachChunk() {
        let headers = "# כותרת\n## פרק"
        let body = String(repeating: "א", count: 1001)
        let tail = "פסקה אחרונה"
        let chunks = HanlinKnowledgeChunking.chunks(from: headers + "\n" + body + "\n" + tail)
        #expect(chunks == [headers + "\n" + body, headers + "\n" + tail])
    }

    @Test(arguments: ["", " \n\t \r\n "])
    func emptyOrWhitespaceOnlyContentKeepsTheOriginalEmptyResult(source: String) {
        #expect(HanlinKnowledgeChunking.chunks(from: source).isEmpty)
    }

    @Test
    func originalTrimmingAndInternalBlankLinesAreKept() {
        let source = " \n  alpha  \n\n beta \t\n "
        #expect(HanlinKnowledgeChunking.chunks(from: source) == ["alpha\n\nbeta"])
    }

    @Test
    func shortHeadingOnlyContentKeepsTheOriginalOutput() {
        #expect(HanlinKnowledgeChunking.chunks(from: "# Title\n## Section") == [
            "# Title",
            "# Title\n## Section"
        ])
    }

    @Test(arguments: ["עברית", "🙂", "e\u{301}"])
    func oversizedUnicodeLinesKeepTheirExactBytes(token: String) throws {
        let line = String(repeating: token, count: 1100)
        let chunks = HanlinKnowledgeChunking.chunks(from: line)
        #expect(chunks.count == 1)
        let actual = try #require(chunks.first)
        #expect(Array(actual.utf8) == Array(line.utf8))
    }
}
