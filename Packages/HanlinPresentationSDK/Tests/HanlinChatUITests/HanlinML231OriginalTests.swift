#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import HanlinChatUI

@MainActor
final class HanlinML231OriginalTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 10)
    private func word(_ s: String) -> HanlinML231Word {
        .init(s: s, font: .systemFont(ofSize: 19), color: .black)
    }

    func testExactOriginalCurveAndStaggerAndStableAppend() {
        var reveal = HanlinML231RevealState()
        reveal.update([word("Hello"), word("world")], at: start)
        XCTAssertEqual(reveal.entries[1].start.timeIntervalSince(start), 0.075, accuracy: 0.000001)
        for t in stride(from: 0.0, through: 0.65, by: 0.025) {
            for i in 0..<2 {
                let v = min(max((t - 0.075 * Double(i)) / 0.4, 0), 1)
                let expected = v * v * v * (v * (v * 6 - 15) + 10)
                XCTAssertEqual(reveal.progress(for: i, at: start.addingTimeInterval(t)), expected, accuracy: 0.000001)
            }
        }
        let old = reveal.entries.map(\.start)
        reveal.update([word("Hello"), word("world"), word("again")], at: start.addingTimeInterval(0.8))
        XCTAssertEqual(Array(reveal.entries.prefix(2).map(\.start)), old)
        XCTAssertEqual(reveal.progress(for: 0, at: start.addingTimeInterval(0.8)), 1)
        XCTAssertEqual(reveal.progress(for: 2, at: start.addingTimeInterval(0.8)), 0)
    }

    func testPartialWordAndPauseKeepOriginalClock() {
        var reveal = HanlinML231RevealState()
        reveal.update([word("של")], at: start)
        reveal.update([word("שלום"), word("עולם")], at: start.addingTimeInterval(0.1))
        XCTAssertEqual(reveal.entries[0].start, start)
        XCTAssertEqual(reveal.entries[0].word.s, "שלום")
        let p = reveal.progress(for: 0, at: start.addingTimeInterval(0.2))
        reveal.shift(by: 5)
        XCTAssertEqual(reveal.progress(for: 0, at: start.addingTimeInterval(5.2)), p, accuracy: 0.000001)
    }

    func testOffscreenSettlementPreservesPrefixAndOnlyNewWordsAnimate() {
        var reveal = HanlinML231RevealState()
        reveal.update([word("Hello"), word("world")], at: start)
        reveal.settle(at: start.addingTimeInterval(0.05))
        XCTAssertTrue(reveal.isSettled(at: start.addingTimeInterval(0.05)))
        reveal.update([word("Hello"), word("world"), word("again")], at: start.addingTimeInterval(1))
        XCTAssertEqual(reveal.progress(for: 0, at: start.addingTimeInterval(1)), 1)
        XCTAssertEqual(reveal.progress(for: 1, at: start.addingTimeInterval(1)), 1)
        XCTAssertEqual(reveal.progress(for: 2, at: start.addingTimeInterval(1)), 0)
    }

    func testEligibilityUsesTextDirectionAndPreservesRichFallback() throws {
        for (text, rtl) in [("Hello world!", false), ("שלום עולם!", true), ("مرحبا بالعالم", true)] {
            let result = try XCTUnwrap(HanlinML231Paragraph.words(in: NSAttributedString(string: text)))
            XCTAssertEqual(result.rtl, rtl)
            XCTAssertEqual(result.words.map(\.s).joined(separator: " "), text)
        }
        XCTAssertNil(HanlinML231Paragraph.words(in: NSAttributedString(string: "עברית English")))
        XCTAssertNil(HanlinML231Paragraph.words(in: NSAttributedString(string: "link", attributes: [.link: URL(string: "https://example.com")!])))
        XCTAssertNil(HanlinML231Paragraph.words(in: NSAttributedString(string: "inline", attributes: [.font: UIFont.monospacedSystemFont(ofSize: 19, weight: .regular)])))
        XCTAssertNil(HanlinML231Paragraph.words(in: NSAttributedString(string: "line\nline")))
    }

    func testOriginalLTRFrameMatchesUpstreamPixels() throws {
        let words = ["Here's", "a", "chill", "week:", "Bangkok", "for", "2", "days"]
        var reveal = HanlinML231RevealState()
        reveal.update(words.map(word), at: start)
        for time in [0.16, 0.31, 0.53, 1.2] {
            let actual = HanlinML231AnswerFrame(reveal: reveal, date: start.addingTimeInterval(time), rightToLeft: false)
            let expected = UpstreamReferenceFrame(words: words, t: time)
            let a = try render(actual)
            let b = try render(expected)
            XCTAssertEqual(a.width, b.width)
            XCTAssertEqual(a.height, b.height)
            XCTAssertEqual(a.dataProvider?.data as Data?, b.dataProvider?.data as Data?, "Original SwiftUI frame at \(time)s")
        }
    }

    private func render<V: View>(_ view: V) throws -> CGImage {
        let renderer = ImageRenderer(content: view.frame(width: 300, height: 100, alignment: .topLeading).environment(\.layoutDirection, .leftToRight).background(.white))
        renderer.proposedSize = .init(width: 300, height: 100)
        renderer.scale = 2
        return try XCTUnwrap(renderer.cgImage)
    }
}

// Exact independent upstream SwiftUI reference for the LTR flow and effect,
// with only the original sample words injected.
private struct UpstreamReferenceFrame: View {
    let words: [String]
    let t: Double
    var body: some View {
        UpstreamFlow(spacing: 5, lineSpacing: 6) {
            ForEach(words.indices, id: \.self) { wi in
                let v = min(max((t - 0.075 * Double(wi)) / 0.4, 0), 1)
                let p = v * v * v * (v * (v * 6 - 15) + 10)
                Text(words[wi]).font(.system(size: 19, weight: .regular))
                    .foregroundStyle(Color.black)
                    .opacity(p).blur(radius: (1 - p) * 3).offset(y: (1 - p) * 9)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct UpstreamFlow: Layout {
    var spacing: CGFloat = 5, lineSpacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(subviews, width: proposal.width ?? 300).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = layout(subviews, width: bounds.width)
        for (i, o) in r.offsets.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + o.x, y: bounds.minY + o.y), proposal: .unspecified)
        }
    }
    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, offsets: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0, out: [CGPoint] = [], maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width && x > 0 { x = 0; y += lineH + lineSpacing; lineH = 0 }
            out.append(CGPoint(x: x, y: y)); x += sz.width + spacing; lineH = max(lineH, sz.height); maxX = max(maxX, x)
        }
        return (CGSize(width: maxX, height: y + lineH), out)
    }
}
#endif
