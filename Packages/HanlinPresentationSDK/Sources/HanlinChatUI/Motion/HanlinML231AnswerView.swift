#if canImport(UIKit)
import SwiftUI
import UIKit

// Tommy Purcell Motion Lab: ThinkingDotOrb, MIT.
// Exact source revision 66f36378724c093793b7534e2c01aea272f5dc22.
// License notice is retained in ML231DotOrb.swift.
// The original Flow and Text modifiers are the presentation, not an imitation
// made from image layers. Host adaptations: live append timestamps, native
// font/color attributes, and a physically mirrored RTL flow for RTL prose.

/// The upstream Flow algorithm, with explicit RTL placement. The host forces
/// this layout's coordinate system to LTR so UIKit/SwiftUI cannot double-mirror
/// the physical positions. Words are never reversed internally.
struct HanlinML231Flow: Layout {
    var spacing: CGFloat = 5
    var lineSpacing: CGFloat = 6
    var rightToLeft: Bool = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(subviews, width: proposal.width ?? 300).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = layout(subviews, width: bounds.width)
        for (i, o) in r.offsets.enumerated() {
            let x = rightToLeft ? bounds.maxX - o.x - subviews[i].sizeThatFits(.unspecified).width : bounds.minX + o.x
            subviews[i].place(at: CGPoint(x: x, y: bounds.minY + o.y), proposal: .unspecified)
        }
    }

    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, offsets: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0, out: [CGPoint] = [], maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width && x > 0 { x = 0; y += lineH + lineSpacing; lineH = 0 }
            out.append(CGPoint(x: x, y: y)); x += sz.width + spacing; lineH = max(lineH, sz.height); maxX = max(maxX, x)
        }
        // RTL needs the proposed width to keep its right edge fixed as words
        // arrive. LTR retains the exact upstream intrinsic-width algorithm.
        return (CGSize(width: rightToLeft ? width : maxX, height: y + lineH), out)
    }
}

/// A presentation-only word with its original parsed font and color.
struct HanlinML231Word: Equatable {
    let s: String
    let font: UIFont
    let color: UIColor

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.s == rhs.s && lhs.font == rhs.font && lhs.color == rhs.color
    }
}

/// Pure, deterministic append scheduler. Source order is preserved. A partial
/// final word keeps its original clock while the provider finishes that word.
struct HanlinML231RevealState {
    struct Entry: Equatable {
        var word: HanlinML231Word
        var start: Date
    }
    private(set) var entries: [Entry] = []
    static let stagger = 0.075
    static let duration = 0.4

    mutating func update(_ words: [HanlinML231Word], at now: Date) {
        var common = 0
        while common < min(entries.count, words.count), entries[common].word == words[common] {
            common += 1
        }
        // Preserve a growing partial tail (character and burst streaming).
        if common < entries.count, common < words.count,
           common == entries.count - 1,
           words[common].s.hasPrefix(entries[common].word.s) {
            entries[common].word = words[common]
            common += 1
        }
        if common < entries.count {
            // Speculative Markdown rewrites may replace old prose. Do not
            // replay the existing prefix or animate already received words.
            let priorCount = entries.count
            let retained = Array(entries.prefix(common))
            let settled = words.dropFirst(common).prefix(max(0, priorCount - common)).map {
                Entry(word: $0, start: now.addingTimeInterval(-Self.duration))
            }
            entries = retained + settled
        }
        for word in words.dropFirst(entries.count) {
            let start = max(now, entries.last?.start.addingTimeInterval(Self.stagger) ?? now)
            entries.append(Entry(word: word, start: start))
        }
    }

    mutating func shift(by interval: TimeInterval) {
        for index in entries.indices { entries[index].start = entries[index].start.addingTimeInterval(interval) }
    }

    func progress(for index: Int, at date: Date) -> Double {
        ml231Smooth(date.timeIntervalSince(entries[index].start) / Self.duration)
    }

    func isSettled(at now: Date) -> Bool {
        guard let last = entries.last else { return true }
        return now.timeIntervalSince(last.start) >= Self.duration
    }
}

/// The original AnswerView's exact frame expression. Kept separate from
/// live delivery so a reference frame can be compared with upstream.
struct HanlinML231AnswerFrame: View {
    let reveal: HanlinML231RevealState
    let date: Date
    let rightToLeft: Bool

    var body: some View {
        HanlinML231Flow(spacing: 5, lineSpacing: 6, rightToLeft: rightToLeft) {
            ForEach(reveal.entries.indices, id: \.self) { wi in
                let w = reveal.entries[wi].word
                let p = reveal.progress(for: wi, at: date)
                Text(w.s)
                    .font(Font(w.font))
                    .foregroundStyle(Color(uiColor: w.color))
                    .opacity(p).blur(radius: (1 - p) * 3).offset(y: (1 - p) * 9)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Only the original ML-231 effect; never rasterizes a glyph or runs TextKit
/// animation layers. Rich/ambiguous paragraphs are returned to the canonical
/// Markdown renderer by the host.
struct HanlinML231AnswerView: View {
    let words: [HanlinML231Word]
    let rightToLeft: Bool
    let isAnimating: Bool
    @State private var reveal: HanlinML231RevealState
    @State private var settled = false
    @State private var pausedAt: Date?

    init(words: [HanlinML231Word], rightToLeft: Bool, isAnimating: Bool = true) {
        self.words = words
        self.rightToLeft = rightToLeft
        self.isAnimating = isAnimating
        let now = Date()
        var initial = HanlinML231RevealState()
        initial.update(words, at: now)
        _reveal = State(initialValue: initial)
        _pausedAt = State(initialValue: isAnimating ? nil : now)
    }

    var body: some View {
        TimelineView(.animation(paused: settled || !isAnimating)) { context in
            let t = pausedAt ?? context.date
            HanlinML231AnswerFrame(reveal: reveal, date: t, rightToLeft: rightToLeft)
                .onChange(of: reveal.isSettled(at: t)) { _, done in
                    if done { settled = true }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.map(\.s).joined(separator: " "))
        .accessibilityIdentifier("hanlin-ml231-original-answer")
        #if targetEnvironment(simulator)
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-LabML231AutoRun") {
                print("ML231_ORIGINAL_MOUNT rtl=\(rightToLeft) words=\(words.count)")
            }
        }
        #endif
        .onChange(of: words) { _, next in
            reveal.update(next, at: pausedAt ?? .now)
            settled = false
        }
        .onChange(of: isAnimating) { _, active in
            let now = Date()
            if active {
                if let pausedAt { reveal.shift(by: max(0, now.timeIntervalSince(pausedAt))) }
                pausedAt = nil
            } else { pausedAt = now }
        }
        // The original timeline defines all motion. Never implicitly animate
        // layout, word insertion, direction changes, or the parent bubble.
        .transaction { $0.animation = nil }
    }
}

/// Eligibility is based on the real parsed paragraph, not a second Markdown
/// parser. A paragraph with links, inline code, attachments, authored spacing
/// or mixed strong directions remains native and fully interactive.
enum HanlinML231Paragraph {
    private static let left = try? NSRegularExpression(pattern: #"\p{Bidi_Class=L}"#)
    private static let right = try? NSRegularExpression(pattern: #"[\p{Bidi_Class=R}\p{Bidi_Class=AL}]"#)

    /// Content direction only for an unambiguous single-script paragraph.
    static func uniformDirection(in text: String) -> LayoutDirection? {
        let range = NSRange(location: 0, length: (text as NSString).length)
        let hasLTR = left?.firstMatch(in: text, range: range) != nil
        let hasRTL = right?.firstMatch(in: text, range: range) != nil
        guard hasLTR != hasRTL else { return nil }
        return hasRTL ? .rightToLeft : .leftToRight
    }

    static func words(in content: NSAttributedString) -> (words: [HanlinML231Word], rtl: Bool)? {
        let text = content.string
        guard !text.isEmpty, !text.contains("\n"), !text.contains("\r"), !text.contains("\t"),
              !text.contains("\u{FFFC}"), !text.contains("  ") else { return nil }
        let full = NSRange(location: 0, length: content.length)
        let hasLTR = left?.firstMatch(in: text, range: full) != nil
        let hasRTL = right?.firstMatch(in: text, range: full) != nil
        guard !(hasLTR && hasRTL), hasLTR || hasRTL else { return nil }
        var eligible = true
        content.enumerateAttributes(in: full) { attrs, _, stop in
            if attrs[.attachment] != nil || attrs[.link] != nil ||
                attrs[.backgroundColor] != nil || attrs[.underlineStyle] != nil ||
                attrs[.strikethroughStyle] != nil || attrs[.baselineOffset] != nil ||
                attrs[.writingDirection] != nil ||
                (attrs[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitMonoSpace) == true {
                eligible = false; stop.pointee = true
            }
            if let style = attrs[.paragraphStyle] as? NSParagraphStyle,
               style.headIndent != 0 || style.firstLineHeadIndent != 0 || style.tailIndent != 0 ||
               style.alignment == .center || style.alignment == .justified {
                eligible = false; stop.pointee = true
            }
        }
        guard eligible else { return nil }
        var words: [HanlinML231Word] = []
        let ns = text as NSString
        let regex = try? NSRegularExpression(pattern: #"\S+"#)
        for match in regex?.matches(in: text, range: full) ?? [] {
            let a = content.attributes(at: match.range.location, effectiveRange: nil)
            let font = a[.font] as? UIFont ?? UIFont.systemFont(ofSize: 19)
            let color = a[.foregroundColor] as? UIColor ?? .label
            // Never flatten a word containing several styled spans.
            var uniform = true
            content.enumerateAttributes(in: match.range) { attrs, _, stop in
                let otherFont = attrs[.font] as? UIFont ?? UIFont.systemFont(ofSize: 19)
                let otherColor = attrs[.foregroundColor] as? UIColor ?? .label
                if otherFont != font || otherColor != color {
                    uniform = false; stop.pointee = true
                }
            }
            guard uniform else { return nil }
            words.append(.init(s: ns.substring(with: match.range), font: font, color: color))
        }
        guard !words.isEmpty else { return nil }
        return (words, hasRTL)
    }
}
#endif
