import Foundation
import HanlinPresentationKit
import Testing

@Suite("Exact rendered message quote ranges")
struct HanlinMessageQuoteTests {
    private let conversation = UUID()
    private let message = UUID()

    @Test func duplicateRTLSelectionsKeepTheSelectedEmojiOccurrenceThroughPersistence() throws {
        let selected = "שלום 👩🏽‍💻"
        let rendered = "התחלה \(selected) ואז \(selected) סוף"
        let source = rendered as NSString
        let firstRange = source.range(of: selected)
        let secondRange = source.range(of: selected, options: .backwards)
        let first = try #require(quote(selected, in: rendered, range: firstRange))
        let second = try #require(quote(selected, in: rendered, range: secondRange))
        let restored = try JSONDecoder().decode(HanlinMessageQuote.self, from: JSONEncoder().encode(second))

        #expect(firstRange != secondRange)
        #expect(restored.range == secondRange)
        #expect(restored.hasExactRenderedRange)
        #expect(second.sameSelection(as: restored))
        #expect(!first.sameSelection(as: restored))
        #expect(quote(selected, in: rendered,
                      range: NSRange(location: secondRange.location, length: secondRange.length - 1)) == nil)
    }

    @Test func legacyQuoteWithAValidButUnrelatedRangeDoesNotClaimAnExactAnchor() throws {
        let rendered = "שלום 👩🏽‍💻 עולם"
        let wrongRange = (rendered as NSString).range(of: "עולם")
        let legacy = try #require(quote("שלום", in: rendered, range: wrongRange))
        let restored = try JSONDecoder().decode(HanlinMessageQuote.self, from: JSONEncoder().encode(legacy))

        #expect(restored.text == "שלום")
        #expect(restored.range == wrongRange)
        #expect(!restored.hasExactRenderedRange)
    }

    @Test func canonicalEquivalenceCannotSubstituteForAnExactUTF16Snapshot() throws {
        let selected = "👩🏽‍💻"
        let composed = "שלום \(selected) café"
        let decomposed = "שלום \(selected) cafe\u{301}"
        let range = (composed as NSString).range(of: selected)
        let original = try #require(quote(selected, in: composed, range: range))
        let rerendered = try #require(quote(selected, in: decomposed, range: range))
        let composedAccent = (composed as NSString).range(of: "é")
        let normalizedExcerpt = try #require(quote("e\u{301}", in: composed, range: composedAccent))

        #expect(composed == decomposed)
        #expect(original.hasExactRenderedRange && rerendered.hasExactRenderedRange)
        #expect(!original.sameSelection(as: rerendered))
        #expect(!normalizedExcerpt.hasExactRenderedRange)
    }

    @Test func expandedAttachmentKeepsItsQuoteTextWithoutClaimingAnExactLiteralRange() throws {
        let rendered = "מקור \u{FFFC}"
        let expanded = "מקור Citation title"
        let attachmentQuote = try #require(
            quote(expanded, in: rendered, range: NSRange(location: 0, length: rendered.utf16.count))
        )

        #expect(attachmentQuote.text == expanded)
        #expect(!attachmentQuote.hasExactRenderedRange)
        #expect(HanlinMessageQuote.contextualizedPrompt("Explain", quotes: [attachmentQuote],
                                                         conversationID: conversation).contains(expanded))
    }

    private func quote(_ text: String, in rendered: String, range: NSRange) -> HanlinMessageQuote? {
        HanlinMessageQuote(conversationID: conversation, messageID: message, text: text,
                           sourceBlockID: "reply:paragraph:1", renderedText: rendered, range: range)
    }
}
