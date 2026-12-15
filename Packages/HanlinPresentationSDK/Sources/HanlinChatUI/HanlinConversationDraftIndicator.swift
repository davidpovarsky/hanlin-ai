import Foundation
import SwiftUI

/// Semantic projection only: the host owns persistence and validates attachments.
public enum HanlinConversationDraftStatus {
    public static func hasContent(text: String?, hasAttachments: Bool = false,
                                  hasQuotes: Bool = false, isTemporary: Bool = false) -> Bool {
        guard !isTemporary else { return false }
        return hasAttachments || hasQuotes
            || !(text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Native noninteractive accessory. The host supplies its localized AX label.
public struct HanlinConversationDraftIndicator: View {
    private let hasDraft: Bool
    private let label: String

    public init(hasDraft: Bool, label: String) {
        self.hasDraft = hasDraft
        self.label = label
    }

    public var body: some View {
        if hasDraft {
            Image(systemName: "pencil")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityIdentifier("hanlin-conversation-draft-indicator")
        }
    }
}
