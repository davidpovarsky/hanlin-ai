#if canImport(UIKit)
import SwiftUI
import HanlinLocalization
import HanlinPresentationKit
import SwiftStreamingMarkdown

public enum HanlinQuoteCopyStrings {
    public static var quote: String { String(localized: "Quote", table: "MessageQuotes", bundle: HanlinLocalization.bundle) }
    public static var copy: String { String(localized: "Copy", table: "MessageQuotes", bundle: HanlinLocalization.bundle) }
    public static var copied: String { String(localized: "Copied", table: "MessageQuotes", bundle: HanlinLocalization.bundle) }
    public static var remove: String { String(localized: "Remove quote", table: "MessageQuotes", bundle: HanlinLocalization.bundle) }
    public static var source: String { String(localized: "Go to quoted message", table: "MessageQuotes", bundle: HanlinLocalization.bundle) }
}

/// Stable frame, neutral icon and only the success check inherits the host accent.
public struct HanlinCopyFeedbackGlyph: View {
    public let isCopied: Bool
    public let allowsAnimation: Bool
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var host
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chatMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase

    public init(isCopied: Bool, allowsAnimation: Bool = true) {
        self.isCopied = isCopied
        self.allowsAnimation = allowsAnimation
    }

    public var body: some View {
        ZStack {
            Image(systemName: "square.on.square")
                .foregroundStyle(.secondary)
                .opacity(isCopied ? 0 : 1)
            let tint = appearance.resolvedComposerControlAccent(hostAccent: host.accent)
            Circle().fill(tint.opacity(0.13))
                .frame(width: 24, height: 24)
                .opacity(isCopied ? 1 : 0)
                .scaleEffect(isCopied || reduceMotion ? 1 : 0.75)
            Path { path in
                path.move(to: CGPoint(x: 1, y: 7))
                path.addLine(to: CGPoint(x: 5.2, y: 11.2))
                path.addLine(to: CGPoint(x: 14, y: 2))
            }
            .trim(from: 0, to: isCopied ? 1 : 0)
            .stroke(tint, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
            .frame(width: 15, height: 14)
        }
        .animation(allowsAnimation && !reduceMotion && motion.isAnimated && scenePhase == .active
                   ? .easeInOut(duration: isCopied ? 0.31 : 0.16) : nil, value: isCopied)
        .accessibilityHidden(true)
    }
}

public extension HanlinMessageQuote {
    init?(conversationID: UUID, messageID: UUID, selection: MarkdownTextSelection, sourcePartID: String? = nil) {
        self.init(conversationID: conversationID, messageID: messageID,
                  text: selection.text, sourceBlockID: selection.sourceBlockID, sourcePartID: sourcePartID,
                  renderedText: selection.renderedText, range: selection.range)
    }

    var selectionHighlight: MarkdownSelectionHighlight? {
        guard hasExactRenderedRange, let sourceBlockID, let renderedText, let range else { return nil }
        return .init(sourceBlockID: sourceBlockID, renderedText: renderedText, range: range)
    }
}

/// Used in both composer and sent messages. No visible label/title.
public struct HanlinMessageQuoteView: View {
    private let ink: Color?
    public let quote: HanlinMessageQuote
    public let onOpen: (() -> Void)?
    public let onRemove: (() -> Void)?
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var host
    @Environment(\.layoutDirection) private var direction

    public init(quote: HanlinMessageQuote, ink: Color? = nil, onOpen: (() -> Void)? = nil,
                onRemove: (() -> Void)? = nil) {
        self.ink = ink; self.quote = quote; self.onOpen = onOpen; self.onRemove = onRemove
    }

    private var accent: Color { appearance.resolvedComposerControlAccent(hostAccent: host.accent) }
    private var excerpt: some View {
        Text(quote.text)
            .font(.subheadline)
            .foregroundStyle(ink ?? .primary)
            .multilineTextAlignment(.leading)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if let onOpen {
                Button(action: onOpen) { excerpt.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityHint(HanlinQuoteCopyStrings.source)
                    .accessibilityIdentifier("hanlin-quote-source")
            } else { excerpt }
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HanlinQuoteCopyStrings.remove)
                .accessibilityIdentifier("hanlin-quote-remove")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, onRemove == nil ? 10 : 2)
        .padding(.vertical, 6)
        .overlay(alignment: .leading) {
            Capsule().fill(ink ?? accent).frame(width: 3).padding(.vertical, 6)
                .allowsHitTesting(false)
        }
        .background((ink ?? accent).opacity(ink == nil ? 0.09 : 0.16),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .environment(\.layoutDirection, HanlinMessageDirection.isRightToLeft(
            quote.text, fallback: direction == .rightToLeft) ? .rightToLeft : .leftToRight)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-quote")
    }
}

/// Reports the actual laid-out cards, including Dynamic Type and line wrapping.
/// Excess quotes scroll inside the composer without moving the send controls.
public struct HanlinDraftQuotes: View {
    private let quotes: [HanlinMessageQuote]
    private let onOpen: (HanlinMessageQuote) -> Void
    private let onRemove: (UUID) -> Void
    @Binding private var height: CGFloat

    public init(quotes: [HanlinMessageQuote], height: Binding<CGFloat>,
                onOpen: @escaping (HanlinMessageQuote) -> Void, onRemove: @escaping (UUID) -> Void) {
        self.quotes = quotes
        self._height = height
        self.onOpen = onOpen
        self.onRemove = onRemove
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 5) {
                ForEach(quotes) { quote in
                    HanlinMessageQuoteView(quote: quote, onOpen: { onOpen(quote) },
                                           onRemove: { onRemove(quote.id) })
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { value in
                if value.isFinite && value > 0 { height = min(152, value) }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: height)
    }
}
#endif
