import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
//
//  SettingsView.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 10/2/25.
//

import SwiftUI
import SwiftData

@MainActor
struct SettingsView: View {
    var onDone: (() -> Void)? = nil
    var onOpenLibrary: (() -> Void)? = nil
    var onOpenMiniApps: (() -> Void)? = nil
    @State private var showsModels = false
    
    @State private var isPushed: Bool = false  // 监听是否进入子页面
    @State private var showSafariGuide: Bool = false
    @State private var showSafariCost: Bool = false
    @State private var nativeAssistantToolGroups: [NativeAssistantToolGroup] = []
    
    @Query var apiKeys: [APIKeys]
    @Query var searchKeys: [SearchKeys]
    @Query var userInfos: [UserInfo]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var modelPresence: HanlinCredentialProbe.Result?
    @State private var searchPresence: HanlinCredentialProbe.Result?

    private func isLive(_ row: some PersistentModel) -> Bool {
        row.modelContext === modelContext && !row.isDeleted
    }
    
    var body: some View {
        
        // The keys are checked off the main actor. No warning shows until the answer is in.
        let enabled = apiKeys.filter { isLive($0) && $0.company != "LOCAL" && !$0.isHidden }
        let active = searchKeys.filter { isLive($0) && $0.isUsing }
        let modelProbe = scenePhase == .active ? HanlinCredentialProbe(enabled, in: modelContext) : nil
        let searchProbe = scenePhase == .active ? HanlinCredentialProbe(active, in: modelContext) : nil
        let noAPIKeys = modelPresence != nil && !enabled.contains {
            modelPresence?.presence(of: $0, in: modelContext).isNonempty == true
        }
        let noSearchKeys = searchPresence != nil && !active.contains {
            $0.company == "AUTOMATIC_KEYLESS" || searchPresence?.presence(of: $0, in: modelContext) == .present
        }

        // 检测是否缺少优化模型
        let userInfo = userInfos.first
        let noOptimizationModel = (userInfo?.optimizationTextModel.isEmpty ?? true) ||
                                  (userInfo?.optimizationVisualModel.isEmpty ?? true)

        // 检测是否缺少向量模型
        let noEmbeddingModel = userInfo?.chooseEmbeddingModel?.isEmpty ?? true

        NavigationStack {
            List {
                Section(header: Text(String(localized: "个性化", bundle: HanlinLocalization.bundle))) {
                    if let onOpenLibrary {
                        Button(action: onOpenLibrary) {
                            Label(hanlin: "Library", systemImage: "books.vertical")
                        }
                        .accessibilityIdentifier("hanlin-settings-library")
                    }
                    NavigationLink(destination: UserInfoView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "用户信息", bundle: HanlinLocalization.bundle), systemImage: "person")
                    }
                    NavigationLink(destination: PromptRepoView().onAppear { isPushed = true }.onDisappear { isPushed = false}.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "提示词库", bundle: HanlinLocalization.bundle), systemImage: "tray.full")
                    }
                    NavigationLink(destination: MemoryArchiveView().onAppear { isPushed = true }.onDisappear { isPushed = false}.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "记忆档案", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("retrieve_memory"), symbol: "brain.head.profile")
                        }
                    }
                    NavigationLink(destination: TranslationDicView().onAppear { isPushed = true }.onDisappear { isPushed = false}.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "翻译词典", bundle: HanlinLocalization.bundle), systemImage: "character.book.closed")
                    }
                }
                if noAPIKeys {
                    Section {
                        Text(String(localized: "指引：暂无开启的大模型厂商，点击下方“模型”中的“模型密钥”设置大模型密钥和厂商的启用状态", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLRed)
                    }
                }
                if noOptimizationModel {
                    Section {
                        Text(String(localized: "指引：点击下方“优化模型”设置文本优化模型和视觉优化模型，以启用提示词优化、系统消息优化、图片内容识别等功能", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLRed)
                    }
                }
                if noEmbeddingModel {
                    Section {
                        Text(String(localized: "指引：点击下方“向量模型“设置向量嵌入模型，以启用知识背包检索功能", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLRed)
                    }
                }
                Section(header: Text(String(localized: "模型", bundle: HanlinLocalization.bundle))) {
                    Button { showsModels = true } label: {
                        Label(hanlin: "Models", systemImage: "square.stack.3d.up")
                    }
                    .accessibilityIdentifier("hanlin-models-tab")
                    NavigationLink(destination: APIKeysView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "模型厂商", bundle: HanlinLocalization.bundle), systemImage: "key.2.on.ring")
                    }
                    .accessibilityIdentifier("hanlin-providers-link")
                    NavigationLink(destination: SelectEmbeddingModelView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "向量模型", bundle: HanlinLocalization.bundle), systemImage: "compass.drawing")
                    }
                    NavigationLink(destination: SelectOptimizationModelView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "优化模型", bundle: HanlinLocalization.bundle), systemImage: "hammer")
                    }
                    NavigationLink(destination: SelectTTSModelView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "语音模型", bundle: HanlinLocalization.bundle), systemImage: "waveform")
                    }
                }
                if noSearchKeys {
                    Section {
                        Text(String(localized: "指引：点击下方“工具”中的“联网搜索”设置搜索引擎密钥和需要使用的搜索引擎", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLRed)
                    }
                }
                Section(header: Text(String(localized: "工具", bundle: HanlinLocalization.bundle))) {
                    if let onOpenMiniApps {
                        Button(action: onOpenMiniApps) {
                            Label(hanlin: "Open MiniApps", systemImage: "square.grid.2x2")
                        }
                        .accessibilityIdentifier("hanlin-settings-miniapps")
                    }
                    NavigationLink(destination: MCPServersSettingsView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(MCPL10n.string("MCP Servers"), systemImage: "server.rack")
                    }
                    .accessibilityIdentifier("hanlin-mcp-servers-link")
                    NavigationLink(destination: RuntimePackagesView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(RuntimeL10n.string("Packages & Tools"), systemImage: "shippingbox.and.arrow.backward")
                    }
                    .accessibilityIdentifier("hanlin-runtimes-packages-link")
                    NavigationLink(destination: SkillCenterView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(SkillL10n.string("Skill Center"), systemImage: "sparkles.rectangle.stack")
                    }
                    .accessibilityIdentifier("hanlin-skill-center-link")
                    NavigationLink {
                        HanlinToolPermissionsView()
                            .onAppear { isPushed = true }.onDisappear { isPushed = false }
                            .toolbar(.hidden, for: .tabBar)
                    } label: {
                        Label(String(localized: "Tool permissions", bundle: HanlinLocalization.bundle), systemImage: "hand.raised")
                    }
                    .accessibilityIdentifier("hanlin-tool-permissions-link")
                    NavigationLink {
                        HanlinMiniAppTransferView(mode: .send)
                            .onAppear { isPushed = true }.onDisappear { isPushed = false }
                    } label: {
                        Label(hanlin: "Transfer mini apps", systemImage: "arrow.right.doc.on.clipboard")
                    }
                    .accessibilityIdentifier("hanlin-transfer-link")
                    NavigationLink(destination: SearchSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "联网搜索", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("search_online"), symbol: "magnifyingglass")
                        }
                    }
                    NavigationLink(destination: KnowledgeSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "知识背包", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("search_knowledge_bag"), symbol: "backpack")
                        }
                    }
                    NavigationLink(destination: CanvasSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "信息画布", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("create_canvas"), symbol: "pencil.and.outline")
                        }
                    }
                    NavigationLink(destination: MapSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "地图规划", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("query_location"), symbol: "map")
                        }
                    }
                    NavigationLink(destination: WeatherSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "天气查询", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("query_weather"), symbol: "cloud.sun")
                        }
                    }
                    .accessibilityIdentifier("hanlin-weather-settings")
                    NavigationLink(destination: CalendarSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "日历提醒", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("search_calendar_and_reminders"), symbol: "calendar")
                        }
                    }
                    NavigationLink(destination: HealthSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "健康生活", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("fetch_step_details"), symbol: "heart")
                        }
                    }
                    NavigationLink(destination: CodeSettingView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label { Text(String(localized: "代码执行", bundle: HanlinLocalization.bundle)) } icon: {
                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool("execute_python_code"), symbol: "terminal")
                        }
                    }
                    ForEach(nativeAssistantToolGroups) { group in
                        NavigationLink {
                            NativeAssistantToolGroupSettingsView(groupID: group.id)
                                .onAppear { isPushed = true }
                                .onDisappear { isPushed = false }
                                .toolbar(.hidden, for: .tabBar)
                        } label: {
                            Label {
                                Text(group.title)
                            } icon: {
                                HanlinToolIdentityIcon(key: HanlinToolIdentityKey.miniApp(group.id), symbol: group.systemImage)
                            }
                        }
                    }
                }
                Section(header: Text(String(localized: "通用", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: GeneralSettingsView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "通用", bundle: HanlinLocalization.bundle), systemImage: "gearshape")
                    }
                }
                Section(header: Text(String(localized: "Developer / Diagnostics", bundle: HanlinLocalization.bundle))) {
                    NavigationLink {
                        HanlinComponentCatalogView()
                            .onAppear { isPushed = true }
                            .onDisappear { isPushed = false }
                            .toolbar(.hidden, for: .tabBar)
                    } label: {
                        Label(String(localized: "Interface catalogue", bundle: HanlinLocalization.bundle), systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("hanlin-interface-catalogue-link")
                    NavigationLink {
                        RuntimeCenterView()
                            .onAppear { isPushed = true }
                            .onDisappear { isPushed = false }
                            .toolbar(.hidden, for: .tabBar)
                    } label: {
                        Label(RuntimeL10n.string("Runtime diagnostics"), systemImage: "waveform.path.ecg")
                    }
                    .accessibilityIdentifier("hanlin-runtime-diagnostics-link")
                    NavigationLink {
                        AgentDiagnosticsView()
                            .onAppear { isPushed = true }
                            .onDisappear { isPushed = false }
                            .toolbar(.hidden, for: .tabBar)
                    } label: {
                        Label(String(localized: "Agent Diagnostics", bundle: HanlinLocalization.bundle), systemImage: "stethoscope")
                    }
                    .accessibilityIdentifier("hanlin-agent-diagnostics-link")
                }
                Section(header: Text(String(localized: "帮助", bundle: HanlinLocalization.bundle))) {
                    Button(action: {
                        showSafariGuide = true
                    }) {
                        Label {
                            Text(String(localized: "软件指南", bundle: HanlinLocalization.bundle))
                                .foregroundColor(.primary)
                        } icon: {
                            Image(systemName: "text.rectangle.page")
                        }
                    }
                    .accessibilityIdentifier("hanlin-help-guide-link")
                    Button(action: {
                        showSafariCost = true
                    }) {
                        Label {
                            Text(String(localized: "成本参考", bundle: HanlinLocalization.bundle))
                                .foregroundColor(.primary)
                        } icon: {
                            Image(systemName: "creditcard")
                        }
                    }
                    .accessibilityIdentifier("hanlin-help-costs-link")
                }
                Section(header: Text(String(localized: "软件", bundle: HanlinLocalization.bundle))) {
                    NavigationLink(destination: SoftwareIntroView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "软件介绍", bundle: HanlinLocalization.bundle), systemImage: "text.book.closed")
                    }
                    NavigationLink(destination: UpdateNotesView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "更新说明", bundle: HanlinLocalization.bundle), systemImage: "newspaper")
                    }
                    NavigationLink(destination: VersionInfoView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "软件信息", bundle: HanlinLocalization.bundle), systemImage: "info.circle")
                    }
                    NavigationLink(destination: ContactUsView().onAppear { isPushed = true }.onDisappear { isPushed = false }.toolbar(.hidden, for: .tabBar)) {
                        Label(String(localized: "Support information", bundle: HanlinLocalization.bundle), systemImage: "questionmark.circle")
                    }
                    .accessibilityIdentifier("hanlin-support-link")
                }
            }
            .accessibilityIdentifier("hanlin-settings-list")
            .navigationTitle(String(localized: "设置", bundle: HanlinLocalization.bundle))
            .toolbar {
                if onDone != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(hanlin: "Done") { self.onDone?() }.accessibilityIdentifier("hanlin-profile-done")
                    }
                }
            }
            .sheet(isPresented: $showsModels) { ModelsView(isPresentedInSheet: true) }
            .task(id: modelProbe) {
                guard let modelProbe, let result = try? await modelProbe.resolve(), !Task.isCancelled else { return }
                modelPresence = result
            }
            .task(id: searchProbe) {
                guard let searchProbe, let result = try? await searchProbe.resolve(), !Task.isCancelled else { return }
                searchPresence = result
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
                NotificationCenter.default.post(name: .hideTabBar, object: isPushed)  // 发送通知，控制TabBar显示/隐藏
            }
            .safeAreaInset(edge: .bottom) { // 额外填充底部一个灰色区域
                Color(.clear)
                    .frame(height: 70)
            }
        }
        .sheet(isPresented: $showSafariGuide) {
            NavigationStack { HanlinHelpView(topic: .guide) }
        }
        .sheet(isPresented: $showSafariCost) {
            NavigationStack { HanlinHelpView(topic: .costs) }
        }
    }
}
