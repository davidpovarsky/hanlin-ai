import HanlinLocalization
//
//  HanlinComposerPopupView.swift
//  AI_HLY
//
//  Native anchored popovers for:
//  1) General `+` Menu (`HanlinComposerGeneralActionsView`)
//  2) Direct 1-Tap Tools / Skills / MCP Menu (`HanlinComposerToolsRootView`)
//  Both use the InteriorOrganizerV3_3 two-phase size expansion + zoom transition
//  and preserve Hanlin's original delicate blue glass visual identity.
//

import SwiftUI
import SwiftData
import Observation
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinChatUI
#if canImport(UIKit)
import UIKit
#endif

// The Morph host supplies the single outer scroll view so its natural child
// height can be measured. Existing standalone/drawer hosts retain scrolling.
private struct HanlinComposerPageScroll<Content: View>: View {
    let intrinsic: Bool
    let showsIndicators: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if intrinsic {
            content()
        } else {
            ScrollView(.vertical, showsIndicators: showsIndicators, content: content)
        }
    }
}

// MARK: - 1. General `+` Popover

@MainActor
struct HanlinComposerGeneralActionsView: View {
    @Bindable var coordinator: HanlinComposerPopupCoordinator
    let capability: HanlinComposerActionBridge.ModelCapabilitySnapshot
    var chatID: UUID? = nil
    let temporaryRecord: Bool
    let isResponding: Bool
    let canObserve: Bool

    // Attachments & prompts
    @Binding var selectedImages: [UIImage]
    @Binding var selectedDocumentURLs: [URL]
    let onInsertPrompt: (String) -> Void
    let availablePrompts: [PromptRepo]
    let onOpenCamera: () -> Void
    let onOpenPhotoLibrary: () -> Void
    let onOpenDocumentPicker: () -> Void
    let onOpenShareInbox: () -> Void
    var miniAppsSession: NativeAppsLaunchSession? = nil
    var capabilityDraft: HanlinComposerDraft? = nil
    var composerCapabilities: [HanlinComposerCapabilityDescriptor] = []
    var editingCapabilityID: Binding<UUID?> = .constant(nil)
    var onAttachCapability: ((HanlinComposerCapabilityDescriptor, String?) -> Void)? = nil

    // Mode toggles
    @Binding var ifSearch: Bool
    @Binding var ifKnowledge: Bool
    @Binding var ifThink: Bool
    @Binding var thinkingLength: Int
    @Binding var ifPlanning: Bool
    @Binding var ifAudio: Bool
    @Binding var selectedImageSize: String
    @Binding var imageReversePrompt: String

    // Availability checks & alerts
    let checkSearchAvailability: () -> Bool
    let checkEmbeddingAvailability: () -> Bool
    @Binding var showSearchAlert: Bool
    @Binding var showKnowledgeAlert: Bool
    let onOpenEmbeddingSettings: () -> Void

    // Parameters
    @Binding var temperature: Double
    @Binding var topP: Double
    @Binding var maxTokens: Int
    @Binding var maxMessagesNum: Int
    let onSaveParameters: () -> Void

    // Composer actions
    let onExpandEditor: () -> Void
    let onSendObserve: () -> Void
    var embeddedInDrawer: Bool = true
    var embeddedInMorph: Bool = false
    var morphHomeOnly: Bool = false
    var enabledCapabilities: [HanlinDetachedCapability] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Query private var userInfos: [UserInfo]
    @State private var mcpProvider = MCPRuntimeProvider.shared
    @State private var selectedMCPServerIDs: Set<UUID> = []
    @State private var nativeToolRevision: Int = 0
    @State private var skillRevision: UInt64 = 0
    @State private var dragTargetItemID: String?
    @AppStorage("hanlin.actionCenter.toolOrder.v1") private var savedToolOrderRaw: String = ""
    @Namespace private var zoomNamespace

    private let compactSize = CGSize(width: 318, height: 420)
    private let expandedSize = CGSize(width: 348, height: 488)

    private var currentSize: CGSize {
        let target = coordinator.generalFrameExpanded ? expandedSize : compactSize
        return coordinator.responsiveSize(target: target)
    }

    private var accentColor: Color {
        temporaryRecord ? .primary : .hanlinHLBluefont
    }

    var body: some View {
        if embeddedInDrawer {
            ZStack(alignment: .top) {
                if let activeRoute = morphHomeOnly ? nil : coordinator.generalNavigationPath.last {
                    Group {
                        switch activeRoute {
                        case .search, .thinking, .creative:
                            conversationModes(filter: activeRoute)
                        case .prompts:
                            promptsSubpage
                        case .parameters:
                            parametersSubpage
                        case .imageSize:
                            imageSizeSubpage
                        case .miniApps:
                            if let miniAppsSession {
                                NativeAppsComposerPage(session: miniAppsSession,
                                    capabilities: composerCapabilities.filter { $0.reference.kind == .miniApp },
                                    attachments: capabilityDraft?.capabilityAttachments ?? [],
                                    onAttach: { onAttachCapability?($0, $1) })
                            }
                        case .capabilities:
                            HanlinComposerCapabilityPage(draft: capabilityDraft,
                                capabilities: composerCapabilities,
                                editingAttachmentID: editingCapabilityID,
                                onAttach: { onAttachCapability?($0, $1) })
                        }
                    }
                    .onAppear {
                        coordinator.generalDestinationDisappeared = false
                    }
                    .onDisappear {
                        coordinator.markGeneralDestinationDisappeared(reduceMotion: reduceMotion)
                    }
                } else {
                    if embeddedInMorph {
                        morphHomePage
                    } else {
                        generalRootPage
                    }
                }
            }
            .onChange(of: coordinator.generalNavigationPath) { _, _ in
                coordinator.handleGeneralNavPathChange(reduceMotion: reduceMotion)
            }
            .frame(maxWidth: .infinity, maxHeight: embeddedInMorph ? nil : .infinity, alignment: .top)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-composer-general-popover")
        } else {
            NavigationStack(path: $coordinator.generalNavigationPath) {
                generalRootPage
                    .navigationDestination(for: ComposerGeneralSubroute.self) { route in
                        Group {
                            switch route {
                            case .search, .thinking, .creative:
                                conversationModes(filter: route)
                            case .prompts:
                                promptsSubpage
                            case .parameters:
                                parametersSubpage
                            case .imageSize:
                                imageSizeSubpage
                            case .miniApps:
                                if let miniAppsSession {
                                    NativeAppsComposerPage(session: miniAppsSession,
                                        capabilities: composerCapabilities.filter { $0.reference.kind == .miniApp },
                                        attachments: capabilityDraft?.capabilityAttachments ?? [],
                                        onAttach: { onAttachCapability?($0, $1) })
                                }
                            case .capabilities:
                                HanlinComposerCapabilityPage(draft: capabilityDraft,
                                    capabilities: composerCapabilities,
                                    editingAttachmentID: editingCapabilityID,
                                    onAttach: { onAttachCapability?($0, $1) })
                            }
                        }
                        .onAppear {
                            coordinator.generalDestinationDisappeared = false
                        }
                        .onDisappear {
                            coordinator.markGeneralDestinationDisappeared(reduceMotion: reduceMotion)
                        }
                    }
            }
            .onChange(of: coordinator.generalNavigationPath) { _, _ in
                coordinator.handleGeneralNavPathChange(reduceMotion: reduceMotion)
            }
            .frame(width: currentSize.width, height: currentSize.height)
            .background(GlassView(style: .systemUltraThinMaterial))
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HanlinControlMetrics.popoverCornerRadius, style: .continuous)
                    .stroke(accentColor.opacity(0.22), lineWidth: 0.8)
                    .allowsHitTesting(false)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-composer-general-popover")
        }
    }

    // MARK: - Root Page (Direct Flat Tool List with Drag-to-Reorder)

    private enum ActionCenterFlatTool: Identifiable, Hashable {
        case onlineSearch
        case knowledgeBag
        case deepThinking
        case planning
        case voiceGeneration
        case imageGeneration
        case systemCalendar
        case systemMaps
        case systemWeather
        case systemCanvas
        case systemCode
        case systemHealth
        case nativeGroup(id: String)
        case mcpServer(id: UUID)
        case skill(id: String)
        case miniApp(id: String)

        var id: String {
            switch self {
            case .onlineSearch: "mode.search"
            case .knowledgeBag: "mode.knowledge"
            case .deepThinking: "mode.thinking"
            case .planning: "mode.planning"
            case .voiceGeneration: "mode.voice"
            case .imageGeneration: "mode.imageGen"
            case .systemCalendar: "system.calendar"
            case .systemMaps: "system.maps"
            case .systemWeather: "system.weather"
            case .systemCanvas: "system.canvas"
            case .systemCode: "system.code"
            case .systemHealth: "system.health"
            case .nativeGroup(let id): "group.\(id)"
            case .mcpServer(let id): "mcp.\(id.uuidString.lowercased())"
            case .skill(let id): "skill.\(id)"
            case .miniApp(let id): "miniapp.\(id)"
            }
        }
    }

    private var savedToolOrder: [String] {
        savedToolOrderRaw.split(separator: ",").map(String.init)
    }

    private func reorderFlatTool(draggedID: String, before targetID: String) {
        guard draggedID != targetID else { return }
        var ids = orderedFlatTools.map(\.id)
        guard let fromIndex = ids.firstIndex(of: draggedID),
              let toIndex = ids.firstIndex(of: targetID)
        else { return }
        let moved = ids.remove(at: fromIndex)
        ids.insert(moved, at: toIndex)
        withAnimation(.snappy(duration: 0.22)) {
            savedToolOrderRaw = ids.joined(separator: ",")
        }
    }

    private var orderedFlatTools: [ActionCenterFlatTool] {
        var items: [ActionCenterFlatTool] = []
        if capability.supportsSearch { items.append(.onlineSearch) }
        if capability.supportsTextGen { items.append(.knowledgeBag) }
        if capability.supportsReasoning { items.append(.deepThinking) }
        if capability.supportsTextGen { items.append(.planning) }
        if capability.supportsVoiceGen { items.append(.voiceGeneration) }
        if capability.supportsImageGen { items.append(.imageGeneration) }

        // Built-in system tools directly in the flat list
        items.append(contentsOf: [
            .systemCalendar,
            .systemMaps,
            .systemWeather,
            .systemCanvas,
            .systemCode,
            .systemHealth
        ])

        // Native assistant tool groups (e.g., Sefaria, Wikipedia, Text Studio)
        for group in NativeToolCatalog.shared.settingsGroups() {
            items.append(.nativeGroup(id: group.id))
        }

        // Installed MCP servers directly by name (no MCP folder grouping!)
        for server in mcpProvider.servers {
            items.append(.mcpServer(id: server.id))
        }

        // Installed skills directly by name (no Skills folder grouping!)
        for skill in HanlinSkillCatalog.shared.allInstalledSkills() {
            items.append(.skill(id: skill.id.rawValue))
        }

        // Available MiniApps directly in the flat list
        for cap in composerCapabilities where cap.reference.kind == .miniApp {
            items.append(.miniApp(id: cap.id))
        }

        let order = savedToolOrder
        guard !order.isEmpty else { return items }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return items.sorted { lhs, rhs in
            let lRank = rank[lhs.id] ?? Int.max
            let rRank = rank[rhs.id] ?? Int.max
            if lRank != rRank { return lRank < rRank }
            return false
        }
    }

    private var formattedTemperatureSubtitle: String {
        if temperature < 0 || temperature > 2.5 || !temperature.isFinite {
            return String(localized: "Default", bundle: HanlinLocalization.bundle)
        }
        return String(format: "Temp %.1f", temperature)
    }

    /// Direct flat Action Center inside the Morph bubble:
    /// 1) Media row (Camera / Photos / Files)
    /// 2) Compact Parameters & Saved Prompts row
    /// 3) Direct flat drag-reorderable list of ALL real tools (no nested box, no MCP/Skills/Tools folders).
    private var morphHomePage: some View {
        let _ = nativeToolRevision
        let _ = skillRevision
        let tools = orderedFlatTools
        return VStack(alignment: .leading, spacing: 10) {
            // 1. Top row: Camera, Photos, Files
            HStack(spacing: 9) {
                if !capability.isLocal {
                    attachmentTile(
                        title: String(localized: "Camera", bundle: HanlinLocalization.bundle),
                        systemImage: "camera.fill",
                        palette: .oceanBlue,
                        identifier: "hanlin-general-camera",
                        disabled: isResponding || selectedImages.count >= 5
                    ) {
                        onOpenCamera()
                    }
                    attachmentTile(
                        title: String(localized: "Photos", bundle: HanlinLocalization.bundle),
                        systemImage: "photo.on.rectangle.angled",
                        palette: .azureSky,
                        identifier: "hanlin-general-photos",
                        disabled: isResponding || selectedImages.count >= 5
                    ) {
                        onOpenPhotoLibrary()
                    }
                }
                attachmentTile(
                    title: String(localized: "Files", bundle: HanlinLocalization.bundle),
                    systemImage: "doc.fill",
                    palette: .cobalt,
                    identifier: "hanlin-general-files",
                    disabled: isResponding || selectedDocumentURLs.count >= 5
                ) {
                    onOpenDocumentPicker()
                }
            }

            #if targetEnvironment(simulator)
            attachmentAcceptanceFixtures
            #endif

            // 2. Quick utility duo: Model Parameters & Saved Prompts (clean, subtle, no nested glass border)
            HStack(spacing: 9) {
                morphQuickUtilityCard(
                    title: String(localized: "Model Parameters", bundle: HanlinLocalization.bundle),
                    subtitle: formattedTemperatureSubtitle,
                    symbol: "slider.horizontal.3",
                    palette: .cobalt,
                    identifier: "tool-parameters"
                ) {
                    coordinator.pushGeneralSubroute(.parameters, reduceMotion: true)
                }

                morphQuickUtilityCard(
                    title: String(localized: "Saved Prompts", bundle: HanlinLocalization.bundle),
                    subtitle: availablePrompts.isEmpty ? nil : "\(availablePrompts.count)",
                    symbol: "text.book.closed.fill",
                    palette: .amber,
                    identifier: "hanlin-general-prompts-button"
                ) {
                    coordinator.pushGeneralSubroute(.prompts, reduceMotion: true)
                }
            }

            Divider()
                .opacity(0.5)

            // 3. Flat, direct, drag-reorderable list of ALL real tools (directly inside the bubble!)
            VStack(spacing: 0) {
                ForEach(Array(tools.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 0) {
                        if dragTargetItemID == item.id {
                            Capsule()
                                .fill(HanlinBadgePalette.oceanBlue.accentColor)
                                .frame(height: 2.5)
                                .padding(.horizontal, 8)
                                .transition(.opacity)
                        }

                        flatToolRow(for: item)
                            .draggable(item.id) {
                                flatToolDragPreview(for: item)
                            }
                            .dropDestination(for: String.self) { droppedIDs, _ in
                                dragTargetItemID = nil
                                guard let draggedID = droppedIDs.first else { return false }
                                reorderFlatTool(draggedID: draggedID, before: item.id)
                                return true
                            } isTargeted: { targeted in
                                if targeted {
                                    dragTargetItemID = item.id
                                } else if dragTargetItemID == item.id {
                                    dragTargetItemID = nil
                                }
                            }

                        if index < tools.count - 1 {
                            Divider()
                                .padding(.leading, 44)
                                .opacity(0.45)
                        }
                    }
                }
            }

            Divider()
                .opacity(0.5)

            // Flat utility rows at bottom (no extra box!)
            VStack(spacing: 0) {
                if capabilityDraft != nil {
                    Button {
                        editingCapabilityID.wrappedValue = nil
                        coordinator.pushGeneralSubroute(.capabilities, reduceMotion: reduceMotion)
                    } label: {
                        HStack(spacing: 12) {
                            HanlinLivelyIconBadge(symbol: "at.badge.plus", palette: .oceanBlue, size: 28)
                            Text(String(localized: "hanlin.composer.capabilities.attach", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color(.tertiaryLabel))
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-composer-open-capabilities")

                    Divider()
                        .padding(.leading, 44)
                        .opacity(0.45)
                }

                Button {
                    onOpenShareInbox()
                } label: {
                    HStack(spacing: 12) {
                        HanlinLivelyIconBadge(symbol: "tray.and.arrow.down.fill", palette: .slate, size: 28)
                        Text("Shared Items", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isResponding)
                .accessibilityIdentifier("hanlin-general-share-inbox")
            }
        }
        .task {
            await mcpProvider.loadIfNeeded(startHost: false)
            if let currentChatID = chatID,
               let selection = try? await mcpProvider.readSelection(chatID: currentChatID, temporary: temporaryRecord) {
                selectedMCPServerIDs = selection
            }
        }
        .onChange(of: SkillStore.shared.revision) { _, rev in
            skillRevision = rev
        }
    }

    private func morphQuickUtilityCard(
        title: String,
        subtitle: String?,
        symbol: String,
        palette: HanlinBadgePalette,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 28, isDimmed: isResponding)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(HanlinTypography.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if let subtitle {
                        Text(subtitle)
                            .font(HanlinTypography.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(Color(.secondarySystemFill).opacity(0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isResponding)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func flatToolRow(for item: ActionCenterFlatTool) -> some View {
        switch item {
        case .onlineSearch:
            flatToggleToolRow(
                title: String(localized: "Online Search", bundle: HanlinLocalization.bundle),
                symbol: "globe",
                palette: .azureSky,
                isOn: Binding(
                    get: { ifSearch },
                    set: { newValue in
                        if !newValue { ifSearch = false }
                        else if checkSearchAvailability() { ifSearch = true }
                        else { showSearchAlert = true }
                    }
                ),
                identifier: "hanlin-general-toggle-search"
            )

        case .knowledgeBag:
            flatToggleToolRow(
                title: String(localized: "Knowledge Bag", bundle: HanlinLocalization.bundle),
                symbol: "books.vertical.fill",
                palette: .oceanBlue,
                isOn: Binding(
                    get: { ifKnowledge },
                    set: { newValue in
                        if !newValue { ifKnowledge = false }
                        else if checkEmbeddingAvailability() { ifKnowledge = true }
                        else { showKnowledgeAlert = true }
                    }
                ),
                identifier: "hanlin-general-toggle-knowledge"
            )

        case .deepThinking:
            VStack(alignment: .leading, spacing: 6) {
                flatToggleToolRow(
                    title: String(localized: "Deep Thinking", bundle: HanlinLocalization.bundle),
                    symbol: "brain.head.profile.fill",
                    palette: .sapphire,
                    isOn: Binding(
                        get: { ifThink },
                        set: { if capability.supportReasoningChange { ifThink = $0 } }
                    ),
                    disabled: !capability.supportReasoningChange,
                    identifier: "hanlin-general-toggle-thinking"
                )
                if ifThink && capability.supportsThinkingLengthMenu {
                    HanlinThinkingLevelPicker(selection: $thinkingLength, capability: capability)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 6)
                }
            }

        case .planning:
            flatToggleToolRow(
                title: String(localized: "Planning & Execution", bundle: HanlinLocalization.bundle),
                symbol: "list.bullet.clipboard.fill",
                palette: .cobalt,
                isOn: $ifPlanning,
                identifier: "hanlin-general-toggle-planning"
            )

        case .voiceGeneration:
            flatToggleToolRow(
                title: String(localized: "Voice Generation", bundle: HanlinLocalization.bundle),
                symbol: "waveform",
                palette: .royalPurple,
                isOn: $ifAudio,
                identifier: "hanlin-general-toggle-audio"
            )

        case .imageGeneration:
            Button {
                coordinator.pushGeneralSubroute(.imageSize, reduceMotion: reduceMotion)
            } label: {
                HStack(spacing: 12) {
                    HanlinLivelyIconBadge(symbol: "paintbrush.pointed.fill", palette: .rose, size: 28, isDimmed: isResponding)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(String(localized: "Image Aspect Ratio & Negative Prompts", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(selectedImageSize)
                            .font(HanlinTypography.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isResponding)
            .accessibilityIdentifier("hanlin-general-imagesize-button")

        case .systemCalendar:
            flatToggleToolRow(
                title: String(localized: "日历提醒", bundle: HanlinLocalization.bundle),
                symbol: "calendar",
                palette: .coral,
                isOn: userInfoToolBinding(\.useCalendar),
                identifier: "hanlin-flat-tool-calendar"
            )

        case .systemMaps:
            flatToggleToolRow(
                title: String(localized: "地图规划", bundle: HanlinLocalization.bundle),
                symbol: "map.fill",
                palette: .emerald,
                isOn: userInfoToolBinding(\.useMap),
                identifier: "hanlin-flat-tool-maps"
            )

        case .systemWeather:
            flatToggleToolRow(
                title: String(localized: "天气查询", bundle: HanlinLocalization.bundle),
                symbol: "cloud.sun.fill",
                palette: .amber,
                isOn: userInfoToolBinding(\.useWeather),
                identifier: "hanlin-flat-tool-weather"
            )

        case .systemCanvas:
            flatToggleToolRow(
                title: String(localized: "信息画布", bundle: HanlinLocalization.bundle),
                symbol: "pencil.and.outline",
                palette: .cobalt,
                isOn: userInfoToolBinding(\.useCanvas),
                identifier: "hanlin-flat-tool-canvas"
            )

        case .systemCode:
            flatToggleToolRow(
                title: String(localized: "代码执行", bundle: HanlinLocalization.bundle),
                symbol: "terminal.fill",
                palette: .midnight,
                isOn: userInfoToolBinding(\.useCode),
                identifier: "hanlin-flat-tool-code"
            )

        case .systemHealth:
            flatToggleToolRow(
                title: String(localized: "健康生活", bundle: HanlinLocalization.bundle),
                symbol: "heart.fill",
                palette: .rose,
                isOn: userInfoToolBinding(\.useHealth),
                identifier: "hanlin-flat-tool-health"
            )

        case .nativeGroup(let groupID):
            if let group = NativeToolCatalog.shared.settingsGroups().first(where: { $0.id == groupID }) {
                flatCustomIconToggleRow(
                    title: group.title,
                    isOn: Binding(
                        get: { NativeToolCatalog.shared.isGroupEnabled(group) },
                        set: { enabled in
                            NativeToolCatalog.shared.setGroupEnabled(enabled, for: group)
                            nativeToolRevision += 1
                        }
                    ),
                    identifier: "hanlin-flat-group-\(group.id)"
                ) {
                    HanlinLivelyIconBadge(
                        symbol: group.systemImage,
                        palette: HanlinBadgePalette.semantic(key: HanlinToolIdentityKey.miniApp(group.id), symbol: group.systemImage),
                        size: 28,
                        isDimmed: isResponding
                    )
                }
            }

        case .mcpServer(let serverID):
            if let server = mcpProvider.servers.first(where: { $0.id == serverID }) {
                let isSelected = selectedMCPServerIDs.contains(server.id)
                flatCustomIconToggleRow(
                    title: MCPServerDisplayName.friendlyName(for: server),
                    isOn: Binding(
                        get: { isSelected },
                        set: { enabled in
                            guard let currentChatID = chatID else { return }
                            let currentTemp = temporaryRecord
                            Task {
                                _ = try? await mcpProvider.applySelectionIntent(
                                    .init(serverID: server.id, isSelected: enabled),
                                    chatID: currentChatID,
                                    temporary: currentTemp
                                )
                                if let refreshed = try? await mcpProvider.readSelection(chatID: currentChatID, temporary: currentTemp) {
                                    selectedMCPServerIDs = refreshed
                                }
                            }
                        }
                    ),
                    identifier: "hanlin-flat-mcp-\(server.slug)"
                ) {
                    MCPServerAppIcon(
                        server: server,
                        presentationIcons: mcpProvider.presentationIcons(for: server.id),
                        size: 28
                    )
                }
            }

        case .skill(let skillRawID):
            if let skill = HanlinSkillCatalog.shared.allInstalledSkills().first(where: { $0.id.rawValue == skillRawID }) {
                let isEnabled = SkillStore.shared.isSkillEnabled(id: skill.id)
                flatCustomIconToggleRow(
                    title: skill.composerDisplayTitle,
                    isOn: Binding(
                        get: { isEnabled },
                        set: { enabled in
                            try? SkillStore.shared.setSkillEnabledPersisting(id: skill.id, enabled: enabled)
                            skillRevision = SkillStore.shared.revision
                        }
                    ),
                    disabled: !SkillStore.shared.isStateAvailable,
                    identifier: "hanlin-flat-skill-\(skill.id.rawValue)"
                ) {
                    HanlinToolIdentityIcon(
                        key: HanlinToolIdentityKey.skill(skill.id.rawValue),
                        symbol: HanlinComposerCapabilities.skillSymbol(skill.id.rawValue),
                        size: 28
                    )
                }
            }

        case .miniApp(let capID):
            if let cap = composerCapabilities.first(where: { $0.id == capID }) {
                let isAttached = capabilityDraft?.capabilityAttachments.contains(where: { $0.capability.id == cap.id }) ?? false
                Button {
                    onAttachCapability?(cap, nil)
                } label: {
                    HStack(spacing: 12) {
                        HanlinToolIdentityIcon(capability: cap, size: 28)
                        Text(cap.title)
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        if isAttached {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(HanlinBadgePalette.oceanBlue.accentColor)
                        } else {
                            Image(systemName: "plus.circle")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isResponding)
                .accessibilityIdentifier("hanlin-flat-miniapp-\(cap.id)")
            }
        }
    }

    private func flatToggleToolRow(
        title: String,
        symbol: String,
        palette: HanlinBadgePalette,
        isOn: Binding<Bool>,
        disabled: Bool = false,
        identifier: String
    ) -> some View {
        flatCustomIconToggleRow(title: title, isOn: isOn, disabled: disabled, identifier: identifier) {
            HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 28, isDimmed: isResponding || disabled)
        }
    }

    private func flatCustomIconToggleRow<Icon: View>(
        title: String,
        isOn: Binding<Bool>,
        disabled: Bool = false,
        identifier: String,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 12) {
            icon()
            Text(title)
                .font(HanlinTypography.subheadline.weight(.medium))
                .foregroundStyle(disabled ? .secondary : .primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(HanlinBadgePalette.oceanBlue.accentColor)
                .disabled(isResponding || disabled)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityIdentifier(identifier)
    }

    private func flatToolDragPreview(for item: ActionCenterFlatTool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(flatToolTitle(for: item))
                .font(HanlinTypography.subheadline.weight(.medium))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func flatToolTitle(for item: ActionCenterFlatTool) -> String {
        switch item {
        case .onlineSearch: String(localized: "Online Search", bundle: HanlinLocalization.bundle)
        case .knowledgeBag: String(localized: "Knowledge Bag", bundle: HanlinLocalization.bundle)
        case .deepThinking: String(localized: "Deep Thinking", bundle: HanlinLocalization.bundle)
        case .planning: String(localized: "Planning & Execution", bundle: HanlinLocalization.bundle)
        case .voiceGeneration: String(localized: "Voice Generation", bundle: HanlinLocalization.bundle)
        case .imageGeneration: String(localized: "Image Aspect Ratio & Negative Prompts", bundle: HanlinLocalization.bundle)
        case .systemCalendar: String(localized: "日历提醒", bundle: HanlinLocalization.bundle)
        case .systemMaps: String(localized: "地图规划", bundle: HanlinLocalization.bundle)
        case .systemWeather: String(localized: "天气查询", bundle: HanlinLocalization.bundle)
        case .systemCanvas: String(localized: "信息画布", bundle: HanlinLocalization.bundle)
        case .systemCode: String(localized: "代码执行", bundle: HanlinLocalization.bundle)
        case .systemHealth: String(localized: "健康生活", bundle: HanlinLocalization.bundle)
        case .nativeGroup(let id): NativeToolCatalog.shared.settingsGroups().first(where: { $0.id == id })?.title ?? id
        case .mcpServer(let id): mcpProvider.servers.first(where: { $0.id == id }).map { MCPServerDisplayName.friendlyName(for: $0) } ?? "MCP"
        case .skill(let id): HanlinSkillCatalog.shared.allInstalledSkills().first(where: { $0.id.rawValue == id })?.composerDisplayTitle ?? id
        case .miniApp(let id): composerCapabilities.first(where: { $0.id == id })?.title ?? id
        }
    }

    private func userInfoToolBinding(_ keyPath: ReferenceWritableKeyPath<UserInfo, Bool>) -> Binding<Bool> {
        Binding(
            get: { userInfos.first?[keyPath: keyPath] ?? true },
            set: { newValue in
                if let existing = userInfos.first {
                    existing[keyPath: keyPath] = newValue
                } else {
                    let created = UserInfo()
                    created[keyPath: keyPath] = newValue
                    modelContext.insert(created)
                }
                try? modelContext.save()
            }
        )
    }

    #if targetEnvironment(simulator)
    @ViewBuilder
    private var attachmentAcceptanceFixtures: some View {
        if AgentRuntimeUIAcceptanceProvider.isEnabled {
            HStack(spacing: HanlinControlMetrics.rowSpacing) {
                Button {
                    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
                    let sampleImage = renderer.image { ctx in
                        UIColor.systemBlue.setFill()
                        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
                    }
                    selectedImages.append(sampleImage)
                    coordinator.closeAll()
                } label: {
                    Label(hanlin: "Sample Image", systemImage: "photo.badge.plus")
                        .font(HanlinTypography.caption.weight(.semibold))
                        .foregroundStyle(accentColor)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-attach-sample-image")

                Button {
                    let tmpURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("sample-attachment.txt")
                    try? "Sample attachment document content for UI acceptance.".write(
                        to: tmpURL,
                        atomically: true,
                        encoding: .utf8
                    )
                    selectedDocumentURLs.append(tmpURL)
                    coordinator.closeAll()
                } label: {
                    Label(hanlin: "Sample Document", systemImage: "doc.badge.plus")
                        .font(HanlinTypography.caption.weight(.semibold))
                        .foregroundStyle(accentColor)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-attach-sample-document")
            }
        }
    }
    #endif

    private var generalRootPage: some View {
        HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: false) {
            VStack(alignment: .leading, spacing: HanlinControlMetrics.sectionSpacing) {
                // Header
                HStack {
                    Label(String(localized: "Add & Modes", bundle: HanlinLocalization.bundle), systemImage: "plus.circle")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    if capability.isLocal {
                        Label(String(localized: "Local Model", bundle: HanlinLocalization.bundle), systemImage: "bolt.horizontal.icloud.fill")
                            .font(HanlinTypography.caption2.weight(.medium))
                            .foregroundStyle(.hanlinHLOrange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.hanlinHLOrange.opacity(0.14), in: Capsule())
                            .accessibilityIdentifier("hanlin-general-local-status-badge")
                    }
                }
                .padding(.horizontal, 4)

                // 1. Attachments Grid (Camera, Photos, Files)
                HStack(spacing: HanlinControlMetrics.rowSpacing) {
                    if !capability.isLocal {
                        attachmentTile(
                            title: String(localized: "Camera", bundle: HanlinLocalization.bundle),
                            systemImage: "camera.fill",
                            identifier: "hanlin-general-camera",
                            disabled: isResponding || selectedImages.count >= 5
                        ) {
                            onOpenCamera()
                        }

                        attachmentTile(
                            title: String(localized: "Photos", bundle: HanlinLocalization.bundle),
                            systemImage: "photo.fill.on.rectangle.fill",
                            identifier: "hanlin-general-photos",
                            disabled: isResponding || selectedImages.count >= 5
                        ) {
                            onOpenPhotoLibrary()
                        }
                    }

                    attachmentTile(
                        title: String(localized: "Files", bundle: HanlinLocalization.bundle),
                        systemImage: "doc.fill",
                        identifier: "hanlin-general-files",
                        disabled: isResponding || selectedDocumentURLs.count >= 5
                    ) {
                        onOpenDocumentPicker()
                    }
                }

                Button {
                    onOpenShareInbox()
                } label: {
                    Label(hanlin: "Shared Items", systemImage: "tray.and.arrow.down")
                        .font(HanlinTypography.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }
                .disabled(isResponding)
                .accessibilityIdentifier("hanlin-general-share-inbox")

                if !capability.supportsMultimodal && !capability.isLocal {
                    Text(String(localized: "Tip: The current model is not a native vision model; attached images will use visual assistance descriptions.", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                #if targetEnvironment(simulator)
                attachmentAcceptanceFixtures
                #endif

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 0.6)

                // R7: Source-faithful horizontal gallery slot (ContentView.swift lines 726-748)
                // Backed by real Hanlin PromptRepo templates ("Saved Prompts"), never fake demo projects.
                savedPromptsGallerySlot

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 0.6)

                if embeddedInMorph {
                    capabilityTiles
                }
                // Shared live controls used by the root and focused capability pages.
                conversationModes(filter: nil)

                Divider()

                // 3. Prompts, Parameters, Long Editor, Observe, and Quick Switch to Tools
                VStack(spacing: 4) {
                    Button {
                        coordinator.pushGeneralSubroute(.prompts, reduceMotion: reduceMotion)
                    } label: {
                        navigationRowLabel(
                            title: String(localized: "Prompt Templates", bundle: HanlinLocalization.bundle),
                            subtitle: availablePrompts.isEmpty ? String(localized: "No unselected templates", bundle: HanlinLocalization.bundle) : String(format: String(localized: "%lld templates available", bundle: HanlinLocalization.bundle), availablePrompts.count),
                            systemImage: "text.book.closed.fill",
                            tint: accentColor
                        )
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "hanlin-general-prompts-row", in: zoomNamespace)
                    .accessibilityIdentifier("hanlin-general-prompts-button")

                    Button {
                        coordinator.pushGeneralSubroute(.parameters, reduceMotion: reduceMotion)
                    } label: {
                        navigationRowLabel(
                            title: String(localized: "Model Parameters", bundle: HanlinLocalization.bundle),
                            subtitle: String(format: "Temp %.1f · Top-P %.1f · %d tokens", temperature, topP, maxTokens),
                            systemImage: "slider.horizontal.3",
                            tint: accentColor
                        )
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "hanlin-general-parameters-row", in: zoomNamespace)
                    .accessibilityIdentifier("hanlin-general-parameters-button")

                    Button {
                        coordinator.switchFromGeneralToTools()
                    } label: {
                        navigationRowLabel(
                            title: String(localized: "Tools, Skills & MCP", bundle: HanlinLocalization.bundle),
                            subtitle: String(localized: "Manage built-in tools, agent skills and MCP", bundle: HanlinLocalization.bundle),
                            systemImage: "hammer.circle.fill",
                            tint: .hanlinHLBrown
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-general-open-tools-button")

                    Button {
                        onExpandEditor()
                    } label: {
                        navigationRowLabel(
                            title: String(localized: "Expand Long Text Editor", bundle: HanlinLocalization.bundle),
                            subtitle: String(localized: "Full screen editing for multi-paragraph prompts", bundle: HanlinLocalization.bundle),
                            systemImage: "arrow.up.left.and.arrow.down.right",
                            tint: accentColor,
                            showsChevron: false
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-general-expand-editor")

                    if canObserve && !isResponding {
                        Button {
                            coordinator.closeAll()
                            onSendObserve()
                        } label: {
                            navigationRowLabel(
                                title: String(localized: "Observe & Continue", bundle: HanlinLocalization.bundle),
                                subtitle: String(localized: "Let the assistant continue the current topic without new input", bundle: HanlinLocalization.bundle),
                                systemImage: "eye.fill",
                                tint: accentColor,
                                showsChevron: false
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hanlin-general-observe-action")
                    }
                }
            }
            .padding(HanlinControlMetrics.pageInset)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var savedPromptsGallerySlot: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(localized: "Saved Prompts", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    coordinator.pushGeneralSubroute(.prompts, reduceMotion: reduceMotion)
                } label: {
                    HStack(spacing: 3) {
                        Text(String(localized: "Browse", bundle: HanlinLocalization.bundle))
                        Image(systemName: "chevron.right")
                            .font(HanlinTypography.fixed(size: 10, weight: .semibold))
                    }
                    .font(HanlinTypography.caption.weight(.medium))
                    .foregroundStyle(accentColor)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            if availablePrompts.isEmpty {
                Button {
                    coordinator.pushGeneralSubroute(.prompts, reduceMotion: reduceMotion)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "text.book.closed")
                            .font(HanlinTypography.subheadline)
                            .foregroundStyle(accentColor)
                            .frame(width: 28, height: 28)
                            .background(accentColor.opacity(0.12), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "No Prompts Available", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(String(localized: "Create or manage templates in Prompt Library", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-drawer-prompts-empty")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(availablePrompts.prefix(6).enumerated()), id: \.element.id) { index, item in
                            Button {
                                onInsertPrompt(item.presentation().content)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "text.quote")
                                            .font(HanlinTypography.caption.weight(.semibold))
                                            .foregroundStyle(accentColor)
                                        Text(item.presentation().name)
                                            .font(HanlinTypography.caption.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                    }
                                    Text(item.presentation().content)
                                        .font(HanlinTypography.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(10)
                                .frame(width: 146, height: 68, alignment: .topLeading)
                                .background(
                                    accentColor.opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(accentColor.opacity(0.18), lineWidth: 0.7)
                                        .allowsHitTesting(false)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(item.presentation().content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("hanlin-drawer-prompt-card-\(index)")
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-drawer-saved-prompts-slot")
    }

    private var capabilityTiles: some View {
        let items: [HanlinDetachedCapability] = [.search, .thinking, .creative, .tools, .skills, .mcp]
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                morphCapabilityRow(
                    title: item.title,
                    subtitle: item.subtitle,
                    symbol: capabilityBadgeSymbol(for: item),
                    palette: capabilityBadgePalette(for: item),
                    identifier: "tool-\(item.id)",
                    enabled: enabledCapabilities.contains(item),
                    showsDivider: index < items.count - 1 || miniAppsSession != nil
                ) {
                    switch item {
                    case .search: coordinator.pushGeneralSubroute(.search, reduceMotion: true)
                    case .thinking: coordinator.pushGeneralSubroute(.thinking, reduceMotion: true)
                    case .creative: coordinator.pushGeneralSubroute(.creative, reduceMotion: true)
                    case .tools: coordinator.switchFromGeneralToTools()
                    case .skills:
                        coordinator.switchFromGeneralToTools()
                        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: true)
                    case .mcp:
                        coordinator.switchFromGeneralToTools()
                        coordinator.pushToolsSubroute(.mcpServers, reduceMotion: true)
                    case .runtimes:
                        coordinator.switchFromGeneralToTools()
                        coordinator.pushToolsSubroute(.toolsCatalog, reduceMotion: true)
                    }
                }
            }
            if miniAppsSession != nil {
                morphCapabilityRow(
                    title: String(localized: "hanlin.morph.miniAppsTitle", bundle: HanlinLocalization.bundle),
                    subtitle: String(localized: "Interfaces in chat", bundle: HanlinLocalization.bundle),
                    symbol: "square.grid.2x2.fill",
                    palette: .azureSky,
                    identifier: "tool-miniApps",
                    enabled: false,
                    showsDivider: false
                ) {
                    coordinator.pushGeneralSubroute(.miniApps, reduceMotion: true)
                }
            }
        }
        .glassEffect(.regular.tint(HanlinMorphStyle.blue.opacity(0.06)),
                     in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(HanlinMorphStyle.azure.opacity(0.18), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    private func capabilityBadgeSymbol(for item: HanlinDetachedCapability) -> String {
        switch item {
        case .search: "globe"
        case .thinking: "brain.head.profile.fill"
        case .creative: "paintbrush.pointed.fill"
        case .tools: "hammer.fill"
        case .skills: "sparkles"
        case .mcp: "puzzlepiece.extension.fill"
        case .runtimes: "terminal.fill"
        }
    }

    private func capabilityBadgePalette(for item: HanlinDetachedCapability) -> HanlinBadgePalette {
        switch item {
        case .search: .azureSky
        case .thinking: .sapphire
        case .creative: .royalPurple
        case .tools: .oceanBlue
        case .skills: .cobalt
        case .mcp: .teal
        case .runtimes: .emerald
        }
    }

    private func morphCapabilityRow(
        title: String,
        subtitle: String,
        symbol: String,
        palette: HanlinBadgePalette,
        identifier: String,
        enabled: Bool = false,
        showsDivider: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 11) {
                    HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 30, isDimmed: isResponding)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(HanlinTypography.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(HanlinTypography.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if enabled {
                        Image(systemName: "checkmark.circle.fill")
                            .font(HanlinTypography.subheadline)
                            .foregroundStyle(HanlinMorphStyle.azure)
                            .accessibilityHidden(true)
                    }
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isResponding)
            .accessibilityIdentifier(identifier)
            .accessibilityValue(enabled ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Open settings", bundle: HanlinLocalization.bundle))

            if showsDivider {
                Divider()
                    .padding(.leading, 53)
                    .opacity(0.6)
            }
        }
    }

    @ViewBuilder
    private func conversationModes(filter: ComposerGeneralSubroute?) -> some View {
                VStack(spacing: 4) {
                    if filter == nil || filter == .search {
                        if capability.supportsSearch {
                            modeToggleRow(
                            title: String(localized: "Online Search", bundle: HanlinLocalization.bundle),
                            subtitle: String(localized: "Search the web and latest reference material in real time", bundle: HanlinLocalization.bundle),
                            systemImage: "globe",
                            tint: .hanlinHLAzure,
                            isOn: Binding(
                                get: { ifSearch },
                                set: { newValue in
                                    if !newValue {
                                        ifSearch = false
                                    } else if checkSearchAvailability() {
                                        ifSearch = true
                                    } else {
                                        showSearchAlert = true
                                    }
                                }
                            ),
                                identifier: "hanlin-general-toggle-search"
                            )
                        }

                        if capability.supportsTextGen {
                          HStack(spacing: 6) {
                            modeToggleRow(
                                title: String(localized: "Knowledge Bag", bundle: HanlinLocalization.bundle),
                                subtitle: String(localized: "Search local vectorized knowledge base", bundle: HanlinLocalization.bundle),
                                systemImage: "backpack.fill",
                                tint: accentColor,
                                isOn: Binding(
                                    get: { ifKnowledge },
                                    set: { newValue in
                                        if !newValue {
                                            ifKnowledge = false
                                        } else if checkEmbeddingAvailability() {
                                            ifKnowledge = true
                                        } else {
                                            showKnowledgeAlert = true
                                        }
                                    }
                                ),
                                identifier: "hanlin-general-toggle-knowledge"
                            )

                            Button {
                                onOpenEmbeddingSettings()
                            } label: {
                                Image(systemName: "slider.horizontal.2.square")
                                    .font(HanlinTypography.footnote)
                                    .foregroundStyle(accentColor)
                                    .padding(7)
                                    .background(accentColor.opacity(0.1), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("hanlin-general-embedding-settings")
                          }
                        }
                    }

                    if (filter == nil || filter == .thinking) && capability.supportsReasoning {
                        VStack(alignment: .leading, spacing: 6) {
                            modeToggleRow(
                                title: String(localized: "Deep Thinking", bundle: HanlinLocalization.bundle),
                                subtitle: capability.supportReasoningChange ? String(localized: "Reason through complex problems and show reasoning summary", bundle: HanlinLocalization.bundle) : String(localized: "The current model enables reasoning by default", bundle: HanlinLocalization.bundle),
                                systemImage: "sparkles",
                                tint: .hanlinHLPurple,
                                isOn: Binding(
                                    get: { ifThink },
                                    set: { newValue in
                                        if capability.supportReasoningChange {
                                            ifThink = newValue
                                        }
                                    }
                                ),
                                disabled: !capability.supportReasoningChange,
                                identifier: "hanlin-general-toggle-thinking"
                            )

                            if ifThink && capability.supportsThinkingLengthMenu {
                                HanlinThinkingLevelPicker(selection: $thinkingLength, capability: capability)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 4)
                            }
                        }
                    }
                    if (filter == nil || filter == .thinking) && capability.supportsTextGen {
                        modeToggleRow(
                            title: String(localized: "Planning & Execution", bundle: HanlinLocalization.bundle),
                            subtitle: String(localized: "Plan tasks step by step before generating answers", bundle: HanlinLocalization.bundle),
                            systemImage: "list.bullet.clipboard.fill",
                            tint: .hanlinHLIndigo,
                            isOn: $ifPlanning,
                            identifier: "hanlin-general-toggle-planning"
                        )
                    }

                    if (filter == nil || filter == .creative) && capability.supportsVoiceGen {
                        modeToggleRow(
                            title: String(localized: "Voice Generation", bundle: HanlinLocalization.bundle),
                            subtitle: String(localized: "Synthesize natural speech for assistant responses", bundle: HanlinLocalization.bundle),
                            systemImage: "waveform",
                            tint: .hanlinHLPink,
                            isOn: $ifAudio,
                            identifier: "hanlin-general-toggle-audio"
                        )
                    }

                    if (filter == nil || filter == .creative) && capability.supportsImageGen {
                        Button {
                            coordinator.pushGeneralSubroute(.imageSize, reduceMotion: reduceMotion)
                        } label: {
                            navigationRowLabel(
                                title: String(localized: "Image Aspect Ratio & Negative Prompts", bundle: HanlinLocalization.bundle),
                                subtitle: String(format: String(localized: "Current aspect ratio: %@", bundle: HanlinLocalization.bundle), selectedImageSize),
                                systemImage: "paintbrush.pointed.fill",
                                tint: .hanlinHLGreen
                            )
                        }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: "hanlin-general-imagesize-row", in: zoomNamespace)
                        .accessibilityIdentifier("hanlin-general-imagesize-button")
                    }
                }

    }

    // MARK: - Subpages

    private var promptsSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph {
                subpageHeader(title: String(localized: "Select Prompt Template", bundle: HanlinLocalization.bundle)) {
                    if !coordinator.generalNavigationPath.isEmpty {
                        coordinator.generalNavigationPath.removeLast()
                    }
                }
            }

            if availablePrompts.isEmpty {
                ContentUnavailableView(
                    String(localized: "No Prompts Available", bundle: HanlinLocalization.bundle),
                    systemImage: "text.book.closed",
                    description: Text(ComposerTemplateCopy.text("prompts.create"))
                )
                .frame(maxWidth: .infinity, maxHeight: embeddedInMorph ? nil : .infinity)
            } else {
                HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: true) {
                    VStack(spacing: 6) {
                        ForEach(availablePrompts, id: \.id) { item in
                            Button {
                                onInsertPrompt(item.presentation().content)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "text.quote")
                                        .foregroundStyle(accentColor)
                                        .fixedSize(horizontal: true, vertical: true)
                                        .frame(minWidth: 24, minHeight: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.presentation().name)
                                            .font(HanlinTypography.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if !item.presentation().content.isEmpty {
                                            Text(item.presentation().content)
                                                .font(HanlinTypography.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(accentColor)
                                }
                                .padding(10)
                                .background(accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(item.presentation().content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("hanlin-prompt-insert-\(item.id.uuidString)")
                        }
                    }
                    .padding(HanlinControlMetrics.pageInset)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var parametersSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph {
                subpageHeader(title: String(localized: "Model Parameters", bundle: HanlinLocalization.bundle)) {
                    if !coordinator.generalNavigationPath.isEmpty {
                        coordinator.generalNavigationPath.removeLast()
                    }
                }
            }

            HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    HanlinInferenceValueControl(
                        String(localized: "Creativity (Temperature)", bundle: HanlinLocalization.bundle),
                        value: $temperature,
                        spec: HanlinInferenceParameterSpec(minimum: 0, maximum: 2,
                            step: 0.1, defaultValue: 0.8),
                        accent: accentColor,
                        format: { String(format: "%.2f", $0) }
                    )
                    .onChange(of: temperature) { _, _ in onSaveParameters() }
                    .accessibilityIdentifier("hanlin-param-temperature-slider")

                    HanlinInferenceValueControl(
                        String(localized: "Sampling Range (Top-P)", bundle: HanlinLocalization.bundle),
                        value: $topP,
                        spec: HanlinInferenceParameterSpec(minimum: 0.1, maximum: 1,
                            step: 0.05, defaultValue: 0.9),
                        accent: accentColor,
                        format: { String(format: "%.2f", $0) }
                    )
                    .onChange(of: topP) { _, _ in onSaveParameters() }
                    .accessibilityIdentifier("hanlin-param-topp-slider")

                    HanlinInferenceValueControl(
                        String(localized: "Max Output Length (Max Tokens)", bundle: HanlinLocalization.bundle),
                        value: Binding(
                            get: { Double(maxTokens) },
                            set: { maxTokens = Int($0) }
                        ),
                        spec: HanlinInferenceParameterSpec(minimum: 512, maximum: 16384,
                            step: 512, defaultValue: 2048),
                        accent: accentColor,
                        format: { String(Int($0)) }
                    )
                    .onChange(of: maxTokens) { _, _ in onSaveParameters() }
                    .accessibilityIdentifier("hanlin-param-maxtokens-slider")

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(String(localized: "Context Memory Turns (Max History)", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption.weight(.semibold))
                            Spacer()
                            Text("\(maxMessagesNum)", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.caption.monospacedDigit())
                                .foregroundStyle(accentColor)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(maxMessagesNum) },
                                set: { maxMessagesNum = Int($0) }
                            ),
                            in: 1...50,
                            step: 1
                        )
                        .tint(accentColor)
                        .onChange(of: maxMessagesNum) { _, _ in onSaveParameters() }
                        .accessibilityIdentifier("hanlin-param-maxmessages-slider")
                        .hanlinPanelDragControl()
                    }
                }
                .padding(14)
            }
            .accessibilityIdentifier("hanlin-general-parameters-page")

            Color.clear
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Model Parameters", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-general-parameters-page")
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-general-parameters-page")
    }

    private var imageSizeSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph {
                subpageHeader(title: String(localized: "Image Generation Settings", bundle: HanlinLocalization.bundle)) {
                    if !coordinator.generalNavigationPath.isEmpty {
                        coordinator.generalNavigationPath.removeLast()
                    }
                }
            }

            VStack(alignment: .leading, spacing: HanlinControlMetrics.sectionSpacing) {
                Text(String(localized: "Select Aspect Ratio", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach([
                    ("square", String(localized: "Square (1:1)", bundle: HanlinLocalization.bundle), "square"),
                    ("landscape", String(localized: "Landscape (4:3 / 16:9)", bundle: HanlinLocalization.bundle), "rectangle"),
                    ("portrait", String(localized: "Portrait (3:4 / 9:16)", bundle: HanlinLocalization.bundle), "rectangle.portrait")
                ], id: \.0) { value, label, icon in
                    Button {
                        selectedImageSize = value
                    } label: {
                        HStack {
                            Image(systemName: icon)
                                .foregroundStyle(selectedImageSize == value ? accentColor : .secondary)
                            Text(label)
                                .font(HanlinTypography.subheadline)
                                .foregroundStyle(.primary)
                            Spacer()
                            if selectedImageSize == value {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(accentColor)
                            }
                        }
                        .padding(10)
                        .background(
                            (selectedImageSize == value ? accentColor.opacity(0.12) : Color(.secondarySystemFill)),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }

                TextField(String(localized: "Negative Prompt (Optional)", bundle: HanlinLocalization.bundle), text: $imageReversePrompt)
                    .font(HanlinTypography.footnote)
                    .padding(10)
                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(14)
            .accessibilityIdentifier("hanlin-general-imagesize-page")
            Spacer()

            Color.clear
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Image Generation Settings", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-general-imagesize-page")
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-general-imagesize-page")
    }

    // MARK: - Helper Subviews

    private func attachmentTile(
        title: String,
        systemImage: String,
        palette: HanlinBadgePalette = .oceanBlue,
        identifier: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                HanlinLivelyIconBadge(symbol: systemImage, palette: palette, size: 28, isDimmed: disabled)
                Text(title)
                    .font(HanlinTypography.caption.weight(.semibold))
                    .foregroundStyle(disabled ? .secondary : .primary)
                    .lineLimit(embeddedInMorph && dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .frame(maxWidth: .infinity, minHeight: HanlinMorphStyle.attachmentMinimumHeight)
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemFill).opacity(0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier(identifier)
    }

    private func modeToggleRow(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        isOn: Binding<Bool>,
        disabled: Bool = false,
        identifier: String
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(HanlinTypography.subheadline.weight(.medium))
                    .foregroundStyle(isOn.wrappedValue ? tint : .secondary)
                    .frame(width: 26, height: 26)
                    .background((isOn.wrappedValue ? tint : Color.secondary).opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(HanlinTypography.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(HanlinTypography.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .tint(tint)
        .disabled(disabled || isResponding)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .accessibilityIdentifier(identifier)
    }

    private func navigationRowLabel(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        showsChevron: Bool = true
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(HanlinTypography.subheadline.weight(.medium))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(HanlinTypography.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(HanlinTypography.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(HanlinTypography.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(.rect(cornerRadius: 10))
    }

    private func subpageHeader(title: String, onBack: @escaping () -> Void) -> some View {
        HStack(spacing: HanlinControlMetrics.rowSpacing) {
            Button(action: onBack) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.backward")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                    Text(String(localized: "Back", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.subheadline.weight(.medium))
                }
                .foregroundStyle(accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(accentColor.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hanlin-general-subpage-back")

            Spacer()

            Text(title)
                .font(HanlinTypography.subheadline.weight(.semibold))

            Spacer()
            Color.clear.frame(width: 48, height: 24)
        }
        .padding(.horizontal, HanlinControlMetrics.pageInset)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }
}

// MARK: - 2. Direct 1-Tap Tools / Skills / MCP / Runtime Popover

@MainActor
@Observable
final class HanlinMCPIntentFeedback {
    private struct Entry {
        let requestID: UUID
        var error: String?
    }
    private var scope: MCPChatSelectionScope?
    private var entries: [UUID: Entry] = [:]

    func setScope(_ newScope: MCPChatSelectionScope?) {
        guard scope != newScope else { return }
        scope = newScope
        entries.removeAll()
    }

    func begin(serverID: UUID, scope: MCPChatSelectionScope) -> UUID {
        setScope(scope)
        let requestID = UUID()
        entries[serverID] = Entry(requestID: requestID, error: nil)
        return requestID
    }

    func finish(serverID: UUID, scope: MCPChatSelectionScope, requestID: UUID, error: String?) {
        guard self.scope == scope, entries[serverID]?.requestID == requestID else { return }
        if let error { entries[serverID]?.error = error }
        else { entries.removeValue(forKey: serverID) }
    }

    func message(for serverID: UUID) -> String? { entries[serverID]?.error }
    func dismiss(serverID: UUID) { entries.removeValue(forKey: serverID) }
    func isCurrent(serverID: UUID, scope: MCPChatSelectionScope, requestID: UUID) -> Bool {
        self.scope == scope && entries[serverID]?.requestID == requestID
    }
}

enum HanlinToolsManagementDestination: String, Identifiable {
    case skills
    case mcp

    var id: String { rawValue }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .skills: SkillCenterView()
        case .mcp: MCPServersSettingsView()
        }
    }
}

struct HanlinToolsManagementSheet: View {
    let destination: HanlinToolsManagementDestination

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            destination.content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(hanlin: "Done") { dismiss() }
                            .accessibilityIdentifier("hanlin-tools-management-done")
                    }
                }
        }
        .accessibilityIdentifier("hanlin-tools-management-\(destination.rawValue)")
    }
}

@MainActor
struct HanlinComposerToolsRootView: View {
    static func applyServerSelection(
        provider: MCPRuntimeProvider,
        serverID: UUID,
        isSelected: Bool,
        chatID: UUID,
        temporary: Bool
    ) async throws -> UInt64 {
        _ = try await provider.applySelectionIntent(
            .init(serverID: serverID, isSelected: isSelected), chatID: chatID, temporary: temporary
        )
        return provider.selectionRevision(chatID: chatID, temporary: temporary)
    }

    static func performServerSelection(
        serverID: UUID, isSelected: Bool, scope: MCPChatSelectionScope, requestID: UUID,
        feedback: HanlinMCPIntentFeedback, isCurrentScope: () -> Bool,
        apply: () async throws -> UInt64, read: () async throws -> Set<UUID>,
        revision: () -> UInt64, publish: (Set<UUID>) -> Void
    ) async {
        do {
            let committedRevision = try await apply()
            let actual = try await read()
            guard !Task.isCancelled, isCurrentScope(), feedback.isCurrent(serverID: serverID, scope: scope, requestID: requestID) else { return }
            if revision() == committedRevision {
                publish(actual)
                feedback.finish(serverID: serverID, scope: scope, requestID: requestID,
                    error: actual.contains(serverID) == isSelected ? nil : String(localized: "MCP selection could not be updated.", bundle: HanlinLocalization.bundle))
            } else {
                // A newer commit may belong to another server; this action still succeeded.
                feedback.finish(serverID: serverID, scope: scope, requestID: requestID, error: nil)
            }
        } catch {
            guard !Task.isCancelled, isCurrentScope(), feedback.isCurrent(serverID: serverID, scope: scope, requestID: requestID) else { return }
            feedback.finish(serverID: serverID, scope: scope, requestID: requestID, error: error.localizedDescription)
        }
    }

    /// Keep the visible value owned by the durable store. A failed write is
    /// reported to the existing Composer surface, never published optimistically.
    static func skillEnabledBinding(
        id: HanlinSkillID, store: SkillStore,
        reportFailure: @escaping (SkillStore.PersistenceFailure?) -> Void
    ) -> Binding<Bool> {
        Binding(
            get: { store.isSkillEnabled(id: id) },
            set: { enabled in
                do {
                    try store.setSkillEnabledPersisting(id: id, enabled: enabled)
                    reportFailure(nil)
                } catch {
                    reportFailure(store.persistenceFailure
                        ?? .init(kind: .write, detail: error.localizedDescription))
                }
            }
        )
    }

    /// Recovery reads the original saved state; it does not repeat a toggle.
    static func reloadSkillState(
        store: SkillStore,
        reportFailure: (SkillStore.PersistenceFailure?) -> Void
    ) {
        do {
            try store.retryStateRecovery()
            reportFailure(nil)
        } catch {
            reportFailure(store.persistenceFailure
                ?? .init(kind: .unavailableState, detail: error.localizedDescription))
        }
    }

    @Bindable var coordinator: HanlinComposerPopupCoordinator
    let chatID: UUID
    let temporaryRecord: Bool
    let capability: HanlinComposerActionBridge.ModelCapabilitySnapshot
    @Binding var ifToolUse: Bool
    var embeddedInDrawer: Bool = true
    var embeddedInMorph: Bool = false
    var enabledCapabilities: [HanlinDetachedCapability] = []
    var capabilityDraft: HanlinComposerDraft? = nil
    var composerCapabilities: [HanlinComposerCapabilityDescriptor] = []
    var onAttachCapability: ((HanlinComposerCapabilityDescriptor, String?) -> Void)? = nil
    let onPresentManagement: (HanlinToolsManagementDestination) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoomNamespace

    @State private var mcpProvider = MCPRuntimeProvider.shared
    @State private var selectedMCPServerIDs: Set<UUID> = []
    @State private var activeLiveContext: LiveContext?
    @State private var selectionError: String?
    @State private var intentFeedback = HanlinMCPIntentFeedback()
    @State private var skillSearchText: String = ""
    @State private var skillPersistenceError: SkillStore.PersistenceFailure?

    private typealias LiveContext = HanlinComposerRefreshContext

    private var liveContext: LiveContext {
        LiveContext(chatID: chatID, temporary: temporaryRecord, selectionRevision: mcpProvider.selectionRevision(chatID: chatID, temporary: temporaryRecord),
                    globallyEnabled: mcpProvider.configuration.isEnabled,
                    serverStates: mcpProvider.servers.map { "\($0.id.uuidString):\($0.isGloballyEnabled):\($0.isEnabledForNewChats)" })
    }

    private var toolGroups: [NativeAssistantToolGroup] { NativeToolCatalog.shared.settingsGroups() }
    private var disabledSkillIDs: Set<String> {
        _ = SkillStore.shared.revision
        return Set(SkillStore.shared.disabledSkillIDs().map(\.rawValue))
    }
    private var allSkills: [HanlinSkillDescriptor] {
        // Use the executable projection for availability. An installed package or
        // a disabled domain is not necessarily callable. Keep explicitly disabled
        // skills visible so the user can turn them back on.
        let catalog = HanlinSkillCatalog.shared
        let disabled = disabledSkillIDs
        let additional = catalog.allInstalledSkills().filter { disabled.contains($0.id.rawValue) }
        return (catalog.allSkills() + additional).sorted {
            $0.composerDisplayTitle.localizedStandardCompare($1.composerDisplayTitle) == .orderedAscending
        }
    }

    private let compactSize = CGSize(width: 326, height: 396)
    private let expandedSize = CGSize(width: 360, height: 496)

    private var currentSize: CGSize {
        let target = coordinator.toolsFrameExpanded ? expandedSize : compactSize
        return coordinator.responsiveSize(target: target)
    }

    private var accentColor: Color {
        temporaryRecord ? .primary : .hanlinHLBluefont
    }

    var body: some View {
        if embeddedInDrawer {
            ZStack(alignment: .top) {
                if let activeRoute = coordinator.toolsNavigationPath.last {
                    Group {
                        switch activeRoute {
                        case .toolsCatalog:
                            toolsCatalogSubpage
                        case .skillsCenter:
                            skillsSubpage
                        case .mcpServers:
                            mcpServersSubpage
                        }
                    }
                    .onAppear {
                        coordinator.toolsDestinationDisappeared = false
                    }
                    .onDisappear {
                        coordinator.markToolsDestinationDisappeared(reduceMotion: reduceMotion)
                    }
                } else {
                    toolsRootPage
                }
            }
            .onChange(of: coordinator.toolsNavigationPath) { _, _ in
                coordinator.handleToolsNavPathChange(reduceMotion: reduceMotion)
            }
            .task(id: liveContext) {
                await refreshLiveState(for: liveContext)
            }
            .onDisappear { intentFeedback.setScope(nil) }
            .frame(maxWidth: .infinity, maxHeight: embeddedInMorph ? nil : .infinity, alignment: .top)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-composer-tools-popover")
        } else {
            NavigationStack(path: $coordinator.toolsNavigationPath) {
                toolsRootPage
                    .navigationDestination(for: ComposerToolsSubroute.self) { route in
                        Group {
                            switch route {
                            case .toolsCatalog:
                                toolsCatalogSubpage
                            case .skillsCenter:
                                skillsSubpage
                            case .mcpServers:
                                mcpServersSubpage
                            }
                        }
                        .onAppear {
                            coordinator.toolsDestinationDisappeared = false
                        }
                        .onDisappear {
                            coordinator.markToolsDestinationDisappeared(reduceMotion: reduceMotion)
                        }
                    }
            }
            .onChange(of: coordinator.toolsNavigationPath) { _, _ in
                coordinator.handleToolsNavPathChange(reduceMotion: reduceMotion)
            }
            .task(id: liveContext) {
                await refreshLiveState(for: liveContext)
            }
            .onDisappear { intentFeedback.setScope(nil) }
            .frame(width: currentSize.width, height: currentSize.height)
            .background(GlassView(style: .systemUltraThinMaterial))
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HanlinControlMetrics.popoverCornerRadius, style: .continuous)
                    .stroke(accentColor.opacity(0.22), lineWidth: 0.8)
                    .allowsHitTesting(false)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-composer-tools-popover")
        }
    }

    // MARK: - Root Page

    @ViewBuilder
    private func managementLink<Label: View>(
        _ destination: HanlinToolsManagementDestination,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if embeddedInDrawer {
            Button { onPresentManagement(destination) } label: { label() }
        } else {
            NavigationLink { destination.content } label: { label() }
        }
    }

    private var toolsRootPage: some View {
        HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(String(localized: "Tools, Skills & MCP", bundle: HanlinLocalization.bundle), systemImage: "hammer.circle.fill")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    if capability.supportsToolUse {
                        Text(ifToolUse ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Paused", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption2.weight(.semibold))
                            .foregroundStyle(ifToolUse ? .hanlinHLBrown : .secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background((ifToolUse ? Color.hanlinHLBrown : Color.secondary).opacity(0.14), in: Capsule())
                    }
                }
                .padding(.horizontal, 4)

                // Master Tool Calling Toggle or Informative Unsupported Banner
                if capability.supportsToolUse {
                    Toggle(isOn: $ifToolUse) {
                        HStack(spacing: HanlinControlMetrics.rowSpacing) {
                            Image(systemName: "hammer.fill")
                                .font(HanlinTypography.caption.weight(.semibold))
                                .foregroundStyle(ifToolUse ? .hanlinHLBrown : .secondary)
                                .frame(width: 24, height: 24)
                                .background((ifToolUse ? Color.hanlinHLBrown : Color.secondary).opacity(0.14), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(String(localized: "Allow tool usage in this chat", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.footnote.weight(.medium))
                                Text(String(localized: "When enabled, the model can call built-in tools, skills, and MCP servers as needed", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .tint(.hanlinHLBrown)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityIdentifier("hanlin-tool-use-toggle")
                } else {
                    HStack(spacing: HanlinControlMetrics.rowSpacing) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.orange)
                        Text(String(format: String(localized: "The current model \"%@\" does not support tool calling. You can still browse and manage skills and MCP.", bundle: HanlinLocalization.bundle), capability.displayName))
                            .font(HanlinTypography.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .padding(6)
                    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityIdentifier("hanlin-tools-model-unsupported-banner")
                }

                Divider()

                // User-facing tool domains; engine diagnostics remain in Settings.
                VStack(spacing: 5) {
                    // 1. Native Tools Catalog
                    Button {
                        coordinator.pushToolsSubroute(.toolsCatalog, reduceMotion: reduceMotion)
                    } label: {
                        domainCard(
                            title: String(localized: "Built-in Tools & Permissions (Tools)", bundle: HanlinLocalization.bundle),
                            subtitle: String(format: String(localized: "%lld tools enabled · %lld tool groups", bundle: HanlinLocalization.bundle), enabledToolsCount, toolGroups.count),
                            systemImage: "hammer.circle.fill",
                            tint: .hanlinHLBrown,
                            enabled: enabledCapabilities.contains(.tools)
                        )
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "hanlin-tools-subroute-catalog", in: zoomNamespace)
                    .accessibilityIdentifier("hanlin-tools-open-catalog")
                    .accessibilityValue(enabledCapabilities.contains(.tools) ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Open settings", bundle: HanlinLocalization.bundle))

                    // 2. Agent Skills
                    Button {
                        coordinator.pushToolsSubroute(.skillsCenter, reduceMotion: reduceMotion)
                    } label: {
                        domainCard(
                            title: String(localized: "Skills", bundle: HanlinLocalization.bundle),
                            subtitle: String(format: ComposerTemplateCopy.text("skills.count"), enabledSkillsCount, allSkills.count),
                            systemImage: "sparkles.rectangle.stack.fill",
                            tint: accentColor,
                            enabled: enabledCapabilities.contains(.skills)
                        )
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "hanlin-tools-subroute-skills", in: zoomNamespace)
                    .accessibilityIdentifier("hanlin-tools-open-skills")
                    .accessibilityValue(enabledCapabilities.contains(.skills) ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Open settings", bundle: HanlinLocalization.bundle))

                    // 3. MCP Servers
                    Button {
                        coordinator.pushToolsSubroute(.mcpServers, reduceMotion: reduceMotion)
                    } label: {
                        domainCard(
                            title: String(localized: "MCP Servers (MCP)", bundle: HanlinLocalization.bundle),
                            subtitle: mcpStatusSummaryText,
                            systemImage: "server.rack",
                            tint: .hanlinHLTeal,
                            enabled: enabledCapabilities.contains(.mcp)
                        )
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "hanlin-tools-subroute-mcp", in: zoomNamespace)
                    .accessibilityIdentifier("hanlin-tools-open-mcp")
                    .accessibilityValue(enabledCapabilities.contains(.mcp) ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Open settings", bundle: HanlinLocalization.bundle))
                }
            }
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.vertical, 6)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func explicitAttachmentPicker(_ kind: HanlinCapabilityKind) -> some View {
        if let capabilityDraft {
            Text("hanlin.composer.capabilities.attachToMessage", bundle: HanlinLocalization.bundle)
                .font(.headline)
            HanlinCapabilityPicker(
                capabilities: composerCapabilities.filter { $0.reference.kind == kind },
                attachments: capabilityDraft.capabilityAttachments,
                onSelect: { onAttachCapability?($0, $1) })
            Divider().padding(.vertical, 6)
            Text("hanlin.composer.capabilities.catalogAvailability", bundle: HanlinLocalization.bundle)
                .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: - Subpage 1: Native Tools Catalog

    private var toolsCatalogSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph { subpageHeader(title: String(localized: "Built-in Tools & Permissions", bundle: HanlinLocalization.bundle)) }

            HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    explicitAttachmentPicker(.tool)
                    ForEach(toolGroups) { group in
                        let groupOn = NativeToolCatalog.shared.isGroupEnabled(group)
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(isOn: Binding(
                                get: { groupOn },
                                set: { enabled in
                                    NativeToolCatalog.shared.setGroupEnabled(enabled, for: group)
                                }
                            )) {
                                HStack(spacing: HanlinControlMetrics.rowSpacing) {
                                    HanlinToolIdentityIcon(key: HanlinToolIdentityKey.miniApp(group.id), symbol: group.systemImage)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(group.title)
                                            .font(HanlinTypography.subheadline.weight(.semibold))
                                        Text(String(format: String(localized: "%lld capabilities", bundle: HanlinLocalization.bundle), group.toolEntries.count))
                                            .font(HanlinTypography.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .tint(accentColor)

                            if groupOn {
                                ForEach(group.toolEntries) { entry in
                                    Toggle(isOn: Binding(
                                        get: { NativeToolCatalog.shared.isEnabled(entry) },
                                        set: { enabled in
                                            NativeToolCatalog.shared.setEnabled(enabled, for: entry)
                                        }
                                    )) {
                                        Label {
                                            Text(entry.title).font(HanlinTypography.subheadline)
                                        } icon: {
                                            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.tool(entry.name),
                                                                   symbol: entry.systemImage)
                                        }
                                    }
                                    .tint(accentColor)
                                    .padding(.leading, 26)
                                }
                            }
                        }
                        .padding(10)
                        .background(Color(.secondarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                    }
                }
                .padding(HanlinControlMetrics.pageInset)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-tools-catalog-page")

            Color.clear
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Built-in Tools & Permissions", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-tools-catalog-page")
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-tools-catalog-page")
    }

    // MARK: - Subpage 2: Agent Skills

    @ViewBuilder
    private func skillToggles(_ skills: [HanlinSkillDescriptor], title: String) -> some View {
        if !skills.isEmpty {
            Text(title).font(.subheadline.weight(.semibold))
            ForEach(skills) { skill in
                Toggle(isOn: Self.skillEnabledBinding(id: skill.id, store: .shared) {
                    skillPersistenceError = $0
                }) {
                    Label {
                        Text(skill.composerDisplayTitle)
                            .font(HanlinTypography.subheadline)
                            .lineLimit(2)
                    } icon: {
                        HanlinToolIdentityIcon(key: HanlinToolIdentityKey.skill(skill.id.rawValue),
                                               symbol: HanlinComposerCapabilities.skillSymbol(skill.id.rawValue))
                    }
                }
                .tint(accentColor)
                .frame(minHeight: 44)
                .disabled(!SkillStore.shared.isStateAvailable)
                .accessibilityIdentifier("hanlin-skill-toggle-\(skill.id.rawValue)")
            }
        }
    }

    @ViewBuilder
    private var skillPersistenceFeedback: some View {
        if let failure = SkillStore.shared.persistenceFailure ?? skillPersistenceError {
            VStack(alignment: .leading, spacing: 8) {
                Label(SkillL10n.string(failure.messageKey), systemImage: "exclamationmark.triangle")
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hanlin-composer-skill-persistence-error")
                Button(SkillL10n.string("Reload saved settings")) {
                    Self.reloadSkillState(store: .shared) { skillPersistenceError = $0 }
                }
                .buttonStyle(.bordered)
                .tint(accentColor)
                .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
                .accessibilityIdentifier("hanlin-composer-skill-reload")
            }
            .accessibilityElement(children: .contain)
        }
    }

    private var skillsSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph {
                subpageHeader(title: String(format: String(localized: "Agent Skills (%lld/%lld)", bundle: HanlinLocalization.bundle), enabledSkillsCount, allSkills.count))
            }

            HanlinSearchField(
                text: $skillSearchText,
                prompt: ComposerTemplateCopy.text("skills.search"),
                accessibilityIdentifier: "hanlin-tools-skills-search",
                tint: accentColor
            )
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.bottom, 6)

            HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    skillPersistenceFeedback
                    let disabled = disabledSkillIDs
                    let matches = filteredSkills
                    skillToggles(matches.filter { !disabled.contains($0.id.rawValue) },
                                 title: ComposerTemplateCopy.text("skills.always"))
                    skillToggles(matches.filter { disabled.contains($0.id.rawValue) },
                                 title: ComposerTemplateCopy.text("skills.more"))
                    if let capabilityDraft {
                        let ids = Set(matches.map { $0.id.rawValue })
                        let attachable = composerCapabilities.filter {
                            $0.reference.kind == .skill && ids.contains($0.reference.capabilityID)
                        }
                        if !attachable.isEmpty {
                            Divider()
                            Text(ComposerTemplateCopy.text("skills.once"))
                                .font(.subheadline.weight(.semibold))
                            HanlinCapabilityPicker(
                                capabilities: attachable,
                                attachments: capabilityDraft.capabilityAttachments,
                                onSelect: { onAttachCapability?($0, $1) })
                                .disabled(!SkillStore.shared.isStateAvailable)
                        }
                    }

                    managementLink(.skills) {
                        HStack {
                            Label(ComposerTemplateCopy.text("skills.manage"), systemImage: "arrow.up.forward.app")
                                .font(HanlinTypography.caption.weight(.semibold))
                                .foregroundStyle(accentColor)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-tools-open-full-skill-center")
                }
                .padding(.horizontal, HanlinControlMetrics.pageInset)
                .padding(.bottom, 10)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-tools-skills-page")

            Color.clear
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Agent Skills", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-tools-skills-page")
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            skillPersistenceError = SkillStore.shared.persistenceFailure
        }
        .onChange(of: SkillStore.shared.persistenceFailure) { _, failure in
            skillPersistenceError = failure
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-tools-skills-page")
    }

    // MARK: - Subpage 3: MCP Servers

    private var mcpServersSubpage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !embeddedInMorph { subpageHeader(title: String(localized: "MCP Servers", bundle: HanlinLocalization.bundle)) }

            HanlinComposerPageScroll(intrinsic: embeddedInMorph, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 8) {
                    explicitAttachmentPicker(.mcp)
                    // Master MCP switch
                    Toggle(isOn: Binding(
                        get: { mcpProvider.configuration.isEnabled },
                        set: { value in
                            Task {
                                await mcpProvider.setEnabled(value)
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(localized: "Enable MCP Globally (global_mcp_enabled)", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.subheadline.weight(.medium))
                            Text(mcpProvider.configuration.isEnabled ? String(localized: "Enabled", bundle: HanlinLocalization.bundle) : String(localized: "Disabled", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.hanlinHLTeal)
                    .padding(10)
                    .background(Color(.secondarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                    .accessibilityIdentifier("hanlin-mcp-global-toggle")

                    if let selectionError {
                        Text(selectionError)
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("hanlin-mcp-selection-error")
                    }

                    if mcpProvider.servers.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "server.rack")
                                .font(HanlinTypography.title3)
                                .foregroundStyle(.secondary)
                            Text(ComposerTemplateCopy.text("mcp.empty"))
                                .font(HanlinTypography.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Text(String(localized: "You can ask the assistant to install servers via chat, or configure them in Settings below.", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(Color(.secondarySystemFill).opacity(0.4), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                        .accessibilityIdentifier("hanlin-tools-mcp-empty")
                    } else {
                        ForEach(mcpProvider.servers) { server in
                            let isSelectedForChat = selectedMCPServerIDs.contains(server.id)
                            let status = mcpProvider.statuses[server.id]
                            let isRunning = (status?.state == .running)
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(isOn: Binding(
                                    get: { isSelectedForChat },
                                    set: { enabled in
                                        let requestChatID = chatID
                                        let requestTemporary = temporaryRecord
                                        let scope = MCPChatSelectionScope(chatID: requestChatID, temporary: requestTemporary)
                                        let requestID = intentFeedback.begin(serverID: server.id, scope: scope)
                                        Task {
                                            await Self.performServerSelection(
                                                serverID: server.id, isSelected: enabled, scope: scope, requestID: requestID,
                                                feedback: intentFeedback,
                                                isCurrentScope: { activeLiveContext?.chatID == requestChatID && activeLiveContext?.temporary == requestTemporary },
                                                apply: { try await Self.applyServerSelection(provider: mcpProvider, serverID: server.id, isSelected: enabled, chatID: requestChatID, temporary: requestTemporary) },
                                                read: { try await mcpProvider.readSelection(chatID: requestChatID, temporary: requestTemporary) },
                                                revision: { mcpProvider.selectionRevision(chatID: requestChatID, temporary: requestTemporary) },
                                                publish: { selectedMCPServerIDs = $0 }
                                            )
                                        }
                                    }
                                )) {
                                    Label {
                                        Text(server.displayName).font(HanlinTypography.subheadline.weight(.semibold))
                                    } icon: {
                                        HanlinToolIdentityIcon(key: HanlinToolIdentityKey.mcp(server.id.uuidString.lowercased()),
                                                               symbol: server.remoteConfiguration == nil ? "server.rack" : "network",
                                                               icons: mcpProvider.presentationIcons(for: server.id))
                                    }
                                }
                                .tint(.hanlinHLTeal)

                                if let error = intentFeedback.message(for: server.id) {
                                    HStack {
                                        Text(error).font(HanlinTypography.caption).foregroundStyle(.red)
                                        Spacer()
                                        Button(String(localized: "Dismiss", bundle: HanlinLocalization.bundle)) { intentFeedback.dismiss(serverID: server.id) }
                                            .font(HanlinTypography.caption)
                                    }
                                    .accessibilityIdentifier("hanlin-mcp-intent-error-\(server.id.uuidString)")
                                }

                                HStack(spacing: 6) {
                                    statusPill(String(localized: "Installed", bundle: HanlinLocalization.bundle), active: true)
                                    statusPill(String(localized: "Enabled", bundle: HanlinLocalization.bundle), active: server.isGloballyEnabled)
                                    statusPill(String(localized: "Chat", bundle: HanlinLocalization.bundle), active: isSelectedForChat)
                                    statusPill(String(localized: "Running", bundle: HanlinLocalization.bundle), active: isRunning)
                                    Spacer()
                                    Button(isRunning ? String(localized: "Restart", bundle: HanlinLocalization.bundle) : String(localized: "Start", bundle: HanlinLocalization.bundle)) {
                                        Task {
                                            if isRunning {
                                                await mcpProvider.restart(server)
                                            } else {
                                                await mcpProvider.start(server)
                                            }
                                        }
                                    }
                                    .font(HanlinTypography.caption2.weight(.semibold))
                                    .foregroundStyle(accentColor)
                                }
                            }
                            .padding(10)
                            .background(Color(.secondarySystemFill).opacity(0.6), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                            .accessibilityIdentifier("hanlin-mcp-server-row-\(server.slug)")
                        }
                    }

                    managementLink(.mcp) {
                        HStack {
                            Label(String(localized: "Open MCP Server Settings & Installation", bundle: HanlinLocalization.bundle), systemImage: "plus.circle.fill")
                                .font(HanlinTypography.caption.weight(.semibold))
                                .foregroundStyle(accentColor)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(HanlinTypography.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-tools-open-full-mcp-settings")
                }
                .padding(HanlinControlMetrics.pageInset)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-tools-mcp-page")

            Color.clear
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "MCP Servers", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-tools-mcp-page")
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-tools-mcp-page")
    }

    // MARK: - Live State Helpers

    private var enabledToolsCount: Int {
        NativeToolCatalog.shared.allEntries().filter {
            NativeToolCatalog.shared.isEffectivelyEnabled($0)
        }.count
    }

    private var enabledSkillsCount: Int {
        HanlinSkillCatalog.shared.allSkills().count
    }

    private var filteredSkills: [HanlinSkillDescriptor] {
        let q = skillSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allSkills }
        return allSkills.filter {
            $0.id.rawValue.lowercased().contains(q)
                || $0.composerDisplayTitle.lowercased().contains(q)
                || $0.title.preferredValue().lowercased().contains(q)
                || $0.summary.preferredValue().lowercased().contains(q)
        }
    }

    private var mcpStatusSummaryText: String {
        guard mcpProvider.configuration.isEnabled else {
            return String(localized: "Globally Disabled · Tap to Configure", bundle: HanlinLocalization.bundle)
        }
        let installedCount = mcpProvider.servers.count
        let runningCount = mcpProvider.servers.filter { mcpProvider.statuses[$0.id]?.state == .running }.count
        return String(format: String(localized: "Installed %lld · Selected in chat %lld · Running %lld", bundle: HanlinLocalization.bundle), installedCount, selectedMCPServerIDs.count, runningCount)
    }

    private func refreshLiveState(for request: LiveContext) async {
        intentFeedback.setScope(MCPChatSelectionScope(chatID: request.chatID, temporary: request.temporary))
        if activeLiveContext?.chatID != request.chatID || activeLiveContext?.temporary != request.temporary {
            selectedMCPServerIDs = []
            selectionError = nil
        }
        activeLiveContext = request
        NativeToolCatalog.shared.ensureBuiltinsRegistered()
        await mcpProvider.loadIfNeeded(startHost: false)
        await HanlinComposerSelectionRefresh.perform(
            request: request,
            current: { activeLiveContext },
            revision: { mcpProvider.selectionRevision(chatID: request.chatID, temporary: request.temporary) },
            read: { try await mcpProvider.readSelection(chatID: request.chatID, temporary: request.temporary) },
            publish: { result in
                switch result {
                case .success(let selection): selectedMCPServerIDs = selection; selectionError = nil
                case .failure(let error): selectionError = error.localizedDescription
                }
            }
        )
    }

    private func domainCard(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        enabled: Bool = false
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(HanlinTypography.fixed(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(HanlinTypography.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(HanlinTypography.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Image(systemName: enabled ? "checkmark.circle.fill" : "chevron.forward")
                .font(HanlinTypography.caption.weight(.semibold))
                .foregroundStyle(enabled ? accentColor : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(enabled ? accentColor.opacity(0.13) : Color(.secondarySystemFill).opacity(0.55), in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous)
                .strokeBorder(enabled ? accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contentShape(.rect(cornerRadius: 12))
    }

    private func statusPill(_ label: String, active: Bool) -> some View {
        Text("\(label): \(active ? "✓" : "–")", bundle: HanlinLocalization.bundle)
            .font(HanlinTypography.fixed(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(active ? Color.hanlinHLTeal : .secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background((active ? Color.hanlinHLTeal : Color.secondary).opacity(0.12), in: Capsule())
    }

    private func subpageHeader(title: String) -> some View {
        HStack(spacing: HanlinControlMetrics.rowSpacing) {
            Button {
                if !coordinator.toolsNavigationPath.isEmpty {
                    coordinator.toolsNavigationPath.removeLast()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.backward")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                    Text(String(localized: "Back", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.subheadline.weight(.medium))
                }
                .foregroundStyle(accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(accentColor.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hanlin-tools-subpage-back")

            Spacer()

            Text(title)
                .font(HanlinTypography.subheadline.weight(.semibold))
                .lineLimit(1)

            Spacer()
            Color.clear.frame(width: 48, height: 24)
        }
        .padding(.horizontal, HanlinControlMetrics.pageInset)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }
}
