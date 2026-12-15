import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// A provider catalogue row. The host supplies status and a stable provider ID
/// without exposing its API key to the catalogue.
public struct HanlinProviderSettingsRow: Identifiable {
    public let id: String
    public let displayName: String
    public let iconAssetName: String?
    public let isEditable: Bool
    public let isEnabled: Bool
    public let isToggleEnabled: Bool
    public let isUpdating: Bool

    /// Pass nil for a custom provider to use Hanlin's original default icon.
    public init(
        id: String,
        displayName: String,
        iconAssetName: String?,
        isEditable: Bool,
        isEnabled: Bool,
        isToggleEnabled: Bool,
        isUpdating: Bool
    ) {
        self.id = id
        self.displayName = displayName
        self.iconAssetName = iconAssetName
        self.isEditable = isEditable
        self.isEnabled = isEnabled
        self.isToggleEnabled = isToggleEnabled
        self.isUpdating = isUpdating
    }
}

/// Hanlin's original provider catalogue. The host supplies its ordered rows
/// and handles provider editing, activation and custom provider creation.
@MainActor
public struct HanlinProviderSettingsList: View {
    private let providers: [HanlinProviderSettingsRow]
    private let onEdit: @MainActor (String) -> Void
    private let onToggle: @MainActor (String, Bool) -> Void
    private let onAdd: @MainActor () -> Void

    public init(
        providers: [HanlinProviderSettingsRow],
        onEdit: @escaping @MainActor (String) -> Void,
        onToggle: @escaping @MainActor (String, Bool) -> Void,
        onAdd: @escaping @MainActor () -> Void
    ) {
        self.providers = providers
        self.onEdit = onEdit
        self.onToggle = onToggle
        self.onAdd = onAdd
    }

    public var body: some View {
        List {
            Section {
                VStack(alignment: .center) {
                    Image(systemName: "key.2.on.ring")
                        .font(HanlinTypography.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.hanlinHLBluefont)
                        .padding()

                    Text(String(localized: "点击名称或钥匙设置厂商密钥，并打开厂商开关以使用该厂商的模型", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.bottom)
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            ForEach(providers) { provider in
                HStack {
                    Button {
                        if provider.isEditable { onEdit(provider.id) }
                    } label: {
                        HStack {
                            if let iconAssetName = provider.iconAssetName {
                                Image(hanlinAsset: iconAssetName)
                                    .resizable()
                                    .frame(width: 24, height: 24)
                            } else {
                                Image(hanlinAsset: "defaultIcon")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 24, height: 24)
                            }

                            Text(provider.displayName)
                            Spacer()
                            if provider.isEditable {
                                Image(systemName: "key")
                                    .foregroundColor(.hanlinHLBluefont)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    if provider.isUpdating {
                        ProgressView()
                    } else {
                        Toggle(isOn: Binding(
                            get: { provider.isEnabled },
                            set: { onToggle(provider.id, $0) }
                        )) {
                            Text(provider.displayName)
                        }
                        .labelsHidden()
                        .tint(.hanlinHLBlue)
                        .disabled(!provider.isToggleEnabled)
                    }
                }
            }
        }
        .navigationTitle(Text("模型厂商", bundle: HanlinLocalization.bundle))
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarTrailing) { addProviderButton }
            #else
            ToolbarItem(placement: .primaryAction) { addProviderButton }
            #endif
        }
    }

    private var addProviderButton: some View {
        Button(action: onAdd) {
            Image(systemName: "plus")
                .foregroundColor(.hanlinHLBluefont)
        }
        .accessibilityLabel(Text("新增自定义供应商", bundle: HanlinLocalization.bundle))
    }
}
