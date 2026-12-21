import HanlinLocalization
import HanlinPresentationKit
import SwiftUI

@MainActor
struct HanlinToolPermissionsView: View {
    @State private var grants: [HanlinToolApprovalStore.Grant] = []
    @State private var saveFailed = false

    var body: some View {
        Form {
            Section {
                if grants.isEmpty {
                    HanlinEmptyStateView(
                        title: String(localized: "No remembered tool permissions", bundle: HanlinLocalization.bundle),
                        description: String(localized: "Sensitive tools will ask before their first use.", bundle: HanlinLocalization.bundle),
                        symbol: "hand.raised.fill",
                        palette: .cobalt
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("hanlin-tool-permissions-empty")
                } else {
                    ForEach(grants) { grant in
                        HStack(spacing: 12) {
                            HanlinLivelyIconBadge(symbol: "checkmark.shield.fill", palette: .cobalt, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(grant.toolTitle)
                                    .font(HanlinTypography.body.weight(.medium))
                                Text(grant.createdAt, style: .date)
                                    .font(HanlinTypography.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                saveFailed = !HanlinToolApprovalStore.shared.revoke(id: grant.id)
                                reload()
                            } label: {
                                Label(String(localized: "Revoke permission", bundle: HanlinLocalization.bundle), systemImage: "minus.circle.fill")
                                    .labelStyle(.iconOnly)
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                            .accessibilityLabel(String(format: String(localized: "Revoke permission for %@", bundle: HanlinLocalization.bundle), grant.toolTitle))
                        }
                    }
                }
            } footer: {
                Text(String(localized: "Remembered permissions apply across your conversations on this device. System permissions remain controlled in Settings.", bundle: HanlinLocalization.bundle))
            }

            if !grants.isEmpty {
                Section {
                    Button(role: .destructive) {
                        saveFailed = !HanlinToolApprovalStore.shared.revokeAll()
                        reload()
                    } label: {
                        Label(String(localized: "Revoke all tool permissions", bundle: HanlinLocalization.bundle), systemImage: "trash")
                    }
                    .accessibilityIdentifier("hanlin-tool-permissions-revoke-all")
                }
            }

            if saveFailed {
                Section {
                    Label(
                        String(localized: "The permission change could not be saved. Please try again.", bundle: HanlinLocalization.bundle),
                        systemImage: "exclamationmark.circle.fill"
                    )
                    .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .hanlinReadableSettingsLayout()
        .accessibilityIdentifier("hanlin-tool-permissions-list")
        .navigationTitle(String(localized: "Tool permissions", bundle: HanlinLocalization.bundle))
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in reload() }
    }

    private func reload() { grants = HanlinToolApprovalStore.shared.grants }
}
