import HanlinLocalization
//
//  HanlinCompactChatWorkspace.swift
//  AI_HLY
//
//  Source-faithful compact workspace host ported from
//  InteriorOrganizerV3_3.swiftpm/AppModule/ContentView.swift (lines 293-405).
//  Owns one keyboard-resizing vertical stack around the original NavigationStack,
//  `@Namespace private var libraryZoom`, and one persistent anchored composer dock
//  shared across the Home screen (`composerKey == "new"`) and any pushed
//  chat destination (`.chat(UUID)`), while hiding the dock in `.allConversations`.
//  ListView keeps this same host in its detail column across compact/wide changes.
//

import HanlinChatUI
import HanlinHostContracts
import SwiftUI
import SwiftData
import UIKit

enum HanlinCompactWorkspaceRoute: Hashable, Sendable {
    case allConversations
    case chat(UUID)
    case appHistory(String)
    case sharedConversation(UUID, originApp: String)

    var sharedHistoryRoute: HanlinSharedHistoryRoute? {
        switch self {
        case .appHistory(let appID): .appHistory(appID)
        case .sharedConversation(let id, let appID): .conversation(id, originApp: appID)
        case .allConversations, .chat: nil
        }
    }

    // A sidebar selection replaces the active workspace. Only the dedicated
    // zoom destination is a parent that the user can navigate back to.
    enum LibraryOrigin {
        case sidebar, allConversations

        var parentPath: [HanlinCompactWorkspaceRoute] {
            self == .allConversations ? [.allConversations] : []
        }
    }

    // A width change is not a new navigation request. Keep the library
    // ancestor when returning to the same chat, but never revive a stale
    // conversation after the user selected a different one in the wide pane.
    static func returningToCompact(
        previous: [Self], selectedChatID: UUID?, sharedRoute: HanlinSharedHistoryRoute?
    ) -> [Self] {
        if let sharedRoute {
            return previous.last?.sharedHistoryRoute == sharedRoute ? previous : path(for: sharedRoute)
        }
        if previous.last == .allConversations { return previous }
        guard let selectedChatID else { return [] }
        return previous.last == .chat(selectedChatID) ? previous : [.chat(selectedChatID)]
    }

    static func path(for route: HanlinSharedHistoryRoute) -> [Self] {
        switch route {
        case .appHistory(let appID): [.appHistory(appID)]
        case .conversation(let id, let appID):
            [.appHistory(appID), .sharedConversation(id, originApp: appID)]
        }
    }
}

@MainActor
struct HanlinCompactChatWorkspace: View {
    let chatRecords: [ChatRecords]
    let displayedChat: HanlinWorkspaceChatMount?
    let waitingChatID: UUID?
    let allModels: [AllModels]
    @Binding var path: [HanlinCompactWorkspaceRoute]
    @Binding var searchText: String
    let matchedSnippets: [UUID: (AttributedString, UUID)]
    let loadHistoryMessages: Bool
    let forceRefresh: Bool

    let onOpenSafariGuide: () -> Void
    let onCreateAuthorizedNewChat: (UUID?) -> ChatRecords?
    let onTogglePin: (ChatRecords) -> Void
    let onEditRecord: (ChatRecords) -> Void
    let onDeleteRecord: (ChatRecords) -> Void
    let onRefresh: () -> Void
    @Bindable var sessionBridge: HanlinActiveComposerSessionBridge
    let onOpenProfile: () -> Void
    let onOpenMiniApps: () -> Void
    let onOpenVision: () -> Void
    var onOpenLibrary: () -> Void = {}
    var onCreateAuthorizedNewChatForNavigation: ((UUID?) throws -> ChatRecords)? = nil
    var compactPresentation: Binding<Bool> = .constant(true)
    private var isCompact: Bool { compactPresentation.wrappedValue }
    @State private var showsHistory = false
    @State private var navigationEpoch = UUID()
    #if targetEnvironment(simulator)
    private static let navigationReadback = HanlinDynamicTypeAcceptanceProbe.isEnabled ? NavigationReadback() : nil

    @MainActor
    private final class NavigationReadback {
        private var remaining = 24
        private var active = false

        func begin(current: [HanlinCompactWorkspaceRoute]) {
            active = true
            record("view-all-request", from: current, to: current + [.allConversations])
        }

        func record(_ event: String, from: [HanlinCompactWorkspaceRoute], to: [HanlinCompactWorkspaceRoute]) {
            guard active, remaining > 0 else { return }
            remaining -= 1
            NSLog("HANLIN_COMPACT_NAVIGATION_READBACK %@ %@ -> %@ same=%@",
                  event, Self.shape(from), Self.shape(to), from == to ? "true" : "false")
        }

        private static func shape(_ path: [HanlinCompactWorkspaceRoute]) -> String {
            if path.isEmpty { return "home" }
            return path.map { route in
                switch route {
                case .allConversations: "all"
                case .chat: "chat"
                case .appHistory: "app-history"
                case .sharedConversation: "shared-chat"
                }
            }.joined(separator: "/")
        }
    }
    #endif
    @State private var hasInitializedHomeModel = false
    @Query private var apiKeys: [APIKeys]
    @Environment(\.hanlinSharedHistoryCoordinator) private var sharedHistory
    @Environment(\.modelContext) private var modelContext

    @Namespace private var libraryZoom
    @State private var dockHeight: CGFloat = 176
    @State private var composerViewportBottom: CGFloat?
    @State private var workspaceSize: CGSize = .zero
    @State private var navigationContentTop: CGFloat = 0
    @State private var keyboardOwner = HanlinCompactKeyboardOwner()
    @State private var keyboardOverlap: CGFloat = 0
    @State private var isComposerPanelInputFocused = false
    @State private var matchedMessageIDByChat: [UUID: UUID] = [:]
    @FocusState private var isCompactComposerInputActive: Bool

    // Dummy bindings used only when the persistent dock is bound to the Home ("new") draft
    @State private var homeShowScrollToBottom: Bool = false
    @State private var homeNeedScrollToBottom: Bool = false
    @State private var homeIsMultiSelectMode: Bool = false
    @State private var homeSelectedMessageIDs: Set<UUID> = []
    @State private var homeChatTemps: [ChatMessages] = []
    @State private var homeIsResponding: Bool = false

    // MARK: - Responsive Width Threshold & Route Helpers (§1 R1, §4.5, §7A.4)

    /// Measured container width threshold below which iPad windows (Split View / Stage Manager)
    /// switch from the wide `NavigationSplitView` to the compact workspace.
    static let compactWidthThreshold: CGFloat = 640

    static func effectiveContainerWidth(
        measuredWidth: CGFloat,
        simulatedWidthEnvironment: String? = ProcessInfo.processInfo.environment["HANLIN_SIMULATE_CONTAINER_WIDTH"]
    ) -> CGFloat {
        if let raw = simulatedWidthEnvironment,
           let parsed = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
           parsed > 0 {
            return CGFloat(parsed)
        }
        return measuredWidth
    }

    static func shouldUseCompactWorkspace(
        isPhoneIdiom: Bool,
        horizontalSizeClass: UserInterfaceSizeClass?,
        availableWidth: CGFloat
    ) -> Bool {
        if isPhoneIdiom {
            return true
        }
        if availableWidth > 0 {
            return availableWidth < compactWidthThreshold
        }
        return horizontalSizeClass == .compact
    }

    static func isComposerVisible(for path: [HanlinCompactWorkspaceRoute]) -> Bool {
        switch path.last {
        case .allConversations?, .appHistory?, .sharedConversation?: false
        case .chat?, nil: true
        }
    }

    static func activeComposerKey(for path: [HanlinCompactWorkspaceRoute]) -> String {
        if case .chat(let id) = path.last {
            return id.uuidString
        }
        return "new"
    }

    private var composerVisible: Bool {
        Self.isComposerVisible(for: path)
    }

    private var activeComposerKey: String {
        Self.activeComposerKey(for: path)
    }

    private var activeChatID: UUID? {
        if case .chat(let id) = path.last {
            return id
        }
        return nil
    }

    private var primaryBackAction: (() -> Void)? {
        guard isCompact, path.count == 1, let id = activeChatID, !showsHistory else { return nil }
        return {
            guard isCompact, path == [.chat(id)], !showsHistory else { return }
            navigate { withAnimation { path.removeLast() } }
        }
    }

    private func navigate(validating: @escaping @MainActor () throws -> Void = {},
                          perform: @escaping @MainActor () throws -> Void) {
        let route = $path, expectedPath = path
        let epoch = $navigationEpoch, expectedEpoch = navigationEpoch
        sessionBridge.requestNavigationWithRecovery(
            expectedSessionID: sessionBridge.activeEndpoint?.sessionID ?? sessionBridge.expectedActiveSessionID,
            validating: {
                guard route.wrappedValue == expectedPath, epoch.wrappedValue == expectedEpoch else {
                    throw HanlinComposerInputCommitError.replaced
                }
                try validating()
            }, perform: perform)
    }

    private func requireDestination(_ record: ChatRecords, id: UUID) throws {
        guard record.id == id, record.modelContext === modelContext else { throw HanlinComposerInputCommitError.replaced }
        let rows = try modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        guard rows.count == 1, rows.first === record else { throw HanlinComposerInputCommitError.replaced }
    }

    private func createChatForNavigation() throws -> ChatRecords {
        if let onCreateAuthorizedNewChatForNavigation {
            return try onCreateAuthorizedNewChatForNavigation(nil)
        }
        // Preserve the original optional callback for existing hosts, while a
        // refused creation remains a failed destination instead of a fake exit.
        guard let record = onCreateAuthorizedNewChat(nil) else {
            throw HanlinComposerInputCommitError.destinationUnavailable
        }
        return record
    }

    private var guardedPath: Binding<[HanlinCompactWorkspaceRoute]> {
        Binding(get: { path }, set: { proposed in
            #if targetEnvironment(simulator)
            Self.navigationReadback?.record("native-proposed", from: path, to: proposed)
            #endif
            guard proposed != path else { return }
            navigate {
                #if targetEnvironment(simulator)
                Self.navigationReadback?.record("native-commit", from: path, to: proposed)
                #endif
                path = proposed
            }
        })
    }

    var body: some View {
        // NavigationStack receives keyboard insets in its own UIKit content
        // host. The persistent sibling dock needs the same visible viewport;
        // the outer workspace owns keyboard avoidance for both children.
        HanlinSidebarReveal(isPresented: $showsHistory, reservesBackGesture: !path.isEmpty,
                            aboveDockedKeyboard: keyboardOverlap > 0,
                            onPrimaryBack: primaryBackAction, isEnabled: compactPresentation) { bottomInset in
            historySidebar(bottomInset: bottomInset)
        } content: { insets in
            workspaceSurface(insets: insets)
        }
        .modifier(HanlinCompactKeyboardAvoidance(owner: keyboardOwner, keyboardOverlap: $keyboardOverlap))
        .onChange(of: showsHistory) { _, presented in
            keyboardOwner.setHistoryPresented(isCompact && presented)
            if isCompact && presented {
                isCompactComposerInputActive = false
                keyboardOwner.editor?.resignFirstResponder()
            }
        }
        .onChange(of: isCompact) { _, compact in
            // The same detail, path, native field and endpoint remain mounted.
            // Only the compact overlay closes when its native sidebar appears.
            if !compact { showsHistory = false }
        }
        .onChange(of: path) { oldPath, newPath in
            #if targetEnvironment(simulator)
            Self.navigationReadback?.record("path-observed", from: oldPath, to: newPath)
            #endif
            showsHistory = false
            isCompactComposerInputActive = false
            sessionBridge.expectedActiveSessionID = activeChatID

            // If leaving a pending first-turn chat before handoff completed, cancel cleanly
            if let pendingTarget = sessionBridge.pendingFirstTurn?.targetChatID,
               sessionBridge.pendingFirstTurn?.isPendingHandoff == true,
               !newPath.contains(.chat(pendingTarget)) {
                sessionBridge.cancelPendingFirstTurn(reason: "Navigated away from pending chat destination.")
            }
            _ = oldPath
        }
        .onAppear {
            keyboardOwner.setHistoryPresented(isCompact && showsHistory)
            sessionBridge.expectedActiveSessionID = activeChatID
            if !hasInitializedHomeModel,
               let defaultIndex = HanlinDefaultChatPolicy.creationModelIndex(in: allModels, providers: apiKeys) {
                sessionBridge.homeSelectedModelIndex = defaultIndex
                hasInitializedHomeModel = true
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isCompact ? "hanlin-compact-chat-workspace" : "hanlin-wide-chat-workspace")
        .onDisappear {
            // A full-screen sidebar destination can temporarily cover this
            // workspace. Preserve its history/draft state for the return.
            keyboardOwner.setHistoryPresented(false)
            navigationEpoch = UUID()
            sessionBridge.cancelNavigationPreparation()
        }
    }

    private func workspaceSurface(insets: EdgeInsets) -> some View {
        let endpoint = mountedEndpointForActiveRoute
        let models = (endpoint?.modelTemp.isEmpty == false) ? (endpoint?.modelTemp ?? allModels) : allModels
        let index = (endpoint?.selectedModelIndex ?? $sessionBridge.homeSelectedModelIndex).wrappedValue
        let busy = (endpoint?.isResponding ?? $homeIsResponding).wrappedValue
        let multiSelect = (endpoint?.isMultiSelectMode ?? $homeIsMultiSelectMode).wrappedValue
        return Group {
            if UIDevice.current.userInterfaceIdiom == .phone {
                VStack(spacing: 0) {
                    navigationRoot(availableHeight: max(0, workspaceSize.height - (composerVisible ? dockHeight : 0)))
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    persistentComposer(insets: insets)
                }
            } else {
                // The UIKit split hosts this whole workspace without adopting
                // its NavigationStack. Its original sibling dock stays mounted
                // while only the navigation pane pushes a conversation.
                VStack(spacing: 0) {
                    navigationRoot(availableHeight: max(0, workspaceSize.height - (composerVisible ? dockHeight : 0)))
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    persistentComposer(insets: insets)
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .modifier(HanlinOriginalThinkingOverlayHost(
            conversationKey: activeComposerKey,
            model: composerVisible && models.indices.contains(index) ? models[index] : nil,
            ifThink: endpoint?.ifThink ?? $sessionBridge.homeIfThink,
            thinkingLength: endpoint?.thinkingLength ?? $sessionBridge.homeThinkingLength,
            allowsInteraction: composerVisible && (activeChatID == nil || endpoint != nil)
                && !(isCompact && showsHistory) && !busy && !multiSelect))
        // Both flexible slots accept the same keyboard-time proposal. The
        // outer effect keeps this exact subtree mounted while revealing History.
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            workspaceSize = newSize
        }
        .compactWorkspaceGeometryProbe("workspace")
        .animation(.spring(response: 0.36, dampingFraction: 0.88), value: composerVisible)
    }

    static func composerViewportHeight(bottom: CGFloat, navigationTop: CGFloat, safeAreaTop: CGFloat) -> CGFloat {
        max(0, bottom - max(navigationTop, safeAreaTop))
    }

    @ViewBuilder
    private func persistentComposer(insets: EdgeInsets) -> some View {
        if composerVisible {
            // The persistent dock is a sibling of NavigationStack. Reserve the
            // active content's actual native navigation boundary, including its
            // safe area, so a large-font draft cannot consume the bar's space.
            // The keyboard-adjusted dock can end above the workspace's
            // nominal height when safe areas change during rotation.
            anchoredComposer(availableSize: CGSize(
                width: max(0, workspaceSize.width - insets.leading - insets.trailing),
                height: Self.composerViewportHeight(
                    bottom: composerViewportBottom ?? workspaceSize.height,
                    navigationTop: navigationContentTop, safeAreaTop: insets.top)),
                workspaceInsets: insets)
                .padding(.leading, insets.leading)
                .padding(.trailing, insets.trailing)
                .onPreferenceChange(HanlinComposerFieldFocusPreferenceKey.self) { focused in
                    isComposerPanelInputFocused = focused
                }
                .background {
                    HanlinCompactSearchFocusRegistration(
                        owner: keyboardOwner, isFocused: isComposerPanelInputFocused
                    )
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                }
                .onDisappear { isComposerPanelInputFocused = false }
                .compactWorkspaceGeometryProbe("composer")
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).maxY
                } action: { bottom in
                    guard bottom.isFinite, composerViewportBottom != bottom else { return }
                    composerViewportBottom = bottom
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private func historySidebar(bottomInset: CGFloat) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            // The native list keeps its navigation and search chrome. The
            // reveal host owns the bottom actions and their hit region across
            // an iPad window resize, outside the list destination's inset.
            VStack(spacing: 0) {
                HanlinCompactHistoryNavigationHost {
                    NavigationStack {
                        historySidebarContent
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                historySidebarActions
            }
        } else {
            // Keep the footer outside the searchable navigation stack so its
            // layout does not update the native search controller's safe area.
            VStack(spacing: 0) {
                NavigationStack {
                    historySidebarContent
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                historySidebarActions
                    .padding(.bottom, bottomInset)
            }
        }
    }

    private var historySidebarContent: some View {
        conversationLibrary(from: .sidebar, isPresented: showsHistory)
            .navigationTitle(Text("History", bundle: HanlinLocalization.bundle))
            .toolbar {
                if showsHistory {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { navigate { onOpenVision() } } label: {
                            Label(hanlin: "视觉", systemImage: "eye")
                        }
                        .accessibilityIdentifier("hanlin-vision-tab")
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        historyToggle(open: true)
                    }
                }
            }
    }

    private var historySidebarActions: some View {
        HanlinSidebarActions(onOpenSettings: { navigate { onOpenProfile() } },
            onNewChat: {
                guard isCompact, showsHistory else { return }
                navigate {
                    let record = try createChatForNavigation()
                    guard let id = record.id else { throw HanlinComposerInputCommitError.destinationUnavailable }
                    showsHistory = false
                    path = [.chat(id)]
                }
            })
            .background(Color.hanlinHLSidebarBackground.ignoresSafeArea(.container, edges: .bottom))
            .accessibilityHidden(true, isEnabled: !showsHistory)
    }

    private var historyButton: some View {
        historyToggle(open: false)
    }

    private func historyToggle(open: Bool) -> some View {
        let activity = HanlinConversationHistory.sidebarActivity(records: chatRecords,
            current: activeChatID, context: modelContext)
        return Button {
            guard isCompact, showsHistory == open else { return }
            showsHistory.toggle()
        } label: {
            CompactHistoryGlyph(activity: activity)
        }
        .accessibilityLabel(Text(open ? "Hide Sidebar" : "Show Sidebar", bundle: HanlinLocalization.bundle))
        .accessibilityValue(Text(verbatim: activity.accessibilityText))
        .accessibilityIdentifier(open ? "hanlin-history-done" : "hanlin-history-open")
    }

    private struct CompactHistoryGlyph: View {
        @Environment(\.hanlinSidebarProgress) private var progress
        let activity: HanlinConversationActivity

        var body: some View {
            HanlinSidebarGlyph(progress: progress, activity: activity)
        }
    }

    // MARK: - Navigation Root (ContentView.swift lines 349-380)

    private func navigationRoot(availableHeight: CGFloat) -> some View {
        // NavigationStack can report its top exclusion in both the content origin
        // and safe-area inset. Reserve that boundary once in the dock's coordinate space.
        let showsRoot = path.isEmpty
        return NavigationStack(path: guardedPath) {
            compactHomeScreen(availableHeight: availableHeight)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    showsRoot
                        ? max(proxy.frame(in: .global).minY, proxy.safeAreaInsets.top)
                        : 0
                } action: { top in
                    if path.isEmpty { observeNavigationContentTop(top) }
                }
                .compactWorkspaceGeometryProbe("home-navigation-content")
                .navigationTitle(Text("Hanlin", bundle: HanlinLocalization.bundle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if isCompact {
                        ToolbarItem(placement: .topBarLeading) {
                            historyButton
                        }
                        if loadHistoryMessages {
                            ToolbarItem(placement: .topBarTrailing) {
                                ProgressView()
                                    .accessibilityLabel(Text("正在加载...", bundle: HanlinLocalization.bundle))
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        HanlinPrivateChatEntry(capture: {
                            guard path.isEmpty, sessionBridge.expectedActiveSessionID == nil,
                                  sessionBridge.navigationPreparationID == nil, !homeIsResponding,
                                  sessionBridge.homeDraft.quoteSnapshot.isEmpty else { return nil }
                            let index = sessionBridge.homeSelectedModelIndex
                            return HanlinPrivateInput(text: sessionBridge.homeMessage,
                                capabilities: sessionBridge.homeDraft.capabilitySnapshot,
                                images: sessionBridge.homeSelectedImages,
                                documents: sessionBridge.homeSelectedDocumentURLs,
                                urls: sessionBridge.homeSelectedURLs, prompts: sessionBridge.homeSelectedPrompts,
                                modelID: allModels.indices.contains(index) ? allModels[index].id : nil)
                        }, restore: { input in
                            guard path.isEmpty, sessionBridge.expectedActiveSessionID == nil,
                                  sessionBridge.navigationPreparationID == nil, !homeIsResponding else { return false }
                            sessionBridge.homeMessage = input.text
                            sessionBridge.homeDraft.capabilityAttachments = input.capabilities
                            sessionBridge.homeSelectedImages = input.images
                            sessionBridge.homeSelectedDocumentURLs = input.documents
                            sessionBridge.homeSelectedURLs = input.urls
                            sessionBridge.homeSelectedPrompts = input.prompts
                            if let id = input.modelID, let index = allModels.firstIndex(where: { $0.id == id }) {
                                sessionBridge.homeSelectedModelIndex = index
                            }
                            return true
                        })
                        .disabled(loadHistoryMessages || sessionBridge.navigationPreparationID != nil)
                    }
                }
                .navigationDestination(for: HanlinCompactWorkspaceRoute.self) { route in
                    let isTopRoute = path.last == route
                    destinationView(for: route)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            isTopRoute
                                ? max(proxy.frame(in: .global).minY, proxy.safeAreaInsets.top)
                                : 0
                        } action: { top in
                            if path.last == route { observeNavigationContentTop(top) }
                        }
                        .compactWorkspaceGeometryProbe("chat-navigation-content")
                }
        }
    }

    private func observeNavigationContentTop(_ top: CGFloat) {
        guard top.isFinite, top >= 0, abs(top - navigationContentTop) > 0.5 else { return }
        navigationContentTop = top
    }

    @ViewBuilder
    private func destinationView(for route: HanlinCompactWorkspaceRoute) -> some View {
        switch route {
        case .allConversations:
            conversationLibrary(from: .allConversations, isPresented: true)
                .navigationTransition(.zoom(sourceID: "all-conversations", in: libraryZoom))
                .toolbarVisibility(.visible, for: .navigationBar)

        case .appHistory(let appID):
            if let sharedHistory {
                HanlinAppHistoryView(coordinator: sharedHistory, appID: appID) { summary in
                    navigate { path.append(.sharedConversation(summary.conversationID, originApp: summary.origin.app)) }
                }
            } else {
                HanlinSharedHistoryUnavailable()
            }

        case .sharedConversation(let id, let originApp):
            if let sharedHistory {
                HanlinSharedHistoryConversationView(coordinator: sharedHistory,
                    conversationID: id, originApp: originApp)
                    .id(id)
                    .navigationBarBackButtonHidden(!isCompact)
                    .toolbar {
                        if !isCompact {
                            ToolbarItem(placement: .topBarLeading) {
                                Button {
                                    guard path.last == route else { return }
                                    navigate { path.removeLast() }
                                } label: {
                                    Label(HanlinSharedHistoryText.value("back_to_history", "Back to app history"),
                                          systemImage: "chevron.backward")
                                }
                                .accessibilityIdentifier("hanlin-shared-back-to-history")
                            }
                        }
                    }
            } else {
                HanlinSharedHistoryUnavailable()
            }

        case .chat(let id):
            if waitingChatID == id {
                ProgressView()
            } else if let displayedChat, let record = chatRecords.first(where: { $0.id == id }),
               displayedChat.record === record {
                ChatViewWrapper(
                    chatRecord: record,
                    matchedMessageID: matchedMessageIDByChat[id] ?? matchedSnippets[id]?.1,
                    lifetime: displayedChat.lifetime
                )
                .environment(\.hanlinExternalCompactComposerHost, true)
                .environment(\.hanlinExternalDockHeight, 0)
                .environment(\.hanlinComposerSessionBridge, sessionBridge)
                .environment(\.hanlinCompactSendFocus, { sessionID, token in
                    guard sessionID == id, activeChatID == id, !showsHistory,
                          sessionBridge.ownsAdmittedComposer(sessionID: sessionID, token: token)
                    else { return }
                    isCompactComposerInputActive = false
                    if let editor = keyboardOwner.editor, editor.isFirstResponder {
                        editor.resignFirstResponder()
                    }
                })
                .environment(\.hanlinStartNewConversation, {
                    // Same admitted navigation and creation transaction as Home.
                    // A retained toolbar from another destination cannot act.
                    guard path.last == .chat(id) else { return }
                    navigate {
                        let created = try createChatForNavigation()
                        guard let newID = created.id else { throw HanlinComposerInputCommitError.destinationUnavailable }
                        path = [.chat(newID)]
                    }
                })
                .toolbar {
                    if isCompact {
                        ToolbarItem(placement: .topBarLeading) {
                            historyButton
                                .contextMenu {
                                    Button {
                                        guard isCompact else { return }
                                        navigate { path.removeAll() }
                                    } label: {
                                        Label(hanlin: "Hanlin", systemImage: "house")
                                    }
                                }
                        }
                    }
                }
                .navigationBarBackButtonHidden(!isCompact || path.first == .chat(id))
                .background {
                    HanlinPrimaryChatEdgePop(enabled: isCompact && !showsHistory,
                        primaryHiddenBack: isCompact && path.first == .chat(id),
                        preparesLeave: isCompact && sessionBridge.requiresNavigationPreparation,
                        shouldPrepareLeave: { isCompact && sessionBridge.requiresNavigationPreparation },
                        onGuardedBack: {
                            guard isCompact, path.last == .chat(id) else { return }
                            navigate { withAnimation { path.removeLast() } }
                        })
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
                .id(ObjectIdentifier(displayedChat))
            } else {
                ContentUnavailableView(
                    String(localized: "Conversation Not Found", bundle: HanlinLocalization.bundle),
                    systemImage: "bubble.left.and.exclamationmark.bubble.right"
                )
            }
        }
    }

    private func conversationLibrary(
        from origin: HanlinCompactWorkspaceRoute.LibraryOrigin, isPresented: Bool
    ) -> some View {
        HanlinCompactConversationLibrary(
            chatRecords: chatRecords,
            searchText: $searchText,
            matchedSnippets: matchedSnippets,
            forceRefresh: forceRefresh,
            onSelectConversation: { record, matchedMsgID in
                guard origin == .allConversations || isCompact && showsHistory else { return }
                guard let id = record.id else { return }
                if activeChatID == id {
                    if let matchedMsgID { matchedMessageIDByChat[id] = matchedMsgID }
                    showsHistory = false
                    return
                }
                navigate(validating: { try requireDestination(record, id: id) }) {
                    if let matchedMsgID { matchedMessageIDByChat[id] = matchedMsgID }
                    showsHistory = false
                    path = origin.parentPath + [.chat(id)]
                }
            },
            onAddNewChat: {
                guard origin == .allConversations || isCompact && showsHistory else { return }
                navigate {
                    let created = try createChatForNavigation()
                    guard let id = created.id else { throw HanlinComposerInputCommitError.destinationUnavailable }
                    showsHistory = false
                    path = origin.parentPath + [.chat(id)]
                }
            },
            onTogglePin: onTogglePin,
            onEditRecord: onEditRecord,
            onDeleteRecord: { record in
                let deletedID = record.id
                onDeleteRecord(record)
                if let deletedID {
                    sessionBridge.clearCachedDraft(for: deletedID)
                }
            },
            onRefresh: onRefresh,
            isPresented: isPresented,
            selectedConversationID: sessionBridge.expectedActiveSessionID,
            keyboardOwner: keyboardOwner,
            selectedSharedAppID: selectedSharedAppID,
            onSelectSharedApplication: { appID in
                guard origin == .allConversations || isCompact && showsHistory else { return }
                navigate {
                    showsHistory = false
                    path = origin.parentPath + [.appHistory(appID)]
                }
            },
            onSelectSharedConversation: { summary in
                guard origin == .allConversations || isCompact && showsHistory else { return }
                navigate {
                    showsHistory = false
                    path = origin.parentPath + HanlinCompactWorkspaceRoute.path(
                        for: .conversation(summary.conversationID, originApp: summary.origin.app))
                }
            }
        )
    }

    private var selectedSharedAppID: String? {
        switch path.last {
        case .appHistory(let appID)?: appID
        case .sharedConversation(_, let appID)?: appID
        default: nil
        }
    }

    private func sendHomeDraft() {
        if let targetID = sessionBridge.beginHomeFirstTurn(
            availableModels: allModels,
            createAuthorizedChat: { onCreateAuthorizedNewChat($0) }) {
            path.append(.chat(targetID))
        }
    }

    // MARK: - Compact Home Screen (ContentView.swift lines 413-513)

    private func compactHomeScreen(availableHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if allModels.indices.contains(sessionBridge.homeSelectedModelIndex),
                   let profile = allModels[sessionBridge.homeSelectedModelIndex].agentProfile {
                    HanlinAgentHomeView(profile: profile,
                        onDraft: { sessionBridge.homeMessage = $0; isCompactComposerInputActive = true },
                        onSend: { sessionBridge.homeMessage = $0; sendHomeDraft() })
                        .id(profile.id)
                }

                Spacer(minLength: 16)

                if isCompact {
                    HanlinCompactRecentChats(
                        chatRecords: chatRecords,
                        temporaryChatIDs: sessionBridge.temporaryChatIDs,
                        libraryZoom: libraryZoom,
                        onSelectConversation: { record in
                            guard isCompact else { return }
                            guard let id = record.id else { return }
                            navigate(validating: { try requireDestination(record, id: id) }) { path.append(.chat(id)) }
                        },
                        onOpenLibrary: {
                            guard isCompact else { return }
                            #if targetEnvironment(simulator)
                            Self.navigationReadback?.begin(current: path)
                            #endif
                            navigate {
                                #if targetEnvironment(simulator)
                                Self.navigationReadback?.record("view-all-commit", from: path, to: path + [.allConversations])
                                #endif
                                path.append(.allConversations)
                            }
                        },
                        onTogglePin: onTogglePin,
                        onEditRecord: onEditRecord,
                        onDeleteRecord: { record in
                            let deletedID = record.id
                            onDeleteRecord(record)
                            if let deletedID {
                                sessionBridge.clearCachedDraft(for: deletedID)
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, minHeight: max(320, availableHeight - 16), alignment: .bottomLeading)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            onRefresh()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isCompact ? "hanlin-compact-home-screen" : "hanlin-wide-home-screen")
    }

    // MARK: - Single Persistent Anchored Composer (ContentView.swift lines 382-405)

    private var mountedEndpointForActiveRoute: HanlinActiveComposerSessionBridge.Endpoint? {
        guard let activeID = activeChatID,
              let endpoint = sessionBridge.activeEndpoint,
              endpoint.sessionID == activeID else {
            return nil
        }
        return endpoint
    }

    private var homeLiveModelID: UUID? {
        let index = sessionBridge.homeSelectedModelIndex
        guard path.isEmpty, !showsHistory, sessionBridge.expectedActiveSessionID == nil,
              sessionBridge.activeEndpoint == nil, sessionBridge.navigationPreparationID == nil,
              sessionBridge.pendingFirstTurn?.isPendingHandoff != true,
              sessionBridge.homeMessage.isEmpty, sessionBridge.homeSelectedImages.isEmpty,
              sessionBridge.homeSelectedDocumentURLs.isEmpty, sessionBridge.homeSelectedURLs.isEmpty,
              sessionBridge.homeSelectedPrompts.isEmpty, sessionBridge.homeDraft.capabilityAttachments.isEmpty,
              sessionBridge.homeDraft.quotes.isEmpty,
              allModels.indices.contains(index), !allModels[index].isHidden,
              HanlinLiveAdmissionDecision.mayRequest(modelAvailable: allModels[index].supportsTextGen,
                  hasForm: ChatViewBottom.requiresLiveForm(allModels[index]),
                  hasDraft: !sessionBridge.homeDraft.text.isEmpty) else { return nil }
        return allModels[index].id
    }

    private func requestHomeLive() -> ChatViewBottom.LiveAdmission? {
        guard let modelID = homeLiveModelID,
              HanlinDefaultChatPolicy.creationModelIndex(in: allModels, providers: apiKeys,
                                                         selectedModelID: modelID) != nil else { return nil }
        // The Home route has no owner/form to flush. The bridge performs this
        // continuation synchronously and rejects a replaced navigation epoch.
        var request: ChatViewBottom.LiveAdmission?
        navigate(validating: {
            guard homeLiveModelID == modelID else { throw HanlinComposerInputCommitError.replaced }
        }) {
            guard let record = onCreateAuthorizedNewChat(modelID),
                  let id = record.id, record.modelContext === modelContext,
                  record.selectedModelID == modelID, !record.isDeleted,
                  record.messages?.isEmpty != false else { throw HanlinComposerInputCommitError.destinationUnavailable }
            let originalEpoch = navigationEpoch
            let originalContext = modelContext
            let originalBridge = sessionBridge
            let createdAt = record.lastEdited
            request = .init(sessionID: id, modelID: modelID, record: record, receipt: HanlinHomeLiveReceipt {
                // Never delete a foreign row, an adopted draft, or a conversation
                // with any committed content. Check the persisted copy as well.
                guard record.modelContext === originalContext,
                      !record.isDeleted, record.id == id, !originalContext.hasChanges,
                      !originalBridge.temporaryChatIDs.contains(id),
                      HanlinConversationRunStatus.shared.activeRunID(container: originalContext.container,
                                                                  conversationID: id) == nil else { return }
                if let live = originalBridge.activeEndpoint, live.sessionID == id {
                    guard live.chatRecord === record, !live.requiresInputCommit,
                          live.currentMessage.isEmpty, !live.isResponding.wrappedValue,
                          live.selectedImages.wrappedValue.isEmpty, live.selectedDocumentURLs.wrappedValue.isEmpty,
                          live.selectedURLs.wrappedValue.isEmpty, live.selectedPrompts.wrappedValue.isEmpty,
                          live.capabilityDraft?.quotes.isEmpty != false,
                          live.capabilityDraft?.capabilityAttachments.isEmpty != false else { return }
                }
                if let draft = originalBridge.perChatDrafts[id] {
                    guard draft.message.isEmpty, draft.selectedImages.isEmpty, draft.selectedDocumentURLs.isEmpty,
                          draft.selectedURLs.isEmpty, draft.selectedPrompts.isEmpty,
                          draft.capabilityAttachments.isEmpty, draft.quoteDraft?.quotes.isEmpty != false else { return }
                }
                func untouched(_ row: ChatRecords) -> Bool {
                    row.lastEdited == createdAt && row.selectedModelID == modelID && !row.isPinned &&
                    !row.metadataWasManuallyEdited && row.messages?.isEmpty != false && row.input?.isEmpty != false &&
                    row.capabilityDraftData == nil && row.agentCreationDraftData == nil &&
                    row.agentSDKRecordData == nil && row.revisionGraphData == nil && row.hostSourceAssociationData == nil
                }
                let reader = ModelContext(originalContext.container)
                guard untouched(record),
                      let rows = try? reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })),
                      rows.count == 1, let saved = rows.first, saved.persistentModelID == record.persistentModelID,
                      untouched(saved) else { return }
                onDeleteRecord(record)
                if record.modelContext == nil || record.isDeleted {
                    originalBridge.clearCachedDraft(for: id)
                    // Parent disappearance can retire the route before the sheet.
                    // It must not block cleanup or restore a different scene.
                    if navigationEpoch == originalEpoch, sessionBridge === originalBridge,
                       modelContext === originalContext, path == [.chat(id)] { path = [] }
                }
            })
            path = [.chat(id)]
        }
        return request
    }

    private func anchoredComposer(availableSize: CGSize, workspaceInsets: EdgeInsets) -> some View {
        let endpoint = mountedEndpointForActiveRoute
        #if targetEnvironment(simulator)
        let diagnosticWorkspace: [String: Double]?
        if HanlinDynamicTypeAcceptanceProbe.isEnabled {
            // Observe the existing viewport inputs; do not trigger a geometry update.
            diagnosticWorkspace = [
                "workspaceWidth": Double(workspaceSize.width),
                "workspaceHeight": Double(workspaceSize.height),
                "navigationContentTop": Double(navigationContentTop),
                "insetTop": Double(workspaceInsets.top),
                "insetBottom": Double(workspaceInsets.bottom),
                "insetLeading": Double(workspaceInsets.leading),
                "insetTrailing": Double(workspaceInsets.trailing),
                "keyboardOverlap": Double(keyboardOverlap),
                "historyPresented": showsHistory ? 1 : 0,
                "selectedConversation": activeChatID != nil ? 1 : 0,
                "mountedConversationEndpoint": endpoint != nil ? 1 : 0,
                "expectedSessionMatchesRoute": sessionBridge.expectedActiveSessionID == activeChatID ? 1 : 0,
                "composerAvailableWidth": Double(availableSize.width),
                "composerAvailableHeight": Double(availableSize.height),
                "dockHeight": Double(dockHeight),
                "composerViewportBottom": Double(composerViewportBottom ?? workspaceSize.height)
            ]
        } else {
            diagnosticWorkspace = nil
        }
        #endif
        return ChatViewBottom(
            chatRecord: endpoint?.chatRecord ?? sessionBridge.homePlaceholderRecord,
            modelTemp: (endpoint?.modelTemp.isEmpty == false) ? (endpoint?.modelTemp ?? allModels) : allModels,
            TemporaryRecord: endpoint?.temporaryRecord ?? false,
            respondIndex: endpoint?.respondIndex ?? 0,
            onSelectModel: { index in
                if let endpoint {
                    endpoint.onSelectModel(index)
                } else if allModels.indices.contains(index) {
                    sessionBridge.homeSelectedModelIndex = index
                }
            },
            onSendUser: {
                if let activeID = activeChatID {
                    sessionBridge.requestSendUser(expectedSessionID: activeID)
                } else {
                    sendHomeDraft()
                }
            },
            onVoiceSend: endpoint?.requiresInputCommit == false && endpoint?.isReadyToSend == true ? endpoint?.onVoiceSend : nil,
            onVoiceCancel: endpoint?.onVoiceCancel,
            onRequestHomeLive: homeLiveModelID == nil ? nil : { requestHomeLive() },
            liveRegistration: endpoint?.registrationToken,
            validateLiveEndpoint: {
                guard let endpoint, sessionBridge.ownsAdmittedComposer(sessionID: endpoint.sessionID,
                    token: endpoint.registrationToken) else { return false }
                try endpoint.validateInputOwner?()
                let index = endpoint.selectedModelIndex.wrappedValue
                return endpoint.isReadyToSend && !endpoint.requiresInputCommit && endpoint.currentMessage.isEmpty
                    && endpoint.modelTemp.indices.contains(index)
                    && endpoint.readCurrentSelectedModelID?() == endpoint.modelTemp[index].id
            },
            onSendObserve: {
                if let activeID = activeChatID {
                    sessionBridge.requestSendObserve(expectedSessionID: activeID)
                }
            },
            onCancel: {
                if let activeID = activeChatID {
                    _ = sessionBridge.performCancel(expectedSessionID: activeID)
                }
            },
            selectedModelIndex: endpoint?.selectedModelIndex ?? $sessionBridge.homeSelectedModelIndex,
            showScrollToBottomButton: endpoint?.showScrollToBottomButton ?? $homeShowScrollToBottom,
            needScrollToBottomButton: endpoint?.needScrollToBottomButton ?? $homeNeedScrollToBottom,
            isMultiSelectMode: endpoint?.isMultiSelectMode ?? $homeIsMultiSelectMode,
            selectedMessageIDs: endpoint?.selectedMessageIDs ?? $homeSelectedMessageIDs,
            chatTemps: endpoint?.chatTemps ?? $homeChatTemps,
            showTemperatureSlider: endpoint?.showTemperatureSlider ?? $sessionBridge.homeShowTemperatureSlider,
            temperature: endpoint?.temperature ?? $sessionBridge.homeTemperature,
            showTopPSlider: endpoint?.showTopPSlider ?? $sessionBridge.homeShowTopPSlider,
            topP: endpoint?.topP ?? $sessionBridge.homeTopP,
            showMaxTokensSlider: endpoint?.showMaxTokensSlider ?? $sessionBridge.homeShowMaxTokensSlider,
            maxTokens: endpoint?.maxTokens ?? $sessionBridge.homeMaxTokens,
            showMaxMessagesNumSlider: endpoint?.showMaxMessagesNumSlider ?? $sessionBridge.homeShowMaxMessagesNumSlider,
            maxMessagesNum: endpoint?.maxMessagesNum ?? $sessionBridge.homeMaxMessagesNum,
            message: endpoint?.message ?? $sessionBridge.homeMessage,
            selectedImages: endpoint?.selectedImages ?? $sessionBridge.homeSelectedImages,
            selectedDocumentURLs: endpoint?.selectedDocumentURLs ?? $sessionBridge.homeSelectedDocumentURLs,
            selectedURLs: endpoint?.selectedURLs ?? $sessionBridge.homeSelectedURLs,
            selectedPrompts: endpoint?.selectedPrompts ?? $sessionBridge.homeSelectedPrompts,
            showPhotoSourceOptions: endpoint?.showPhotoSourceOptions ?? $sessionBridge.homeShowPhotoSourceOptions,
            showModelSuggestions: endpoint?.showModelSuggestions ?? $sessionBridge.homeShowModelSuggestions,
            filteredModels: endpoint?.filteredModels ?? $sessionBridge.homeFilteredModels,
            isResponding: endpoint?.isResponding ?? $homeIsResponding,
            isFeedBack: endpoint?.isFeedBack ?? $sessionBridge.homeIsFeedBack,
            ifKnowledge: endpoint?.ifKnowledge ?? $sessionBridge.homeIfKnowledge,
            ifSearch: endpoint?.ifSearch ?? $sessionBridge.homeIfSearch,
            ifToolUse: endpoint?.ifToolUse ?? $sessionBridge.homeIfToolUse,
            ifThink: endpoint?.ifThink ?? $sessionBridge.homeIfThink,
            ifAudio: endpoint?.ifAudio ?? $sessionBridge.homeIfAudio,
            ifPlanning: endpoint?.ifPlanning ?? $sessionBridge.homeIfPlanning,
            thinkingLength: endpoint?.thinkingLength ?? $sessionBridge.homeThinkingLength,
            showKnowledgeAlert: endpoint?.showKnowledgeAlert ?? $sessionBridge.homeShowKnowledgeAlert,
            knowledgeAlertMessage: endpoint?.knowledgeAlertMessage ?? $sessionBridge.homeKnowledgeAlertMessage,
            showSearchAlert: endpoint?.showSearchAlert ?? $sessionBridge.homeShowSearchAlert,
            selectedImageSize: endpoint?.selectedImageSize ?? $sessionBridge.homeSelectedImageSize,
            imageReversePrompt: endpoint?.imageReversePrompt ?? $sessionBridge.homeImageReversePrompt,
            isInputActive: $isCompactComposerInputActive,
            dockContextKey: activeComposerKey,
            availableWorkspaceSize: availableSize,
            isWorkspaceObscured: isCompact && showsHistory,
            onNativeEditorLifecycle: { editor, event in
                keyboardOwner.observe(editor, event: event)
                #if targetEnvironment(simulator)
                if case .attached = event, let diagnosticWorkspace {
                    HanlinDynamicTypeAcceptanceProbe.observeWorkspaceGeometry(editor, fields: diagnosticWorkspace)
                }
                #endif
            },
            onModelPopoverPresentationChange: { id, presented in
                keyboardOwner.modelPopoverPresentationChanged(id, presented: presented)
            },
            readCurrentMessageState: {
                if let endpoint { return endpoint.readCurrentMessageState?() }
                return sessionBridge.homeDraft.snapshot
            },
            validatePolishOwner: endpoint?.validateInputOwner,
            capabilityDraft: endpoint?.capabilityDraft ?? sessionBridge.homeDraft,
            composerCapabilities: HanlinComposerCapabilities.catalog(agentModels: allModels)
        )
        .hanlinPresentationProfileStyle(endpoint?.presentationProfile)
        .onGeometryChange(for: CGFloat.self) { geo in
            geo.size.height
        } action: { height in
            let clamped = max(136, height)
            if abs(dockHeight - clamped) > 1 {
                dockHeight = clamped
            }
        }
    }
}

// The probe measures the unpadded workspace, so applying its inset does not
// move its own reference bounds. There is one overlap writer for navigation
// and the existing persistent composer; editor identity and bindings stay intact.
@MainActor
private struct HanlinCompactKeyboardAvoidance: ViewModifier {
    let owner: HanlinCompactKeyboardOwner
    @Binding var keyboardOverlap: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.bottom, keyboardOverlap)
            .background {
                HanlinCompactKeyboardFrameProbe(owner: owner) { overlap in
                    guard keyboardOverlap != overlap else { return }
                    keyboardOverlap = overlap
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

/// Hiding a primary chat's redundant chevron also disables UIKit's native
/// edge pop. Keep that interaction available only on this visible destination.
struct HanlinPrimaryChatEdgePop: UIViewControllerRepresentable {
    let enabled: Bool
    var primaryHiddenBack = true
    var preparesLeave = false
    var shouldPrepareLeave: (() -> Bool)? = nil
    var onGuardedBack: (() -> Void)? = nil

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.enabled = enabled
        controller.primaryHiddenBack = primaryHiddenBack
        controller.preparesLeave = preparesLeave
        controller.shouldPrepareLeave = shouldPrepareLeave
        controller.onGuardedBack = onGuardedBack
        controller.installIfVisible()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: Void) {
        controller.restore()
        controller.shouldPrepareLeave = nil
        controller.onGuardedBack = nil
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        var enabled = false
        var primaryHiddenBack = true
        var preparesLeave = false
        var shouldPrepareLeave: (() -> Bool)?
        var onGuardedBack: (() -> Void)?
        @MainActor
        private final class GestureLease {
            weak var recognizer: UIGestureRecognizer?
            weak var previous: (any UIGestureRecognizerDelegate)?
            var reenabled = false
            init(_ recognizer: UIGestureRecognizer) {
                self.recognizer = recognizer
                previous = recognizer.delegate
            }
        }
        private var edge: GestureLease?
        private var content: GestureLease?
        private weak var destination: UIViewController?
        private weak var backItem: UINavigationItem?
        private var previousBackAction: UIAction?
        private var backActionID: UIAction.Identifier?
        private var appeared = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            appeared = true
            installIfVisible()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            installIfVisible()
        }

        func installIfVisible() {
            // SwiftUI may reconfigure the navigation item after appearance,
            // especially when closing the drawer and pushing in one transaction.
            guard appeared, viewIfLoaded?.window != nil,
                  let stack = navigationController, let top = stack.topViewController,
                  view.isDescendant(of: top.view), stack.viewControllers.count > 1 else {
                restore()
                return
            }
            let prepares = shouldPrepareLeave?() ?? preparesLeave
            guard primaryHiddenBack || prepares else { restore(); return }
            if destination !== top {
                restore()
                destination = top
            }
            if let recognizer = stack.interactivePopGestureRecognizer {
                edge = lease(edge, recognizer: recognizer)
                if primaryHiddenBack, enabled, !recognizer.isEnabled {
                    edge?.reenabled = true
                    recognizer.isEnabled = true
                }
            }
            if prepares {
                if #available(iOS 26.0, *), let recognizer = stack.interactiveContentPopGestureRecognizer,
                   recognizer !== edge?.recognizer {
                    content = lease(content, recognizer: recognizer)
                }
                // The primary arrow is intentionally hidden. Never let
                // backAction synthesize a duplicate button for that route.
                if !primaryHiddenBack, !top.navigationItem.hidesBackButton {
                    installBackAction(on: top.navigationItem)
                } else { restoreBackAction() }
            } else {
                restore(content); content = nil
                restoreBackAction()
            }
        }

        private func lease(_ original: GestureLease?, recognizer: UIGestureRecognizer) -> GestureLease {
            if let original, original.recognizer === recognizer, recognizer.delegate === self { return original }
            restore(original)
            let lease = GestureLease(recognizer)
            recognizer.delegate = self
            return lease
        }

        private func installBackAction(on item: UINavigationItem) {
            if backItem === item, let backActionID, item.backAction?.identifier == backActionID { return }
            restoreBackAction()
            let identifier = UIAction.Identifier(rawValue: "hanlin-home-leave-" + UUID().uuidString)
            backItem = item
            backActionID = identifier
            previousBackAction = item.backAction
            item.backAction = UIAction(identifier: identifier) { [weak self, weak item] _ in
                guard let self, let item, backItem === item, backActionID == identifier,
                      item.backAction?.identifier == identifier, canNavigateBack else { return }
                // Reads the original current route at the actual native tap;
                // the same callback is immediate if the form has just retired.
                onGuardedBack?()
            }
        }

        private func restoreBackAction() {
            // UIKit copies backAction. Its unique identifier, not object
            // identity, proves this controller still owns the installed value.
            if let backItem, let backActionID, backItem.backAction?.identifier == backActionID {
                backItem.backAction = previousBackAction
            }
            backActionID = nil
            backItem = nil
            previousBackAction = nil
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            appeared = false
            restore()
        }

        func restore() {
            restoreBackAction()
            restore(edge); restore(content)
            edge = nil
            content = nil
            destination = nil
        }

        private func restore(_ lease: GestureLease?) {
            if let lease, let recognizer = lease.recognizer, recognizer.delegate === self {
                recognizer.delegate = lease.previous
                if lease.reenabled, navigationController?.topViewController === destination {
                    recognizer.isEnabled = false
                }
            }
        }

        private func previous(for gesture: UIGestureRecognizer) -> (any UIGestureRecognizerDelegate)? {
            gesture === edge?.recognizer ? edge?.previous : content?.previous
        }

        private var canNavigateBack: Bool {
            guard enabled, let stack = navigationController,
                  stack.topViewController === destination, stack.viewControllers.count > 1,
                  stack.transitionCoordinator == nil, stack.presentedViewController == nil,
                  viewIfLoaded?.window != nil else { return false }
            return true
        }

        // The transcript owns a scroll pan and a simultaneous drag for keyboard
        // dismissal. Give the system edge recognizer first refusal inside that
        // destination. Away from the edge it fails immediately.
        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            previous(for: gesture)?.gestureRecognizer?(gesture, shouldRecognizeSimultaneouslyWith: other) ?? false
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            previous(for: gesture)?.gestureRecognizer?(gesture, shouldRequireFailureOf: other) ?? false
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            if enabled, primaryHiddenBack, gesture === edge?.recognizer, other is UIPanGestureRecognizer,
               let content = destination?.viewIfLoaded, other.view?.isDescendant(of: content) == true {
                return true
            }
            return previous(for: gesture)?.gestureRecognizer?(gesture, shouldBeRequiredToFailBy: other) ?? false
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            previous(for: gesture)?.gestureRecognizer?(gesture, shouldReceive: touch) ?? true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard canNavigateBack, gestureRecognizer.delegate === self,
                  gestureRecognizer === edge?.recognizer || gestureRecognizer === content?.recognizer else { return false }
            if shouldPrepareLeave?() ?? preparesLeave {
                onGuardedBack?()
                return false
            }
            if primaryHiddenBack, gestureRecognizer === edge?.recognizer { return true }
            return previous(for: gestureRecognizer)?.gestureRecognizerShouldBegin?(gestureRecognizer) ?? true
        }
    }
}

// Ownership comes from this workspace's actual editor or registered history
// search subtree. Settings/sheet inputs and other panes are not owners.
// Weak view registrations need no walk through private hosting hierarchies.
@MainActor
final class HanlinCompactKeyboardOwner {
    private(set) weak var editor: UITextView?
    fileprivate weak var observer: HanlinCompactKeyboardFrameView?
    private var modelPopoverIDs: Set<UUID> = []
    private var historyPresented = false
    private var editorAccessibilityBeforeHistory: (isElement: Bool, elementsHidden: Bool)?
    private struct SearchFocus {
        weak var anchor: UIView?
        weak var window: UIWindow?
    }
    private var searchFocus: [UUID: SearchFocus] = [:]

    /// Each actual searchable subtree registers its own view/window and focus.
    /// A hidden or removed library can revoke only its own registration.
    func setSearchFocus(_ id: UUID, anchor: UIView, focused: Bool) {
        guard focused, let window = anchor.window else {
            removeSearchFocus(id)
            return
        }
        guard searchFocus[id]?.anchor !== anchor || searchFocus[id]?.window !== window else { return }
        searchFocus[id] = SearchFocus(anchor: anchor, window: window)
        observer?.ownershipDidChange("history-search-focused")
    }

    func removeSearchFocus(_ id: UUID) {
        guard searchFocus.removeValue(forKey: id) != nil else { return }
        observer?.ownershipDidChange("history-search-unfocused")
    }

    /// The model picker is part of this composer's keyboard context. Its native
    /// search may take focus without moving the source below the keyboard.
    /// Tokens prevent a late dismissal from clearing a newer presentation.
    func modelPopoverPresentationChanged(_ id: UUID, presented: Bool) {
        let changed = presented ? modelPopoverIDs.insert(id).inserted : modelPopoverIDs.remove(id) != nil
        guard changed else { return }
        observer?.ownershipDidChange(presented ? "model-presented" : "model-dismissed")
    }

    func ownsKeyboardFocus(in window: UIWindow) -> Bool {
        let ownsComposer = editor?.window === window
            && (editor?.isFirstResponder == true || !modelPopoverIDs.isEmpty)
        let ownsSearch = searchFocus.values.contains {
            $0.window === window && $0.anchor?.window === window
        }
        return ownsComposer || ownsSearch
    }

    /// The mounted editor belongs to this workspace. History temporarily owns
    /// accessibility without replacing the editor or changing its text/focus.
    func setHistoryPresented(_ presented: Bool) {
        historyPresented = presented
        applyEditorAccessibilityOwnership()
    }

    private func applyEditorAccessibilityOwnership() {
        guard let editor else {
            editorAccessibilityBeforeHistory = nil
            return
        }
        if historyPresented {
            if editorAccessibilityBeforeHistory == nil {
                editorAccessibilityBeforeHistory = (
                    editor.isAccessibilityElement, editor.accessibilityElementsHidden)
            }
            // Native attachment reports can repeat during layout and composition.
            // Avoid sending UIKit an accessibility mutation for an unchanged value.
            if editor.isAccessibilityElement { editor.isAccessibilityElement = false }
            if !editor.accessibilityElementsHidden { editor.accessibilityElementsHidden = true }
        } else {
            restoreEditorAccessibility()
        }
    }

    private func restoreEditorAccessibility() {
        guard let original = editorAccessibilityBeforeHistory else { return }
        if let editor {
            if editor.isAccessibilityElement != original.isElement {
                editor.isAccessibilityElement = original.isElement
            }
            if editor.accessibilityElementsHidden != original.elementsHidden {
                editor.accessibilityElementsHidden = original.elementsHidden
            }
        }
        editorAccessibilityBeforeHistory = nil
    }

    func observe(_ editor: UITextView, event: NativeMultilineTextEditor.LifecycleEvent) {
        switch event {
        case .attached:
            let changed = self.editor !== editor
            if changed {
                restoreEditorAccessibility()
                self.editor = editor
            }
            // Every native update reports attachment, including active IME
            // composition. Reassert ownership before the same-editor fast path.
            applyEditorAccessibilityOwnership()
            guard changed else { return }
            observer?.ownershipDidChange("editor-attached")
        case .focusChanged(let focused):
            guard self.editor === editor else { return }
            observer?.ownershipDidChange(focused ? "editor-focused" : "editor-unfocused")
        case .detached:
            // A late teardown from a replaced editor cannot unregister its successor.
            guard self.editor === editor else { return }
            restoreEditorAccessibility()
            self.editor = nil
            observer?.ownershipDidChange("editor-detached")
        }
    }
}

/// A noninteractive anchor for this searchable library's native window. It
/// contributes focus ownership only; the existing workspace probe remains the
/// sole keyboard frame observer and overlap writer.
@MainActor
struct HanlinCompactSearchFocusRegistration: UIViewRepresentable {
    let owner: HanlinCompactKeyboardOwner
    let isFocused: Bool

    func makeUIView(context: Context) -> Anchor {
        Anchor(owner: owner, focused: isFocused)
    }

    func updateUIView(_ view: Anchor, context: Context) {
        view.update(owner: owner, focused: isFocused)
    }

    static func dismantleUIView(_ view: Anchor, coordinator: Void) {
        view.disconnect()
    }

    final class Anchor: UIView {
        private let token = UUID()
        private weak var owner: HanlinCompactKeyboardOwner?
        private var searchIsFocused: Bool

        init(owner: HanlinCompactKeyboardOwner, focused: Bool) {
            self.owner = owner
            self.searchIsFocused = focused
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            publishFocus()
        }

        func update(owner: HanlinCompactKeyboardOwner, focused: Bool) {
            if self.owner !== owner {
                self.owner?.removeSearchFocus(token)
                self.owner = owner
            }
            self.searchIsFocused = focused
            publishFocus()
        }

        func disconnect() {
            owner?.removeSearchFocus(token)
            owner = nil
        }

        private func publishFocus() {
            owner?.setSearchFocus(token, anchor: self, focused: searchIsFocused)
        }
    }
}

@MainActor
private struct HanlinCompactKeyboardFrameProbe: UIViewRepresentable {
    let owner: HanlinCompactKeyboardOwner
    var onOverlapChanged: (CGFloat) -> Void

    func makeUIView(context: Context) -> HanlinCompactKeyboardFrameView {
        let view = HanlinCompactKeyboardFrameView(owner: owner)
        view.onOverlapChanged = onOverlapChanged
        return view
    }

    func updateUIView(_ uiView: HanlinCompactKeyboardFrameView, context: Context) {
        uiView.onOverlapChanged = onOverlapChanged
        uiView.setNeedsLayout()
    }

    static func dismantleUIView(_ uiView: HanlinCompactKeyboardFrameView, coordinator: Void) {
        uiView.disconnect()
    }
}

@MainActor
fileprivate final class HanlinCompactKeyboardFrameView: UIView {
    var onOverlapChanged: ((CGFloat) -> Void)?
    private let owner: HanlinCompactKeyboardOwner
    private weak var observedWindow: UIWindow?
    private weak var keyboardScreen: UIScreen?
    private var keyboardFrame: CGRect?
    private var keyboardScreenBounds: CGRect?
    private var observations: [NotificationCenter.ObservationToken] = []
    private var deliveredOverlap: CGFloat?
    private var deliveryScheduled = false
    #if DEBUG || HANLIN_TESTING
    private var lastLayoutWitness: String?
    #endif

    init(owner: HanlinCompactKeyboardOwner) {
        self.owner = owner
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        owner.observer = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window !== observedWindow {
            // Releasing typed tokens stops observation of the previous window.
            observations.removeAll()
            observedWindow = window
            clearKeyboardFrame()
            if window != nil { observeKeyboard() }
        }
        queueOverlapUpdate(reason: "window-changed")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        queueOverlapUpdate(reason: "layout")
    }

    func ownershipDidChange(_ reason: String) {
        queueOverlapUpdate(reason: reason)
    }

    func disconnect() {
        observations.removeAll()
        clearKeyboardFrame()
        observedWindow = nil
        if owner.observer === self { owner.observer = nil }
        onOverlapChanged = nil
    }

    private func observeKeyboard() {
        let center = NotificationCenter.default
        observations = [
            center.addObserver(of: nil, for: UIResponder.KeyboardWillChangeFrameMessage.self) { [weak self] message in
                self?.receiveFrame(message.endFrame, screen: message.screen, isLocal: message.isLocal, reason: "will-change-frame")
            },
            center.addObserver(of: nil, for: UIResponder.KeyboardDidChangeFrameMessage.self) { [weak self] message in
                self?.receiveFrame(message.endFrame, screen: message.screen, isLocal: message.isLocal, reason: "did-change-frame")
            },
            center.addObserver(of: nil, for: UIResponder.KeyboardWillHideMessage.self) { [weak self] message in
                self?.receiveHide(on: message.screen, reason: "will-hide")
            },
            center.addObserver(of: nil, for: UIResponder.KeyboardDidHideMessage.self) { [weak self] message in
                self?.receiveHide(on: message.screen, reason: "did-hide")
            },
            center.addObserver(of: nil, for: UIWindow.DidResignKeyMessage.self) { [weak self] message in
                guard let self, self.observedWindow === message.window else { return }
                self.clearKeyboardFrame()
                self.queueOverlapUpdate(reason: "window-resigned-key")
            },
            center.addObserver(of: nil, for: UIScene.WillDeactivateMessage.self) { [weak self] message in
                guard let self, self.observedWindow?.windowScene === message.scene else { return }
                self.clearKeyboardFrame()
                self.queueOverlapUpdate(reason: "scene-deactivated")
            }
        ]
    }

    private func receiveFrame(_ frame: CGRect, screen: UIScreen, isLocal: Bool, reason: String) {
        guard let window, window === observedWindow, window.windowScene?.screen === screen else { return }
        if isLocal {
            keyboardScreen = screen
            keyboardScreenBounds = screen.bounds
            keyboardFrame = frame
        } else {
            clearKeyboardFrame()
        }
        queueOverlapUpdate(reason: isLocal ? reason : "nonlocal-frame")
    }

    private func receiveHide(on screen: UIScreen, reason: String) {
        guard observedWindow?.windowScene?.screen === screen else { return }
        // Clearing does not require first responder: UIKit may already have resigned it.
        clearKeyboardFrame()
        queueOverlapUpdate(reason: reason)
    }

    private func clearKeyboardFrame() {
        keyboardFrame = nil
        keyboardScreen = nil
        keyboardScreenBounds = nil
    }

    private var ownsKeyboardContext: Bool {
        guard owner.observer === self,
              let window, window === observedWindow, window.isKeyWindow,
              window.windowScene?.activationState == .foregroundActive else { return false }
        return owner.ownsKeyboardFocus(in: window)
    }

    private func currentOverlap() -> CGFloat {
        guard ownsKeyboardContext,
              let window, let screen = keyboardScreen,
              window.windowScene?.screen === screen,
              let frame = keyboardFrame, keyboardScreenBounds == screen.bounds else { return 0 }
        // Keyboard endFrame is in this message's screen coordinate space.
        // Convert through the actual window, including Split View/Stage Manager offsets.
        let frameInWindow = screen.coordinateSpace.convert(frame, to: window)
        let frameInView = convert(frameInWindow, from: window)
        return HanlinCompactKeyboardGeometry.dockedOverlap(
            bounds: bounds, keyboardFrameInView: frameInView,
            keyboardFrameInScreen: frame, screenBounds: screen.bounds, displayScale: screen.scale)
    }

    private func queueOverlapUpdate(reason: String) {
        witness(reason: reason)
        guard !deliveryScheduled else { return }
        deliveryScheduled = true
        // Publish after SwiftUI's current update/layout. Re-read all ownership and
        // geometry at delivery, so a queued frame cannot outlive hide/focus/window loss.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.deliveryScheduled = false
            guard self.owner.observer === self else { return }
            let overlap = self.currentOverlap()
            guard self.deliveredOverlap != overlap else { return }
            self.deliveredOverlap = overlap
            self.witness(reason: "publish")
            self.onOverlapChanged?(overlap)
        }
    }

    private func witness(reason: String) {
        #if DEBUG || HANLIN_TESTING
        guard ProcessInfo.processInfo.environment["HANLIN_COMPACT_KEYBOARD_WITNESS"] == "1" else { return }
        let localFrame: CGRect? = {
            guard let window, let screen = keyboardScreen, let keyboardFrame else { return nil }
            return convert(screen.coordinateSpace.convert(keyboardFrame, to: window), from: window)
        }()
        let facts = "bounds=\(bounds) screenFrame=\(String(describing: keyboardFrame)) localFrame=\(String(describing: localFrame)) registered=\(owner.editor != nil) firstResponder=\(owner.editor?.isFirstResponder == true) sameWindow=\(owner.editor?.window != nil && owner.editor?.window === window) keyWindow=\(window?.isKeyWindow == true) activeScene=\(window?.windowScene?.activationState == .foregroundActive) owns=\(ownsKeyboardContext) overlap=\(currentOverlap())"
        if reason == "layout" {
            guard facts != lastLayoutWitness else { return }
            lastLayoutWitness = facts
        }
        print("[HANLIN_COMPACT_KEYBOARD] event=\(reason) \(facts)")
        #endif
    }
}

// Pure intersection policy. Only a keyboard docked across its actual screen's
// bottom can resize the workspace; floating/undocked keyboards remain overlays.
enum HanlinCompactKeyboardGeometry {
    static func dockedOverlap(
        bounds: CGRect, keyboardFrameInView: CGRect, keyboardFrameInScreen: CGRect,
        screenBounds: CGRect, displayScale: CGFloat
    ) -> CGFloat {
        let rectangles = [bounds, keyboardFrameInView, keyboardFrameInScreen, screenBounds]
        guard displayScale.isFinite, displayScale > 0,
              rectangles.allSatisfy({ rect in
                  [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height].allSatisfy(\.isFinite)
                      && rect.width > 0 && rect.height > 0
              }) else { return 0 }
        let tolerance = 1 / displayScale
        guard keyboardFrameInScreen.minX <= screenBounds.minX + tolerance,
              keyboardFrameInScreen.maxX >= screenBounds.maxX - tolerance,
              keyboardFrameInScreen.minY < screenBounds.maxY,
              keyboardFrameInScreen.maxY >= screenBounds.maxY - tolerance else { return 0 }
        let intersection = bounds.intersection(keyboardFrameInView)
        guard !intersection.isNull, !intersection.isEmpty,
              intersection.maxY >= bounds.maxY - tolerance else { return 0 }
        return min(bounds.height, max(0, bounds.maxY - intersection.minY))
    }
}

// Observation only: keep the real keyboard/layout path unchanged during acceptance.
private extension View {
    @ViewBuilder
    func compactWorkspaceGeometryProbe(_ location: String) -> some View {
        #if DEBUG || HANLIN_TESTING
        if ProcessInfo.processInfo.environment["HANLIN_DOCK_ACCEPTANCE_FIXTURES"] == "1" {
            self.onGeometryChange(for: String.self) { proxy in
                let frame = proxy.frame(in: .global)
                let insets = proxy.safeAreaInsets
                let measurements = [
                    proxy.size.width, proxy.size.height,
                    frame.minX, frame.minY, frame.width, frame.height,
                    insets.top, insets.leading, insets.bottom, insets.trailing
                ]
                return measurements.map { String(Int($0.rounded())) }.joined(separator: ",")
            } action: { measurements in
                print("[HANLIN_COMPACT_GEOMETRY] \(location) size,frame,insets=\(measurements)")
            }
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// A native hosting boundary for the iPad History navigation surface.
/// Its original SwiftUI list, toolbar and actions remain together; the retained
/// workspace and composer continue to belong to their existing whole-window host.
@MainActor
private struct HanlinCompactHistoryNavigationHost<Content: View>: UIViewControllerRepresentable {
    var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    struct HostedContent: View {
        var content: Content
        var environment: EnvironmentValues

        var body: some View {
            content.environment(\.self, environment)
        }
    }

    func makeUIViewController(context: Context) -> UIHostingController<HostedContent> {
        let controller = UIHostingController(
            rootView: HostedContent(content: content, environment: context.environment))
        controller.view.backgroundColor = .clear
        return controller
    }

    func updateUIViewController(_ controller: UIHostingController<HostedContent>, context: Context) {
        withTransaction(context.transaction) {
            controller.rootView = HostedContent(content: content, environment: context.environment)
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiViewController: UIHostingController<HostedContent>,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }
}
