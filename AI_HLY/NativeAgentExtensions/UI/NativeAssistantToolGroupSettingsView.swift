import HanlinChatUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftUI

@MainActor
struct NativeAssistantToolGroupSettingsView: View {
    let groupID: String

    @State private var isGroupEnabled = true
    @State private var individualEnabled: [String: Bool] = [:]

    private var group: NativeAssistantToolGroup? {
        NativeToolCatalog.shared.settingsGroups().first { $0.id == groupID }
    }

    var body: some View {
        Group {
            if let group {
                Form {
                    Section {
                        HanlinSettingsHeroHeader(
                            title: group.title,
                            subtitle: isGroupEnabled
                                ? String(localized: "This app's enabled functions are available to the model", bundle: HanlinLocalization.bundle)
                                : String(localized: "This app is disabled; function preferences are preserved", bundle: HanlinLocalization.bundle),
                            symbol: group.systemImage,
                            palette: HanlinBadgePalette.semantic(key: HanlinToolIdentityKey.miniApp(group.id), symbol: group.systemImage)
                        )
                    }

                    Section {
                        Toggle(
                            String(format: String(localized: "Enable %@", bundle: HanlinLocalization.bundle), group.title),
                            isOn: groupEnabledBinding(for: group)
                        )
                        .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    }

                    Section(String(localized: "Functions", bundle: HanlinLocalization.bundle)) {
                        ForEach(group.toolEntries) { entry in
                            Toggle(isOn: toolEnabledBinding(for: entry)) {
                                HStack(spacing: 12) {
                                    HanlinLivelyIconBadge(
                                        symbol: entry.systemImage,
                                        palette: HanlinBadgePalette.semantic(key: HanlinToolIdentityKey.tool(entry.name), symbol: entry.systemImage),
                                        size: 30,
                                        isDimmed: !isGroupEnabled
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.title)
                                            .foregroundStyle(isGroupEnabled ? .primary : .secondary)
                                        if entry.isSensitive {
                                            HanlinTagChip(
                                                String(localized: "Sensitive", bundle: HanlinLocalization.bundle),
                                                symbol: "hand.raised.fill",
                                                tint: HanlinBadgePalette.amber.accentColor
                                            )
                                        }
                                    }
                                }
                            }
                            .tint(HanlinBadgePalette.oceanBlue.accentColor)
                            .disabled(!isGroupEnabled)
                        }
                    }
                }
                .formStyle(.grouped)
                .hanlinReadableSettingsLayout()
                .navigationTitle(group.title)
                .onAppear {
                    loadState(for: group)
                    NativeToolTraceLogger.shared.log(
                        "native_assistant_tool_group_settings_opened",
                        [
                            "groupID": group.id,
                            "toolNames": group.toolEntries.map(\.name),
                            "groupEnabled": isGroupEnabled,
                            "individualStates": group.toolEntries.map {
                                "\($0.name):\(individualEnabled[$0.name] ?? $0.isEnabledByDefault)"
                            },
                            "effectiveEnabledToolNames": group.toolEntries.filter {
                                NativeToolCatalog.shared.isEffectivelyEnabled($0)
                            }.map(\.name)
                        ]
                    )
                }
            } else {
                HanlinEmptyStateView(
                    title: String(localized: "Assistant Tool Unavailable", bundle: HanlinLocalization.bundle),
                    description: String(localized: "The requested assistant tool could not be found.", bundle: HanlinLocalization.bundle),
                    symbol: "wrench.and.screwdriver.fill",
                    palette: .slate
                )
                .navigationTitle(String(localized: "Assistant Tool", bundle: HanlinLocalization.bundle))
                .onAppear {
                    NativeToolTraceLogger.shared.log(
                        "native_assistant_tool_group_settings_missing",
                        ["groupID": groupID]
                    )
                }
            }
        }
    }

    private func loadState(for group: NativeAssistantToolGroup) {
        isGroupEnabled = NativeToolCatalog.shared.isGroupEnabled(group)
        individualEnabled = Dictionary(uniqueKeysWithValues: group.toolEntries.map {
            ($0.name, NativeToolCatalog.shared.isEnabled($0))
        })
    }

    private func groupEnabledBinding(for group: NativeAssistantToolGroup) -> Binding<Bool> {
        Binding(
            get: { isGroupEnabled },
            set: { enabled in
                isGroupEnabled = enabled
                NativeToolCatalog.shared.setGroupEnabled(enabled, for: group)
            }
        )
    }

    private func toolEnabledBinding(for entry: NativeToolCatalogEntry) -> Binding<Bool> {
        Binding(
            get: { individualEnabled[entry.name] ?? entry.isEnabledByDefault },
            set: { enabled in
                individualEnabled[entry.name] = enabled
                NativeToolCatalog.shared.setEnabled(enabled, for: entry)
            }
        )
    }
}
