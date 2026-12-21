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

                Section(header: Text(String(localized: "Extensions & Runtime", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(HanlinPluginsHubView(onOpenMiniApps: onOpenMiniApps))) {
                        settingsRowLabel(
                            title: String(localized: "Plugins & Tools", bundle: HanlinLocalization.bundle),
                            symbol: "puzzlepiece.extension.fill",
                            palette: .oceanBlue
                        )
                    }
                    .accessibilityIdentifier("hanlin-plugins-hub-link")

                    NavigationLink(destination: pushed(MCPServersSettingsView())) {
                        settingsRowLabel(
                            title: MCPL10n.string("MCP Servers"),
                            symbol: "server.rack",
                            palette: .oceanBlue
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

                    NavigationLink(destination: pushed(HanlinMiniAppTransferView(mode: .send))) {
                        settingsRowLabel(
                            title: String(localized: "Transfer mini apps", bundle: HanlinLocalization.bundle),
                            symbol: "arrow.left.arrow.right",
                            palette: .teal
                        )
                    }
                    .accessibilityIdentifier("hanlin-transfer-link")
                }

                Section(header: Text(String(localized: "工具", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: pushed(HanlinToolPermissionsView())) {
                        settingsRowLabel(
                            title: String(localized: "Tool permissions", bundle: HanlinLocalization.bundle),
                            symbol: "hand.raised.fill",
                            palette: .cobalt
                        )
                    }
                    .accessibilityIdentifier("hanlin-tool-permissions-link")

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
            HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 28)
        }
    }

    private func settingsToolRow(title: String, toolKey: String, symbol: String, palette: HanlinBadgePalette) -> some View {
        Label {
            Text(title)
                .foregroundStyle(.primary)
        } icon: {
            HanlinToolIdentityOverride(key: toolKey, size: 28) {
                HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 28)
            }
        }
    }

    private func settingsActionRow(title: String, symbol: String, palette: HanlinBadgePalette) -> some View {
        HStack {
            settingsRowLabel(title: title, symbol: symbol, palette: palette)
            Spacer()
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(.tertiaryLabel))
        }
        .contentShape(Rectangle())
    }
}

// MARK: - ChatGPT-Style Organized Plugins & Tools Hub (Settings)

@MainActor
struct HanlinPluginsHubView: View {
    var onOpenMiniApps: (() -> Void)? = nil

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var mcpProvider = MCPRuntimeProvider.shared
    @State private var searchText = ""
    @State private var skills: [HanlinSkillDescriptor] = []
    @State private var toolGroups: [NativeAssistantToolGroup] = []

    private var gridColumns: [GridItem] {
        if horizontalSizeClass == .regular {
            return [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
        }
        return [GridItem(.flexible())]
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func matches(_ texts: String...) -> Bool {
        guard !query.isEmpty else { return true }
        return texts.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    private var filteredMCPServers: [MCPServerDescriptor] {
        mcpProvider.servers.filter {
            matches(MCPServerDisplayName.friendlyName(for: $0), $0.packageName, $0.displayName)
        }
    }

    private var filteredSkills: [HanlinSkillDescriptor] {
        skills.filter {
            matches($0.composerDisplayTitle, $0.id.rawValue, $0.summary.preferredValue())
        }
    }

    private var filteredToolGroups: [NativeAssistantToolGroup] {
        toolGroups.filter { matches($0.title, $0.id) }
    }

    private struct SystemToolEntry: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let palette: HanlinBadgePalette
        let destination: AnyView
    }

    private var systemTools: [SystemToolEntry] {
        [
            SystemToolEntry(
                id: "search",
                title: String(localized: "联网搜索", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Online Search", bundle: HanlinLocalization.bundle),
                symbol: "magnifyingglass",
                palette: .azureSky,
                destination: AnyView(SearchSettingView())
            ),
            SystemToolEntry(
                id: "knowledge",
                title: String(localized: "知识背包", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Knowledge Bag", bundle: HanlinLocalization.bundle),
                symbol: "books.vertical.fill",
                palette: .oceanBlue,
                destination: AnyView(KnowledgeSettingView())
            ),
            SystemToolEntry(
                id: "calendar",
                title: String(localized: "日历提醒", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Calendar & Reminders", bundle: HanlinLocalization.bundle),
                symbol: "calendar",
                palette: .coral,
                destination: AnyView(CalendarSettingView())
            ),
            SystemToolEntry(
                id: "maps",
                title: String(localized: "地图规划", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Maps & Location", bundle: HanlinLocalization.bundle),
                symbol: "map.fill",
                palette: .emerald,
                destination: AnyView(MapSettingView())
            ),
            SystemToolEntry(
                id: "weather",
                title: String(localized: "天气查询", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Weather Forecast", bundle: HanlinLocalization.bundle),
                symbol: "cloud.sun.fill",
                palette: .amber,
                destination: AnyView(WeatherSettingView())
            ),
            SystemToolEntry(
                id: "canvas",
                title: String(localized: "信息画布", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Canvas", bundle: HanlinLocalization.bundle),
                symbol: "pencil.and.outline",
                palette: .cobalt,
                destination: AnyView(CanvasSettingView())
            ),
            SystemToolEntry(
                id: "code",
                title: String(localized: "代码执行", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Code Execution", bundle: HanlinLocalization.bundle),
                symbol: "terminal.fill",
                palette: .midnight,
                destination: AnyView(CodeSettingView())
            ),
            SystemToolEntry(
                id: "health",
                title: String(localized: "健康生活", bundle: HanlinLocalization.bundle),
                subtitle: String(localized: "Health", bundle: HanlinLocalization.bundle),
                symbol: "heart.fill",
                palette: .rose,
                destination: AnyView(HealthSettingView())
            )
        ].filter { matches($0.title, $0.subtitle) }
    }

    private var totalInstalledCount: Int {
        mcpProvider.servers.count + systemTools.count + skills.count + toolGroups.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if query.isEmpty {
                    installedRibbonSection
                }

                // 1. MCP Servers
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(title: MCPL10n.string("MCP Servers")) {
                        MCPServersSettingsView()
                    }
                    LazyVGrid(columns: gridColumns, spacing: 14) {
                        ForEach(filteredMCPServers) { server in
                            NavigationLink {
                                if server.remoteConfiguration != nil {
                                    MCPRemoteServerSettingsView(server: server)
                                } else {
                                    MCPServerDetailView(server: server)
                                }
                            } label: {
                                pluginItemRow(
                                    title: MCPServerDisplayName.friendlyName(for: server),
                                    subtitle: server.remoteConfiguration?.endpoint.host ?? server.packageName,
                                    isInstalled: true
                                ) {
                                    MCPServerAppIcon(
                                        server: server,
                                        presentationIcons: mcpProvider.presentationIcons(for: server.id),
                                        size: 40
                                    )
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        NavigationLink {
                            MCPServerInstallView()
                        } label: {
                            pluginItemRow(
                                title: MCPL10n.string("Add MCP Server"),
                                subtitle: MCPL10n.string("Package name or .tgz URL"),
                                isInstalled: false
                            ) {
                                HanlinLivelyIconBadge(symbol: "plus", palette: .oceanBlue, size: 40)
                            }
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            MCPRemoteServerSettingsView()
                        } label: {
                            pluginItemRow(
                                title: MCPL10n.string("Remote MCP Server"),
                                subtitle: MCPL10n.string("Remote HTTPS MCP server"),
                                isInstalled: false
                            ) {
                                HanlinLivelyIconBadge(symbol: "network", palette: .teal, size: 40)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 2. Built-in System Tools
                if !systemTools.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader(title: String(localized: "工具", bundle: HanlinLocalization.bundle)) {
                            HanlinToolPermissionsView()
                        }
                        LazyVGrid(columns: gridColumns, spacing: 14) {
                            ForEach(systemTools) { tool in
                                NavigationLink {
                                    tool.destination
                                } label: {
                                    pluginItemRow(
                                        title: tool.title,
                                        subtitle: tool.subtitle,
                                        isInstalled: true
                                    ) {
                                        HanlinLivelyIconBadge(symbol: tool.symbol, palette: tool.palette, size: 40)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // 3. Skills
                if !filteredSkills.isEmpty || query.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader(title: SkillL10n.string("Skill Center")) {
                            SkillCenterView()
                        }
                        LazyVGrid(columns: gridColumns, spacing: 14) {
                            ForEach(filteredSkills.prefix(8)) { skill in
                                NavigationLink {
                                    SkillCenterView()
                                } label: {
                                    pluginItemRow(
                                        title: skill.composerDisplayTitle,
                                        subtitle: skill.summary.preferredValue(),
                                        isInstalled: SkillStore.shared.isSkillEnabled(id: skill.id)
                                    ) {
                                        HanlinToolIdentityIcon(
                                            key: HanlinToolIdentityKey.skill(skill.id.rawValue),
                                            symbol: HanlinComposerCapabilities.skillSymbol(skill.id.rawValue),
                                            size: 40
                                        )
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // 4. Packages & Runtimes
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(title: RuntimeL10n.string("Packages & Tools")) {
                        RuntimePackagesView()
                    }
                    LazyVGrid(columns: gridColumns, spacing: 14) {
                        NavigationLink { PythonPackagesView() } label: {
                            pluginItemRow(
                                title: RuntimeL10n.string("Python Packages"),
                                subtitle: RuntimeL10n.string("Python package or source"),
                                isInstalled: true
                            ) {
                                RuntimeBrandIconBadge(kind: .pythonPackages, size: 40)
                            }
                        }
                        .buttonStyle(.plain)

                        NavigationLink { NodePackagesView() } label: {
                            pluginItemRow(
                                title: RuntimeL10n.string("Node Packages"),
                                subtitle: RuntimeL10n.string("npm package"),
                                isInstalled: true
                            ) {
                                RuntimeBrandIconBadge(kind: .nodePackages, size: 40)
                            }
                        }
                        .buttonStyle(.plain)

                        NavigationLink { RuntimeEnvironmentView() } label: {
                            pluginItemRow(
                                title: RuntimeL10n.string("Environment"),
                                subtitle: RuntimeL10n.string("API keys & variables"),
                                isInstalled: true
                            ) {
                                RuntimeBrandIconBadge(kind: .environment, size: 40)
                            }
                        }
                        .buttonStyle(.plain)

                        NavigationLink { RuntimeToolsSettingsView() } label: {
                            pluginItemRow(
                                title: RuntimeL10n.string("Code & Shell Tools"),
                                subtitle: RuntimeL10n.string("JavaScript, Python & Shell"),
                                isInstalled: true
                            ) {
                                RuntimeBrandIconBadge(kind: .shell, size: 40)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 5. MiniApps & Native App Groups
                if !filteredToolGroups.isEmpty || onOpenMiniApps != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 4) {
                            Text("MiniApps")
                                .font(HanlinTypography.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        LazyVGrid(columns: gridColumns, spacing: 14) {
                            ForEach(filteredToolGroups) { group in
                                NavigationLink {
                                    NativeAssistantToolGroupSettingsView(groupID: group.id)
                                } label: {
                                    pluginItemRow(
                                        title: group.title,
                                        subtitle: String(format: String(localized: "%lld capabilities", bundle: HanlinLocalization.bundle), group.toolEntries.count),
                                        isInstalled: NativeToolCatalog.shared.isGroupEnabled(group)
                                    ) {
                                        HanlinLivelyIconBadge(
                                            symbol: group.systemImage,
                                            palette: HanlinBadgePalette.semantic(key: HanlinToolIdentityKey.miniApp(group.id), symbol: group.systemImage),
                                            size: 40
                                        )
                                    }
                                }
                                .buttonStyle(.plain)
                            }

                            if let onOpenMiniApps {
                                Button(action: onOpenMiniApps) {
                                    pluginItemRow(
                                        title: String(localized: "Open MiniApps", bundle: HanlinLocalization.bundle),
                                        subtitle: String(localized: "Interfaces in chat", bundle: HanlinLocalization.bundle),
                                        isInstalled: false
                                    ) {
                                        HanlinLivelyIconBadge(symbol: "square.grid.2x2.fill", palette: .azureSky, size: 40)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(Color(.systemBackground))
        .navigationTitle(String(localized: "Plugins & Tools", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: String(localized: "Search plugins & tools", bundle: HanlinLocalization.bundle))
        .task {
            await mcpProvider.loadIfNeeded(startHost: false)
            skills = HanlinSkillCatalog.shared.allInstalledSkills()
            toolGroups = NativeToolCatalog.shared.settingsGroups()
        }
    }

    private var installedRibbonSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(title: String(localized: "Installed", bundle: HanlinLocalization.bundle)) {
                MCPServersSettingsView()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(mcpProvider.servers.prefix(6)) { server in
                        NavigationLink {
                            if server.remoteConfiguration != nil {
                                MCPRemoteServerSettingsView(server: server)
                            } else {
                                MCPServerDetailView(server: server)
                            }
                        } label: {
                            MCPServerAppIcon(
                                server: server,
                                presentationIcons: mcpProvider.presentationIcons(for: server.id),
                                size: 44
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(systemTools.prefix(5)) { tool in
                        NavigationLink { tool.destination } label: {
                            HanlinLivelyIconBadge(symbol: tool.symbol, palette: tool.palette, size: 44)
                        }
                        .buttonStyle(.plain)
                    }

                    let shownCount = min(mcpProvider.servers.count, 6) + min(systemTools.count, 5)
                    if totalInstalledCount > shownCount {
                        Text("+\(totalInstalledCount - shownCount)")
                            .font(HanlinTypography.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func sectionHeader<Destination: View>(title: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 4) {
                Text(title)
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(.tertiaryLabel))
            }
        }
        .buttonStyle(.plain)
    }

    private func pluginItemRow<Icon: View>(
        title: String,
        subtitle: String,
        isInstalled: Bool,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(HanlinTypography.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: isInstalled ? "ellipsis" : "plus")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
