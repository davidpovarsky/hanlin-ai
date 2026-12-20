#if canImport(UIKit)
import SwiftUI
import Foundation
import UIKit
import HanlinLocalization
import HanlinPresentationKit

/// Resolve the paragraph base once from the message, rather than from
/// the surrounding application's language. Unicode first-strong direction
/// ignores neutral punctuation, emoji and digits; neutral-only prompts
/// inherit the host direction. Mixed-script text keeps native bidi shaping.
public enum HanlinMessageDirection {
    private static let strong = try? NSRegularExpression(pattern: #"[\p{Bidi_Class=L}\p{Bidi_Class=R}\p{Bidi_Class=AL}]"#)
    private static let rtl = try? NSRegularExpression(pattern: #"[\p{Bidi_Class=R}\p{Bidi_Class=AL}]"#)

    public static func isRightToLeft(_ text: String, fallback: Bool) -> Bool {
        let full = NSRange(location: 0, length: text.utf16.count)
        guard let first = strong?.firstMatch(in: text, range: full) else { return fallback }
        return rtl?.firstMatch(in: text, range: first.range) != nil
    }
}

/// The exact text layout shared by the sent message and the moving
/// content. The flight scales the already-laid-out text rather than
/// proposing a different wrapping width on every animation sample.
struct HanlinUserMessageText: View {
    let text: String
    let rightToLeft: Bool
    @Environment(\.hanlinChatAppearance) private var appearance

    var body: some View {
        Text(text)
            .font(appearance.bodyFont ?? .body)
            .lineLimit(nil)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
    }
}

/// Original Hanlin user-message chrome. The host supplies only its original
/// context-menu actions and measured transcript width; layout, shape and motion
/// are owned here by the same component used in Hanlin's ChatBubbleView.
public struct HanlinUserMessageBubble<Menu: View>: View {
    public let text: String
    public let containerWidth: CGFloat
    public let temporaryRecord: Bool
    private let quotes: [HanlinMessageQuote]
    private let onOpenQuote: ((HanlinMessageQuote) -> Void)?
    private let menu: Menu
    private let physicalRight: Bool
    private let sendFrameKey: String?
    private let sendFrameStore: HanlinSendFrameStore?
    @Environment(\.layoutDirection) private var direction
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(text: String, containerWidth: CGFloat, temporaryRecord: Bool = false,
                physicalRight: Bool = false, quotes: [HanlinMessageQuote] = [],
                onOpenQuote: ((HanlinMessageQuote) -> Void)? = nil, sendFrameKey: String? = nil, sendFrameStore: HanlinSendFrameStore? = nil, @ViewBuilder contextMenu: () -> Menu) {
        self.quotes = quotes; self.onOpenQuote = onOpenQuote
        self.text = text; self.containerWidth = containerWidth
        self.temporaryRecord = temporaryRecord; self.physicalRight = physicalRight; menu = contextMenu()
        self.sendFrameKey = sendFrameKey; self.sendFrameStore = sendFrameStore
    }

    private var messageRTL: Bool {
        HanlinMessageDirection.isRightToLeft(text, fallback: direction == .rightToLeft)
    }
    private var bubbleShape: HanlinMessageCorners {
        HanlinMessageCorners.userMessage(rightToLeft: messageRTL)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(quotes) { quote in
                HanlinMessageQuoteView(quote: quote,
                    ink: temporaryRecord ? (appearance.temporaryMessageForeground ?? Color(.systemBackground))
                        : (appearance.userMessageForeground ?? .white),
                    onOpen: onOpenQuote.map { open in { open(quote) } })
            }
            if !text.isEmpty {
                HanlinUserMessageText(text: text, rightToLeft: messageRTL)
            }
        }
        .padding(10)
        .background(temporaryRecord
            ? (appearance.temporaryMessageBackground ?? .primary)
            : (appearance.userMessageBackground ?? Color.hanlinHLBlue))
        .foregroundColor(temporaryRecord
            ? (appearance.temporaryMessageForeground ?? Color(.systemBackground))
            : (appearance.userMessageForeground ?? .white))
        // Keep the first lift frame, hit area, and accessibility target on
        // the visible bubble before giving it an aligned transcript frame.
        .clipShape(bubbleShape)
        .contentShape([.interaction, .contextMenuPreview], bubbleShape)
        .contextMenu { menu }
        .fixedSize(horizontal: false, vertical: true)
        .hanlinSendFrame(sendFrameKey, store: sendFrameStore)
        .accessibilityElement(children: quotes.isEmpty ? .combine : .contain)
        .accessibilityIdentifier("hanlin-user-bubble")
        .frame(maxWidth: containerWidth * 0.75, alignment: physicalRight && direction == .rightToLeft ? .leading : .trailing)
        .transition(sendFrameKey == nil ? .move(edge: .trailing).combined(with: .opacity) : .identity)
        .animation(.spring(response: 0.5, dampingFraction: 0.7, blendDuration: 0.4), value: text.isEmpty)
    }


}

public extension HanlinUserMessageBubble where Menu == EmptyView {
    init(text: String, containerWidth: CGFloat, temporaryRecord: Bool = false) {
        self.init(text: text, containerWidth: containerWidth, temporaryRecord: temporaryRecord) { EmptyView() }
    }
}

/// Original assistant-message stack, including its accessibility grouping and
/// entrance motion. Actual Markdown, sources, activity and rich payload views
/// remain the caller's canonical components inside the content slot.
public struct HanlinAssistantMessageBubble<Content: View>: View {
    public let isResponding: Bool
    private let content: Content

    public init(isResponding: Bool, @ViewBuilder content: () -> Content) {
        self.isResponding = isResponding; self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-assistant-bubble")
        .transition(.move(edge: .leading).combined(with: .opacity))
        .animation(.spring(response: 0.5, dampingFraction: 0.8, blendDuration: 0.4),
                   value: isResponding)
    }
}

public struct HanlinMessageCorners: Shape {
    public var topLeft: CGFloat = 0
    public var topRight: CGFloat = 0
    public var bottomLeft: CGFloat = 0
    public var bottomRight: CGFloat = 0
    private var fixedDirection: Bool

    public nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior {
        fixedDirection ? .fixed : .mirrors
    }

    public init(topLeft: CGFloat = 0, topRight: CGFloat = 0,
                bottomLeft: CGFloat = 0, bottomRight: CGFloat = 0, fixedDirection: Bool = false) {
        self.topLeft = topLeft; self.topRight = topRight
        self.bottomLeft = bottomLeft; self.bottomRight = bottomRight
        self.fixedDirection = fixedDirection
    }

    /// Shared physical contour for the ordinary bubble and the send flight.
    /// Resolve direction once; an LTR animation canvas cannot mirror it again.
    public nonisolated static func userMessage(rightToLeft: Bool, progress: CGFloat = 1) -> Self {
        let t = min(1, max(0, progress))
        let rounded = 12 + 8 * t
        let small = 12 - 7 * t
        return Self(topLeft: rounded, topRight: rounded,
                    bottomLeft: rightToLeft ? rounded : small,
                    bottomRight: rightToLeft ? small : rounded,
                    fixedDirection: true)
    }

    public func path(in rect: CGRect) -> Path {
        // 限制半径不超过宽高一半
        let tl = min(min(topLeft, rect.width / 2), rect.height / 2)
        let tr = min(min(topRight, rect.width / 2), rect.height / 2)
        let bl = min(min(bottomLeft, rect.width / 2), rect.height / 2)
        let br = min(min(bottomRight, rect.width / 2), rect.height / 2)

        let minX = rect.minX
        let maxX = rect.maxX
        let minY = rect.minY
        let maxY = rect.maxY

        let path = CGMutablePath()
        // 起点放在左上边，偏移 tl，使下段线、弧线自动衔接
        path.move(to: CGPoint(x: minX + tl, y: minY))

        // top edge → top-right corner
        path.addLine(to: CGPoint(x: maxX - tr, y: minY))
        path.addArc(tangent1End: CGPoint(x: maxX, y: minY),
                    tangent2End: CGPoint(x: maxX, y: minY + tr),
                    radius: tr)

        // right edge → bottom-right corner
        path.addLine(to: CGPoint(x: maxX, y: maxY - br))
        path.addArc(tangent1End: CGPoint(x: maxX, y: maxY),
                    tangent2End: CGPoint(x: maxX - br, y: maxY),
                    radius: br)

        // bottom edge → bottom-left corner
        path.addLine(to: CGPoint(x: minX + bl, y: maxY))
        path.addArc(tangent1End: CGPoint(x: minX, y: maxY),
                    tangent2End: CGPoint(x: minX, y: maxY - bl),
                    radius: bl)

        // left edge → back to top-left corner
        path.addLine(to: CGPoint(x: minX, y: minY + tl))
        path.addArc(tangent1End: CGPoint(x: minX, y: minY),
                    tangent2End: CGPoint(x: minX + tl, y: minY),
                    radius: tl)

        path.closeSubpath()

        return Path(path)
    }
}
#endif
