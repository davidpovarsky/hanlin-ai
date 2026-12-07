#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// A shared row shape keeps the loading and loaded layouts aligned. The
/// original Hanlin shimmer clock is reused; this owns no loading task.
public struct HanlinConversationSummaryRow: View {
    public let title: String
    public let snippet: String
    public let date: String
    public let isLoading: Bool
    public init(title: String, snippet: String, date: String, isLoading: Bool = false) {
        self.title = title; self.snippet = snippet; self.date = date; self.isLoading = isLoading
    }
    public var body: some View {
        HStack(alignment: .center,spacing: 10) {
            if isLoading {
                RoundedRectangle(cornerRadius: 9).fill(.secondary.opacity(0.18)).frame(width: 28,height: 28)
            } else {
                Image(systemName: "bubble.left").font(.system(size: 15))
                    .foregroundStyle(.secondary).frame(width: 28,height: 28)
            }
            VStack(alignment: .leading,spacing: 5) {
                if isLoading {
                    Capsule().fill(.secondary.opacity(0.18)).frame(height: 13)
                    Capsule().fill(.secondary.opacity(0.13)).frame(height: 9)
                        .padding(.trailing,28)
                } else {
                    Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(snippet).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity,alignment: .leading)
            if isLoading {
                Capsule().fill(.secondary.opacity(0.12)).frame(width: 27,height: 8)
            } else {
                Text(date).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
        .accessibilityHidden(isLoading)
    }
}

public struct HanlinConversationLoadingRows: View {
    let count: Int
    let label: String
    public init(count: Int = 5, label: String) { self.count = max(1,min(12,count)); self.label = label }
    public var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<count,id: \.self) { _ in
                HanlinConversationSummaryRow(title: "",snippet: "",date: "",isLoading: true)
            }
        }
        .chatShimmer(isActive: true, colors: [.clear, Color.primary.opacity(0.10), .clear])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier("hanlin-sidebar-loading")
    }
}
#endif
