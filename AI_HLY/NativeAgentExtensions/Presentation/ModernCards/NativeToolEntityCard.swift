import HanlinLocalization
import SwiftUI

struct NativeToolEntityCard: View {
    let block: NativeUIBlock
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?
    let onViewAll: () -> Void

    var body: some View {
        NativeToolResultCardContainer(
            title: block.title ?? defaultTitle,
            subtitle: block.subtitle,
            systemImage: block.systemImage ?? defaultImage,
            actions: safeActions,
            onLaunchRequest: onLaunchRequest,
            onViewAll: hasMoreContent ? onViewAll : nil
        ) {
            VStack(alignment: .leading, spacing: 10) {
                NativeUIEmbeddedMap(block: block, presentationMode: .compact)
                if let body = block.body, !body.isEmpty {
                    Text(body)
                        .font(HanlinTypography.body)
                        .lineLimit(block.compactLineLimit ?? 4)
                        .textSelection(.enabled)
                }
                NativeUIEmbeddedImage(block: block, presentationMode: .compact)
                if let file = block.file {
                    NativeRetainedFileRow(reference: file, onLaunchRequest: onLaunchRequest)
                }
                if !block.items.isEmpty {
                    NativeUIItemRows(block: block, presentationMode: .compact, onLaunchRequest: onLaunchRequest)
                }
                ForEach(block.keyValues.prefix(4)) { pair in
                    LabeledContent(pair.key) {
                        Text(pair.value)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    .font(HanlinTypography.subheadline)
                }
                if let footnote = block.footnote, !footnote.isEmpty {
                    Text(footnote)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }

    private var safeActions: [NativeUIAction] {
        guard let url = block.url,
              !block.actions.contains(where: { $0.type == .openURL }) else { return block.actions }
        return block.actions + [
            NativeUIAction(
                type: .openURL,
                title: String(localized: "Open", bundle: HanlinLocalization.bundle),
                systemImage: "arrow.up.right.square",
                url: url
            )
        ]
    }

    private var hasMoreContent: Bool {
        (block.allowsExpansion ?? true) && block.hasExpandableContent
    }

    private var defaultTitle: String {
        switch block.type {
        case .source: String(localized: "Source", bundle: HanlinLocalization.bundle)
        case .wikipediaSummary: "Wikipedia"
        case .calculation: String(localized: "Calculation", bundle: HanlinLocalization.bundle)
        default: String(localized: "Result card", bundle: HanlinLocalization.bundle)
        }
    }

    private var defaultImage: String {
        switch block.type {
        case .source: "book.closed"
        case .wikipediaSummary: "globe"
        case .calculation: "function"
        case .keyValueList: "list.bullet.rectangle"
        default: "sparkles"
        }
    }
}
