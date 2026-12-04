import HanlinLocalization
import HanlinChatUI
import SwiftUI
import SwiftData
import HanlinHostContracts

struct ListView: View {
    @Binding var requestedSelection: HanlinConversationSelection?
    let onOpenProfile: () -> Void
    let onOpenMiniApps: () -> Void
    let onOpenVision: () -> Void
    let onOpenLibrary: () -> Void
    @State private var conversationUnavailable = false

    init(requestedSelection: Binding<HanlinConversationSelection?> = .constant(nil),
         onOpenProfile: @escaping () -> Void = {},
         onOpenMiniApps: @escaping () -> Void = {},
         onOpenVision: @escaping () -> Void = {},
         onOpenLibrary: @escaping () -> Void = {}) {
        self.init(requestedSelection: requestedSelection, sessionBridge: HanlinActiveComposerSessionBridge(),
                  onOpenProfile: onOpenProfile, onOpenMiniApps: onOpenMiniApps,
                  onOpenVision: onOpenVision, onOpenLibrary: onOpenLibrary)
    }

    init(requestedSelection: Binding<HanlinConversationSelection?> = .constant(nil),
         sessionBridge: HanlinActiveComposerSessionBridge,
         onOpenProfile: @escaping () -> Void = {},
         onOpenMiniApps: @escaping () -> Void = {},
         onOpenVision: @escaping () -> Void = {},
         onOpenLibrary: @escaping () -> Void = {}) {
        self._requestedSelection = requestedSelection
        self._sessionBridge = State(initialValue: sessionBridge)
        self.onOpenProfile = onOpenProfile
        self.onOpenMiniApps = onOpenMiniApps
        self.onOpenVision = onOpenVision
        self.onOpenLibrary = onOpenLibrary
    }
    @Environment(\.modelContext) private var modelContext
    @Environment(\.hanlinSharedHistoryCoordinator) private var sharedHistory
    @State private var sharedHistoryRoute: HanlinSharedHistoryRoute?
    @SceneStorage("hanlin.sharedHistory.route.v1") private var savedSharedHistoryRoute = ""
    @Environment(\.hanlinAIReceivingWindowID) private var receivingWindowID
    private let splitCoordinator = HanlinAppSplitOriginCoordinator.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var chatRecords: [ChatRecords]
    @Query private var allModels: [AllModels]
    @Query private var apiKeys: [APIKeys]
    
    @State private var searchText: String = ""
    @State private var loadHistoryMessages: Bool = false
    @State private var infoDescriptionCache: [UUID: String] = [:]
    @State private var newlyCreatedChat: ChatRecords?
    
    @State private var showIconSheet = false
    @State private var editingRecord: ChatRecords? = nil
    @State private var editingIcon: String = "bubble.left.circle"
    @State private var editingColor: Color = .hanlinHLBlue
    @State private var editingTitle: String = "title"
    
    @State private var navigationPath: [ChatRecords] = []
    @State private var compactWorkspacePath: [HanlinCompactWorkspaceRoute] = []
    @State private var sessionBridge: HanlinActiveComposerSessionBridge
    @State private var navigationEpoch = UUID()
    @State private var measuredContainerWidth: CGFloat = 0
    @State private var selectedChatRecord: ChatRecords? = nil
    #if DEBUG || HANLIN_TESTING
    private final class FollowLatestActionDiagnostics {
        var conversationID: UUID?
        var count = 0
    }
    @State private var followLatestActionDiagnostics = FollowLatestActionDiagnostics()
    #endif
    @State private var savedSourceDestination: ChatSourceDestination?
    @State private var matchedSnippets: [UUID: (AttributedString, UUID)] = [:]
    
    @State private var showSafariGuide: Bool = false

    @State private var showValidationAlert: Bool = false
    @State private var validationAlertMessage: String = ""
    @State private var validationSettingType: SettingType? = nil
    @State private var showSettingSheet: Bool = false

    // 设置类型枚举
    enum SettingType {
        case apiKeys        // 模型厂商
        case optimization   // 优化模型
        case embedding      // 向量模型
    }

    // 添加一个强制刷新状态，当需要更新列表时切换该状态
    @State private var forceRefresh: Bool = false

    static func filterAndSortChatRecords(_ records: [ChatRecords], searchText: String) -> [ChatRecords] {
        let baseRecords: [ChatRecords]
        if searchText.isEmpty {
            baseRecords = records
        } else {
            let lowercasedSearchText = searchText.lowercased()
            let pinyinSearchText = searchText.toPinyin().lowercased()
            baseRecords = records.filter { record in
                let recordName = record.name ?? ""
                let lowercasedRecordName = recordName.lowercased()
                let matchName = lowercasedRecordName.contains(lowercasedSearchText)
                let matchNamePinyin = recordName.toPinyin().lowercased().contains(pinyinSearchText)
                let matchMessages = record.messages?.contains { message in
                    message.text?.range(of: searchText, options: .caseInsensitive) != nil
                } ?? false
                return matchName || matchNamePinyin || matchMessages
            }
        }
        let pinnedRecords = baseRecords.filter { $0.isPinned }
            .sorted { $0.lastEdited > $1.lastEdited }
        let unpinnedRecords = baseRecords.filter { !$0.isPinned }
            .sorted { $0.lastEdited > $1.lastEdited }
        return pinnedRecords + unpinnedRecords
    }

    // 修改计算属性，让置顶的记录始终显示在上方
    private var migratedConversationIDs: Set<UUID> {
        sharedHistory?.migratedConversationIDs ?? []
    }

    private var visibleLegacyChatRecords: [ChatRecords] {
        chatRecords.filter { record in
            record.id.map { !migratedConversationIDs.contains($0) } ?? true
        }
    }

    private var filteredChatRecords: [ChatRecords] {
        Self.filterAndSortChatRecords(visibleLegacyChatRecords, searchText: searchText)
    }

    private var defaultInitialChatRecord: ChatRecords? {
        visibleLegacyChatRecords
            .filter { ($0.type ?? "chat") == "chat" }
            .max(by: { $0.lastEdited < $1.lastEdited })
            ?? filteredChatRecords.first
    }
    
    private var useCompactWorkspace: Bool {
        let effectiveWidth = HanlinCompactChatWorkspace.effectiveContainerWidth(
            measuredWidth: measuredContainerWidth
        )
        return HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
            horizontalSizeClass: horizontalSizeClass,
            availableWidth: effectiveWidth
        )
    }

    private func navigate(preservingChat id: UUID? = nil,
                          validating: @escaping @MainActor () throws -> Void = {},
                          perform: @escaping @MainActor () throws -> Void) {
        let visibleID: UUID? = {
            if useCompactWorkspace, case .chat(let active) = compactWorkspacePath.last { return active }
            return useCompactWorkspace || sharedHistoryRoute != nil ? nil : selectedChatRecord?.id
        }()
        if let id, id == visibleID {
            // Updating a source anchor or handing off into the SAME chat does
            // not unmount Home. The original first-turn input boundary still
            // owns any resulting Send; do not release its form underneath it.
            guard sessionBridge.navigationPreparationID == nil else { return }
            do { try validating(); try perform() }
            catch { conversationUnavailable = true }
            return
        }
        let epoch = $navigationEpoch, expectedEpoch = navigationEpoch
        let selected = $selectedChatRecord, expectedSelected = selectedChatRecord.map(ObjectIdentifier.init)
        let path = $compactWorkspacePath, expectedPath = compactWorkspacePath
        let history = $sharedHistoryRoute, expectedHistory = sharedHistoryRoute
        sessionBridge.requestNavigationWithRecovery(
            expectedSessionID: sessionBridge.activeEndpoint?.sessionID ?? sessionBridge.expectedActiveSessionID,
            validating: {
                guard epoch.wrappedValue == expectedEpoch,
                      selected.wrappedValue.map(ObjectIdentifier.init) == expectedSelected,
                      path.wrappedValue == expectedPath, history.wrappedValue == expectedHistory else {
                    throw HanlinComposerInputCommitError.replaced
                }
                try validating()
            }, perform: perform)
    }

    private func requireDestination(_ record: ChatRecords) throws {
        guard let id = record.id, record.modelContext === modelContext,
              !migratedConversationIDs.contains(id) else { throw HanlinComposerInputCommitError.replaced }
        let rows = try modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        guard rows.count == 1, rows.first === record else { throw HanlinComposerInputCommitError.replaced }
    }

    private var guardedSelection: Binding<ChatRecords?> {
        Binding(get: { selectedChatRecord }, set: { record in
            guard record !== selectedChatRecord else { return }
            navigate(validating: { if let record { try requireDestination(record) } }) {
                sharedHistoryRoute = nil
                selectedChatRecord = record
            }
        })
    }

    private func dispatchPendingMiniAppRepair() {
        guard let repair = MiniAppRepairCoordinator.shared.pending(for: receivingWindowID) else { return }
        let id = repair.conversationID
        do {
            let rows = try modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            guard rows.count == 1, let record = rows.first else { return }
            navigate(preservingChat: id, validating: {
                try requireDestination(record)
                guard MiniAppRepairCoordinator.shared.pending(for: receivingWindowID)?.id == repair.id else {
                    throw HanlinComposerInputCommitError.replaced
                }
            }) {
                guard sessionBridge.beginImportedFirstTurn(submissionID: repair.id,
                    text: repair.text, documentURLs: repair.documents,
                    targetChatID: repair.conversationID, selectedModelIndex: repair.selectedModelIndex)
                else { throw HanlinComposerInputCommitError.destinationUnavailable }
                selectedChatRecord = record
                sessionBridge.expectedActiveSessionID = id
                if useCompactWorkspace { compactWorkspacePath = [.chat(id)] }
            }
        } catch {
            conversationUnavailable = true
        }
    }

    private func traceFollowLatestHostAction(_ request: HanlinFollowLatestOverlayRequest) {
        #if DEBUG || HANLIN_TESTING
        guard ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" else { return }
        let diagnostics = followLatestActionDiagnostics
        if diagnostics.conversationID != request.conversationID {
            diagnostics.conversationID = request.conversationID
            diagnostics.count = 0
        }
        guard diagnostics.count < 16 else { return }
        diagnostics.count += 1
        let selected = useCompactWorkspace ? nil : selectedChatRecord?.id
        NativeToolTraceLogger.shared.log("followLatestHostActionEntry", [
            "requestConversationID": request.conversationID.uuidString,
            "selectedConversationID": selected?.uuidString ?? "none",
            "requestOwnerToken": request.ownerToken.uuidString,
            "selectionMatches": selected == request.conversationID
        ], conversationID: request.conversationID.uuidString)
        #endif
    }

    var body: some View {
        Group {
            if !useCompactWorkspace {
                NavigationSplitView {
                    sidebarContent
                        .navigationTitle(Text("Hanlin", bundle: HanlinLocalization.bundle))
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            HanlinSidebarActions(onOpenSettings: { navigate(perform: onOpenProfile) },
                                onOpenVision: { navigate(perform: onOpenVision) })
                        }
                        .toolbar {
                            commonToolbar
                        }
                } detail: {
                    if let sharedHistoryRoute {
                        NavigationStack { sharedHistoryPanel(sharedHistoryRoute) }
                    } else if let selected = selectedChatRecord,
                              selected.id.map({ !migratedConversationIDs.contains($0) }) ?? true {
                        let snippetPair = matchedSnippets[selected.id ?? UUID()]
                        let messageID = snippetPair?.1
                        NavigationStack {
                            ChatViewWrapper(chatRecord: selected, matchedMessageID: messageID)
                        }
                        .id(selected.id)
                        // Resolve the transcript's anchor inside its detail pane.
                        // A sibling sidebar can never own this control's coordinates.
                        .hanlinFollowLatestOverlayHost(selectedConversationID: Binding(
                            get: { useCompactWorkspace ? nil : selectedChatRecord?.id },
                            set: { _ in }
                        )) { request in
                            HanlinFollowLatestButton(isTemporaryRecord: request.isTemporaryRecord) {
                                traceFollowLatestHostAction(request)
                                request.perform()
                            }
                        }
                    } else {
                        ContentUnavailableView(hanlin: "请选择一个对话", systemImage: "bubble.left.and.bubble.right")
                    }
                }
            } else {
                HanlinCompactChatWorkspace(
                    chatRecords: visibleLegacyChatRecords,
                    allModels: allModels,
                    path: $compactWorkspacePath,
                    searchText: $searchText,
                    matchedSnippets: matchedSnippets,
                    loadHistoryMessages: loadHistoryMessages,
                    forceRefresh: forceRefresh,
                    onOpenSafariGuide: { showSafariGuide = true },
                    onCreateAuthorizedNewChat: { createAuthorizedNewChatRecord(modelID: $0) },
                    onTogglePin: { record in togglePin(record) },
                    onEditRecord: { record in beginEditingRecord(record) },
                    onDeleteRecord: { record in deleteChat(record) },
                    onRefresh: { handleOnAppear() },
                    sessionBridge: sessionBridge,
                    onOpenProfile: onOpenProfile, onOpenMiniApps: onOpenMiniApps,
                    onOpenVision: onOpenVision, onOpenLibrary: onOpenLibrary,
                    onCreateAuthorizedNewChatForNavigation: { try createAuthorizedNewChatRecordThrowing(modelID: $0) }
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: HanlinConversationMutation.didChange)) { notification in
            guard let change = HanlinConversationMutation.change(from: notification, in: modelContext.container) else { return }
            if case .deleted = change.kind {
                if let selectedChatRecord, ObjectIdentifier(selectedChatRecord) == change.originalRow {
                    self.selectedChatRecord = nil
                }
                compactWorkspacePath.removeAll { route in
                    if case .chat(let id) = route { return id == change.conversationID }
                    return false
                }
                if sessionBridge.expectedActiveSessionID == change.conversationID {
                    sessionBridge.expectedActiveSessionID = nil
                }
                sessionBridge.clearCachedDraft(for: change.conversationID)
                matchedSnippets.removeValue(forKey: change.conversationID)
                infoDescriptionCache.removeValue(forKey: change.conversationID)
            }
            forceRefresh.toggle()
        }
        .task(id: MiniAppRepairCoordinator.shared.destination(for: receivingWindowID)) {
            guard let id = MiniAppRepairCoordinator.shared.destination(for: receivingWindowID),
                  let rows = try? modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })),
                  rows.count == 1, let record = rows.first else { return }
            navigate(preservingChat: id, validating: {
                try requireDestination(record)
                guard MiniAppRepairCoordinator.shared.destination(for: receivingWindowID) == id else {
                    throw HanlinComposerInputCommitError.replaced
                }
            }) {
                selectedChatRecord = record
                sessionBridge.expectedActiveSessionID = id
                if useCompactWorkspace { compactWorkspacePath = [.chat(id)] }
                dispatchPendingMiniAppRepair()
            }
        }
        .task(id: MiniAppRepairCoordinator.shared.pending(for: receivingWindowID)?.id) {
            dispatchPendingMiniAppRepair()
        }
        .onChange(of: sessionBridge.pendingFirstTurn?.status) {
            MiniAppRepairCoordinator.shared.acknowledge(sessionBridge.pendingFirstTurn, window: receivingWindowID)
            dispatchPendingMiniAppRepair()
        }
        .task(id: requestedSelection?.id) {
            guard let request = requestedSelection else { return }
            guard splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID) == nil else {
                requestedSelection = nil
                return
            }
            let id = request.conversationID
            do {
                let matches = try modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
                guard matches.count == 1, let record = matches.first else {
                    conversationUnavailable = true
                    requestedSelection = nil
                    return
                }
                let requested = $requestedSelection
                navigate(preservingChat: id, validating: {
                    try requireDestination(record)
                    guard requested.wrappedValue?.id == request.id,
                          splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID) == nil else {
                        throw HanlinComposerInputCommitError.replaced
                    }
                }) {
                    savedSourceDestination = request.source
                    if let source = request.source {
                        matchedSnippets[id] = (AttributedString(source.quote), source.messageID)
                    } else if let messageID = request.messageID {
                        matchedSnippets[id] = (AttributedString(""), messageID)
                    } else {
                        matchedSnippets.removeValue(forKey: id)
                    }
                    selectedChatRecord = record
                    sessionBridge.expectedActiveSessionID = id
                    if useCompactWorkspace { compactWorkspacePath = [.chat(id)] }
                    requestedSelection = nil
                }
            } catch {
                conversationUnavailable = true
                requestedSelection = nil
            }
        }
        .alert(Text("Conversation unavailable", bundle: HanlinLocalization.bundle), isPresented: $conversationUnavailable) {
            Button(hanlin: "OK", role: .cancel) {}
        } message: { Text("The original conversation could not be opened. Your library item is kept.", bundle: HanlinLocalization.bundle) }
        .task(id: splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID)?.id) {
            guard !Task.isCancelled,
                  let request = splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID) else { return }
            let id = request.chat
            guard let rows = try? modelContext.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })),
                  rows.count == 1, let original = rows.first,
                  splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID)?.id == request.id else { return }
            navigate(preservingChat: id, validating: {
                try requireDestination(original)
                guard splitCoordinator.acceptedOrigin(forReceivingWindowID: receivingWindowID)?.id == request.id else {
                    throw HanlinComposerInputCommitError.replaced
                }
            }) {
                selectedChatRecord = original
                sessionBridge.expectedActiveSessionID = id
                if useCompactWorkspace { compactWorkspacePath = [.chat(id)] }
            }
            // ChatViewWrapper acknowledges only after this exact existing chat mounts.
        }
        .environment(\.hanlinComposerSessionBridge, sessionBridge)
        .confirmationDialog(
            String(localized: "home_navigation_exit_failed_title", table: "AgentHomeLive", bundle: HanlinLocalization.bundle),
            isPresented: Binding(
                get: { sessionBridge.showsNavigationFailure && !showValidationAlert && !showSettingSheet },
                set: { sessionBridge.showsNavigationFailure = $0 }
            ), titleVisibility: .visible,
            presenting: sessionBridge.navigationFailure
        ) { failure in
            Button(String(localized: "home_navigation_retry", table: "AgentHomeLive", bundle: HanlinLocalization.bundle)) {
                sessionBridge.retryNavigationFailure(id: failure.id, choice: .save)
            }
            Button(String(localized: "home_navigation_discard_and_leave", table: "AgentHomeLive", bundle: HanlinLocalization.bundle),
                   role: .destructive) {
                sessionBridge.retryNavigationFailure(id: failure.id, choice: .discard)
            }
            Button(String(localized: "home_navigation_stay", table: "AgentHomeLive", bundle: HanlinLocalization.bundle), role: .cancel) {
                sessionBridge.dismissNavigationFailure()
            }
        } message: { failure in
            Text(verbatim: failure.message + "\n\n" + String(localized: "home_navigation_discard_message",
                table: "AgentHomeLive", bundle: HanlinLocalization.bundle))
        }
        .onDisappear {
            navigationEpoch = UUID()
            sessionBridge.cancelNavigationPreparation()
        }
        .environment(\.chatSourceDestination, savedSourceDestination)
        .environment(\.chatOpenSavedSource, { record, destination in
            navigate(preservingChat: destination.chatRecordID, validating: { try requireDestination(record) }) {
                savedSourceDestination = destination
                matchedSnippets[destination.chatRecordID] = (AttributedString(destination.quote), destination.messageID)
                selectedChatRecord = record
                if useCompactWorkspace { compactWorkspacePath = [.chat(destination.chatRecordID)] }
            }
        })
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(measuredContainerWidth - newWidth) > 1 {
                let wasCompact = useCompactWorkspace
                let nextEffective = HanlinCompactChatWorkspace.effectiveContainerWidth(measuredWidth: newWidth)
                let willBeCompact = HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
                    isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                    horizontalSizeClass: horizontalSizeClass,
                    availableWidth: nextEffective
                )
                if wasCompact != willBeCompact {
                    sessionBridge.beginLayoutModeTransition()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        sessionBridge.endLayoutModeTransition()
                    }
                }
                measuredContainerWidth = newWidth
            }
        }
        .onChange(of: migratedConversationIDs) { _, migratedIDs in
            if let id = selectedChatRecord?.id, migratedIDs.contains(id) {
                selectedChatRecord = nil
                sessionBridge.expectedActiveSessionID = nil
            }
            compactWorkspacePath.removeAll { route in
                if case .chat(let id) = route { return migratedIDs.contains(id) }
                return false
            }
            if let id = editingRecord?.id, migratedIDs.contains(id) {
                editingRecord = nil
                showIconSheet = false
            }
            matchedSnippets = matchedSnippets.filter { !migratedIDs.contains($0.key) }
            infoDescriptionCache = infoDescriptionCache.filter { !migratedIDs.contains($0.key) }
        }
        .onChange(of: sharedHistoryContext) { previous, current in
            if current == nil, previous != nil {
                clearSharedHistoryNavigation()
            } else if current != nil {
                restoreSharedHistoryNavigation()
            }
        }
        .onChange(of: sharedHistoryRoute) { _, route in
            persistSharedHistoryNavigation(route)
        }
        .onChange(of: compactWorkspacePath) { _, path in
            guard useCompactWorkspace else { return }
            let route = path.last?.sharedHistoryRoute
            if route != nil { selectedChatRecord = nil }
            sharedHistoryRoute = route
            persistSharedHistoryNavigation(route)
        }
        .onChange(of: selectedChatRecord) { _, newSelected in
            if newSelected != nil { sharedHistoryRoute = nil }
            if !useCompactWorkspace {
                sessionBridge.expectedActiveSessionID = newSelected?.id
            }
        }
        .onChange(of: useCompactWorkspace) { _, isCompact in
            navigationEpoch = UUID()
            sessionBridge.cancelNavigationPreparation()
            sessionBridge.beginLayoutModeTransition()
            if isCompact {
                compactWorkspacePath = HanlinCompactWorkspaceRoute.returningToCompact(
                    previous: compactWorkspacePath, selectedChatID: selectedChatRecord?.id,
                    sharedRoute: sharedHistoryRoute)
                if case .chat(let activeID) = compactWorkspacePath.last {
                    sessionBridge.expectedActiveSessionID = activeID
                } else {
                    sessionBridge.expectedActiveSessionID = nil
                }
            } else {
                switch compactWorkspacePath.last {
                case .appHistory(let appID)?:
                    selectedChatRecord = nil
                    sharedHistoryRoute = .appHistory(appID)
                case .sharedConversation(let id, let appID)?:
                    selectedChatRecord = nil
                    sharedHistoryRoute = .conversation(id, originApp: appID)
                case .chat(let activeID)?:
                    sharedHistoryRoute = nil
                    selectedChatRecord = visibleLegacyChatRecords.first(where: { $0.id == activeID })
                default:
                    if sharedHistoryRoute == nil, selectedChatRecord == nil {
                        selectedChatRecord = defaultInitialChatRecord
                    }
                }
                sessionBridge.expectedActiveSessionID = sharedHistoryRoute == nil ? selectedChatRecord?.id : nil
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                sessionBridge.endLayoutModeTransition()
            }
        }
        .onChange(of: searchText) {
            searchTask?.cancel()
            searchTask = Task {
                do {
                    try await Task.sleep(nanoseconds: 300_000_000)
                    if !Task.isCancelled {
                        searchRecords()
                    }
                } catch {}
            }
        }
        .onAppear {
            handleOnAppear()
            searchText = ""
            restoreSharedHistoryNavigation()
            if !useCompactWorkspace && selectedChatRecord == nil && sharedHistoryRoute == nil {
                selectedChatRecord = defaultInitialChatRecord
                sessionBridge.expectedActiveSessionID = selectedChatRecord?.id
            }
        }
        .sheet(isPresented: $showIconSheet) {
            IconAndColorPicker(
                selectedIcon: $editingIcon,
                selectedColor: $editingColor,
                title: $editingTitle
            )
            .onDisappear {
                // 当编辑面板关闭时，将编辑好的 icon/color 回写到对应 record
                guard let editingRecord = editingRecord else { return }
                do {
                    try HanlinConversationMutation.updateAppearance(editingRecord, title: editingTitle,
                        icon: editingIcon, color: editingColor.name, in: modelContext)
                } catch {
                    print("Error saving icon or color: \(error.localizedDescription)")
                }
            }
        }
        .sheet(isPresented: $showSafariGuide) {
            NavigationStack { HanlinHelpView(topic: .guide) }
        }
        .alert(Text("无法新建对话", bundle: HanlinLocalization.bundle), isPresented: $showValidationAlert) {
            Button(hanlin: "前往设置") {
                sessionBridge.dismissNavigationFailure()
                showSettingSheet = true
            }
            Button(hanlin: "取消", role: .cancel) { sessionBridge.dismissNavigationFailure() }
        } message: {
            Text(validationAlertMessage)
        }
        .sheet(isPresented: $showSettingSheet) {
            NavigationStack {
                Group {
                    switch validationSettingType {
                    case .apiKeys:
                        APIKeysView()
                    case .optimization:
                        SelectOptimizationModelView()
                    case .embedding:
                        SelectEmbeddingModelView()
                    case .none:
                        EmptyView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(hanlin: "完成") {
                            showSettingSheet = false
                        }
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var commonToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                addNewChat()
            } label: {
                Label(hanlin: "New chat", systemImage: "plus.bubble")
            }
            .accessibilityIdentifier("hanlin-new-chat-button")
        }
        if loadHistoryMessages {
            ToolbarItem(placement: .topBarLeading) {
                ProgressView()
                    .accessibilityLabel(Text("正在加载...", bundle: HanlinLocalization.bundle))
            }
        }
    }
    
    private var sharedHistoryContext: HanlinHostContext? {
        guard let sharedHistory, sharedHistory.isValid else { return nil }
        return sharedHistory.context
    }

    private func persistSharedHistoryNavigation(_ route: HanlinSharedHistoryRoute?) {
        guard let context = sharedHistoryContext else { return }
        savedSharedHistoryRoute = route.flatMap {
            HanlinSharedHistoryBookmark.encode($0, namespace: context.namespace)
        } ?? ""
    }

    private func restoreSharedHistoryNavigation() {
        guard let sharedHistory, let context = sharedHistoryContext else { return }
        guard let route = HanlinSharedHistoryBookmark.decode(savedSharedHistoryRoute,
            namespace: context.namespace, registeredAppIDs: sharedHistory.applications.map(\.id)) else {
            clearSharedHistoryNavigation()
            return
        }
        selectedChatRecord = nil
        sharedHistoryRoute = route
        sessionBridge.expectedActiveSessionID = nil
        if useCompactWorkspace { compactWorkspacePath = HanlinCompactWorkspaceRoute.path(for: route) }
    }

    private func clearSharedHistoryNavigation() {
        sharedHistoryRoute = nil
        savedSharedHistoryRoute = ""
        if compactWorkspacePath.contains(where: { $0.sharedHistoryRoute != nil }) {
            compactWorkspacePath = []
        }
    }

    @ViewBuilder
    private func sharedHistoryPanel(_ route: HanlinSharedHistoryRoute) -> some View {
        if let sharedHistory {
            switch route {
            case .appHistory(let appID):
                HanlinAppHistoryView(coordinator: sharedHistory, appID: appID) { summary in
                    openSharedConversation(summary)
                }
            case .conversation(let id, let appID):
                HanlinSharedHistoryConversationView(coordinator: sharedHistory,
                    conversationID: id, originApp: appID)
                    .id(id)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                sharedHistoryRoute = .appHistory(appID)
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
    }

    private func openSharedConversation(_ summary: HanlinSharedConversationSummary) {
        navigate {
            selectedChatRecord = nil
            sharedHistoryRoute = .conversation(summary.conversationID, originApp: summary.origin.app)
        }
    }

    // MARK: - Main Content
    @State private var searchTask: Task<Void, Never>? = nil
    
    @ViewBuilder
    private var sidebarContent: some View {
        List(selection: guardedSelection) {
            if let sharedHistory {
                HanlinSharedApplicationShortcuts(coordinator: sharedHistory,
                    selectedAppID: sharedHistoryRoute?.appID) { appID in
                        navigate {
                            selectedChatRecord = nil
                            sharedHistoryRoute = .appHistory(appID)
                        }
                    }
                HanlinSharedHistoryRecentSection(coordinator: sharedHistory,
                    excludingIDs: Set(visibleLegacyChatRecords.compactMap(\.id)), search: searchText) { summary in
                        openSharedConversation(summary)
                    }
                    .id(ObjectIdentifier(sharedHistory))
            }
            chatRecordsSection
        }
        .listStyle(.sidebar)
        .contentMargins(.horizontal, 0, for: .scrollContent)
        .listSectionMargins(.horizontal, HanlinConversationSidebarLayout.horizontalMargin)
        .scrollContentBackground(.hidden)
        .background {
            Color.hanlinHLSidebarBackground.ignoresSafeArea(.container)
        }
        .accessibilityIdentifier("hanlin-sidebar-conversation-library")
        .searchable(text: $searchText, prompt: Text("搜索聊天与消息内容", bundle: HanlinLocalization.bundle))
        .onChange(of: searchText) {
            searchTask?.cancel()
            searchTask = Task {
                do {
                    try await Task.sleep(nanoseconds: 300_000_000)
                    if !Task.isCancelled {
                        searchRecords()
                    }
                } catch {}
            }
        }
        .refreshable {
            handleOnAppear()
        }
    }
    
    @ViewBuilder
    private var content: some View {
        List {
            chatRecordsSection
        }
        .listStyle(.sidebar)
        .contentMargins(.horizontal, 0, for: .scrollContent)
        .listSectionMargins(.horizontal, HanlinConversationSidebarLayout.horizontalMargin)
        .scrollContentBackground(.hidden)
        .background {
            Color.hanlinHLSidebarBackground.ignoresSafeArea(.container)
        }
        .searchable(text: $searchText, prompt: Text("搜索聊天与消息内容", bundle: HanlinLocalization.bundle))
        .onChange(of: searchText) {
            // 取消上一次搜索任务
            searchTask?.cancel()
            
            // 创建新的搜索任务并延迟 300 毫秒
            searchTask = Task {
                do {
                    try await Task.sleep(nanoseconds: 300_000_000)
                    // 若没有被取消，执行搜索逻辑（这里只更新 matchedSnippets）
                    if !Task.isCancelled {
                        searchRecords()
                    }
                } catch {
                    // 被取消或出现其它错误时可忽略
                }
            }
        }
        .onChange(of: navigationPath) { oldPath, newPath in
            let isHidden = !newPath.isEmpty
            NotificationCenter.default.post(name: .hideTabBar, object: isHidden)
        }
        .refreshable {
            handleOnAppear()
        }
        .navigationDestination(for: ChatRecords.self) { chat in
            ChatViewWrapper(chatRecord: chat)
        }
    }
    
    // MARK: - 子视图：聊天记录列表
    @ViewBuilder
    private func chatRecordRow(for record: ChatRecords) -> some View {
        let snippetPair = matchedSnippets[record.id ?? UUID()]
        let snippet = snippetPair?.0

        Button {
            guard record !== selectedChatRecord || sharedHistoryRoute != nil else { return }
            navigate(validating: { try requireDestination(record) }) {
                sharedHistoryRoute = nil
                selectedChatRecord = record
            }
        } label: {
            ChatRowView(
                record: record,
                searchText: searchText,
                matchedSnippet: snippet,
                isSelected: selectedChatRecord === record
            )
            .contentShape(Rectangle())
            .contextMenu {
                Button {
                    // 编辑图标操作
                    editingRecord = record
                    editingIcon   = record.icon ?? "bubble.left.circle"
                    editingColor  = Color.from(name: record.color ?? ".hlBlue")
                    editingTitle  = record.name ?? ""
                    showIconSheet = true
                } label: {
                    Label(hanlin: "编辑图标", systemImage: "paintbrush")
                }
                
                Button {
                    togglePin(record)
                } label: {
                    Label(record.isPinned ? "取消置顶" : "置顶消息", systemImage: record.isPinned ? "pin.slash" : "pin")
                }
                
                Button(role: .destructive) {
                    deleteChat(record)
                } label: {
                    Label(hanlin: "删除消息", systemImage: "trash")
                }
            }
        }
        .buttonStyle(.plain)
        .listRowInsets(HanlinConversationSidebarLayout.rowInsets)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteChat(record)
            } label: {
                Label(hanlin: "删除消息", systemImage: "trash")
            }
            .tint(Color(.hanlinHLRed))
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                togglePin(record)
            } label: {
                Label(
                    record.isPinned ? "取消置顶" : "置顶消息",
                    systemImage: record.isPinned ? "pin.slash" : "pin"
                )
            }
            .tint(Color(.hanlinHLBlue))
            
            Button {
                // 进入编辑模式
                editingRecord = record
                editingIcon   = record.icon ?? "bubble.left.circle"
                editingColor  = Color.from(name: record.color ?? ".hlBlue")
                editingTitle  = record.name ?? ""
                showIconSheet = true
            } label: {
                Label(hanlin: "编辑图标", systemImage: "paintbrush")
            }
            .tint(.hanlinHLGreen)
        }
        .tag(record)
        .id((record.id?.uuidString ?? "") + String(forceRefresh))
        .accessibilityIdentifier("hanlin-chat-row-\(record.name ?? "")")
    }
    
    private var chatRecordsSection: some View {
        ForEach(HanlinConversationHistory.sections(from: filteredChatRecords)) { section in
            Section {
                ForEach(section.records, id: \.id) { record in
                    chatRecordRow(for: record)
                }
            } header: {
                Text(section.title)
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .textCase(nil)
                    .accessibilityIdentifier("hanlin-history-section-\(section.id.rawValue)")
            }
        }
    }
    
    // MARK: - 其他逻辑
    private func handleOnAppear() {
        loadHistoryMessages = true
        Task {
            let records: [ChatRecords] = visibleLegacyChatRecords
            let sortedRecords = await sortChatRecords(records)
            await MainActor.run {
                loadHistoryMessages = false
                infoDescriptionCache = sortedRecords.reduce(into: [:]) {
                    $0[$1.id ?? UUID()] = $1.infoDescription
                }
            }
        }
    }
    
    private func sortChatRecords(_ records: [ChatRecords]) async -> [ChatRecords] {
        var pinnedRecords: [ChatRecords] = []
        var unpinnedRecords: [ChatRecords] = []
        
        for record in records {
            if record.isPinned {
                pinnedRecords.append(record)
            } else {
                unpinnedRecords.append(record)
            }
        }
        
        pinnedRecords.sort { $0.lastEdited > $1.lastEdited }
        unpinnedRecords.sort { $0.lastEdited > $1.lastEdited }
        
        return pinnedRecords + unpinnedRecords
    }
    
    // MARK: - 搜索逻辑
    private func searchRecords() {
        if searchText.isEmpty {
            matchedSnippets.removeAll()
        } else {
            var newMatchedSnippets: [UUID: (AttributedString, UUID)] = [:]
            for record in visibleLegacyChatRecords {
                if let messages = record.messages {
                    if let snippetResult = findMatchSnippet(
                        messages: messages,
                        searchText: searchText
                    ) {
                        newMatchedSnippets[record.id ?? UUID()] = snippetResult
                    } else {
                        newMatchedSnippets.removeValue(forKey: record.id ?? UUID())
                    }
                }
            }
            matchedSnippets = newMatchedSnippets
        }
    }
    
    /// Search and slice the same String: case folding may change UTF-8 length.
    /// Context remains forty complete Characters on either side of the match.
    nonisolated static func messageSearchSnippet(in text: String, searchText: String) -> String? {
        guard !searchText.isEmpty,
              let range = text.range(of: searchText, options: .caseInsensitive) else { return nil }
        let start = text.index(range.lowerBound, offsetBy: -40, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 40, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[start..<end])
    }

    /// 找到第一条包含 searchText 的消息，并返回 (带前后文高亮的片段, 消息ID)
    private func findMatchSnippet(messages: [ChatMessages], searchText: String) -> (AttributedString, UUID)? {
        for msg in messages.reversed() {
            guard let msgText = HanlinConversationHistory.searchText(for: msg), !msgText.isEmpty else { continue }
            if let snippetString = Self.messageSearchSnippet(in: msgText, searchText: searchText) {
                
                var attributed = AttributedString(snippetString)
                attributed.font = .caption
                attributed.foregroundColor = Color(.systemGray)
                
                if let subRange = snippetString.range(of: searchText, options: .caseInsensitive) {
                    let nsRange = NSRange(subRange, in: snippetString)
                    if let attrRange = Range(nsRange, in: attributed) {
                        attributed[attrRange].foregroundColor = .hanlinHLBlue
                        attributed[attrRange].font = .caption.bold()
                    }
                }
                return (attributed, msg.id)
            }
        }
        return nil
    }
    
    private func togglePin(_ record: ChatRecords) {
        do {
            try HanlinConversationMutation.setPinned(record, isPinned: !record.isPinned, in: modelContext)
        } catch {
            print("Error saving pin state: \(error.localizedDescription)")
        }
    }

    private func deleteChat(_ record: ChatRecords) {
        do {
            try HanlinConversationMutation.delete(record, in: modelContext)
        } catch {
            print("Error deleting chat: \(error.localizedDescription)")
        }
    }
    
    private func beginEditingRecord(_ record: ChatRecords) {
        editingRecord = record
        editingIcon   = record.icon ?? "bubble.left.circle"
        editingColor  = Color.from(name: record.color ?? ".hlBlue")
        editingTitle  = record.name ?? ""
        showIconSheet = true
    }

    @discardableResult
    private func createAuthorizedNewChatRecord(modelID: UUID? = nil) -> ChatRecords? {
        try? createAuthorizedNewChatRecordThrowing(modelID: modelID)
    }

    private func createAuthorizedNewChatRecordThrowing(modelID: UUID? = nil) throws -> ChatRecords {
        do {
            return try HanlinConversationCreation.create(in: modelContext, modelID: modelID)
        } catch HanlinApplicationError.noChatModelReady {
            validationAlertMessage = String(localized: "No chat model is ready. Enable a provider or make an on-device model available in Settings.", bundle: HanlinLocalization.bundle)
            validationSettingType = .apiKeys
            showValidationAlert = true
            throw HanlinApplicationError.noChatModelReady
        } catch {
            print("Error saving new chat: \(error.localizedDescription)")
            throw error
        }
    }

    private func addNewChat() {
        navigate {
            let newChat = try createAuthorizedNewChatRecordThrowing()
            if !useCompactWorkspace {
                selectedChatRecord = newChat
            } else if let id = newChat.id {
                compactWorkspacePath.append(.chat(id))
            }
        }
    }
}
