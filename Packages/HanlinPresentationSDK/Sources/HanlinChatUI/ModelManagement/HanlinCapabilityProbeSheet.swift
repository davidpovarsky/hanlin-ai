import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

public enum HanlinCapabilityProbePhase: Sendable {
    case pending
    case running
    case success
    case failure
}

/// A display snapshot. The host owns the provider operation and its diagnostics.
public struct HanlinCapabilityProbeRow: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let status: HanlinCapabilityProbePhase
    public let message: String?

    public init(id: String, title: String, status: HanlinCapabilityProbePhase, message: String? = nil) {
        self.id = id
        self.title = title
        self.status = status
        self.message = message
    }
}

@MainActor
public struct HanlinCapabilityProbeSheet: View {
    @Environment(\.hanlinHostSurface) private var hostSurface
    private let items: [HanlinCapabilityProbeRow]
    private let onClose: () -> Void

    public init(items: [HanlinCapabilityProbeRow], onClose: @escaping () -> Void) {
        self.items = items
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 16) {
            Text(String(localized: "模型能力自动探测", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.headline)
                .padding(.top, 16)

            ScrollView {
                VStack(spacing: 12) {
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: 12) {
                            statusView(for: item.status)
                                .frame(width: 20, height: 20)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(HanlinTypography.subheadline)
                                if let message = item.message, !message.isEmpty {
                                    Text(message)
                                        .font(HanlinTypography.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .padding(.horizontal)

            Button(String(localized: "完成", bundle: HanlinLocalization.bundle)) {
                onClose()
            }
            .buttonStyle(.borderedProminent)
            .tint(hostSurface.accent ?? .hanlinHLBlue)
            .padding(.bottom, 12)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    @ViewBuilder
    private func statusView(for status: HanlinCapabilityProbePhase) -> some View {
        switch status {
        case .pending:
            Image(systemName: "circle")
                .foregroundColor(.secondary)
                .font(HanlinTypography.fixed(size: 16, weight: .semibold))
        case .running:
            ProgressView()
                .scaleEffect(0.8)
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(HanlinTypography.fixed(size: 16, weight: .semibold))
        case .failure:
            Image(systemName: "xmark.circle.fill")
                .foregroundColor(.red)
                .font(HanlinTypography.fixed(size: 16, weight: .semibold))
        }
    }
}
