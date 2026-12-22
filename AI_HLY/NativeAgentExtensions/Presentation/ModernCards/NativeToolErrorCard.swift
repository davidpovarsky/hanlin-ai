import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

struct NativeToolErrorCard: View {
    let block: NativeUIBlock
    let onLaunchRequest: ((NativeAppLaunchRequest) -> Void)?
    let onViewAll: () -> Void

    var body: some View {
        NativeToolResultCardContainer(
            title: block.title ?? String(localized: "Couldn’t load the source", bundle: HanlinLocalization.bundle),
            subtitle: nil,
            systemImage: block.systemImage ?? "exclamationmark.triangle",
            actions: block.actions,
            onLaunchRequest: onLaunchRequest,
            onViewAll: hasMoreContent ? onViewAll : nil
        ) {
            if let body = block.body, !body.isEmpty {
                Text(body)
                    .font(HanlinTypography.subheadline)
                    .hanlinSecondaryForeground()
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
        }
        .tint(.orange)
        .accessibilityIdentifier("hanlin-native-error-card-" + block.id)
    }

    private var hasMoreContent: Bool {
        // Error cards show only a short body inline; even a single metadata
        // field or nested retained output needs the original expanded renderer.
        block.allowsExpansion == true
            || block.hasExpandableContent
            || !block.keyValues.isEmpty
            || block.subtitle?.isEmpty == false
            || block.footnote?.isEmpty == false
    }
}
