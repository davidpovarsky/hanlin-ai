import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

/// A passage the reader asks about: its text and the name of its source. It stands
/// beside the question in the composer and in the sent message, never inside its text.
public struct HanlinQuotation: Codable, Hashable, Sendable {
    /// Empty when the host has no name for the place.
    public let source: String
    public let text: String

    /// Nil when there is no text to quote.
    public init?(text: String, source: String = "") {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        self.text = text
        self.source = source.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The whole quotation as the model reads it.
    var messageText: String {
        let quoted = text.components(separatedBy: .newlines).map { "> " + $0 }.joined(separator: "\n")
        return source.isEmpty ? quoted : "\(source)\n\n\(quoted)"
    }
}

extension ChatRecords {
    /// The unsent quotation. The row is its only owner, unlike the draft's text, so it
    /// outlives any screen of the chat, and a screen that closes late cannot erase it.
    var quotationDraft: HanlinQuotation? {
        get { quotationDraftData.flatMap { try? JSONDecoder().decode(HanlinQuotation.self, from: $0) } }
        set { quotationDraftData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
}

extension ChatMessages {
    var quotation: HanlinQuotation? {
        quotationData.flatMap { try? JSONDecoder().decode(HanlinQuotation.self, from: $0) }
    }

    /// The quotation and the question, wherever the message leaves the screen as plain text.
    var quotedText: String {
        [quotation?.messageText, text].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

/// One look for both places. With `onRemove` it is in the composer, short and removable.
struct HanlinQuotationView: View {
    let quotation: HanlinQuotation
    /// One line, for a window too low for the whole card. The card was cut through its text there.
    var isCompact = false
    var onRemove: (() -> Void)?
    @State private var isExpanded = false

    private var lineLimit: Int? { onRemove != nil ? 3 : isExpanded ? nil : 8 }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(HanlinHostStyle.accent(or: .hanlinHLBlue))
                .frame(width: 3)
            // In one line both parts share the width, so a long name of a place cannot hide the passage.
            let texts = isCompact ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            texts {
                if !quotation.source.isEmpty {
                    Text(quotation.source)
                        .font(HanlinTypography.footnote.weight(.semibold))
                        .foregroundStyle(HanlinHostStyle.accent(or: .hanlinHLBluefont))
                        .lineLimit(isCompact ? 1 : 2)
                }
                Text(quotation.text)
                    .font(HanlinTypography.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(isCompact ? 1 : lineLimit)
            }
            .accessibilityElement(children: .combine)
            if let onRemove {
                Spacer(minLength: 0)
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(HanlinTypography.body)
                        .hanlinSecondaryForeground()
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                // The touch area is larger than the symbol and must not make the card taller.
                .padding(isCompact ? -13 : -10)
                .accessibilityLabel(Text(HanlinHostedText.string("Remove quotation")))
                .accessibilityIdentifier("hanlin-quotation-remove")
            }
        }
        // Otherwise the bar at the side takes all the height it is offered.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, isCompact ? 6 : 12)
        .background(HanlinHostStyle.accent(or: .hanlinHLBlue).opacity(0.1), in: .rect(cornerRadius: isCompact ? 12 : 16))
        .contentShape(.rect)
        .onTapGesture { if onRemove == nil { withAnimation { isExpanded.toggle() } } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(onRemove == nil ? "hanlin-message-quotation" : "hanlin-composer-quotation")
    }
}
