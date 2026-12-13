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
            Image(systemName: "checkmark")
                .foregroundStyle(appearance.resolvedComposerControlAccent(hostAccent: host.accent))
                .opacity(isCopied ? 1 : 0)
        }
        .animation(allowsAnimation && !reduceMotion && motion.isAnimated && scenePhase == .active
                   ? .easeInOut(duration: 0.18) : nil, value: isCopied)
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
    public let quote: HanlinMessageQuote
    public let onOpen: (() -> Void)?
    public let onRemove: (() -> Void)?
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var host
    @Environment(\.layoutDirection) private var direction

    public init(quote: HanlinMessageQuote, onOpen: (() -> Void)? = nil,
                onRemove: (() -> Void)? = nil) {
        self.quote = quote; self.onOpen = onOpen; self.onRemove = onRemove
    }

    private var accent: Color { appearance.resolvedComposerControlAccent(hostAccent: host.accent) }
    private var excerpt: some View {
        Text(quote.text)
            .font(.subheadline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .lineLimit(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, HanlinMessageDirection.isRightToLeft(
                quote.text, fallback: direction == .rightToLeft) ? .rightToLeft : .leftToRight)
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5).fill(accent)
                .frame(width: 3)
                .accessibilityHidden(true)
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
        .padding(8)
        .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-quote")
    }
}
#endif
