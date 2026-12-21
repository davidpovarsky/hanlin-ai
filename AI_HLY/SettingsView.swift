import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import SwiftUI

@MainActor
struct SettingsView: View {
    var onDone: (() -> Void)? = nil
    var onOpenLibrary: (() -> Void)? = nil
    var onOpenMiniApps: (() -> Void)? = nil
    var onOpenVision: (() -> Void)? = nil
    var onOpenConversation: ((HanlinConversationSelection) -> Void)? = nil

    @State private var isPushed: Bool = false
    @State private var showSafariGuide: Bool = false
    @State private var showSafariCost: Bool = false
    @State private var nativeAssistantToolGroups: [NativeAssistantToolGroup] = []
    var body: some View {
        NavigationStack {
            List {
                Section(header: Text(String(localized: "个性化", bundle: HanlinLocalization.bundle))) {
                    if let onOpenConversation {
                        NavigationLink(
                            destination: pushed(
                                HanlinPersonalLibraryView(
                                    onOpenProfile: {},
                                    onOpenMiniApps: onOpenMiniApps ?? {},
                                    onOpenVision: onOpenVision ?? {},
                                    onOpenConversation: onOpenConversation,
                                    isEmbeddedInNavigationStack: true
                                )
                            )
                        ) {
                            settingsRowLabel(
                                title: String(localized: "Library", bundle: HanlinLocalization.bundle),
                                symbol: "books.vertical.fill",
                                palette: .oceanBlue
                            )
                        }
                        .accessibilityIdentifier("hanlin-settings-library")
                    } else if let onOpenLibrary {
                        Button(action: onOpenLibrary) {
                            settingsActionRow(
                                title: String(localized: "Library", bundle: HanlinLocalization.bundle),
                                symbol: "books.vertical.fill",
                                palette: .oceanBlue
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hanlin-settings-library")
                    }
                    NavigationLink(destination: pushed(UserInfoView())) {
                        settingsRowLabel(
                            title: String(localized: "用户信息", bundle: HanlinLocalization.bundle),
                            symbol: "person.fill",
                            palette: .cobalt
                        )
                    }
                    NavigationLink(destination: pushed(TranslationDicView())) {
                        settingsRowLabel(
                            title: String(localized: "翻译词典", bundle: HanlinLocalization.bundle),
                            symbol: "character.book.closed.fill",
                            palette: .teal
                        )
                    }
                }

                Section(header: Text(String(localized: "模型", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(ModelsView(isPresentedInSheet: false, isEmbeddedInNavigationStack: true))) {
                        settingsRowLabel(
                            title: String(localized: "Models", bundle: HanlinLocalization.bundle),
                            symbol: "square.stack.3d.up.fill",
                            palette: .oceanBlue
                        )
                    }
                    .accessibilityIdentifier("hanlin-models-tab")

                    NavigationLink(destination: pushed(APIKeysView())) {
                        settingsRowLabel(
                            title: String(localized: "模型厂商", bundle: HanlinLocalization.bundle),
                            symbol: "key.fill",
                            palette: .amber
                        )
                    }
                    NavigationLink(destination: pushed(SelectEmbeddingModelView())) {
                        settingsRowLabel(
                            title: String(localized: "向量模型", bundle: HanlinLocalization.bundle),
                            symbol: "compass.drawing",
                            palette: .azureSky
                        )
                    }
                    NavigationLink(destination: pushed(SelectOptimizationModelView())) {
                        settingsRowLabel(
                            title: String(localized: "优化模型", bundle: HanlinLocalization.bundle),
                            symbol: "wand.and.stars",
                            palette: .sapphire
                        )
                    }
                    NavigationLink(destination: pushed(SelectTTSModelView())) {
                        settingsRowLabel(
                            title: String(localized: "语音模型", bundle: HanlinLocalization.bundle),
                            symbol: "waveform",
                            palette: .royalPurple
                        )
                    }
                }

                Section(header: Text(String(localized: "工具", bundle: HanlinLocalization.bundle))) {
                    if let onOpenMiniApps {
                        Button(action: onOpenMiniApps) {
                            settingsActionRow(
                                title: String(localized: "Open MiniApps", bundle: HanlinLocalization.bundle),
                                symbol: "square.grid.2x2.fill",
                                palette: .azureSky
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hanlin-settings-miniapps")
                    }
                    NavigationLink(destination: pushed(MCPServersSettingsView())) {
                        settingsRowLabel(
                            title: MCPL10n.string("MCP Servers"),
                            symbol: "puzzlepiece.extension.fill",
                            palette: .teal
                        )
                    }
                    .accessibilityIdentifier("hanlin-mcp-servers-link")

                    NavigationLink(destination: pushed(RuntimePackagesView())) {
                        settingsRowLabel(
                            title: RuntimeL10n.string("Packages & Tools"),
                            symbol: "shippingbox.fill",
                            palette: .emerald
                        )
                    }
                    .accessibilityIdentifier("hanlin-runtimes-packages-link")

                    NavigationLink(destination: pushed(SkillCenterView())) {
                        settingsRowLabel(
                            title: SkillL10n.string("Skill Center"),
                            symbol: "sparkles",
                            palette: .royalPurple
                        )
                    }
                    .accessibilityIdentifier("hanlin-skill-center-link")

                    NavigationLink(destination: pushed(HanlinToolPermissionsView())) {
                        settingsRowLabel(
                            title: String(localized: "Tool permissions", bundle: HanlinLocalization.bundle),
                            symbol: "hand.raised.fill",
                            palette: .cobalt
                        )
                    }
                    .accessibilityIdentifier("hanlin-tool-permissions-link")

                    NavigationLink(destination: pushed(HanlinMiniAppTransferView(mode: .send))) {
                        settingsRowLabel(
                            title: String(localized: "Transfer mini apps", bundle: HanlinLocalization.bundle),
                            symbol: "arrow.left.arrow.right",
                            palette: .oceanBlue
                        )
                    }
                    .accessibilityIdentifier("hanlin-transfer-link")

                    NavigationLink(destination: pushed(SearchSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "联网搜索", bundle: HanlinLocalization.bundle),
                            symbol: "magnifyingglass",
                            palette: .azureSky
                        )
                    }
                    NavigationLink(destination: pushed(KnowledgeSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "知识背包", bundle: HanlinLocalization.bundle),
                            symbol: "books.vertical.fill",
                            palette: .oceanBlue
                        )
                    }
                    NavigationLink(destination: pushed(CanvasSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "信息画布", bundle: HanlinLocalization.bundle),
                            symbol: "pencil.and.outline",
                            palette: .cobalt
                        )
                    }
                    NavigationLink(destination: pushed(MapSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "地图规划", bundle: HanlinLocalization.bundle),
                            symbol: "map.fill",
                            palette: .emerald
                        )
                    }
                    NavigationLink(destination: pushed(WeatherSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "天气查询", bundle: HanlinLocalization.bundle),
                            symbol: "cloud.sun.fill",
                            palette: .amber
                        )
                    }
                    .accessibilityIdentifier("hanlin-weather-settings")

                    NavigationLink(destination: pushed(CalendarSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "日历提醒", bundle: HanlinLocalization.bundle),
                            symbol: "calendar",
                            palette: .coral
                        )
                    }
                    NavigationLink(destination: pushed(HealthSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "健康生活", bundle: HanlinLocalization.bundle),
                            symbol: "heart.fill",
                            palette: .rose
                        )
                    }
                    NavigationLink(destination: pushed(CodeSettingView())) {
                        settingsRowLabel(
                            title: String(localized: "代码执行", bundle: HanlinLocalization.bundle),
                            symbol: "terminal.fill",
                            palette: .midnight
                        )
                    }
                    ForEach(nativeAssistantToolGroups) { group in
                        NavigationLink(destination: pushed(NativeAssistantToolGroupSettingsView(groupID: group.id))) {
                            settingsToolRow(
                                title: group.title,
                                toolKey: HanlinToolIdentityKey.miniApp(group.id),
                                symbol: group.systemImage,
                                palette: .sapphire
                            )
                        }
                    }
                }

                Section(header: Text(String(localized: "通用", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(GeneralSettingsView())) {
                        settingsRowLabel(
                            title: String(localized: "通用", bundle: HanlinLocalization.bundle),
                            symbol: "gearshape.fill",
                            palette: .slate
                        )
                    }
                }

                Section(header: Text(String(localized: "Developer / Diagnostics", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(HanlinComponentCatalogView())) {
                        settingsRowLabel(
                            title: String(localized: "Interface catalogue", bundle: HanlinLocalization.bundle),
                            symbol: "square.grid.2x2.fill",
                            palette: .slate
                        )
                    }
                    .accessibilityIdentifier("hanlin-interface-catalogue-link")

                    NavigationLink(destination: pushed(RuntimeCenterView())) {
                        settingsRowLabel(
                            title: RuntimeL10n.string("Runtime diagnostics"),
                            symbol: "waveform.path.ecg",
                            palette: .slate
                        )
                    }
                    .accessibilityIdentifier("hanlin-runtime-diagnostics-link")

                    NavigationLink(destination: pushed(AgentDiagnosticsView())) {
                        settingsRowLabel(
                            title: String(localized: "Agent Diagnostics", bundle: HanlinLocalization.bundle),
                            symbol: "stethoscope",
                            palette: .slate
                        )
                    }
                    .accessibilityIdentifier("hanlin-agent-diagnostics-link")
                }

                Section(header: Text(String(localized: "帮助", bundle: HanlinLocalization.bundle))) {
                    Button { showSafariGuide = true } label: {
                        settingsActionRow(
                            title: String(localized: "软件指南", bundle: HanlinLocalization.bundle),
                            symbol: "book.pages.fill",
                            palette: .oceanBlue
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-help-guide-link")

                    Button { showSafariCost = true } label: {
                        settingsActionRow(
                            title: String(localized: "成本参考", bundle: HanlinLocalization.bundle),
                            symbol: "creditcard.fill",
                            palette: .teal
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-help-costs-link")
                }

                Section(header: Text(String(localized: "软件", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(SoftwareIntroView())) {
                        settingsRowLabel(
                            title: String(localized: "软件介绍", bundle: HanlinLocalization.bundle),
                            symbol: "text.book.closed.fill",
                            palette: .cobalt
                        )
                    }
                    NavigationLink(destination: pushed(UpdateNotesView())) {
                        settingsRowLabel(
                            title: String(localized: "更新说明", bundle: HanlinLocalization.bundle),
                            symbol: "sparkles.rectangle.stack.fill",
                            palette: .azureSky
                        )
                    }
                    NavigationLink(destination: pushed(VersionInfoView())) {
                        settingsRowLabel(
                            title: String(localized: "软件信息", bundle: HanlinLocalization.bundle),
                            symbol: "info.circle.fill",
                            palette: .slate
                        )
                    }
                    NavigationLink(destination: pushed(ContactUsView())) {
                        settingsRowLabel(
                            title: String(localized: "Support information", bundle: HanlinLocalization.bundle),
                            symbol: "questionmark.circle.fill",
                            palette: .oceanBlue
                        )
                    }
                    .accessibilityIdentifier("hanlin-support-link")
                }
            }
            .listStyle(.insetGrouped)
            .hanlinReadableSettingsLayout()
            .accessibilityIdentifier("hanlin-settings-list")
            .navigationTitle(String(localized: "设置", bundle: HanlinLocalization.bundle))
            .toolbar {
                if onDone != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(hanlin: "Done") { self.onDone?() }.accessibilityIdentifier("hanlin-profile-done")
                    }
                }
            }
            .onAppear {
                nativeAssistantToolGroups = NativeToolCatalog.shared.settingsGroups()
                NativeToolTraceLogger.shared.log(
                    "native_assistant_tool_groups_shown_in_settings",
                    [
                        "groupCount": nativeAssistantToolGroups.count,
                        "groupIDs": nativeAssistantToolGroups.map(\.id),
                        "toolsByGroup": nativeAssistantToolGroups.map {
                            "\($0.id):\($0.toolEntries.map(\.name).joined(separator: ","))"
                        },
                        "groupStates": nativeAssistantToolGroups.map {
                            "\($0.id):\(NativeToolCatalog.shared.isGroupEnabled($0))"
                        }
                    ]
                )
            }
            .onChange(of: isPushed) {
                NotificationCenter.default.post(name: .hideTabBar, object: isPushed)
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 24)
            }
        }
        .sheet(isPresented: $showSafariGuide) {
            NavigationStack { HanlinHelpView(topic: .guide) }
        }
        .sheet(isPresented: $showSafariCost) {
            NavigationStack { HanlinHelpView(topic: .costs) }
        }
    }

    private func pushed<Destination: View>(_ destination: Destination) -> some View {
        destination
            .onAppear { isPushed = true }
            .onDisappear { isPushed = false }
            .toolbar(.hidden, for: .tabBar)
    }

    private func settingsRowLabel(title: String, symbol: String, palette: HanlinBadgePalette) -> some View {
        Label {
            Text(title)
                .foregroundStyle(.primary)
        } icon: {
            HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 30)
        }
    }

    private func settingsToolRow(title: String, toolKey: String, symbol: String, palette: HanlinBadgePalette) -> some View {
        Label {
            Text(title)
                .foregroundStyle(.primary)
        } icon: {
            HanlinToolIdentityOverride(key: toolKey, size: 30) {
                HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 30)
            }
        }
    }

    private func settingsActionRow(title: String, symbol: String, palette: HanlinBadgePalette) -> some View {
        HStack {
            settingsRowLabel(title: title, symbol: symbol, palette: palette)
            Spacer()
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}
