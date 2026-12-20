import HanlinLocalization
import HanlinChatUI
import SwiftUI
import SwiftData
import UIKit
import HanlinHostContracts

extension HanlinConversationHistory {
    static func sidebarActivity(records: [ChatRecords], current: UUID?, context: ModelContext) -> HanlinConversationActivity {
        let ids = records.lazy.compactMap { record -> UUID? in
            guard record.modelContext === context, !record.isDeleted else { return nil }
            return record.id
        }
        let container = context.container
        return .sidebar(ids: ids, excluding: current,
                        unread: HanlinConversationCompletions.shared.unreadConversationIDs(container: container)) {
            HanlinConversationRunStatus.shared.activeRunID(container: container, conversationID: $0)
        }
    }
}

extension EnvironmentValues {
    @Entry var openConversationFork: (@MainActor (HanlinConversationLifetime, ChatRecords, UUID) throws -> Void)? = nil
}

/// Owned by the selected route, independent of the detail's width or visibility.
@MainActor
final class HanlinWorkspaceChatMount {
    let record: ChatRecords
    let lifetime: HanlinConversationLifetime?
    private var drain: Task<Void, any Error>?

    init(record: ChatRecords, modelContext: ModelContext, sceneID: UUID?,
         bridge: HanlinActiveComposerSessionBridge, history: HanlinSharedHistoryCoordinator?) throws {
        guard let id = record.id, record.modelContext === modelContext, !record.isDeleted,
              bridge.expectedActiveSessionID == id else { throw HanlinHostError.staleContext }
        self.record = record
        // Preserve the original unmanaged host. Never infer a different application or scene.
        guard let sceneID, let context = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
            lifetime = nil
            return
        }
        let validateRecord: @MainActor () throws -> Void = {
            guard record.modelContext === modelContext, !record.isDeleted,
                  record.id == id, history?.migratedConversationIDs.contains(id) != true,
                  history?.isValid != false else { throw HanlinHostError.staleContext }
        }
        guard try context.record(id) === record else { throw HanlinHostError.staleContext }
        lifetime = try HanlinConversationLifetime(context: context, conversationID: id,
            executionSceneID: sceneID, validateFinalWriteAuthority: validateRecord,
            validateSource: { [weak bridge] in
                guard bridge?.expectedActiveSessionID == id else { throw HanlinHostError.staleContext }
                try validateRecord()
            })
        lifetime?.allowsWorkspaceContinuation = true
    }

    // Close admission before navigation can unregister or cancel the original owner.
    // The external join must not inherit a producer's task-local execution.
    @discardableResult
    func retire() -> Task<Void, any Error>? {
        guard let lifetime else { return nil }
        if let drain { return drain }
        lifetime.invalidate()
        let task = Task.detached {
            do { try await lifetime.invalidateAndDrain() }
            catch {
                print("Workspace conversation drain failed: \(type(of: error))")
                throw error
            }
        }
        drain = task
        return task
    }

    isolated deinit { retire() }
}

/// Only the original row must wait for its captured writer. A different chat
/// can mount immediately while the previous lifetime finishes its terminal save.
@MainActor @Observable
final class HanlinWorkspaceChatSelection {
    private(set) var current: HanlinWorkspaceChatMount?
    private(set) var waiting: ChatRecords?
    @ObservationIgnored private var drains: [ObjectIdentifier: Task<Void, any Error>] = [:]

    @ObservationIgnored private var running: [ObjectIdentifier: HanlinWorkspaceChatMount] = [:]

    func leave() {
        waiting = nil
        guard let mount = current else { return }
        current = nil
        if let lifetime = mount.lifetime, let runID = lifetime.turnState.activeAgentCoordinator?.runID,
           lifetime.canContinue(runID: runID) {
            let key = ObjectIdentifier(mount.record)
            running[key] = mount
            lifetime.onTurnEnded = { [weak self, weak mount] in
                // The synchronous projection finish must return before draining its task.
                Task { @MainActor [weak self, weak mount] in
                    guard let self, let mount, running[key] === mount else { return }
                    running[key] = nil
                    retire(mount)
                }
            }
            return
        }
        retire(mount)
    }

    func revokeBackgroundTurns(migrated: Set<UUID>? = nil) {
        for (key, mount) in running {
            if let migrated, let id = mount.record.id, !migrated.contains(id) { continue }
            running[key] = nil
            if let lifetime = mount.lifetime {
                HanlinConversationRunLease.revoke(container: lifetime.context.modelContainer,
                    conversationID: lifetime.conversationID)
            }
            retire(mount)
        }
    }

    private func retire(_ mount: HanlinWorkspaceChatMount) {
        mount.lifetime?.onTurnEnded = nil
        guard let drain = mount.retire() else { return }
        let key = ObjectIdentifier(mount.record)
        drains[key] = drain
        Task { @MainActor [weak self] in
            _ = await drain.result
            guard let self, drains[key] == drain else { return }
            drains[key] = nil
        }
    }

    func select(_ record: ChatRecords, modelContext: ModelContext, sceneID: UUID?,
                bridge: HanlinActiveComposerSessionBridge, history: HanlinSharedHistoryCoordinator?) throws {
        guard current == nil else { return }
        if let mount = running.removeValue(forKey: ObjectIdentifier(record)) {
            if let lifetime = mount.lifetime, lifetime.executionSceneID == sceneID,
               lifetime.context.modelContainer === modelContext.container,
               bridge.expectedActiveSessionID == lifetime.conversationID,
               (try? lifetime.validateMountedSource()) != nil {
                lifetime.onTurnEnded = nil
                current = mount
                waiting = nil
                return
            }
            retire(mount)
        }
        if drains[ObjectIdentifier(record)] != nil {
            if waiting !== record { waiting = record }
            return
        }
        waiting = nil
        current = try HanlinWorkspaceChatMount(record: record, modelContext: modelContext,
            sceneID: sceneID, bridge: bridge, history: history)
    }

    func finishWaiting(for record: ChatRecords) async -> Bool {
        let key = ObjectIdentifier(record)
        if let drain = drains[key] {
            _ = await drain.result
            if drains[key] == drain { drains[key] = nil }
        }
        return !Task.isCancelled && waiting === record
    }
}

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
    
    @Environment(\.hanlinAIExecutionSceneID) private var executionSceneID
    @State private var chatSelection = HanlinWorkspaceChatSelection()
    @State private var compactWorkspacePath: [HanlinCompactWorkspaceRoute] = []
    @State private var sessionBridge: HanlinActiveComposerSessionBridge
    @State private var navigationEpoch = UUID()
    @State private var measuredContainerWidth: CGFloat = 0
    @State private var selectedChatRecord: ChatRecords? = nil
    @State private var wideColumnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var compactColumnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .detail
    @State private var hasInitializedWorkspaceRoute = false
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
        // The phone uses its native compact stack at every width.
        if UIDevice.current.userInterfaceIdiom == .phone { return true }

        let effectiveWidth = HanlinCompactChatWorkspace.effectiveContainerWidth(
            measuredWidth: measuredContainerWidth
        )
        return HanlinCompactChatWorkspace.shouldUseCompactWorkspace(
            isPhoneIdiom: false,
            horizontalSizeClass: horizontalSizeClass,
            availableWidth: effectiveWidth
        )
    }

    // The original path is now shared by both native column presentations. A
    // resize changes visibility, never the identity or destination of its Chat.
    private var workspacePath: Binding<[HanlinCompactWorkspaceRoute]> {
        Binding(get: { compactWorkspacePath }, set: { proposed in
            setWorkspacePath(proposed)
        })
    }

    private var columnVisibility: Binding<NavigationSplitViewVisibility> {
        // Native compact navigation must be able to reconcile its visibility.
        // Its updates retain the separate wide sidebar preference.
        Binding(get: { useCompactWorkspace ? compactColumnVisibility : wideColumnVisibility }, set: { proposed in
            if useCompactWorkspace {
                compactColumnVisibility = proposed
            } else {
                wideColumnVisibility = proposed
            }
        })
    }

    private func setWorkspacePath(_ proposed: [HanlinCompactWorkspaceRoute]) {
        if compactWorkspacePath.last != proposed.last {
            chatSelection.leave()
        }
        if compactWorkspacePath != proposed { compactWorkspacePath = proposed }
        // These are the existing sidebar projections, not a second router.
        // They never write back into the path from an onChange callback.
        let record: ChatRecords?
        if case .chat(let id) = proposed.last {
            // The original create/fetch continuation can precede @Query's next
            // projection. Keep its exact admitted row, never a copied draft.
            record = visibleLegacyChatRecords.first { $0.id == id }
                ?? (selectedChatRecord?.id == id && selectedChatRecord?.modelContext === modelContext
                    && !migratedConversationIDs.contains(id) ? selectedChatRecord : nil)
                ?? newlyCreatedWorkspaceRecord(id)
        } else { record = nil }
        if selectedChatRecord !== record { selectedChatRecord = record }
        let history = proposed.last?.sharedHistoryRoute
        if sharedHistoryRoute != history { sharedHistoryRoute = history }
        let selectedID: UUID?
        if case .chat(let id) = proposed.last { selectedID = id } else { selectedID = nil }
        if sessionBridge.expectedActiveSessionID != selectedID {
            sessionBridge.expectedActiveSessionID = selectedID
        }
        if let record, chatSelection.current == nil {
            do {
                try chatSelection.select(record, modelContext: modelContext,
                    sceneID: executionSceneID, bridge: sessionBridge, history: sharedHistory)
            } catch { conversationUnavailable = true }
        }
    }

    // The compact first-turn path can arrive before @Query publishes its insert.
    private func newlyCreatedWorkspaceRecord(_ id: UUID) -> ChatRecords? {
        guard !migratedConversationIDs.contains(id) else { return nil }
        var request = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })
        request.fetchLimit = 2
        guard let rows = try? modelContext.fetch(request), rows.count == 1 else { return nil }
        return rows.first
    }

    private func selectWorkspaceConversation(_ record: ChatRecords?) {
        guard let record, let id = record.id else { setWorkspacePath([]); return }
        if selectedChatRecord !== record { selectedChatRecord = record }
        // A source jump in the same Chat must retain its actual library ancestor
        // and native mount, just as a size change does.
        setWorkspacePath(compactWorkspacePath.last == .chat(id) ? compactWorkspacePath : [.chat(id)])
    }

    private func initializeWorkspaceRouteIfNeeded() {
        guard !hasInitializedWorkspaceRoute, measuredContainerWidth > 0 else { return }
        hasInitializedWorkspaceRoute = true
        if compactWorkspacePath.isEmpty, !useCompactWorkspace, let initial = defaultInitialChatRecord {
            selectWorkspaceConversation(initial)
        }
    }

    private func navigate(preservingChat id: UUID? = nil,
                          validating: @escaping @MainActor () throws -> Void = {},
                          perform: @escaping @MainActor () throws -> Void) {
        let visibleID: UUID? = {
            if case .chat(let active) = compactWorkspacePath.last { return active }
            return nil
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

    private func navigateFromSidebar(validating: @escaping @MainActor () throws -> Void = {},
                                     perform: @escaping @MainActor () throws -> Void) {
        // A retained control from the removed wide sidebar cannot initiate a
        // new route in compact. An already admitted request keeps its original
        // route/input witness and may finish while the same detail resizes.
        guard !useCompactWorkspace else { return }
        navigate(validating: validating, perform: perform)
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
            navigateFromSidebar(validating: { if let record { try requireDestination(record) } }) {
                selectWorkspaceConversation(record)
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
                selectWorkspaceConversation(record)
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

    private var retainedWorkspaceDetail: some View {
        // Keep this detail, its NavigationStack and its one native editor at
        // the same structural position when the window changes width.
        HanlinCompactChatWorkspace(
            chatRecords: visibleLegacyChatRecords,
            displayedChat: chatSelection.current,
            waitingChatID: chatSelection.waiting?.id,
            allModels: allModels,
            path: workspacePath,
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
            onCreateAuthorizedNewChatForNavigation: { try createAuthorizedNewChatRecordThrowing(modelID: $0) },
            compactPresentation: Binding(get: { useCompactWorkspace }, set: { _ in })
        )
        .environment(\.hanlinFollowLatestHostedExternally, !useCompactWorkspace)
        // The nearer environment keeps compact's original local control.
        // Wide still resolves the original anchor in this detail, not in
        // its sibling sidebar or a copied geometry cache.
        .hanlinFollowLatestOverlayHost(selectedConversationID: Binding(
            get: { useCompactWorkspace ? nil : selectedChatRecord?.id }, set: { _ in }
        )) { request in
            HanlinFollowLatestButton(isTemporaryRecord: request.isTemporaryRecord) {
                traceFollowLatestHostAction(request)
                request.perform()
            }
        }
    }

    @ViewBuilder
    private var workspaceNavigation: some View {
        // The device idiom is stable across rotation and window resizing.
        // Phones retain their original direct native stack; iPad keeps this
        // same split/detail owner at every width instead of remounting Chat.
        if UIDevice.current.userInterfaceIdiom == .phone {
            retainedWorkspaceDetail
        } else {
            HanlinNativeWorkspaceSplit(columnVisibility: columnVisibility,
                                       preferredCompactColumn: $preferredCompactColumn,
                                       compactPresentation: useCompactWorkspace,
                                       activity: useCompactWorkspace ? .idle : HanlinConversationHistory.sidebarActivity(
                                           records: visibleLegacyChatRecords, current: selectedChatRecord?.id, context: modelContext),
                                       showSidebarTitle: String(localized: "Show Sidebar", bundle: HanlinLocalization.bundle),
                                       hideSidebarTitle: String(localized: "Hide Sidebar", bundle: HanlinLocalization.bundle)) {
                NavigationStack {
                    if !useCompactWorkspace {
                        sidebarContent
                            .navigationTitle(Text("Hanlin", bundle: HanlinLocalization.bundle))
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                HanlinSidebarActions(onOpenSettings: { navigateFromSidebar(perform: onOpenProfile) })
                            }
                            .toolbar { commonToolbar }
                    }
                }
            } detail: {
                retainedWorkspaceDetail
            }
            // Fill the scene with the native split, not just the outer SwiftUI safe rect.
            // Both child hosting controllers still receive UIKit safe areas and keyboard insets.
            .ignoresSafeArea(.container, edges: .vertical)
        }
    }

    var body: some View {
        workspaceNavigation
        .toolbar(removing: useCompactWorkspace ? .sidebarToggle : nil)
        .onReceive(NotificationCenter.default.publisher(for: HanlinConversationMutation.didChange)) { notification in
            guard let change = HanlinConversationMutation.change(from: notification, in: modelContext.container) else { return }
            if case .deleted = change.kind {
                if let selectedChatRecord, ObjectIdentifier(selectedChatRecord) == change.originalRow {
                    self.selectedChatRecord = nil
                }
                setWorkspacePath(compactWorkspacePath.filter { route in
                    if case .chat(let id) = route { return id != change.conversationID }
                    return true
                })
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
                selectWorkspaceConversation(record)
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
                    selectWorkspaceConversation(record)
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
                selectWorkspaceConversation(original)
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
        .environment(\.openConversationFork, { lifetime, target, targetID in
            let validate: @MainActor () throws -> Void = {
                guard chatSelection.current?.lifetime === lifetime,
                      executionSceneID == lifetime.executionSceneID,
                      sessionBridge.activeEndpoint?.ownsDisplayedLifetime?(lifetime) == true,
                      !sessionBridge.isTemporaryChat(lifetime.conversationID),
                      target.id == targetID, !target.isDeleted else { throw HanlinHostError.staleContext }
                try lifetime.validateMountedSource()
                try requireDestination(target)
            }
            guard sessionBridge.navigationPreparationID == nil,
                  sessionBridge.navigationFailure == nil else { throw HanlinComposerInputCommitError.busy }
            try validate()
            navigate(preservingChat: targetID, validating: validate) {
                try validate()
                selectWorkspaceConversation(target)
            }
        })
        .environment(\.chatSourceDestination, savedSourceDestination)
        .environment(\.chatOpenSavedSource, { record, destination in
            navigate(preservingChat: destination.chatRecordID, validating: { try requireDestination(record) }) {
                savedSourceDestination = destination
                matchedSnippets[destination.chatRecordID] = (AttributedString(destination.quote), destination.messageID)
                selectWorkspaceConversation(record)
            }
        })
        .onChange(of: useCompactWorkspace) { _, compact in
            // The native sidebar is removed in compact layout. Select the
            // retained detail once at this layout boundary; native navigation
            // still owns subsequent writes to its preferred-column binding.
            if compact, preferredCompactColumn != .detail {
                preferredCompactColumn = .detail
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            guard newWidth.isFinite, newWidth > 0 else { return }
            if abs(measuredContainerWidth - newWidth) > 1 { measuredContainerWidth = newWidth }
            initializeWorkspaceRouteIfNeeded()
        }
        .onChange(of: migratedConversationIDs) { _, migratedIDs in
            chatSelection.revokeBackgroundTurns(migrated: migratedIDs)
            if let id = selectedChatRecord?.id, migratedIDs.contains(id) {
                selectedChatRecord = nil
                sessionBridge.expectedActiveSessionID = nil
            }
            setWorkspacePath(compactWorkspacePath.filter { route in
                if case .chat(let id) = route { return !migratedIDs.contains(id) }
                return true
            })
            if let id = editingRecord?.id, migratedIDs.contains(id) {
                editingRecord = nil
                showIconSheet = false
            }
            matchedSnippets = matchedSnippets.filter { !migratedIDs.contains($0.key) }
            infoDescriptionCache = infoDescriptionCache.filter { !migratedIDs.contains($0.key) }
        }
        .onChange(of: executionSceneID) { _, _ in chatSelection.revokeBackgroundTurns() }
        .onChange(of: sharedHistoryContext) { previous, current in
            chatSelection.revokeBackgroundTurns()
            if current == nil, previous != nil {
                clearSharedHistoryNavigation()
            } else if current != nil {
                restoreSharedHistoryNavigation()
            }
        }
        .onChange(of: sharedHistoryRoute) { _, route in
            persistSharedHistoryNavigation(route)
        }
        .task(id: chatSelection.waiting.map(ObjectIdentifier.init)) {
            guard let record = chatSelection.waiting, let id = record.id,
                  await chatSelection.finishWaiting(for: record),
                  compactWorkspacePath.last == .chat(id), selectedChatRecord === record else { return }
            // Re-resolve the live route and all original guards after suspension.
            setWorkspacePath(compactWorkspacePath)
        }
        .onChange(of: compactWorkspacePath) { _, path in
            // Direct original removals (deleted/migrated rows) also update the
            // sidebar projection. Equal paths never cause a write-back loop.
            guard path == compactWorkspacePath else { return }
            setWorkspacePath(path)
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
            initializeWorkspaceRouteIfNeeded()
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
        ToolbarItem(placement: .topBarLeading) {
            Button { navigateFromSidebar(perform: onOpenVision) } label: {
                Label(hanlin: "视觉", systemImage: "eye")
            }
            .accessibilityIdentifier("hanlin-vision-tab")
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
        setWorkspacePath(HanlinCompactWorkspaceRoute.path(for: route))
    }

    private func clearSharedHistoryNavigation() {
        savedSharedHistoryRoute = ""
        if compactWorkspacePath.contains(where: { $0.sharedHistoryRoute != nil }) {
            setWorkspacePath([])
        }
    }

    private func openSharedConversation(_ summary: HanlinSharedConversationSummary) {
        navigateFromSidebar {
            setWorkspacePath(HanlinCompactWorkspaceRoute.path(for:
                .conversation(summary.conversationID, originApp: summary.origin.app)))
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
                        navigateFromSidebar {
                            setWorkspacePath([.appHistory(appID)])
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
        .refreshable {
            handleOnAppear()
        }
    }
    
    // MARK: - 子视图：聊天记录列表
    @ViewBuilder
    private func chatRecordRow(for record: ChatRecords) -> some View {
        let snippetPair = matchedSnippets[record.id ?? UUID()]
        let snippet = snippetPair?.0

        Button {
            guard record !== selectedChatRecord || sharedHistoryRoute != nil else { return }
            navigateFromSidebar(validating: { try requireDestination(record) }) {
                selectWorkspaceConversation(record)
            }
        } label: {
            ChatRowView(
                record: record,
                agentIcon: HanlinConversationHistory.agentIcon(for: record, models: allModels),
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
                    Label(hanlin: record.isPinned ? "取消置顶" : "置顶消息",
                          systemImage: record.isPinned ? "pin.slash" : "pin")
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
                    hanlin: record.isPinned ? "取消置顶" : "置顶消息",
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

}


/// UIKit owns the two columns; the existing SwiftUI workspace owns its one
/// navigation stack and persistent composer. A SwiftUI NavigationSplitView
/// adopts the nested stack and pushes the entire workspace root offscreen.
@MainActor
private struct HanlinNativeWorkspaceSplit<Sidebar: View, Detail: View>: UIViewControllerRepresentable {
    let columnVisibility: Binding<NavigationSplitViewVisibility>
    let preferredCompactColumn: Binding<NavigationSplitViewColumn>
    let compactPresentation: Bool
    let activity: HanlinConversationActivity
    let showSidebarTitle: String
    let hideSidebarTitle: String
    let sidebar: Sidebar
    let detail: Detail

    init(columnVisibility: Binding<NavigationSplitViewVisibility>,
         preferredCompactColumn: Binding<NavigationSplitViewColumn>,
         compactPresentation: Bool,
         activity: HanlinConversationActivity,
         showSidebarTitle: String,
         hideSidebarTitle: String,
         @ViewBuilder sidebar: () -> Sidebar,
         @ViewBuilder detail: () -> Detail) {
        self.columnVisibility = columnVisibility
        self.preferredCompactColumn = preferredCompactColumn
        self.compactPresentation = compactPresentation
        self.activity = activity
        self.showSidebarTitle = showSidebarTitle
        self.hideSidebarTitle = hideSidebarTitle
        self.sidebar = sidebar()
        self.detail = detail()
    }

    struct HostedContent<Content: View>: View {
        let content: Content
        let environment: EnvironmentValues

        var body: some View {
            content.environment(\.self, environment)
        }
    }

    @MainActor
    final class WholeWorkspaceHost<Content: View>: UIHostingController<Content> {
        var didLayout: (() -> Void)?

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            didLayout?()
        }
    }

    @MainActor
    final class WorkspaceSlot: UIViewController {
        var mountWorkspace: ((WorkspaceSlot) -> Void)?

        init() { super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { return nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            mountWorkspace?(self)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UISplitViewControllerDelegate {
        var parent: HanlinNativeWorkspaceSplit
        var sidebarHost: UIHostingController<HostedContent<Sidebar>>?
        var detailHost: WholeWorkspaceHost<HostedContent<Detail>>?
        var secondarySlot: WorkspaceSlot?
        var compactSlot: WorkspaceSlot?
        private var hostConstraints: [NSLayoutConstraint] = []
        weak var split: UISplitViewController?
        private var appliedVisibility: NavigationSplitViewVisibility?
        private var appliedCompactPresentation: Bool?
        private var applyingPresentation = false
        private var reconcilingChrome = false
        private let glyph = WideSidebarGlyphState()
        private var observation: CADisplayLink?
        private var transitionID: UUID?
        private weak var sidebarButton: UIButton?

        func refreshGlyph(environment: EnvironmentValues) {
            glyph.environment = environment
            glyph.activity = parent.activity
            if parent.compactPresentation || environment.scenePhase != .active || environment.accessibilityReduceMotion {
                finishTracking()
            }
        }

        private func finishTracking() {
            transitionID = nil
            observation?.invalidate()
            observation = nil
            glyph.tracking = false
            glyph.progress = split?.isShowing(.primary) == true ? 1 : 0
        }

        func splitViewController(_ svc: UISplitViewController, willChangeTo displayMode: UISplitViewController.DisplayMode) {
            finishTracking()
            guard svc === split, !parent.compactPresentation, !svc.isCollapsed,
                  let transition = svc.transitionCoordinator else { return }
            let id = UUID()
            transitionID = id
            let accepted = transition.animate(alongsideTransition: nil) { [weak self] _ in
                guard let self, self.transitionID == id else { return }
                self.finishTracking()
                self.reconcileNativeChrome()
            }
            guard transitionID == id else { return }
            guard accepted else { finishTracking(); return }
            if transition.isInteractive, glyph.environment.scenePhase == .active,
               !glyph.environment.accessibilityReduceMotion {
                // Observe the existing UIKit transition, including reversals and cancellation.
                let link = CADisplayLink(target: self, selector: #selector(samplePrimary(_:)))
                observation = link
                link.add(to: .main, forMode: .common)
            } else {
                glyph.progress = displayMode == .secondaryOnly ? 0 : 1
            }
        }

        @objc private func samplePrimary(_ link: CADisplayLink) {
            guard observation === link else { link.invalidate(); return }
            guard let split, split.viewIfLoaded?.window != nil, !split.isCollapsed,
                  let view = sidebarHost?.viewIfLoaded, view.window === split.view.window else {
                finishTracking()
                return
            }
            let column = view.layer.presentation() ?? view.layer
            let root = split.view.layer.presentation() ?? split.view.layer
            glyph.tracking = true
            glyph.progress = HanlinSidebarGlyphLayout.visibleFraction(
                column: column.convert(column.bounds, to: root), viewport: root.bounds,
                open: split.isShowing(.primary))
        }

        private var sidebarGroup: UIBarButtonItemGroup?
        private weak var sidebarNavigationItem: UINavigationItem?

        init(_ parent: HanlinNativeWorkspaceSplit) {
            self.parent = parent
        }

        /// UIKit adds an empty navigation wrapper around the secondary slot.
        /// Hide only that exact wrapper; the workspace's original navigation
        /// controller, Back item and navigation bar remain untouched.
        func reconcileNativeChrome() {
            guard !reconcilingChrome, let host = detailHost, let split else { return }
            reconcilingChrome = true
            defer {
                // The detail toggle controls both column states. Keep UIKit's fallback
                // only while a wide navigation stack has no installed Hanlin item.
                let installed = sidebarGroup.map { group in
                    sidebarNavigationItem?.leadingItemGroups.contains(where: { $0 === group }) == true
                } ?? false
                let hideSystemItem = parent.compactPresentation || installed
                if hideSystemItem && split.displayModeButtonVisibility != .never {
                    split.displayModeButtonVisibility = .never
                } else if !hideSystemItem && split.displayModeButtonVisibility != .automatic {
                    split.displayModeButtonVisibility = .automatic
                }
                reconcilingChrome = false
            }
            let canShowSidebar = !parent.compactPresentation && !split.isCollapsed &&
                host.parent === secondarySlot
            if !canShowSidebar { removeSidebarItem() }
            let navigations = host.children.flatMap { child -> [UINavigationController] in
                if let navigation = child as? UINavigationController { return [navigation] }
                guard let foreground = child as? any HanlinSidebarForegroundNavigationOwner else { return [] }
                foreground.sidebarForegroundDidLayout = { [weak self] in
                    self?.reconcileNativeChrome()
                }
                return foreground.sidebarForegroundNavigationControllers
            }
            guard navigations.count == 1, let navigation = navigations.first else {
                removeSidebarItem()
                return
            }
            if let secondarySlot,
               let outer = secondarySlot.parent as? UINavigationController,
               outer !== navigation, outer.parent === split,
               outer.viewControllers.count == 1, outer.viewControllers.first === secondarySlot,
               !outer.isNavigationBarHidden {
                outer.setNavigationBarHidden(true, animated: false)
            }
            guard canShowSidebar else { return }
            guard let item = navigation.topViewController?.navigationItem else {
                removeSidebarItem()
                return
            }
            if sidebarGroup == nil {
                // A column-style split uses the public column actions. Its
                // classic displayModeButtonItem does not control these columns.
                let action = UIAction(title: "") { [weak self, weak split] _ in
                    guard let self, let split, self.split === split,
                          split.viewIfLoaded?.window != nil, !split.isCollapsed,
                          !self.parent.compactPresentation,
                          self.detailHost?.parent === self.secondarySlot else { return }
                    if split.isShowing(.primary) { split.hide(.primary) }
                    else { split.show(.primary) }
                }
                let control = UIButton(type: .system, primaryAction: action)
                control.accessibilityIdentifier = "ToggleSidebar"
                let icon = UIHostingConfiguration { WideSidebarGlyph(state: glyph) }
                    .margins(.all, 0).background { Color.clear }.makeContentView()
                icon.isUserInteractionEnabled = false
                icon.isAccessibilityElement = false
                icon.translatesAutoresizingMaskIntoConstraints = false
                control.addSubview(icon)
                NSLayoutConstraint.activate([
                    control.widthAnchor.constraint(equalToConstant: 44),
                    control.heightAnchor.constraint(equalToConstant: 44),
                    icon.centerXAnchor.constraint(equalTo: control.centerXAnchor),
                    icon.centerYAnchor.constraint(equalTo: control.centerYAnchor),
                    icon.widthAnchor.constraint(equalToConstant: 28),
                    icon.heightAnchor.constraint(equalToConstant: 28)
                ])
                sidebarButton = control
                let button = UIBarButtonItem(customView: control)
                sidebarGroup = UIBarButtonItemGroup(barButtonItems: [button], representativeItem: nil)
            }
            guard let sidebarGroup else { return }
            if transitionID == nil { glyph.progress = split.isShowing(.primary) ? 1 : 0 }
            sidebarButton?.accessibilityValue = parent.activity.accessibilityText
            sidebarButton?.accessibilityLabel =
                split.isShowing(.primary) ? parent.hideSidebarTitle : parent.showSidebarTitle
            if sidebarNavigationItem !== item {
                removeSidebarItem()
                sidebarNavigationItem = item
            }
            if !item.leadingItemGroups.contains(where: { $0 === sidebarGroup }) {
                item.leadingItemGroups = [sidebarGroup] + item.leadingItemGroups
            }
        }

        func removeSidebarItem() {
            finishTracking()
            if let sidebarGroup, let sidebarNavigationItem {
                sidebarNavigationItem.leadingItemGroups =
                    sidebarNavigationItem.leadingItemGroups.filter { $0 !== sidebarGroup }
            }
            sidebarNavigationItem = nil
        }

        /// Both native slots are stable and distinct. Only this one complete
        /// hosting controller moves; UIKit never extracts its navigation stack
        /// into the primary column or creates another composer.
        func mountWholeWorkspace(in slot: WorkspaceSlot) {
            guard let host = detailHost, host.parent !== slot else { return }
            if host.parent != nil {
                host.willMove(toParent: nil)
                NSLayoutConstraint.deactivate(hostConstraints)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            slot.addChild(host)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            slot.view.addSubview(host.view)
            hostConstraints = [
                host.view.leadingAnchor.constraint(equalTo: slot.view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: slot.view.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: slot.view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: slot.view.bottomAnchor)
            ]
            NSLayoutConstraint.activate(hostConstraints)
            host.didMove(toParent: slot)
            reconcileNativeChrome()
        }

        private var requestedVisibility: NavigationSplitViewVisibility {
            parent.compactPresentation ? .detailOnly : parent.columnVisibility.wrappedValue
        }

        private func displayMode(for visibility: NavigationSplitViewVisibility) -> UISplitViewController.DisplayMode {
            if visibility == .detailOnly { return .secondaryOnly }
            if visibility == .all || visibility == .doubleColumn { return .oneBesideSecondary }
            return .automatic
        }

        func updatePresentation(_ split: UISplitViewController) {
            applyingPresentation = true
            defer { applyingPresentation = false }

            let visibility = requestedVisibility
            if appliedVisibility != visibility || appliedCompactPresentation != parent.compactPresentation {
                appliedVisibility = visibility
                appliedCompactPresentation = parent.compactPresentation
                split.presentsWithGesture = !parent.compactPresentation
                split.preferredDisplayMode = displayMode(for: visibility)
            }

            // The explicit compact slot contains this same original detail.
            // Do not ask UIKit to transfer its inner stack to another column.
            reconcileNativeChrome()
        }

        private func recordNativePresentation(_ controller: UISplitViewController) {
            guard !applyingPresentation else { return }
            let compact = parent.compactPresentation
            // Delegate callbacks can arrive during a SwiftUI update. Reconcile
            // the actual native presentation after that update, without writing
            // the conversation path or remounting either column.
            Task { @MainActor [weak self, weak controller] in
                guard let self, let controller, self.split === controller,
                      controller.viewIfLoaded?.window != nil,
                      self.parent.compactPresentation == compact else { return }
                if controller.isCollapsed {
                    // With an explicit compact controller UIKit reports only
                    // .compact as showing, even though it hosts our detail.
                    let showsDetail = controller.isShowing(.compact) || controller.isShowing(.secondary)
                    let column: NavigationSplitViewColumn = showsDetail ? .detail : .sidebar
                    if self.parent.preferredCompactColumn.wrappedValue != column {
                        self.parent.preferredCompactColumn.wrappedValue = column
                    }
                } else {
                    let visibility: NavigationSplitViewVisibility = controller.isShowing(.primary) ? .all : .detailOnly
                    if self.parent.columnVisibility.wrappedValue != visibility {
                        self.parent.columnVisibility.wrappedValue = visibility
                    }
                }
                self.reconcileNativeChrome()
            }
        }

        func splitViewController(_ svc: UISplitViewController,
                                 topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column)
            -> UISplitViewController.Column {
            parent.preferredCompactColumn.wrappedValue == .sidebar ? .primary : .secondary
        }

        func splitViewController(_ svc: UISplitViewController,
                                 displayModeForExpandingToProposedDisplayMode proposedDisplayMode: UISplitViewController.DisplayMode)
            -> UISplitViewController.DisplayMode {
            let requested = displayMode(for: requestedVisibility)
            return requested == .automatic ? proposedDisplayMode : requested
        }

        func splitViewControllerDidCollapse(_ svc: UISplitViewController) {
            recordNativePresentation(svc)
        }

        func splitViewControllerDidExpand(_ svc: UISplitViewController) {
            recordNativePresentation(svc)
        }

        func splitViewController(_ svc: UISplitViewController, didShow column: UISplitViewController.Column) {
            recordNativePresentation(svc)
        }

        func splitViewController(_ svc: UISplitViewController, didHide column: UISplitViewController.Column) {
            recordNativePresentation(svc)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UISplitViewController {
        let controller = UISplitViewController(style: .doubleColumn)
        let sidebarHost = UIHostingController(rootView: HostedContent(content: sidebar, environment: context.environment))
        let detailHost = WholeWorkspaceHost(rootView: HostedContent(content: detail, environment: context.environment))
        let secondarySlot = WorkspaceSlot()
        let compactSlot = WorkspaceSlot()
        let coordinator = context.coordinator
        coordinator.sidebarHost = sidebarHost
        coordinator.detailHost = detailHost
        coordinator.secondarySlot = secondarySlot
        coordinator.compactSlot = compactSlot
        coordinator.split = controller
        coordinator.refreshGlyph(environment: context.environment)
        detailHost.didLayout = { [weak coordinator] in
            coordinator?.reconcileNativeChrome()
        }
        secondarySlot.mountWorkspace = { [weak coordinator] slot in
            coordinator?.mountWholeWorkspace(in: slot)
        }
        compactSlot.mountWorkspace = { [weak coordinator] slot in
            coordinator?.mountWholeWorkspace(in: slot)
        }
        coordinator.mountWholeWorkspace(in: secondarySlot)
        controller.delegate = coordinator
        controller.setViewController(sidebarHost, for: .primary)
        controller.setViewController(secondarySlot, for: .secondary)
        controller.setViewController(compactSlot, for: .compact)
        coordinator.updatePresentation(controller)
        return controller
    }

    func updateUIViewController(_ controller: UISplitViewController, context: Context) {
        context.coordinator.parent = self
        context.coordinator.refreshGlyph(environment: context.environment)
        // Keep both hosting controllers and the entire detail subtree alive.
        // The original model context, window authority, preferences and
        // animation transaction travel together across this UIKit boundary.
        withTransaction(context.transaction) {
            context.coordinator.sidebarHost?.rootView = HostedContent(content: sidebar, environment: context.environment)
            context.coordinator.detailHost?.rootView = HostedContent(content: detail, environment: context.environment)
        }
        context.coordinator.updatePresentation(controller)
    }

    static func dismantleUIViewController(_ controller: UISplitViewController, coordinator: Coordinator) {
        controller.delegate = nil
        coordinator.detailHost?.didLayout = nil
        for child in coordinator.detailHost?.children ?? [] {
            (child as? any HanlinSidebarForegroundNavigationOwner)?.sidebarForegroundDidLayout = nil
        }
        coordinator.removeSidebarItem()
        coordinator.secondarySlot?.mountWorkspace = nil
        coordinator.compactSlot?.mountWorkspace = nil
        coordinator.split = nil
    }
}

@MainActor @Observable
private final class WideSidebarGlyphState {
    var environment = EnvironmentValues()
    var activity: HanlinConversationActivity = .idle
    var progress: CGFloat = 0
    var tracking = false
}

private struct WideSidebarGlyph: View {
    let state: WideSidebarGlyphState
    var body: some View {
        HanlinSidebarGlyph(progress: state.progress, activity: state.activity, tracksGeometry: state.tracking)
            .environment(\.self, state.environment)
    }
}
