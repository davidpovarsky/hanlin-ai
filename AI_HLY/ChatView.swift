import HanlinLocalization
//
//  Views/ChatView.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 3/2/25.
//

import SwiftUI
import HanlinChatUI
import HanlinAgentActivityCore
import HanlinAgentActivityUI
import HanlinPresentationKit
import HanlinRichUI
import SwiftData
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts

/// Snapshot of the unsent input only. Never share a draft object with an
/// observing persistent writer while the private composer is open.
@MainActor
struct HanlinPrivateInput {
    let text: String
    let capabilities: [HanlinCapabilityAttachment]
    let images: [UIImage]
    var documents: [URL]
    let urls: [String]
    let prompts: [PromptRepo]
    let modelID: UUID?
}

@MainActor
final class HanlinPrivateChatSession: Identifiable {
    let id = UUID()
    let application: HanlinApplicationContext
    let owner: HanlinTemporaryConversationOwner
    let state: HanlinDisplayedTurnState
    let initial: HanlinPrivateInput
    let restore: (HanlinPrivateInput) -> Bool
    var started = false
    private var closing = false

    init(application: HanlinApplicationContext, input: HanlinPrivateInput,
         restore: @escaping (HanlinPrivateInput) -> Bool) throws {
        let id = try application.createTemporaryConversation(modelID: input.modelID)
        let owner = try application.temporaryConversationOwner(id)
        self.application = application
        self.owner = owner
        self.initial = input
        self.restore = restore
        state = HanlinDisplayedTurnState()
        state.agentSessionOwner = owner.sessionOwner
        state.richPresentation = owner.richPresentation
        state.composerDraft.text = input.text
        state.composerDraft.capabilityAttachments = input.capabilities
    }

    isolated deinit { close() }

    func close() {
        guard !closing else { return }
        closing = true
        let application = application, conversationID = owner.conversationID
        Task { @MainActor in
            do { try await application.closeTemporaryConversation(conversationID) }
            catch { print("Temporary conversation cleanup failed: \\(type(of: error))") }
        }
    }
}

/// Both Home and an empty managed chat enter the original ChatView using
/// the SDK's never-inserted owner. Regular history remains untouched.
@MainActor
struct HanlinPrivateChatEntry: View {
    @Environment(\.modelContext) private var context
    @State private var session: HanlinPrivateChatSession?
    @State private var failure: String?
    let capture: () -> HanlinPrivateInput?
    let restore: (HanlinPrivateInput) -> Bool

    init(capture: @escaping () -> HanlinPrivateInput?, restore: @escaping (HanlinPrivateInput) -> Bool) {
        self.capture = capture
        self.restore = restore
    }

    private func close() {
        session?.close()
        session = nil
    }

    var body: some View {
        HanlinPrivateModeButton(isPrivate: false) {
            guard session == nil, let input = capture(),
                  let application = HanlinApplicationContextRegistry.context(for: context.container) else { return }
            do { session = try HanlinPrivateChatSession(application: application, input: input, restore: restore) }
            catch { failure = error.localizedDescription }
        }
        .fullScreenCover(item: Binding(get: { session }, set: { if $0 == nil { close() } })) { privateChat in
            NavigationStack {
                ChatView(chatRecord: privateChat.owner.record, executionSceneID: privateChat.owner.sceneID,
                    privateChat: privateChat)
                    .environment(\.hanlinExternalCompactComposerHost, false)
                    .environment(\.hanlinComposerSessionBridge, nil)
                    .environment(\.hanlinStartNewConversation, { close() })
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { close() } label: {
                                Label(hanlin: "Close", systemImage: "xmark")
                            }
                        }
                    }
            }
        }
        .alert(Text("Conversation unavailable", bundle: HanlinLocalization.bundle),
               isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button(hanlin: "OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }
}

/// Reference state belongs to the original conversation lifetime. Reopening an
/// active route projects its existing rows and Stop target without a new request.
@MainActor @Observable
final class HanlinDisplayedTurnState {
    let composerDraft = HanlinComposerDraft()
    var draftWriter: HanlinDraftPersistence.CapturedWriter?
    var isResponding = false
    var isCancelled = false
    var respondIndex = 0
    var isObserving = false
    var operationalState: String = ""
    var operationalDescription: String = ""
    var apiManager: APIManager?
    var agentSessionOwner = HanlinAppAgentSessionOwner()
    var richPresentation = HanlinAppRichPresentation()
    var activeAgentCoordinator: AgentRunCoordinator?
    var activeTurnProjection: HanlinConversationStreamProjection?
    var activeAgentRun: AgentRun?
    var activeAgentMessage: ChatMessages?
    var chatTemps: [ChatMessages] = []
}

// 聊天界面
@MainActor
struct ChatView: View {
    @Environment(\.locale) private var hanlinLocalizationLocale

    var chatRecord: ChatRecords
    var surface: HanlinConversationSurface = .full
    var externalComposerBottomInset: CGFloat? = nil
    var availableComposerWorkspaceSize: CGSize? = nil
    private let privateChat: HanlinPrivateChatSession?
    private let executionSceneID: UUID?
    private let conversationLifetime: HanlinConversationLifetime?
    @State private var turnState: HanlinDisplayedTurnState

    private var continuingWorkspaceTurn: Bool {
        guard let runID = activeAgentCoordinator?.runID else { return false }
        return conversationLifetime?.canContinue(runID: runID) == true
    }
    @Environment(\.hanlinDraftPersistenceTaskObserver) private var externalDraftTaskObserver

    // Preserve the original construction API for ordinary/unmanaged hosts.
    init(chatRecord: ChatRecords, surface: HanlinConversationSurface = .full,
         externalComposerBottomInset: CGFloat? = nil, availableComposerWorkspaceSize: CGSize? = nil,
         matchedMessageID: UUID? = nil) {
        self.init(chatRecord: chatRecord, surface: surface,
            externalComposerBottomInset: externalComposerBottomInset,
            availableComposerWorkspaceSize: availableComposerWorkspaceSize,
            matchedMessageID: matchedMessageID, executionSceneID: nil)
    }

    init(chatRecord: ChatRecords, surface: HanlinConversationSurface = .full,
         externalComposerBottomInset: CGFloat? = nil, availableComposerWorkspaceSize: CGSize? = nil,
         matchedMessageID: UUID? = nil, executionSceneID: UUID?,
         lifetime: HanlinConversationLifetime? = nil, privateChat: HanlinPrivateChatSession? = nil) {
        self.privateChat = privateChat
        self.chatRecord = chatRecord
        if let privateChat {
            _TemporaryRecord = State(initialValue: true)
            _selectedImages = State(initialValue: privateChat.initial.images)
            _selectedDocumentURLs = State(initialValue: privateChat.initial.documents)
            _selectedURLs = State(initialValue: privateChat.initial.urls)
            _selectedPrompts = State(initialValue: privateChat.initial.prompts)
        }
        self.surface = surface
        self.externalComposerBottomInset = externalComposerBottomInset
        self.availableComposerWorkspaceSize = availableComposerWorkspaceSize
        self.matchedMessageID = matchedMessageID
        self.executionSceneID = executionSceneID
        self.conversationLifetime = lifetime
        let retainedState = lifetime?.allowsWorkspaceContinuation == true ? lifetime?.turnState : nil
        _turnState = State(initialValue: privateChat?.state ?? retainedState ?? HanlinDisplayedTurnState())
        _sessionScopeID = State(initialValue: executionSceneID ?? UUID())
        _executionSceneAdmission = State(initialValue: executionSceneID == nil ? .legacy : .provided)
    }

    @Environment(\.scenePhase) private var chatScenePhase
    // 输入与会话状态相关
    private var composerDraft: HanlinComposerDraft { turnState.composerDraft }
    private var draftWriter: HanlinDraftPersistence.CapturedWriter? {
        get { turnState.draftWriter }
        nonmutating set { turnState.draftWriter = newValue }
    }
    @State private var draftPersistenceActivation = UUID()
    @State private var capabilitySendError = ""
    @State private var showsCapabilitySendError = false
    @Environment(\.openConversationFork) private var openConversationFork
    @State private var pendingFork: Task<Void, Never>?
    @State private var persistenceFailure: (title: String, message: String)?

    // One owner for native edits, restored drafts and send clears. Keeping the
    // value behind the original ChatView's stable reference lets the external
    // compact composer read it before SwiftUI refreshes a retained Binding.
    private var message: String {
        get { composerDraft.text }
        nonmutating set {
            guard conversationLifetime?.isInvalidated != true else { return }
            composerDraft.text = newValue
        }
    }

    private var messageBinding: Binding<String> {
        let draft = composerDraft
        let lifetime = conversationLifetime
        return Binding(get: { draft.text }, set: {
            guard lifetime?.isInvalidated != true else { return }
            draft.text = $0
        })
    }
    private var isResponding: Bool {
        get { turnState.isResponding }
        nonmutating set { turnState.isResponding = newValue }
    }
    private var isCancelled: Bool {
        get { turnState.isCancelled }
        nonmutating set { turnState.isCancelled = newValue }
    }
    private var respondIndex: Int {
        get { turnState.respondIndex }
        nonmutating set { turnState.respondIndex = newValue }
    }
    @FocusState private var isInputActive: Bool            // 输入框是否聚焦
    private var isObserving: Bool {
        get { turnState.isObserving }
        nonmutating set { turnState.isObserving = newValue }
    }
    @State private var isRetry = false                     // 是否为重试请求
    @State private var retryMessagesOverride: [ChatMessages]?
    @State private var sessionScopeID: UUID
    @State private var executionSceneAdmission: ExecutionSceneAdmission

    private struct DisplayedHistoryScope<History: Equatable & Sendable>: Equatable, Sendable {
        let history: History
        let ownerIsBound: Bool
    }

    private enum ExecutionSceneAdmission: Equatable {
        case legacy, provided
        case retired(homeInputID: UUID?)
    }

    /// One UI admission witness for this mount. A changed host scope cannot
    /// replace the original owner's identity or revive it by changing back.
    private var retainsOriginalExecutionScene: Bool {
        switch executionSceneAdmission {
        case .legacy: executionSceneID == nil
        case .provided: executionSceneID == sessionScopeID
        case .retired: false
        }
    }

    private var admitsCurrentExecutionScene: Bool {
        guard retainsOriginalExecutionScene else { return false }
        if let privateChat {
            guard privateChat.owner.record === chatRecord, privateChat.owner.context === context,
                  privateChat.owner.sceneID == sessionScopeID, TemporaryRecord,
                  (try? privateChat.owner.requireCurrent()) != nil else { return false }
        }
        guard let conversationLifetime else { return true }
        guard conversationLifetime.admits(owner: agentSessionOwner, sourceID: sessionScopeID) else { return false }
        do { try conversationLifetime.validateMountedSource(); return true }
        catch { return false }
    }

    private var executionSceneUnavailableMessage: String {
        String(localized: "execution_scene_retired_message", table: "ExecutionScene",
            bundle: HanlinLocalization.bundle)
    }

    private func renewComposerRegistration(unregister: Bool = false) {
        // A cover can unregister the composer while the selected lifetime stays
        // mounted. Cancel its lock waiter before relinquishing this registration.
        pendingFork?.cancel()
        if unregister {
            sessionBridge?.unregister(sessionID: effectiveChatSessionID, token: composerRegistrationToken)
        }
        composerRegistrationToken = UUID()
    }

    private func retireChangedExecutionScene() {
        if case .retired = executionSceneAdmission { return }
        guard !retainsOriginalExecutionScene else { return }
        let previousRegistration = composerRegistrationToken
        // Only the real mounted Home capability can join its original rowless
        // operation. An active/model producer needs the separate original
        // producer join; isResponding becoming false cannot supply that proof.
        let homeInputID = !isResponding && apiManager == nil && activeTurnProjection == nil &&
            chatTemps.isEmpty && (chatRecord.messages?.isEmpty ?? true) ? composerInputCommit?.id : nil
        // Revoke retained input/Home callbacks before asking the original owner
        // to cancel. This is not a producer join or an admission of the new scope.
        executionSceneAdmission = .retired(homeInputID: homeInputID)
        renewComposerRegistration()
        if homeInputID == nil {
            if isResponding { handleCancellation() } else { agentSessionOwner.cancel() }
        }
        // For a real Home, its original view retains the exact facade and
        // release task. Global Owner.cancel would clear that binding before
        // releaseAgentHome could join the original rowless operation.
        // Keep this same draft endpoint mounted and unavailable. Removing it
        // would make the compact dock fall back to its unrelated Home draft.
        sessionBridge?.replaceOwnedUnavailableEndpoint(makeExternalComposerEndpoint(),
            replacing: previousRegistration)
    }

    private var effectiveChatSessionID: UUID {
        chatRecord.id ?? sessionScopeID
    }

    /// Supplies the actual selected Chat scope. A compact draft with no real row
    /// never creates a second Session or model request merely to render Home.
    private func agentHomeContext(for profile: HanlinAgentProfile) -> HanlinAgentHomeView.LiveContext? {
        guard admitsCurrentExecutionScene, executionSceneAdmission == .provided,
              let conversationID = chatRecord.id,
              modelTemp.indices.contains(selectedModelIndex) else { return nil }
        let conversation = chatRecord
        let modelContext = context
        let sceneID = sessionScopeID
        let bridge = sessionBridge
        let temporary = TemporaryRecord || bridge?.isTemporaryChat(conversationID) == true
        let selectionID = modelTemp[selectedModelIndex].id
        let models = $modelTemp
        let selection = $selectedModelIndex
        let currentScene = $sessionScopeID
        let currentAdmission = $executionSceneAdmission
        let currentTemporary = $TemporaryRecord
        let responding = $turnState.isResponding
        return .init(owner: agentSessionOwner, conversation: conversation, conversationID: conversationID,
            sceneID: sceneID, temporary: temporary, modelContext: modelContext, selectionID: selectionID,
            requireCurrentProfile: { [weak conversation, weak modelContext] in
                guard let conversation, let modelContext,
                      conversation.id == conversationID, !conversation.isDeleted,
                      conversation.modelContext === modelContext || (temporary && conversation.modelContext == nil),
                      currentAdmission.wrappedValue == .provided,
                      currentScene.wrappedValue == sceneID, !responding.wrappedValue,
                      (currentTemporary.wrappedValue || bridge?.isTemporaryChat(conversationID) == true) == temporary,
                      models.wrappedValue.indices.contains(selection.wrappedValue),
                      models.wrappedValue[selection.wrappedValue].id == selectionID,
                      !models.wrappedValue[selection.wrappedValue].isDeleted,
                      models.wrappedValue[selection.wrappedValue].agentProfile == profile else {
                    throw HanlinHostError.staleContext
                }
                if let bridge, bridge.expectedActiveSessionID != conversationID {
                    throw HanlinHostError.staleContext
                }
            })
    }

    @State private var chatTitle = String(localized: "新群聊", bundle: HanlinLocalization.bundle)                 // 群聊标题
    @State private var chatToast: HanlinToast?
    @State private var isEditingTitle = false              // 是否正在编辑群聊标题
    @State private var newChatTitle = ""                   // 编辑群聊标题时的临时变量
    @AppStorage("hanlin.responseMotion.thinking") private var thinkingAnimation: HanlinThinkingAnimation = .original
    @AppStorage("hanlin.responseMotion.streaming") private var streamingAnimation: HanlinStreamingAnimation = .original
    @Environment(\.hanlinStartNewConversation) private var startNewConversation

    // 媒体与附件相关
    @State private var selectedImages: [UIImage] = []      // 存储选定的图片
    @State private var showPhotoSourceOptions = false      // 控制图片来源选择框的显示
    @State private var showFastImagePicker = false         // 控制相册选择器的显示
    @State private var showFastCameraPicker = false        // 控制相机选择器的显示
    @State private var selectedDocumentURLs: [URL] = []    // 存储选定的文档 URL
    @State private var selectedImageSize: String = "square"// 选定的生成画幅
    @State private var imageReversePrompt: String = ""     // 反向提示词

    // 搜索与模型选择相关
    @State private var ifSearch = false                    // 控制是否进行联网搜索
    @State private var ifKnowledge = false                 // 控制是否进行知识库搜索
    @State private var ifToolUse = true                    // 控制是否进行工具使用
    @State private var ifThink = false                     // 控制是否进行深度思考
    @State private var ifAudio = false                     // 控制是否进行语音生成
    @State private var ifPlanning = false                  // 控制是否进行规划生成
    @State private var thinkingLength: Int = 0             // 控制思维长度
    @State private var ImageSize: String = "Square"        // 控制图像生成的画幅
    @State private var showModelSheet = false              // 控制模型列表的显示
    @State private var loadHistoryMessages = false         // 控制历史数据加载状态
    @State private var selectedModelIndex: Int = -1        // 当前选中的模型
    @State private var modelSelectionError: String?
    @State private var showKnowledgeAlert = false          // 显示知识库的错误
    @State private var KnowledgeAlertMessgae: String = ""  // 错误信息
    @State private var showSearchAlert = false             // 显示搜索引擎未启用提示弹窗

    // 参数调整（滑块）相关
    @State private var showTemperatureSlider = false       // 控制采样温度滑块显示
    @State private var temperature: Double = 0.8           // 采样温度参数（默认 0.8）
    @State private var showTopPSlider = false              // 控制累积概率滑块显示
    @State private var topP: Double = 0.9                  // 累积概率参数（默认 0.9）
    @State private var showMaxTokensSlider = false         // 控制最大回复长度滑块显示
    @State private var maxTokens: Int = 2048               // 最大输出参数（默认 2048）
    @State private var showMaxMessagesNumSlider = false    // 控制消息数量上限滑块显示
    @State private var maxMessagesNum: Int = 20            // 消息数量上限（默认 20）

    // 反馈与动画相关
    @State private var isFeedBack = false                   // 是否需要震动反馈
    @State private var isOutPut = false                     // 输出反馈状态（用于触发动画）
    @State private var outPutFeedBackEnabled: Bool = true   // 是否启用输出反馈震动

    // 聊天数据管理相关
    @State private var allMessages: [ChatMessages] = []     // 所有聊天记录
    @State private var loadedMessageCount: Int = 0          // 当前加载的消息数量
    @State private var topVisibleMessageID: UUID? = nil     // 当前顶部可见消息的ID
    @State private var TemporaryRecord: Bool = false        // 是否为临时聊天
    @State private var discardedTemporarySessionID: UUID?
    @State private var useSystemMessage: Bool = true        // 是否自定义系统消息
    @State private var systemMessage: String = ""           // 是否系统消息内容
    @State private var showSystemMessageSheet = false       // 打开系统消息设置
    private var operationalState: String {
        get { turnState.operationalState }
        nonmutating set { turnState.operationalState = newValue }
    }
    private var operationalDescription: String {
        get { turnState.operationalDescription }
        nonmutating set { turnState.operationalDescription = newValue }
    }
    private var apiManager: APIManager? {
        get { turnState.apiManager }
        nonmutating set { turnState.apiManager = newValue }
    }
    private var agentSessionOwner: HanlinAppAgentSessionOwner {
        get { turnState.agentSessionOwner }
    }
    private var richPresentation: HanlinAppRichPresentation {
        get { turnState.richPresentation }
    }
    @State private var showsResearchSources = false
    @State private var workflowPanelProfileID: UUID?
    @State private var showsAgentWorkspace = false
    @State private var richLinkBrowser = ChatWebBrowser()

    #if HANLIN_A2UI_POC
    @State private var a2uiPresentation: HanlinA2UIAppPresentation?
    @State private var a2uiSubmittingAction: HanlinA2UIAppPresentation.PendingAction?
    @State private var a2uiOriginalModelChoice: A2UIModelChoice?
    @State private var a2uiHistoryUnavailable = false

    private struct A2UIModelChoice: Equatable, Sendable {
        let id: UUID
        let company: String?
        let name: String?
    }

    private struct A2UIHistoryScope: Equatable, Sendable {
        let conversationID: UUID?
        let temporary: Bool
        let model: A2UIModelChoice?
        let session: HanlinHostSession?
    }

    private var a2uiModelChoice: A2UIModelChoice? {
        guard modelTemp.indices.contains(selectedModelIndex) else { return nil }
        let model = modelTemp[selectedModelIndex]
        return .init(id: model.id, company: model.company, name: model.name)
    }
    #endif
    private var activeAgentCoordinator: AgentRunCoordinator? {
        get { turnState.activeAgentCoordinator }
        nonmutating set { turnState.activeAgentCoordinator = newValue }
    }
    private var activeTurnProjection: HanlinConversationStreamProjection? {
        get { turnState.activeTurnProjection }
        nonmutating set { turnState.activeTurnProjection = newValue }
    }
    @State private var agentRunReadCache = HanlinAgentRunReadCache()
    private var activeAgentRun: AgentRun? {
        get { turnState.activeAgentRun }
        nonmutating set { turnState.activeAgentRun = newValue }
    }
    private var activeAgentMessage: ChatMessages? {
        get { turnState.activeAgentMessage }
        nonmutating set { turnState.activeAgentMessage = newValue }
    }

    // URL解析与多选操作相关
    @State private var selectedURLs: [String] = []          // 解析出的 URL 列表
    @State private var isMultiSelectMode: Bool = false      // 是否开启多选模式
    @State private var selectedMessageIDs: Set<UUID> = []   // 选中的消息 ID 集合
    @Environment(\.chatSourceDestination) private var inheritedSourceDestination
    @State private var replyQuoteDestination: ChatSourceDestination?
    private var sourceDestination: ChatSourceDestination? {
        if let replyQuoteDestination, replyQuoteDestination.chatRecordID == effectiveChatSessionID {
            return replyQuoteDestination
        }
        return inheritedSourceDestination
    }
    private func openReplyQuote(_ quote: HanlinMessageQuote) {
        guard ownsCurrentMutationOrigin, quote.conversationID == effectiveChatSessionID,
              let row = allMessages.first(where: { $0.id == quote.messageID && $0.role == "assistant" }) else { return }
        replyQuoteDestination = .init(replyQuote: quote, markdown: row.text ?? "")
    }
    @State private var nativeSelectionIDs: Set<UUID> = []
    @State private var pendingSourceScroll: UUID?
    @State private var sourceScrollTask: Task<Void, Never>?
    @State private var sourceScrollGeneration = UUID()
    @State private var sourceScrollHasRevealed = false
    @State private var sourceScrollNeedsCorrection = false
    @State private var revealedSourceRequest: UUID?
    private var effectiveMatchedMessageID: UUID? {
        if let sourceDestination, sourceDestination.chatRecordID == effectiveChatSessionID { return sourceDestination.messageID }
        return matchedMessageID
    }
    var matchedMessageID: UUID?                             // 匹配的消息 ID
    private var showScrollToBottomButton: Bool { autoFollowController.showsScrollToBottomButton }

    private var scrollToBottomVisibility: Binding<Bool> {
        // The persistent external composer outlives individual ChatView renders.
        // Capture the shared observable owner, not a State Binding's cached value.
        Binding(get: { [autoFollowController] in autoFollowController.showsScrollToBottomButton },
                set: { [autoFollowController] in autoFollowController.updateNearBottom(!$0) })
    }
    @State private var needScrollToBottomButton = false     // 是否需要显示滚动到底部按钮
    @State private var autoFollowController = ChatAutoFollowController(onTrace: { event, fields in
        #if DEBUG || HANLIN_TESTING
        if ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" {
            // Controller fields contain geometry, counters and policy state only.
            print("HANLIN_TRANSCRIPT_AUTOFOLLOW event=\(event) fields=\(fields)")
        }
        #endif
        guard AgentDiagnosticsConfiguration.level != .off else { return }
        NativeToolTraceLogger.shared.log(event, fields)
    })
    @State private var transcriptScrollView = ChatScrollViewHandle()
    @State private var pendingNativeScrollIdle: UUID?
    #if DEBUG || HANLIN_TESTING
    // Reference counters do not invalidate the transcript they are measuring.
    private final class ScrollGeometryDiagnostics {
        var conversationID: UUID?
        var initialSamples = 0
        var significantSamples = 0
        var boundarySamples = 0
        var actionConversationID: UUID?
        var actionSamples = 0
    }
    @State private var scrollGeometryDiagnostics = ScrollGeometryDiagnostics()
    #endif
    @State private var measuredComposerHeight: CGFloat = 0
    @State private var chatContainerWidth: CGFloat = 0

    private struct TranscriptBottomTarget: Hashable {
        let conversationID: UUID
    }

    // 提示词管理相关
    @State private var selectedPrompts: [PromptRepo] = []   // 选中的提示词

    // 导出与导入相关
    @State private var showingExportOptions = false         // 是否显示导出选项菜单
    @State private var isShowingExportPicker = false        // 是否显示文件导出选择器
    @State private var exportDocument: ChatExportDocument?  // 导出文件文档
    @State private var exportUTType: UTType = .plainText    // 导出文件类型（默认纯文本）
    // 用于分享的临时文件 URL
    @State private var exportFileURL: URL? = nil
    // 控制分享界面显示
    @State private var showShareSheet: Bool = false
    @State private var exportedImage: UIImage? = nil
    @State private var showImageShareSheet: Bool = false

    @State private var pendingChatImport: ChatTurnStateOperations.ImportRequest?
    @State private var observedMutationOrigin: ChatTurnStateOperations.ImportOrigin?
    @State private var observedMutationRouteID: UUID?
    @State private var isShowingImportPicker = false        // 是否显示文件导入选择器
    @State private var importError: String? = nil           // 导入错误信息
    @State private var isShowingImportErrorAlert = false    // 是否显示导入错误弹窗
    @State private var showClearChatConfirmation = false    // 清空聊天记录确认弹窗显示标志
    @State private var showClearChatError = false
    @State private var showImportExplanationAlert = false   // 导入聊天记录说明弹窗显示标志
    
    // 便捷输入
    @State private var showModelSuggestions: Bool = false
    @State private var filteredModels: [AllModels] = []
    
    @Environment(\.modelContext) private var context: ModelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.hanlinExternalCompactComposerHost) private var isExternalCompactComposerHost
    @Environment(\.hanlinFollowLatestHostedExternally) private var followLatestHostedExternally
    @Environment(\.hanlinExternalDockHeight) private var externalDockHeight
    @Environment(\.hanlinComposerSessionBridge) private var sessionBridge

    @Environment(\.hanlinCompactSendFocus) private var releaseCompactSendFocus
    @State private var composerRegistrationToken = UUID()
    @State private var liveVoicePresentation: HanlinLivePresentation?
    @State private var composerInputCommit: HanlinComposerInputCommit?
    @State private var inputPreparationError: String?
    @State private var measuredWorkspaceSize: CGSize = .zero
    private var chatTemps: [ChatMessages] {
        get { turnState.chatTemps }
        nonmutating set { turnState.chatTemps = newValue }
    }
    @State private var modelTemp: [AllModels] = []
    @State private var hasLoadedModelCatalog = false
    @Query private var userInfos: [UserInfo]
    
    private func handleOnAppear() {
        hasLoadedModelCatalog = false
        loadHistoryMessages = true
        
        // 直接在主线程内读取 SwiftData 数据（View 已标记 @MainActor）
        let messages: [ChatMessages] = chatRecord.messages ?? []
        
        do {
            let fetchDesc = FetchDescriptor<AllModels>(
                sortBy: [ SortDescriptor(\AllModels.position, order: .forward) ]
            )
            self.modelTemp = try context.fetch(fetchDesc)
        } catch {
            print("Failed to fetch AllModels:", error)
            self.modelTemp = []
        }
        
        let feedbackEnabled = (try? context.fetch(FetchDescriptor<UserInfo>()).first?.outPutFeedBack) ?? true
        
        // 同步参数设置
        // Reappearance must not overwrite an unsaved or failed original draft,
        // including an intentionally empty draft. Only this mount hydrates once.
        if draftWriter == nil, privateChat == nil {
            message = chatRecord.input ?? ""
            if !TemporaryRecord, chatRecord.modelContext === context {
                let saved = HanlinDraftPersistence.savedAttachments(for: chatRecord)
                composerDraft.capabilityAttachments = saved.capabilities
                // The bridge registers below. Let its live snapshot (including a
                // last removal) win over a potentially older on-disk snapshot.
                if !composerDraft.hasEditedQuotes,
                   sessionBridge?.restorableQuotes(sessionID: effectiveChatSessionID,
                       record: chatRecord, draft: composerDraft) == nil {
                    for quote in saved.quotes { composerDraft.attachQuote(quote) }
                }
            }
        }
        temperature = chatRecord.temperature
        topP = chatRecord.topP
        maxTokens = chatRecord.maxTokens
        maxMessagesNum = chatRecord.maxMessagesNum
        useSystemMessage = chatRecord.useSystemMessage
        systemMessage = chatRecord.systemMessage ?? ""
        
        // 对聊天记录和模型数据排序
        let sortedMessages = messages.sorted { $0.timestamp < $1.timestamp }
        let firstVisibleModelIndex = HanlinDefaultChatPolicy.defaultModelIndex(in: modelTemp) ?? 0
        
        // 根据匹配消息决定加载数量
        let targetCount: Int
        if let matchedID = effectiveMatchedMessageID,
           let matchedIndex = sortedMessages.firstIndex(where: { $0.id == matchedID }) {
            let matchedFromBottom = sortedMessages.count - matchedIndex
            targetCount = (matchedFromBottom <= 20) ? 20 : ((matchedFromBottom + 9) / 10) * 10
        } else {
            targetCount = 20
        }
        
        allMessages = sortedMessages
        loadedMessageCount = min(targetCount, sortedMessages.count)
        if !isResponding { chatTemps = Array(sortedMessages.suffix(loadedMessageCount)) }
        topVisibleMessageID = chatTemps.first?.id
        
        chatTitle = chatRecord.name ?? "Unknown"
        loadHistoryMessages = false
        outPutFeedBackEnabled = feedbackEnabled
        if chatRecord.selectedModelID != nil {
            synchronizeModelSelection()
        } else {
            selectedModelIndex = chatRecord.useModel ?? -1
            if selectedModelIndex >= 0 && selectedModelIndex < modelTemp.count && modelTemp[selectedModelIndex].isHidden == false {
                selectModel(at: selectedModelIndex)
            } else {
                selectedModelIndex = firstVisibleModelIndex
                selectModel(at: selectedModelIndex)
            }
        }
        
        hasLoadedModelCatalog = true

        // 延时后通知模型选择区域滚动
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                NotificationCenter.default.post(name: .scrollToModelIndex, object: selectedModelIndex)
            }
        }
    }
    
    private func prependHistory(through requested: Int) {
        let count = min(allMessages.count, requested)
        guard count > loadedMessageCount, !chatRecord.isDeleted else { return }
        let mounted = chatTemps
        let combined = ChatAutoFollowController.prependingHistory(allMessages, loaded: loadedMessageCount,
            through: count, to: mounted, id: { $0.id }, admitting: { !$0.isDeleted && $0.record === chatRecord })
        loadedMessageCount = count
        // Preserve the same LazyVStack IDs and let its native visible anchor
        // account for the prepended rows without jumping to a row boundary.
        if combined.count > mounted.count { chatTemps = combined }
    }

    private func loadMoreMessages() {
        guard ownsCurrentMutationOrigin, loadedMessageCount < allMessages.count else { return }
        cancelSourceScroll()
        pendingNativeScrollIdle = nil
        autoFollowController.pauseFollowing(reason: "history")
        prependHistory(through: loadedMessageCount + 15)
    }

    static func calculateDynamicBottomPadding(
        measuredComposerHeight: CGFloat,
        hasURLs: Bool,
        hasImages: Bool,
        hasDocuments: Bool,
        showPhotoSourceOptions: Bool,
        hasPrompts: Bool
    ) -> CGFloat {
        if measuredComposerHeight.isFinite, measuredComposerHeight > 40 {
            return max(96, min(measuredComposerHeight + 20, 680))
        }
        var baseHeight: CGFloat = 116
        if hasURLs { baseHeight += 32 }
        if hasImages { baseHeight += 44 }
        if hasDocuments { baseHeight += 32 }
        if showPhotoSourceOptions { baseHeight += 110 }
        if hasPrompts { baseHeight += 44 }
        return baseHeight
    }

    private func dynamicBottomPadding() -> CGFloat {
        if let inset = externalComposerBottomInset, inset.isFinite { return max(0, inset) }
        if isExternalCompactComposerHost {
            let height = externalDockHeight + 24
            return height.isFinite ? max(24, height) : 24
        }
        return Self.calculateDynamicBottomPadding(
            measuredComposerHeight: measuredComposerHeight,
            hasURLs: !selectedURLs.isEmpty,
            hasImages: !selectedImages.isEmpty,
            hasDocuments: !selectedDocumentURLs.isEmpty,
            showPhotoSourceOptions: showPhotoSourceOptions,
            hasPrompts: !selectedPrompts.isEmpty
        )
    }

    private func makeExternalComposerEndpoint() -> HanlinActiveComposerSessionBridge.Endpoint {
        let registration = composerRegistrationToken
        let stopRunID = activeAgentCoordinator?.runID
        let currentRegistration = $composerRegistrationToken
        let currentAdmission = $executionSceneAdmission
        let currentOwner = $turnState.agentSessionOwner
        let currentScene = $sessionScopeID
        let displayedScene = sessionScopeID
        let currentInput = $composerInputCommit
        let currentModels = $modelTemp, currentModelIndex = $selectedModelIndex
        let preparationError = $inputPreparationError
        let conversationID = effectiveChatSessionID
        let record = chatRecord, bridge = sessionBridge
        let requireCurrentRegistration = { [weak record, weak bridge] in
            guard currentRegistration.wrappedValue == registration,
                  record?.id == conversationID else { throw HanlinComposerInputCommitError.replaced }
            if let expected = bridge?.expectedActiveSessionID, expected != conversationID {
                throw HanlinComposerInputCommitError.replaced
            }
        }
        return HanlinActiveComposerSessionBridge.Endpoint(
            sessionID: effectiveChatSessionID,
            registrationToken: composerRegistrationToken,
            isReadyToSend: admitsCurrentExecutionScene && !loadHistoryMessages && !modelTemp.isEmpty,
            chatRecord: chatRecord,
            modelTemp: modelTemp,
            temporaryRecord: TemporaryRecord,
            respondIndex: respondIndex,
            selectedModelIndex: $selectedModelIndex,
            showScrollToBottomButton: scrollToBottomVisibility,
            needScrollToBottomButton: $needScrollToBottomButton,
            isMultiSelectMode: $isMultiSelectMode,
            selectedMessageIDs: $selectedMessageIDs,
            chatTemps: $turnState.chatTemps,
            showTemperatureSlider: $showTemperatureSlider,
            temperature: $temperature,
            showTopPSlider: $showTopPSlider,
            topP: $topP,
            showMaxTokensSlider: $showMaxTokensSlider,
            maxTokens: $maxTokens,
            showMaxMessagesNumSlider: $showMaxMessagesNumSlider,
            maxMessagesNum: $maxMessagesNum,
            message: messageBinding,
            selectedImages: $selectedImages,
            selectedDocumentURLs: $selectedDocumentURLs,
            selectedURLs: $selectedURLs,
            selectedPrompts: $selectedPrompts,
            showPhotoSourceOptions: $showPhotoSourceOptions,
            showModelSuggestions: $showModelSuggestions,
            filteredModels: $filteredModels,
            isResponding: agentBusyBinding,
            isFeedBack: $isFeedBack,
            ifKnowledge: $ifKnowledge,
            ifSearch: $ifSearch,
            ifToolUse: $ifToolUse,
            ifThink: $ifThink,
            ifAudio: $ifAudio,
            ifPlanning: $ifPlanning,
            thinkingLength: $thinkingLength,
            showKnowledgeAlert: $showKnowledgeAlert,
            knowledgeAlertMessage: $KnowledgeAlertMessgae,
            showSearchAlert: $showSearchAlert,
            selectedImageSize: $selectedImageSize,
            imageReversePrompt: $imageReversePrompt,
            onSelectModel: selectModel,
            onSendUser: { handleMessageSending(ifObservingMode: false) },
            onVoiceSend: { draft, events in
                if let route = events.livePresentation?.placement {
                    guard route.mode != .ended, route.session == conversationID,
                          route.registration == registration else { return }
                }
                guard ownsCurrentMutationOrigin, !loadHistoryMessages, !isResponding,
                      !isRetry, !isObserving, !isMultiSelectMode, currentInput.wrappedValue == nil,
                      (events.isLive ? (message.isEmpty && selectedURLs.isEmpty) : draft == message),
                      !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      selectedImages.isEmpty, selectedDocumentURLs.isEmpty, selectedPrompts.isEmpty,
                      composerDraft.capabilitySnapshot.isEmpty, composerDraft.quotes.isEmpty else { return }
                do { try requireCurrentRegistration() } catch { return }
                if let bridge {
                    guard let live = bridge.activeEndpoint, live.sessionID == conversationID,
                          live.registrationToken == registration, live.isReadyToSend,
                          !live.requiresInputCommit else { return }
                }
                handleMessageSending(ifObservingMode: false, voiceEvents: events,
                                     liveTranscript: events.isLive ? draft : nil)
                if events.admittedGroupID != nil, let live = bridge?.activeEndpoint,
                   live.registrationToken == registration, live.sessionID == conversationID {
                    bridge?.snapshotDraft(from: live)
                }
            },
            onVoiceCancel: { groupID in
                guard ownsCurrentMutationOrigin, isResponding, activeAgentRun?.groupID == groupID else { return }
                do { try requireCurrentRegistration() } catch { return }
                handleCancellation()
            },
            onSendObserve: { handleMessageSending(ifObservingMode: true) },
            onCancel: {
                guard ownsCurrentMutationOrigin, activeAgentCoordinator?.runID == stopRunID else { return }
                do { try requireCurrentRegistration() }
                catch { return }
                handleCancellation()
            },
            validateSendAcceptance: { [self] in
                isResponding || chatTemps.contains(where: { $0.role == "user" })
            },
            readCurrentMessageState: { [composerDraft] in composerDraft.snapshot },
            capabilityDraft: composerDraft,
            presentationProfile: currentPresentationStyle.profile,
            readInputCommit: { currentInput.wrappedValue },
            validateInputOwner: {
                if case .retired = currentAdmission.wrappedValue {
                    throw HanlinComposerInputCommitError.replaced
                }
                try requireCurrentRegistration()
            },
            ownsDisplayedLifetime: { [weak lifetime = conversationLifetime, weak owner = agentSessionOwner] candidate in
                guard let lifetime, let owner, candidate === lifetime,
                      currentRegistration.wrappedValue == registration,
                      currentOwner.wrappedValue === owner,
                      currentScene.wrappedValue == displayedScene else { return false }
                if case .retired = currentAdmission.wrappedValue { return false }
                return lifetime.admits(owner: owner, sourceID: displayedScene)
            },
            validateNavigationOwner: {
                try requireCurrentRegistration()
                if case .retired(let homeInputID) = currentAdmission.wrappedValue {
                    // No nil-form shortcut can stand in for an unjoined model
                    // producer. The same original Home must own actual release.
                    guard let homeInputID, currentInput.wrappedValue?.id == homeInputID else {
                        throw HanlinComposerInputCommitError.replaced
                    }
                }
            },
            readCurrentSelectedModelID: {
                let models = currentModels.wrappedValue, index = currentModelIndex.wrappedValue
                return models.indices.contains(index) ? models[index].id : nil
            },
            onInputPreparationFailure: { error in
                guard currentRegistration.wrappedValue == registration else { return }
                preparationError.wrappedValue = error.localizedDescription
            }
        )
    }

    private struct ComposerBridgeSyncState: Equatable {
        var runID: UUID?
        var showScrollToBottomButton: Bool
        var temporaryRecord: Bool
        var respondIndex: Int
        var isResponding: Bool
        var selectedImagesCount: Int
        var selectedDocumentURLs: [URL]
        var selectedURLs: [String]
        var selectedPromptsCount: Int
        var selectedModelIndex: Int
        var ifKnowledge: Bool
        var ifSearch: Bool
        var ifToolUse: Bool
        var ifThink: Bool
        var ifAudio: Bool
        var ifPlanning: Bool
        var presentationProfile: PresentationProfile?
        var inputCommitID: UUID?
    }

    private var agentBusyBinding: Binding<Bool> {
        Binding(get: { isResponding || agentSessionOwner.inlineToolIsRunning }, set: { isResponding = $0 })
    }

    private var composerBridgeSyncState: ComposerBridgeSyncState {
        ComposerBridgeSyncState(
            runID: activeAgentCoordinator?.runID,
            showScrollToBottomButton: showScrollToBottomButton,
            temporaryRecord: TemporaryRecord,
            respondIndex: respondIndex,
            isResponding: isResponding || agentSessionOwner.inlineToolIsRunning,
            selectedImagesCount: selectedImages.count,
            selectedDocumentURLs: selectedDocumentURLs,
            selectedURLs: selectedURLs,
            selectedPromptsCount: selectedPrompts.count,
            selectedModelIndex: selectedModelIndex,
            ifKnowledge: ifKnowledge,
            ifSearch: ifSearch,
            ifToolUse: ifToolUse,
            ifThink: ifThink,
            ifAudio: ifAudio,
            ifPlanning: ifPlanning,
            presentationProfile: currentPresentationStyle.profile,
            inputCommitID: composerInputCommit?.id
        )
    }

    private func syncComposerEndpointWithBridge() {
        guard let sessionBridge else { return }
        sessionBridge.update(endpoint: makeExternalComposerEndpoint())
    }

    private var currentPresentationStyle: HanlinConversationProfileStyle {
        .current(conversation: chatRecord, conversationID: effectiveChatSessionID,
                 presentation: richPresentation)
    }

    private var resolvedChatShell: ShellDescriptor { currentPresentationStyle.shell }

    @ViewBuilder
    private var chatWorkspaceStack: some View {
        if resolvedChatShell.usesSourcesSidebar {
            HanlinResearchShell(showsSources: $showsResearchSources) {
                canonicalChatWorkspace
            } sources: {
                List(researchSources, id: \.link) { source in
                    if let url = URL(string: source.link) { Link(source.title, destination: url) }
                }
                .navigationTitle(Text("Sources", bundle: HanlinLocalization.bundle))
                .modifier(ChatLinkPresentation())
            }
        } else { canonicalChatWorkspace }
    }

    private var researchSources: [Resource] {
        var seen = Set<String>()
        return chatTemps.flatMap { $0.resources ?? [] }.filter { seen.insert($0.link).inserted }
    }

    @ViewBuilder
    private var canonicalComposer: some View {
        if !isExternalCompactComposerHost {
            HanlinMountedComposerContent(endpoint: makeExternalComposerEndpoint(),
                isInputActive: $isInputActive,
                availableWorkspaceSize: availableComposerWorkspaceSize ?? measuredWorkspaceSize)
        }
    }

    private var floatingFollowLatestBottomInset: CGFloat {
        // Compact workspaces give the transcript its own viewport (overlap 0).
        // Overlaid composers and SDK hosts already provide their actual overlap.
        let overlap = isExternalCompactComposerHost
            ? (externalComposerBottomInset ?? externalDockHeight)
            : measuredComposerHeight
        return (overlap.isFinite ? max(0, overlap) : 0) + 8
    }

    private func floatingFollowLatestControl(using scrollViewProxy: ScrollViewProxy) -> some View {
        Group {
            if showScrollToBottomButton && chatRecord.canvas?.content.isEmpty != false && !isMultiSelectMode {
                Group {
                    if followLatestHostedExternally {
                        externalFollowLatestAnchor(using: scrollViewProxy)
                    } else {
                        HanlinFollowLatestButton(isTemporaryRecord: TemporaryRecord) {
                            // This is the native Button's action entry, before any policy
                            // mutation. A current reader needs no State/onChange relay.
                            traceAutoFollowPosition("button-entry", significant: true)
                            resumeFollowingLatest(using: scrollViewProxy)
                        }
                    }
                }
                .padding(.trailing, 15)
                .padding(.bottom, floatingFollowLatestBottomInset)
            }
        }
        // Animate this overlay only; its visibility cannot resize the composer
        // or animate the transcript's lazy content measurements.
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showScrollToBottomButton)
    }

    private func externalFollowLatestAnchor(using scrollViewProxy: ScrollViewProxy) -> some View {
        let conversationID = effectiveChatSessionID
        let ownerToken = composerRegistrationToken
        let liveOwnerToken = $composerRegistrationToken
        let liveMultiSelect = $isMultiSelectMode
        return Color.clear
            .frame(width: 36, height: 36)
            .anchorPreference(key: HanlinFollowLatestOverlayPreferenceKey.self, value: .bounds) { bounds in
                [HanlinFollowLatestOverlayRequest(
                    conversationID: conversationID, ownerToken: ownerToken,
                    bounds: bounds, isTemporaryRecord: TemporaryRecord
                ) {
                    // The exported reader belongs only to this mounted transcript.
                    // Validate live State and the attached weak native viewport
                    // BEFORE changing following mode or cancelling a source jump.
                    traceFollowLatestActionBoundary("external-entry",
                        conversationID: conversationID, ownerToken: ownerToken)
                    guard liveOwnerToken.wrappedValue == ownerToken else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "owner-token")
                        return
                    }
                    guard !liveMultiSelect.wrappedValue else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "multiselect")
                        return
                    }
                    guard showScrollToBottomButton else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "arrow-not-visible")
                        return
                    }
                    guard chatRecord.canvas?.content.isEmpty != false else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "canvas")
                        return
                    }
                    guard effectiveChatSessionID == conversationID else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "conversation")
                        return
                    }
                    guard transcriptScrollView.layout(conversationID: conversationID) != nil else {
                        traceFollowLatestActionBoundary("rejected", conversationID: conversationID,
                            ownerToken: ownerToken, reason: "native-layout-unavailable")
                        return
                    }
                    traceAutoFollowPosition("button-entry", significant: true)
                    resumeFollowingLatest(using: scrollViewProxy)
                }]
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var canonicalChatWorkspace: some View {
        Group {
            if surface == .composer {
                canonicalComposer
            } else {
                ScrollViewReader { scrollViewProxy in
                    HanlinChatView(shell: resolvedChatShell,
                                   showsComposerBackdrop: !isExternalCompactComposerHost) {
                        buildScrollContent(scrollViewProxy).padding(.bottom, 6)
                    } composer: {
                        canonicalComposer
                    }
                    // Measure the viewport proposed by the host. The overlaid
                    // panel still has its previous height as the keyboard rises.
                    // Letting it enlarge this stack feeds that stale height back
                    // into the panel budget and pushes the toolbar under the
                    // keyboard. SwiftUI already accounts for the keyboard here.
                    .frame(minHeight: 0, maxHeight: .infinity, alignment: .bottom)
                    // Keep the floating control above the complete workspace,
                    // including the overlaid composer used by wide layouts.
                    .overlay(alignment: .bottomTrailing) {
                        floatingFollowLatestControl(using: scrollViewProxy)
                    }
                }
                // A reader may retain a pending scroll context until its native
                // scroll view attaches. Never carry that context to another chat.
                // Keyboard, split-view resizing and activity updates keep this ID.
                .id(effectiveChatSessionID)
            }
        }
            .modifier(HanlinOriginalThinkingOverlayHost(
                conversationKey: effectiveChatSessionID.uuidString,
                model: !isExternalCompactComposerHost && surface == .full
                    && modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex] : nil,
                ifThink: $ifThink, thinkingLength: $thinkingLength,
                allowsInteraction: !isExternalCompactComposerHost && surface == .full
                    && !agentBusyBinding.wrappedValue && !isMultiSelectMode))
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                guard newSize.width.isFinite, newSize.height.isFinite,
                      newSize.width > 0, newSize.height > 0 else { return }
                if abs(measuredWorkspaceSize.width - newSize.width) > 1 || abs(measuredWorkspaceSize.height - newSize.height) > 1 {
                    measuredWorkspaceSize = newSize
                }
            }
            .onPreferenceChange(ComposerHeightPreferenceKey.self) { newHeight in
                guard newHeight.isFinite, newHeight > 0,
                      abs(measuredComposerHeight - newHeight) > 1 else { return }
                measuredComposerHeight = newHeight
            }
    }

    private var liveDelegationControls: HanlinAgentDelegationControls? {
        guard isResponding, let run = activeAgentRun,
              run.status == .running || run.status == .pending else { return nil }
        let owner = agentSessionOwner
        let runID = run.id
        return .init(ownerRunID: runID) { id in
            try await owner.cancelDelegation(id, uiRunID: runID)
        }
    }

    private var workflowProfileID: UUID? {
        guard modelTemp.indices.contains(selectedModelIndex),
              modelTemp[selectedModelIndex].identity == "agent" else { return nil }
        return modelTemp[selectedModelIndex].id
    }

    // Opaque boundaries keep the original modifier order without adding layout containers.
    private var agentConnectedWorkspace: some View {
        chatWorkspaceStack
        .background { richLinkBrowser.presentationAnchor }
        .hanlinPresentationProfileStyle(currentPresentationStyle.profile)
        .safeAreaInset(edge: .top, spacing: 0) {
            HanlinPresentationProfileStyleNotice(issues: currentPresentationStyle.issues)
        }
        .environment(\.hanlinAgentDelegationControls, liveDelegationControls)
        .sheet(isPresented: $showsAgentWorkspace) {
            NavigationStack {
                HanlinAgentWorkspaceBrowserView(conversation: chatRecord, conversationID: effectiveChatSessionID,
                    owner: agentSessionOwner, modelContext: context,
                    temporary: TemporaryRecord || sessionBridge?.isTemporaryChat(effectiveChatSessionID) == true,
                    lifetime: conversationLifetime)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(HanlinWorkspaceText.value("workspace.close")) { showsAgentWorkspace = false }
                        }
                    }
            }
        }
        .sheet(isPresented: Binding(get: { workflowPanelProfileID != nil }, set: {
            if !$0 { workflowPanelProfileID = nil }
        })) {
            if let profileID = workflowPanelProfileID {
                NavigationStack {
                    HanlinAgentWorkflowRunsView(profileID: profileID, conversationID: chatRecord.id,
                        liveOwner: agentSessionOwner, temporary: TemporaryRecord, lifetime: conversationLifetime)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(HanlinAgentEditorText.string("Done")) { workflowPanelProfileID = nil }
                            }
                        }
                }
            }
        }
        #if !HANLIN_A2UI_POC
        .task(id: DisplayedHistoryScope(history: NativeUIFileHistoryScope(
            conversationID: effectiveChatSessionID, temporary: TemporaryRecord),
            ownerIsBound: conversationLifetime?.isBound ?? true)) { @MainActor in
            guard admitsCurrentExecutionScene, let originalID = chatRecord.id else { return }
            do {
                try await agentSessionOwner.restoreHistory(conversation: chatRecord,
                    conversationID: originalID, sceneID: sessionScopeID,
                    temporary: TemporaryRecord || sessionBridge?.isTemporaryChat(originalID) == true,
                    modelContext: context)
            } catch is CancellationError {
                return
            } catch let error as HanlinHostError where error == .staleContext || error == .cancelled {
                return
            } catch {
                NativeToolTraceLogger.shared.log("native_file_history_unavailable", ["code": "unavailable"])
            }
        }
        #endif
        #if HANLIN_A2UI_POC
        .environment(\.hanlinA2UIAppPresentation, a2uiPresentation)
        .environment(\.hanlinA2UIResultProjectionSource, a2uiPresentation?.toolSource)
        #if targetEnvironment(simulator)
        .safeAreaInset(edge: .top) {
            if AgentRuntimeUIAcceptanceProvider.isEnabled,
               ProcessInfo.processInfo.environment["HANLIN_RETRY_REQUEST_WITNESS"] == "1" {
                HanlinPhase2AcceptanceStatusView(isResponding: isResponding, conversationID: chatRecord.id,
                                                 retryOnly: true)
            } else {
                #if DEBUG || HANLIN_TESTING
                if HanlinNativeA2UIAcceptanceProvider.isEnabled {
                    HanlinA2UIAcceptanceStatusView(isResponding: isResponding, conversationID: chatRecord.id)
                } else if AgentRuntimeUIAcceptanceProvider.phase2StoreID != nil {
                    HanlinPhase2AcceptanceStatusView(isResponding: isResponding, conversationID: chatRecord.id)
                }
                #endif
            }
        }
        #endif
        .task(id: DisplayedHistoryScope(history: A2UIHistoryScope(
            conversationID: chatRecord.id, temporary: TemporaryRecord,
            model: a2uiModelChoice, session: agentSessionOwner.session?.identity),
            ownerIsBound: conversationLifetime?.isBound ?? true)) { @MainActor in
            guard admitsCurrentExecutionScene, let originalID = chatRecord.id else { return }
            let originalConversation = chatRecord
            let originalScene = sessionScopeID
            let originalTemporary = TemporaryRecord || sessionBridge?.isTemporaryChat(originalID) == true
            if a2uiPresentation == nil { a2uiPresentation = HanlinA2UIAppPresentation() }
            agentSessionOwner.presentation = a2uiPresentation
            a2uiHistoryUnavailable = false
            do {
                try await agentSessionOwner.restoreHistory(conversation: originalConversation,
                    conversationID: originalID, sceneID: originalScene,
                    temporary: originalTemporary, modelContext: context)
                guard !Task.isCancelled, admitsCurrentExecutionScene,
                      chatRecord === originalConversation, sessionScopeID == originalScene else { return }
                for run in chatTemps.compactMap(\.agentRun) where run.id != activeAgentRun?.id {
                    a2uiPresentation?.synchronizeTools(run, isLive: false)
                }
            } catch is CancellationError {
                return
            } catch let error as HanlinHostError where error == .staleContext || error == .cancelled {
                return
            } catch {
                guard !Task.isCancelled, admitsCurrentExecutionScene,
                      chatRecord === originalConversation, sessionScopeID == originalScene else { return }
                a2uiHistoryUnavailable = true
                NativeToolTraceLogger.shared.log("a2ui_history_restore_failed", ["code": "unavailable"])
            }
        }
        .safeAreaInset(edge: .top) {
            if a2uiHistoryUnavailable {
                Label(hanlin: "Some rich content could not be restored.", systemImage: "exclamationmark.bubble")
                    .font(HanlinTypography.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    .accessibilityIdentifier("hanlin-a2ui-history-unavailable")
            }
        }
        .onChange(of: a2uiPresentation?.pendingAction?.request.requestID) { _, _ in
            guard let action = a2uiPresentation?.takePendingAction(), !isResponding,
                  a2uiPresentation?.isCurrent(action) == true,
                  a2uiModelChoice == a2uiOriginalModelChoice else { return }
            a2uiSubmittingAction = action
            handleMessageSending(ifObservingMode: false, continuationText: String(localized: "Form submitted", bundle: HanlinLocalization.bundle))
        }
        .onChange(of: a2uiModelChoice) { _, current in
            guard let original = a2uiOriginalModelChoice, original != current else { return }
            if isResponding { handleCancellation() }
            agentSessionOwner.cancel()
            a2uiOriginalModelChoice = nil
        }
        #endif
    }

    private var lifecycleWorkspace: some View {
        agentConnectedWorkspace
        .toolbar((horizontalSizeClass == .compact || isExternalCompactComposerHost) ? .hidden : .visible, for: .tabBar)
        .background(Color(.systemBackground))
        .safeAreaInset(edge: .top, spacing: 0) {
            if !admitsCurrentExecutionScene {
                VStack(alignment: .leading, spacing: 4) {
                    Label(String(localized: "execution_scene_retired_title", table: "ExecutionScene",
                        bundle: HanlinLocalization.bundle), systemImage: "exclamationmark.bubble")
                        .font(HanlinTypography.subheadline.weight(.semibold))
                    Text(executionSceneUnavailableMessage)
                        .font(HanlinTypography.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.regularMaterial)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hanlin-chat-execution-scene-unavailable")
            }
        }
        .alert(String(localized: "Attached capability", table: "ComposerCapabilityErrors", bundle: HanlinLocalization.bundle), isPresented: $showsCapabilitySendError) {
            Button(String(localized: "OK", bundle: HanlinLocalization.bundle), role: .cancel) { }
        } message: { Text(capabilitySendError) }
        .alert(Text(persistenceFailure?.title ?? ""),
            isPresented: Binding(get: { persistenceFailure != nil },
                set: { if !$0 { persistenceFailure = nil } })) {
            Button(hanlin: "OK", role: .cancel) { persistenceFailure = nil }
        } message: {
            Text(persistenceFailure?.message ?? "")
        }
        .background {
            // Observe typing below the transcript. Neither the workspace nor
            // its SwiftData conversation changes for every native keystroke.
            HanlinDraftPersistence(draft: composerDraft, record: chatRecord, temporary: TemporaryRecord,
                writer: draftWriter, activationID: draftPersistenceActivation,
                origin: draftPersistenceOrigin, sceneAdmitted: admitsCurrentExecutionScene,
                onFailure: { [currentWriter = $turnState.draftWriter, failure = $persistenceFailure] writerID, error in
                    guard currentWriter.wrappedValue?.id == writerID,
                          currentWriter.wrappedValue?.isRetired == false else { return }
                    failure.wrappedValue = (
                        String(localized: "chat_save_failed_title", table: "ConversationPersistence",
                               bundle: HanlinLocalization.bundle), error.localizedDescription)
                })
                .environment(\.hanlinDraftPersistenceTaskObserver, { [conversationLifetime, externalDraftTaskObserver] event in
                    conversationLifetime?.observeDraftTask(event)
                    externalDraftTaskObserver?(event)
                })
            HanlinModelCatalogObserver(onChange: refreshModelCatalog)
        }
        .onAppear {
            #if HANLIN_A2UI_POC
            if a2uiPresentation == nil { a2uiPresentation = HanlinA2UIAppPresentation() }
            agentSessionOwner.presentation = a2uiPresentation
            #endif
            if sessionBridge?.isTemporaryChat(effectiveChatSessionID) == true {
                TemporaryRecord = true
            }
            bindDisplayedConversationLifetime()
            if admitsCurrentExecutionScene {
                renewComposerRegistration()
                handleOnAppear()
                if privateChat == nil { prepareDraftPersistence() }
                // Inline and external composers share the mounted chat's send endpoint.
                // Imported first turns must also dispatch in the wide iPad layout.
                sessionBridge?.register(endpoint: makeExternalComposerEndpoint())
            } else {
                if case .retired = executionSceneAdmission {
                    let previousRegistration = composerRegistrationToken
                    renewComposerRegistration()
                    sessionBridge?.replaceOwnedUnavailableEndpoint(makeExternalComposerEndpoint(),
                        replacing: previousRegistration)
                } else {
                    retireChangedExecutionScene()
                }
                // An empty registry is allowed only on actual appearance with
                // explicit router ownership. Any newer active owner wins first.
                sessionBridge?.registerUnavailableEndpointIfVacant(makeExternalComposerEndpoint())
            }
            if horizontalSizeClass == .compact || isExternalCompactComposerHost {
                NotificationCenter.default.post(name: .hideTabBar, object: true) // 仅在紧凑模式下隐藏 TabBar
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: HanlinConversationMutation.didChange)) { notification in
            guard let change = HanlinConversationMutation.change(from: notification, in: context.container),
                  change.originalRow == ObjectIdentifier(chatRecord) else { return }
            applyConversationChange(change)
        }
        .onChange(of: chatRecord.selectedModelID) { _, _ in
            synchronizeModelSelection()
        }
        .alert(Text("Select Model", bundle: HanlinLocalization.bundle),
            isPresented: Binding(get: { modelSelectionError != nil },
                set: { if !$0 { modelSelectionError = nil } })) {
            Button(hanlin: "OK", role: .cancel) { modelSelectionError = nil }
        } message: {
            Text(modelSelectionError ?? "")
        }
        .alert(Text(String(localized: "composer_input_error_title", table: "AgentHomeLive",
                           bundle: HanlinLocalization.bundle)),
            isPresented: Binding(get: { inputPreparationError != nil },
                set: { if !$0 { inputPreparationError = nil } })) {
            Button(hanlin: "OK", role: .cancel) { inputPreparationError = nil }
        } message: {
            Text(inputPreparationError ?? "")
        }
        .onChange(of: chatScenePhase) { _, phase in
            if phase != .active, !TemporaryRecord {
                openHistory()
            }
        }
        .onChange(of: executionSceneID) { _, _ in
            draftWriter?.retire()
            retireChangedExecutionScene()
        }
        .onChange(of: draftPersistenceOrigin) { _, current in
            if let draftWriter, draftWriter.origin != current {
                draftWriter.retire()
                // This is the live source observer, never an obsolete task callback.
                persistenceFailure = (
                    String(localized: "chat_save_failed_title", table: "ConversationPersistence",
                           bundle: HanlinLocalization.bundle), executionSceneUnavailableMessage)
            }
        }
        .onChange(of: TemporaryRecord) { _, newValue in
            pendingFork?.cancel()
            draftWriter?.invalidatePending()
            if isResponding { handleCancellation() }
            agentSessionOwner.cancel()
            sessionBridge?.setTemporaryChat(newValue, for: effectiveChatSessionID)
        }
        .onChange(of: chatRecord.id) { _, _ in
            agentSessionOwner.cancel()
            cancelSourceScroll()
            autoFollowController.invalidateLayout()
            autoFollowController.resumeFollowing(reason: "conversationChanged")
            transcriptScrollView.activate(conversationID: effectiveChatSessionID)
        }
        .onChange(of: sessionBridge?.expectedActiveSessionID) { _, current in
            observedMutationRouteID = current
            if sessionBridge != nil, current != effectiveChatSessionID {
                invalidateChatImport()
                if !continuingWorkspaceTurn { agentSessionOwner.cancel() }
                discardTemporaryConversationIfUnselected()
            }
        }
        .onChange(of: composerBridgeSyncState) { _, _ in
            syncComposerEndpointWithBridge()
        }
        .onDisappear {
            // The workspace router supplies actual selection ownership. A sheet/full-screen
            // result that leaves that original selection mounted does not revoke its Session.
            if let sessionBridge, sessionBridge.expectedActiveSessionID != effectiveChatSessionID,
               !continuingWorkspaceTurn {
                agentSessionOwner.cancel()
            }
            renewComposerRegistration(unregister: true)
            if horizontalSizeClass == .compact || isExternalCompactComposerHost {
                NotificationCenter.default.post(name: .hideTabBar, object: false) // 显示 TabBar
            }
            if !continuingWorkspaceTurn || admitsCurrentExecutionScene { openHistory() }
            draftWriter?.pause()
            discardTemporaryConversationIfUnselected()
        }
    }

    private var toolbarActivitySnapshot: HanlinAgentActivitySnapshot {
        .init(run: activeAgentRun,
              isActive: admitsCurrentExecutionScene && isResponding,
              hasAnswerText: activeAgentRun?.finalAnswerStartedAt != nil)
    }

    @ViewBuilder private var conversationToolbarTitle: some View {
        HStack(spacing: 5) {
            HanlinToolbarActivityTitle(snapshot: toolbarActivitySnapshot) {
                Text(chatTitle)
                    .font(HanlinTypography.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } idle: {
                Image(hanlinAsset: "applogo")
                    .resizable().scaledToFit()
                    .frame(width: 28, height: 28)
                    .accessibilityLabel(Text("Hanlin", bundle: HanlinLocalization.bundle))
            }
            // Temporary mode remains clearly visible even with a brand/Orb
            // principal, including after the first private turn.
            if TemporaryRecord {
                Image(systemName: "exclamationmark.bubble.fill")
                    .font(.caption)
                    .accessibilityLabel(Text(" 临 时 对 话 模 式 ", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-temporary-chat-mode")
            }
        }
    }

    @ViewBuilder private var conversationToolbarActions: some View {
        Button {
            newChatTitle = chatTitle
            isEditingTitle = true
        } label: {
            Label(hanlin: "Rename conversation", systemImage: "pencil")
        }
        .disabled(!admitsCurrentExecutionScene || TemporaryRecord)
        .accessibilityIdentifier("hanlin-rename-conversation")
        Picker(selection: $thinkingAnimation) {
            Text("Original thinking", bundle: HanlinLocalization.bundle).tag(HanlinThinkingAnimation.original)
            Text("Dot Orb in chat", bundle: HanlinLocalization.bundle).tag(HanlinThinkingAnimation.dotOrb)
            Text("Dot Orb in toolbar", bundle: HanlinLocalization.bundle).tag(HanlinThinkingAnimation.toolbarOrb)
        } label: {
            Label(hanlin: "Thinking animation", systemImage: "circle.dotted")
        }
        .accessibilityIdentifier("hanlin-thinking-animation-menu")

        Picker(selection: $streamingAnimation) {
            Text("Original streaming", bundle: HanlinLocalization.bundle).tag(HanlinStreamingAnimation.original)
            Text("Word reveal", bundle: HanlinLocalization.bundle).tag(HanlinStreamingAnimation.wordReveal)
        } label: {
            Label(hanlin: "Streaming animation", systemImage: "text.word.spacing")
        }
        .accessibilityIdentifier("hanlin-streaming-animation-menu")

        Button { showsAgentWorkspace = true } label: {
            Label(HanlinWorkspaceText.value("workspace.title"), systemImage: "folder")
        }
        if let profileID = workflowProfileID {
            Button { workflowPanelProfileID = profileID } label: {
                Label(HanlinWorkflowRunText.value("workflow.run.title"), systemImage: "point.3.connected.trianglepath.dotted")
            }
        }
        Menu {
            Button(hanlin: "Standard conversation") { richPresentation.select("hanlin.standard", conversation: chatRecord,
                conversationID: effectiveChatSessionID, context: context, temporary: TemporaryRecord) }
            Button(hanlin: "Research conversation") { richPresentation.select("hanlin.research", conversation: chatRecord,
                conversationID: effectiveChatSessionID, context: context, temporary: TemporaryRecord) }
            Button(hanlin: "Interactive conversation") {
                richPresentation.select(OpenUICatalogs.motionV2ProfileReference, conversation: chatRecord,
                    conversationID: effectiveChatSessionID, context: context, temporary: TemporaryRecord)
            }
            .accessibilityIdentifier("hanlin-conversation-presentation-motion-v2")
            if resolvedChatShell.usesSourcesSidebar { Button(hanlin: "Sources") { showsResearchSources.toggle() } }
        } label: { Label(hanlin: "Conversation presentation", systemImage: "rectangle.3.group") }
        .disabled(isResponding)
        Divider()
        // ------ 调整参数 ------
        Menu(hanlin: "调整模型参数", systemImage: "slider.horizontal.3"){
            Button(action: {
                showTopPSlider = false
                showMaxTokensSlider = false
                showMaxMessagesNumSlider = false
                showTemperatureSlider.toggle()
            }) {
                Label(hanlin: "调整采样温度", systemImage: "thermometer.variable")
            }

            Button(action: {
                showTemperatureSlider = false
                showMaxTokensSlider = false
                showMaxMessagesNumSlider = false
                showTopPSlider.toggle()
            }) {
                Label(hanlin: "调整累积概率", systemImage: "percent")
            }

            Button(action: {
                showTemperatureSlider = false
                showTopPSlider = false
                showMaxMessagesNumSlider = false
                showMaxTokensSlider.toggle()
            }) {
                Label(hanlin: "最大回复长度", systemImage: "textformat.characters.arrow.left.and.right")
            }

            Button(action: {
                showTemperatureSlider = false
                showTopPSlider = false
                showMaxTokensSlider = false
                showMaxMessagesNumSlider.toggle()
            }) {
                Label(hanlin: "消息数量上限", systemImage: "arrow.up.and.down.text.horizontal")
            }
        }

        // ------ 聊天记录管理 ------
        Menu(hanlin: "聊天记录管理", systemImage: "bubble.left.and.bubble.right"){
            Button(action: {
                showSystemMessageSheet = true
            }) {
                Label(hanlin: "设置系统消息", systemImage: "paintbrush.pointed")
            }
            Button(action: {
                isMultiSelectMode.toggle()
            }) {
                Label(isMultiSelectMode ? "退出编辑模式" : "编辑聊天记录", systemImage: "checkmark.circle")
            }

            Button(action: {
                showingExportOptions = true
            }) {
                Label(hanlin: "导出聊天记录", systemImage: "square.and.arrow.up")
            }

            Button(action: {
                beginChatImport()
            }) {
                Label(hanlin: "导入聊天记录", systemImage: "square.and.arrow.down")
            }

            Button(role: .destructive, action: {
                showClearChatConfirmation = true
            }) {
                Label(hanlin: "清空聊天记录", systemImage: "eraser.line.dashed")
            }
        }
    }

    private func renameCurrentConversation() {
        let title = newChatTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ownsCurrentMutationOrigin, admitsCurrentExecutionScene, !TemporaryRecord,
              !title.isEmpty, chatTitle != title else { return }
        do {
            let newMessage = try HanlinConversationMutation.rename(chatRecord,
                title: title, announceChange: true, in: context, temporary: TemporaryRecord)
            chatTitle = title
            if let newMessage, !chatTemps.contains(where: { $0.id == newMessage.id }) {
                chatTemps.append(newMessage)
            }
        } catch {
            persistenceFailure = (String(localized: "Rename conversation", bundle: HanlinLocalization.bundle),
                error.localizedDescription)
        }
    }

    private var canChoosePrivateMode: Bool {
        !isResponding && activeTurnProjection == nil && !agentSessionOwner.inlineToolIsRunning &&
            privateChat?.started != true && chatTemps.isEmpty && (chatRecord.messages ?? []).isEmpty &&
            chatRecord.revisionArchiveData == nil && composerDraft.quoteSnapshot.isEmpty
    }

    private var privateInput: HanlinPrivateInput {
        HanlinPrivateInput(text: message, capabilities: composerDraft.capabilitySnapshot,
            images: selectedImages, documents: selectedDocumentURLs, urls: selectedURLs,
            prompts: selectedPrompts, modelID: chatRecord.selectedModelID)
    }

    @ViewBuilder private var privateEntry: some View {
        if let privateChat {
            HanlinPrivateModeButton(isPrivate: true) {
                guard canChoosePrivateMode, admitsCurrentExecutionScene else { return }
                var input = privateInput
                do {
                    for url in input.documents where url.isFileURL && !privateChat.initial.documents.contains(url) {
                        guard try privateChat.owner.ownsAttachment(url) else { throw HanlinHostError.staleContext }
                    }
                    let accepted = try privateChat.owner.returnDocuments(input.documents) { documents in
                        input.documents = documents
                        return privateChat.restore(input)
                    }
                    guard accepted else {
                        inputPreparationError = executionSceneUnavailableMessage
                        return
                    }
                    startNewConversation?()
                } catch { inputPreparationError = error.localizedDescription }
            }
        } else {
            HanlinPrivateChatEntry(capture: {
                guard canChoosePrivateMode, admitsCurrentExecutionScene, ownsCurrentMutationOrigin,
                      !TemporaryRecord else { return nil }
                return privateInput
            }, restore: { input in
                guard canChoosePrivateMode, admitsCurrentExecutionScene, ownsCurrentMutationOrigin,
                      !TemporaryRecord else { return false }
                message = input.text
                composerDraft.capabilityAttachments = input.capabilities
                selectedImages = input.images
                selectedDocumentURLs = input.documents
                selectedURLs = input.urls
                selectedPrompts = input.prompts
                if let id = input.modelID, let index = modelTemp.firstIndex(where: { $0.id == id }) {
                    selectModel(at: index)
                }
                return true
            })
        }
    }

    private var navigationWorkspace: some View {
        lifecycleWorkspace
            .environment(\.hanlinMessageToast, $chatToast)
            .hanlinToast($chatToast)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if canChoosePrivateMode, startNewConversation != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        privateEntry.disabled(!admitsCurrentExecutionScene || sessionBridge?.navigationPreparationID != nil)
                    }
                }
                HanlinChatNavigationToolbar(onNewChat: canChoosePrivateMode ? nil : startNewConversation,
                    newChatEnabled: admitsCurrentExecutionScene && sessionBridge?.navigationPreparationID == nil) {
                    conversationToolbarTitle
                } actions: {
                    conversationToolbarActions
                }
            }
            .transformEnvironment(\.hanlinResponseMotion) {
                // A medium sheet can leave both the title and the original
                // activity row visible. Keep their content, suppress only the Orb.
                let voiceOrb = liveVoicePresentation?.placement.showsVoiceOrb(
                    session: effectiveChatSessionID, registration: composerRegistrationToken) == true
                $0.thinking = voiceOrb ? .original : thinkingAnimation
                $0.streaming = streamingAnimation
            }
            .alert(Text("Rename conversation", bundle: HanlinLocalization.bundle), isPresented: $isEditingTitle) {
                TextField(String(localized: "请输入群聊名称", bundle: HanlinLocalization.bundle, locale: hanlinLocalizationLocale),
                    text: $newChatTitle)
                Button(hanlin: "Save") { renameCurrentConversation() }
                Button(hanlin: "Cancel", role: .cancel) {}
            }
    }

    var body: some View {
        navigationWorkspace
        .confirmationDialog(Text("选择导出格式", bundle: HanlinLocalization.bundle), isPresented: $showingExportOptions, titleVisibility: .visible) {
            Button(hanlin: "纯文本 (.txt)") {
                exportUTType = UTType.plainText
                let exportText = generateExportText(for: .txt)
                let fileName = "ChatExport.txt"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                do {
                    try exportText.write(to: tempURL, atomically: true, encoding: .utf8)
                    exportFileURL = tempURL
                    showShareSheet = true
                } catch {
                    print("写入临时文件失败：\(error)")
                }
            }
            Button(hanlin: "JSON文件 (.json)（文本）") {
                exportUTType = UTType.json
                let exportText = generateExportText(for: .json, includeImages: false)
                let fileName = "ChatExport_text.json"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                do {
                    try exportText.write(to: tempURL, atomically: true, encoding: .utf8)
                    exportFileURL = tempURL
                    showShareSheet = true
                } catch {
                    print("写入临时文件失败：\(error)")
                }
            }
            Button(hanlin: "JSON文件 (.json)（多模态）") {
                exportUTType = UTType.json
                let exportText = generateExportText(for: .json, includeImages: true)
                let fileName = "ChatExport_multimodal.json"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                do {
                    try exportText.write(to: tempURL, atomically: true, encoding: .utf8)
                    exportFileURL = tempURL
                    showShareSheet = true
                } catch {
                    print("写入临时文件失败：\(error)")
                }
            }
            Button(hanlin: "取消", role: .cancel) { }
        }
        .sheet(isPresented: $showShareSheet, onDismiss: {
            // 分享结束后清除临时文件 URL
            exportFileURL = nil
        }) {
            if let fileURL = exportFileURL {
                ActivityViewController(activityItems: [fileURL])
            } else {
                // 安全兜底，防止 nil 时不显示内容
                EmptyView()
            }
        }
        .sheet(isPresented: $showSystemMessageSheet) {
            SystemMessageSettingsView(useSystemMessage: $useSystemMessage, systemMessage: $systemMessage)
        }
        .fileImporter(
            isPresented: $isShowingImportPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { [request = pendingChatImport] result in
            receiveChatImport(result, request: request)
        }
        .onAppear {
            let current = currentMutationOrigin
            observedMutationRouteID = sessionBridge?.expectedActiveSessionID
            if observedMutationOrigin != current ||
                (sessionBridge != nil && observedMutationRouteID != effectiveChatSessionID) {
                observedMutationOrigin = current
                invalidateChatImport()
            }
        }
        .onChange(of: currentMutationOrigin) { _, current in
            observedMutationOrigin = current
            invalidateChatImport()
        }
        .onChange(of: admitsCurrentExecutionScene) { _, admitted in
            if !admitted { invalidateChatImport() }
        }
        .alert(isPresented: $isShowingImportErrorAlert) {
            Alert(title: Text("导入错误", bundle: HanlinLocalization.bundle),
                  message: Text(importError ?? "未知错误"),
                  dismissButton: .default(Text("确定", bundle: HanlinLocalization.bundle)))
        }
        .alert(Text("确认清空聊天记录", bundle: HanlinLocalization.bundle), isPresented: $showClearChatConfirmation) {
            Button(hanlin: "删除", role: .destructive) {
                newConversation()
            }
            Button(hanlin: "取消", role: .cancel) { }
        } message: {
            Text("是否要删除所有聊天记录？删除后不可恢复。", bundle: HanlinLocalization.bundle)
                .multilineTextAlignment(.leading)
        }
        .alert(Text("Unable to clear chat history", bundle: HanlinLocalization.bundle), isPresented: $showClearChatError) {
            Button(hanlin: "OK", role: .cancel) { }
        } message: {
            Text("The conversation was not cleared. Please try again.", bundle: HanlinLocalization.bundle)
        }
        .alert(Text("导入聊天记录说明", bundle: HanlinLocalization.bundle), isPresented: $showImportExplanationAlert) {
            Button(hanlin: "继续") { [request = pendingChatImport] in
                presentChatImportPicker(request)
            }
            Button(hanlin: "取消", role: .cancel) { [request = pendingChatImport] in
                if pendingChatImport?.id == request?.id { pendingChatImport = nil }
            }
        } message: {
            Text("请提供 JSON 文件，格式要求与本软件导出的 JSON 文件格式一致，本软件采用 OpenAI 的请求 JSON 格式，包括文本对话和含图片的多模态对话，图片使用 base64 数据。", bundle: HanlinLocalization.bundle)
                    .multilineTextAlignment(.leading)
        }
        .tint(TemporaryRecord ? .primary : nil)
    }
    private var currentMutationOrigin: ChatTurnStateOperations.ImportOrigin {
        .init(record: chatRecord, context: context, temporary: TemporaryRecord,
            sceneID: sessionScopeID, suppliedSceneID: executionSceneID, route: sessionBridge)
    }

    /// A retained menu/Composer callback does not own a replacement view's mutation or alert.
    /// The original draft's departure flush has its separate captured-writer lifecycle.
    private var ownsCurrentMutationOrigin: Bool {
        observedMutationOrigin == currentMutationOrigin &&
            (sessionBridge == nil || sessionBridge?.expectedActiveSessionID == effectiveChatSessionID)
    }

    private func invalidateChatImport() {
        pendingChatImport = nil
        isShowingImportPicker = false
        showImportExplanationAlert = false
    }

    private func beginChatImport() {
        // A retained old menu callback has no ownership of the current alert.
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene,
              sessionBridge == nil || observedMutationRouteID == effectiveChatSessionID,
              !isResponding, !agentSessionOwner.inlineToolIsRunning else {
            importError = HanlinHostError.staleContext.localizedDescription
            isShowingImportErrorAlert = true
            return
        }
        let request = ChatTurnStateOperations.ImportRequest(record: chatRecord, context: context,
            temporary: TemporaryRecord, sceneID: sessionScopeID, suppliedSceneID: executionSceneID,
            route: sessionBridge, scope: HanlinApplicationLegacyWriteAuthority.capture(for: chatRecord, in: context))
        do {
            try request.requireCurrent(activeID: request.id, currentOrigin: currentMutationOrigin,
                sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID)
            observedMutationOrigin = currentMutationOrigin
            pendingChatImport = request
            showImportExplanationAlert = true
        } catch {
            importError = error.localizedDescription
            isShowingImportErrorAlert = true
        }
    }

    private func presentChatImportPicker(_ request: ChatTurnStateOperations.ImportRequest?) {
        guard let request, pendingChatImport?.id == request.id else { return }
        do {
            try request.requireCurrent(activeID: pendingChatImport?.id, currentOrigin: observedMutationOrigin,
                sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID)
            guard !isResponding, !agentSessionOwner.inlineToolIsRunning else { throw HanlinHostError.unresolvedWrite }
            isShowingImportPicker = true
        } catch {
            if request.isCurrent(activeID: pendingChatImport?.id, currentOrigin: observedMutationOrigin,
                                 sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID) {
                importError = error.localizedDescription
                isShowingImportErrorAlert = true
            }
            if pendingChatImport?.id == request.id { pendingChatImport = nil }
        }
    }

    private func receiveChatImport(_ result: Result<[URL], Error>,
                                   request: ChatTurnStateOperations.ImportRequest?) {
        // An old modal completion cannot use, clear, or report errors through a
        // replacement operation. The current origin is a live State witness.
        guard let request, pendingChatImport?.id == request.id else { return }
        defer { if pendingChatImport?.id == request.id { pendingChatImport = nil } }
        guard request.isCurrent(activeID: pendingChatImport?.id, currentOrigin: observedMutationOrigin,
                                sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID) else { return }
        do {
            try request.requireCurrent(activeID: pendingChatImport?.id, currentOrigin: observedMutationOrigin,
                sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID)
            guard !isResponding, !agentSessionOwner.inlineToolIsRunning else { throw HanlinHostError.unresolvedWrite }
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
                defer { url.stopAccessingSecurityScopedResource() }
                let data = try Data(contentsOf: url)
                if let importedMessages = try? JSONDecoder().decode([ExportMessage].self, from: data) {
                    try importMessages(importedMessages: importedMessages, request: request)
                } else if let simpleMessages = try? JSONDecoder().decode([[String: String]].self, from: data) {
                    try importSimpleMessages(simpleMessages: simpleMessages, request: request)
                } else {
                    importError = "文件格式错误，请检查文件是否为导出时的正确格式。"
                    isShowingImportErrorAlert = true
                }
            case .failure(let error):
                throw error
            }
        } catch {
            if request.isCurrent(activeID: pendingChatImport?.id, currentOrigin: observedMutationOrigin,
                                 sceneAdmitted: admitsCurrentExecutionScene, expectedActiveSessionID: observedMutationRouteID) {
                importError = error.localizedDescription
                isShowingImportErrorAlert = true
            }
        }
    }

    /// 用于触发滚动的状态集合
    private struct ScrollTriggerState: Equatable {
        var lastID: UUID?
        var ifSearch: Bool
        var ifKnowledge: Bool
        var selectedURLsIsEmpty: Bool
        var selectedPromptsCount: Int
        var selectedImagesIsEmpty: Bool
        var selectedDocumentString: Bool
        var showPhotoSourceOptions: Bool
        var isInputActive: Bool
        var showModelSuggestions: Bool
        var showVisualSuggestion: Bool
        var showImageSize: Bool
    }
    
    /// Route saved excerpts through this existing chat, preserving its composer/run.
    /// First reveal the lazy row, then correct its position after Markdown finishes layout.
    @MainActor
    private func revealMatchedSource(using proxy: ScrollViewProxy) {
        guard let id = effectiveMatchedMessageID,
              let index = allMessages.firstIndex(where: { $0.id == id }) else {
            cancelSourceScroll()
            return
        }
        cancelSourceScroll()
        revealedSourceRequest = sourceDestination?.id
        autoFollowController.cancelPendingScroll()
        autoFollowController.pauseFollowing(reason: "savedSource")
        let count = allMessages.count - index
        if count > loadedMessageCount {
            prependHistory(through: count + 5)
        }
        pendingSourceScroll = id
        scheduleSourceScroll(using: proxy)
    }

    /// The initial reveal and Markdown correction share a cancellable request.
    /// A retained proxy must never position a detached or replaced transcript.
    private func scheduleSourceScroll(using proxy: ScrollViewProxy) {
        guard let id = pendingSourceScroll else { return }
        guard effectiveMatchedMessageID == id, chatTemps.contains(where: { $0.id == id }) else {
            cancelSourceScroll()
            return
        }
        guard !sourceScrollHasRevealed || sourceScrollNeedsCorrection,
              sourceScrollTask == nil, nativeSelectionIDs.isEmpty,
              !autoFollowController.state.isUserInteracting else { return }
        let conversationID = effectiveChatSessionID
        guard transcriptScrollView.layout(conversationID: conversationID) != nil else { return }
        let viewportGeneration = transcriptScrollView.generation
        let requestGeneration = sourceScrollGeneration
        sourceScrollTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, sourceScrollGeneration == requestGeneration else { return }
            sourceScrollTask = nil
            guard pendingSourceScroll == id else { return }
            guard effectiveMatchedMessageID == id, effectiveChatSessionID == conversationID,
                  chatTemps.contains(where: { $0.id == id }) else {
                cancelSourceScroll()
                return
            }
            guard nativeSelectionIDs.isEmpty, !autoFollowController.state.isUserInteracting,
                  let layout = transcriptScrollView.layout(conversationID: conversationID,
                      expectedGeneration: viewportGeneration) else { return }
            if layout.hasScrollableContent {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) { proxy.scrollTo(id, anchor: .center) }
            }
            sourceScrollHasRevealed = true
            if sourceScrollNeedsCorrection {
                pendingSourceScroll = nil
                sourceScrollNeedsCorrection = false
            }
        }
    }

    private func cancelSourceScroll() {
        sourceScrollTask?.cancel()
        sourceScrollTask = nil
        sourceScrollGeneration = UUID()
        pendingSourceScroll = nil
        sourceScrollHasRevealed = false
        sourceScrollNeedsCorrection = false
    }

    private var scrollTriggerState: ScrollTriggerState {
        ScrollTriggerState(
            lastID: chatTemps.last?.id,
            ifSearch: ifSearch,
            ifKnowledge: ifKnowledge,
            selectedURLsIsEmpty: selectedURLs.isEmpty,
            selectedPromptsCount: selectedPrompts.count,
            selectedImagesIsEmpty: selectedImages.isEmpty,
            selectedDocumentString: selectedDocumentURLs.isEmpty,
            showPhotoSourceOptions: showPhotoSourceOptions,
            isInputActive: isInputActive,
            showModelSuggestions: showModelSuggestions,
            showVisualSuggestion: modelTemp.indices.contains(selectedModelIndex) && !modelTemp[selectedModelIndex].supportsMultimodal && modelTemp[selectedModelIndex].company != "LOCAL",
            showImageSize: modelTemp.indices.contains(selectedModelIndex) && modelTemp[selectedModelIndex].supportsImageGen
        )
    }

    // MARK: - 可滚动聊天区
    private func buildScrollContent(_ scrollViewProxy: ScrollViewProxy) -> some View {
        
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8, pinnedViews: []) {
                    // 加载数据提示
                    HStack {
                        Spacer()
                        if loadHistoryMessages {
                            ProgressView()
                                .font(HanlinTypography.caption)
                                .padding()
                        }
                        Spacer()
                    }

                    if !loadHistoryMessages, chatTemps.isEmpty,
                       chatRecord.messages?.isEmpty ?? true,
                       modelTemp.indices.contains(selectedModelIndex),
                       let profile = modelTemp[selectedModelIndex].agentProfile {
                        HanlinAgentHomeView(profile: profile, conversationID: effectiveChatSessionID,
                            liveContext: agentHomeContext(for: profile),
                            onInputCommit: { [currentInput = $composerInputCommit] event in
                                switch event {
                                case .available(let input): currentInput.wrappedValue = input
                                case .retired(let id):
                                    if currentInput.wrappedValue?.id == id { currentInput.wrappedValue = nil }
                                }
                            },
                            onDraft: { message = $0; isInputActive = true },
                            onSend: { message = $0; handleMessageSending(ifObservingMode: false) })
                    }

                    // 聊天记录
                    ForEach(chatTemps) { msg in
                        createChatBubble(for: msg)
                            .hanlinMotionInScrollViewport()
                            .id(msg.id)
                    }

                    Spacer()

                    // 底部留白
                    Color.clear
                        // Give the lazy scroll target an actual finite extent;
                        // padding around an unconstrained Color has no intrinsic
                        // content height during initial/reattachment measurement.
                        .frame(height: dynamicBottomPadding())
                        .animation(.easeInOut(duration: 0.5), value: dynamicBottomPadding())
                        .id(TranscriptBottomTarget(conversationID: effectiveChatSessionID))
                }
                .onChange(of: agentSessionOwner.consent.pending?.id) { _, _ in
                    traceAutoFollowBoundary("consent-changed")
                    scheduleAutoFollow(using: scrollViewProxy, animated: true)
                }
                .padding(.horizontal)
                .frame(maxWidth: .infinity)
                .chatScrollImmediateContentTouches(onOwnedScrollViewChanged: {
                    [transcriptScrollView, conversationID = effectiveChatSessionID] scrollView, producerID in
                    guard transcriptScrollView.bind(scrollView, conversationID: conversationID,
                                                    producerID: producerID) else { return }
                    traceAutoFollowBoundary(scrollView == nil ? "viewport-unbound" : "viewport-bound")
                    scheduleNativePositionRead()
                    scheduleScrollWhenViewportReady(using: scrollViewProxy)
                })
            }
            .hanlinFeedback(.success, trigger: isOutPut)
            // One measured policy owns positioning. A mutable default bottom
            // anchor also restores offsets during HostingScrollView attachment,
            // bypassing the finite-viewport and current-request checks below.
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("hanlin-chat-transcript")
            .refreshable {
                loadMoreMessages()
            }
            .onChange(of: needScrollToBottomButton) {
                // The canvas row retains the external composer's existing relay.
                traceAutoFollowPosition("jump-request", significant: true)
                resumeFollowingLatest(using: scrollViewProxy)
            }
            .environment(\.chatSourceDestination, sourceDestination)
            .onChange(of: composerDraft.quoteNavigationRequest?.id) { _, _ in
                if let request = composerDraft.quoteNavigationRequest { openReplyQuote(request.quote) }
            }
            .task(id: sourceDestination?.id) {
                revealMatchedSource(using: scrollViewProxy)
            }
            .onChange(of: allMessages.count) {
                if let sourceDestination, revealedSourceRequest != sourceDestination.id {
                    revealMatchedSource(using: scrollViewProxy)
                }
            }
            .task(id: effectiveMatchedMessageID) {
                revealMatchedSource(using: scrollViewProxy)
            }
            .environment(\.hanlinActivityDisclosureWillToggle, {
                guard ownsCurrentMutationOrigin else { return }
                cancelSourceScroll()
                pendingNativeScrollIdle = nil
                autoFollowController.activityDisclosureWillToggle()
            })
            .environment(\.chatMarkdownSelectionActivity, { id, active in
                if active, !nativeSelectionIDs.contains(id) {
                    nativeSelectionIDs.insert(id)
                    cancelSourceScroll()
                    autoFollowController.pauseFollowing(reason: "textSelection")
                } else if !active, nativeSelectionIDs.contains(id) { nativeSelectionIDs.remove(id) }
            })
            .environment(\.chatMarkdownDidRender, { messageID in
                guard pendingSourceScroll == messageID else { return }
                sourceScrollNeedsCorrection = true
                scheduleSourceScroll(using: scrollViewProxy)
            })
            // The original text views own link and selection interactions.
            // Dismiss composer controls alongside their tap recognizers instead
            // of cancelling the native link tap before its delegate can route it.
            .simultaneousGesture(
                TapGesture().onEnded { _ in
                    isInputActive = false
                    if nativeSelectionIDs.isEmpty {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    showTemperatureSlider = false
                    showTopPSlider = false
                    showMaxTokensSlider = false
                    showMaxMessagesNumSlider = false
                }
            )
            .simultaneousGesture(
                DragGesture().onChanged { _ in
                    isInputActive = false
                    if nativeSelectionIDs.isEmpty {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                    showTemperatureSlider = false
                    showTopPSlider = false
                    showMaxTokensSlider = false
                    showMaxMessagesNumSlider = false
                }
            )
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.containerSize.width
            } action: { _, newWidth in
                if newWidth.isFinite, newWidth > 0, abs(chatContainerWidth - newWidth) > 1 {
                    chatContainerWidth = newWidth
                }
            }
            .onScrollGeometryChange(for: ChatAutoFollowPosition.self) { geometry in
                ChatAutoFollowPosition(
                    layout: ChatAutoFollowLayout(contentHeight: Double(geometry.contentSize.height).rounded(),
                        viewportHeight: Double(geometry.containerSize.height).rounded(),
                        topInset: Double(geometry.contentInsets.top).rounded(),
                        bottomInset: Double(geometry.contentInsets.bottom).rounded()),
                    contentOffsetY: Double(geometry.contentOffset.y).rounded())
            } action: { previous, position in
                let wasNearBottom = autoFollowController.state.isNearBottom
                // SwiftUI's early content measure admits growth, while the
                // attached native viewport owns position and arrow visibility.
                // Its contentSize can settle after the last scroll-idle event.
                autoFollowController.updateLayout(position.layout)
                scheduleNativePositionRead()
                traceAutoFollowPosition("geometry", position: position,
                    significant: previous.layout == position.layout ||
                        wasNearBottom != autoFollowController.state.isNearBottom)
                guard previous.layout != position.layout else { return }
                scheduleSourceScroll(using: scrollViewProxy)
                scheduleAutoFollow(using: scrollViewProxy, animated: false, measuredLayout: position.layout)
            }
            .onScrollPhaseChange { _, newPhase in
                switch newPhase {
                case .tracking, .interacting, .decelerating:
                    pendingNativeScrollIdle = nil
                    cancelSourceScroll()
                    autoFollowController.userInteractionBegan()
                case .idle:
                    // Finish a manual gesture using the post-layout native
                    // sample, not a transient lazy height at the idle callback.
                    pendingNativeScrollIdle = autoFollowController.state.isUserInteracting
                        ? effectiveChatSessionID : nil
                    scheduleNativePositionRead()
                case .animating:
                    break
                @unknown default:
                    break
                }
            }
            .onAppear {
                pendingNativeScrollIdle = nil
                transcriptScrollView.activate(conversationID: effectiveChatSessionID)
                autoFollowController.invalidateLayout()
                scheduleScrollWhenViewportReady(using: scrollViewProxy)
            }
            .task(id: effectiveChatSessionID) {
                guard !Task.isCancelled else { return }
                pendingNativeScrollIdle = nil
                transcriptScrollView.activate(conversationID: effectiveChatSessionID)
                scheduleScrollWhenViewportReady(using: scrollViewProxy)
            }
            .onDisappear {
                guard transcriptScrollView.deactivate(conversationID: effectiveChatSessionID) else { return }
                pendingNativeScrollIdle = nil
                cancelSourceScroll()
                autoFollowController.invalidateLayout()
            }
    }

    private func scheduleScrollWhenViewportReady(using proxy: ScrollViewProxy) {
        let conversationID = effectiveChatSessionID
        guard transcriptScrollView.layout(conversationID: conversationID) != nil else { return }
        let bindingGeneration = transcriptScrollView.bindingGeneration
        transcriptScrollView.whenReady(conversationID: conversationID,
                                       expectedBindingGeneration: bindingGeneration) {
            guard effectiveChatSessionID == conversationID else { return }
            refreshSettledScrollPosition()
            scheduleSourceScroll(using: proxy)
            scheduleAutoFollow(using: proxy, animated: false)
        }
    }
    
    private func refreshSettledScrollPosition() {
        guard let position = transcriptScrollView.position(conversationID: effectiveChatSessionID) else {
            autoFollowController.invalidateLayout()
            return
        }
        autoFollowController.updatePosition(position)
        traceAutoFollowPosition("native-settled", position: position, significant: true)
    }

    private func scheduleNativePositionRead() {
        let conversationID = effectiveChatSessionID
        guard transcriptScrollView.layout(conversationID: conversationID) != nil else { return }
        let bindingGeneration = transcriptScrollView.bindingGeneration
        transcriptScrollView.readPositionAfterLayout(conversationID: conversationID,
                                                    expectedBindingGeneration: bindingGeneration) { position in
            guard effectiveChatSessionID == conversationID,
                  let isNearBottom = position.isNearBottom else { return }
            let wasNearBottom = autoFollowController.state.isNearBottom
            // Observe bottom truth without replacing a newer SwiftUI growth
            // measurement that has already admitted a pending follow request.
            autoFollowController.updateNearBottom(isNearBottom)
            let finishesManualScroll = pendingNativeScrollIdle == conversationID
            if finishesManualScroll {
                pendingNativeScrollIdle = nil
                autoFollowController.userInteractionEnded()
            }
            if finishesManualScroll || wasNearBottom != autoFollowController.state.isNearBottom {
                traceAutoFollowPosition(finishesManualScroll ? "native-settled" : "native-layout",
                                        position: position, significant: true)
            }
        }
    }

    private func resumeFollowingLatest(using scrollViewProxy: ScrollViewProxy) {
        cancelSourceScroll()
        autoFollowController.resumeFollowing()
        scheduleAutoFollow(using: scrollViewProxy, animated: true, force: true)
    }

    // 聊天时滚动到最底层
    private func scrollToLastMessage(using scrollViewProxy: ScrollViewProxy, animated: Bool = true) {
        let target = TranscriptBottomTarget(conversationID: effectiveChatSessionID)
        if animated {
            withAnimation(.easeOut(duration: 0.18)) {
                scrollViewProxy.scrollTo(target, anchor: .bottom)
            }
        } else {
            scrollViewProxy.scrollTo(target, anchor: .bottom)
        }
    }

    private func scheduleAutoFollow(
        using scrollViewProxy: ScrollViewProxy,
        animated: Bool,
        force: Bool = false,
        measuredLayout: ChatAutoFollowLayout? = nil
    ) {
        guard force || autoFollowController.shouldRequestScrollForVisualUpdate() else { return }
        guard pendingSourceScroll == nil, force || nativeSelectionIDs.isEmpty else {
            traceAutoFollowBoundary("request-blocked-by-selection-or-source")
            return
        }
        let conversationID = effectiveChatSessionID
        guard let attachedLayout = transcriptScrollView.layout(conversationID: conversationID) else {
            autoFollowController.invalidateLayout()
            traceAutoFollowBoundary("request-without-current-viewport")
            return
        }
        // SwiftUI can report content growth before UIKit commits contentSize.
        // Keep that current measurement for admission instead of overwriting it
        // with the earlier native size. Execution still rechecks the actual
        // attached viewport, generation and scroll range below.
        let layout = measuredLayout ?? attachedLayout
        autoFollowController.updateLayout(layout)
        traceAutoFollowBoundary("request", layout: layout)
        // A resize must use fresh geometry without discarding the latest
        // request. Ownership still excludes an outgoing producer/reader/window.
        let bindingGeneration = transcriptScrollView.bindingGeneration
        autoFollowController.scheduleScroll(animated: animated, force: force) { animate in
            guard pendingSourceScroll == nil, force || nativeSelectionIDs.isEmpty,
                  effectiveChatSessionID == conversationID,
                  transcriptScrollView.layout(conversationID: conversationID,
                      expectedBindingGeneration: bindingGeneration)?.hasScrollableContent == true else {
                traceAutoFollowBoundary("execution-rejected")
                return
            }
            traceAutoFollowBoundary("perform")
            traceAutoFollowPosition("perform-before", significant: true)
            scrollToLastMessage(using: scrollViewProxy, animated: animate)
            traceAutoFollowPosition("perform-after", significant: true)
            // An admitted scroll can already be at its final offset and produce
            // no new idle transition. Still reconcile the committed native size.
            scheduleNativePositionRead()
        }
    }

    private func traceFollowLatestActionBoundary(_ stage: String, conversationID: UUID,
                                                ownerToken: UUID, reason: String? = nil) {
        #if DEBUG || HANLIN_TESTING
        guard ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" else { return }
        let diagnostics = scrollGeometryDiagnostics
        if diagnostics.actionConversationID != effectiveChatSessionID {
            diagnostics.actionConversationID = effectiveChatSessionID
            diagnostics.actionSamples = 0
        }
        guard diagnostics.actionSamples < 16 else { return }
        diagnostics.actionSamples += 1
        var fields: [String: Any] = [
            "stage": stage, "requestConversationID": conversationID.uuidString,
            "currentConversationID": effectiveChatSessionID.uuidString,
            "requestOwnerToken": ownerToken.uuidString,
            "currentOwnerToken": composerRegistrationToken.uuidString,
            "multiselect": isMultiSelectMode, "arrowVisible": showScrollToBottomButton,
            "canvasPresent": chatRecord.canvas?.content.isEmpty == false,
            "viewportGeneration": transcriptScrollView.generation.uuidString,
            "nativePositionAvailable": transcriptScrollView.peekPosition(conversationID: conversationID) != nil
        ]
        if let reason { fields["reason"] = reason }
        NativeToolTraceLogger.shared.log("followLatestActionBoundary", fields,
                                        conversationID: conversationID.uuidString)
        #endif
    }

    private func traceAutoFollowPosition(_ source: String,
                                         position: ChatAutoFollowPosition? = nil,
                                         significant: Bool = false) {
        #if DEBUG || HANLIN_TESTING
        guard ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" else { return }
        let diagnostics = scrollGeometryDiagnostics
        if diagnostics.conversationID != effectiveChatSessionID {
            diagnostics.conversationID = effectiveChatSessionID
            diagnostics.initialSamples = 0
            diagnostics.significantSamples = 0
            diagnostics.boundarySamples = 0
        }
        // Fast gesture samples must not consume the evidence for an actual
        // button request, admitted scroll, or settled native position.
        if source != "geometry" {
            guard diagnostics.boundarySamples < 48 else { return }
            diagnostics.boundarySamples += 1
        } else if significant {
            guard diagnostics.significantSamples < 64 else { return }
            diagnostics.significantSamples += 1
        } else {
            guard diagnostics.initialSamples < 12 else { return }
            diagnostics.initialSamples += 1
        }
        var fields: [String: Any] = [
            "source": source,
            "nearBottom": autoFollowController.state.isNearBottom,
            "mode": autoFollowController.state.mode.rawValue,
            "interacting": autoFollowController.state.isUserInteracting
        ]
        func include(_ sample: ChatAutoFollowPosition?, prefix: String) {
            guard let sample else { return }
            fields[prefix + "Content"] = sample.layout.contentHeight
            fields[prefix + "Viewport"] = sample.layout.viewportHeight
            fields[prefix + "TopInset"] = sample.layout.topInset
            fields[prefix + "BottomInset"] = sample.layout.bottomInset
            fields[prefix + "Offset"] = sample.contentOffsetY
            if let range = sample.layout.validOffsetRange {
                fields[prefix + "Minimum"] = range.lowerBound
                fields[prefix + "Maximum"] = range.upperBound
                fields[prefix + "Distance"] = range.upperBound - sample.contentOffsetY
            }
        }
        include(position, prefix: "sample")
        include(transcriptScrollView.peekPosition(conversationID: effectiveChatSessionID), prefix: "native")
        NativeToolTraceLogger.shared.log("autoFollowPositionSample", fields,
            conversationID: effectiveChatSessionID.uuidString)
        #endif
    }

    private func traceAutoFollowBoundary(_ event: String, layout: ChatAutoFollowLayout? = nil) {
        #if DEBUG || HANLIN_TESTING
        guard ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" else { return }
        // Never include draft text, request arguments or tool results.
        let geometry = layout.map {
            "content=\($0.contentHeight) viewport=\($0.viewportHeight) top=\($0.topInset) bottom=\($0.bottomInset)"
        } ?? "layout=unmeasured"
        print("HANLIN_TRANSCRIPT_BOUNDARY event=\(event) mode=\(autoFollowController.state.mode.rawValue) nearBottom=\(autoFollowController.state.isNearBottom) interacting=\(autoFollowController.state.isUserInteracting) sourcePending=\(pendingSourceScroll != nil) nativeSelection=\(!nativeSelectionIDs.isEmpty) generation=\(transcriptScrollView.generation) \(geometry)")
        #endif
    }

    private func richMessageContext(for row: ChatMessages) -> HanlinRichMessageContext? {
        guard row.role == "assistant", let state = richPresentation.state(for: row, conversation: chatRecord,
            conversationID: effectiveChatSessionID, context: context, temporary: TemporaryRecord) else { return nil }
        return .init(state: state, isStreaming: isResponding && row.groupID == chatTemps.last(where: { $0.role == "assistant" })?.groupID,
            perform: performRichAction)
    }

    @MainActor
    private func performRichAction(_ action: PresentationAction) async throws -> PresentationValue {
        try await HanlinConversationLifetime.withOriginalOperation(lifetime: conversationLifetime) {
            try await performOriginalRichAction(action)
        }
    }

    private func performOriginalRichAction(_ action: PresentationAction) async throws -> PresentationValue {
        try Task.checkCancellation()
        let appID = HanlinApplicationContextRegistry.configuration(for: context.container).appIdentifier
        guard admitsCurrentExecutionScene, observedMutationOrigin == currentMutationOrigin,
              sessionBridge == nil || sessionBridge?.expectedActiveSessionID == effectiveChatSessionID,
              action.identity.appID == appID, action.identity.conversationID == effectiveChatSessionID,
              let source = chatTemps.first(where: { $0.id == action.identity.messageID && $0.role == "assistant" }),
              !isResponding else { throw HanlinHostError.staleContext }
        if action.name == "tool" {
            guard modelTemp.indices.contains(selectedModelIndex), source.modelName == modelTemp[selectedModelIndex].name,
                  let alias = action.parameters["name"]?.string else { throw HanlinHostError.staleContext }
            let arguments = try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(action.parameters["args"] ?? .object([:])))
            guard let row = chatTemps.first(where: { $0.groupID == source.groupID && $0.agentRun != nil }),
                  let originalRun = row.agentRun else { throw HanlinHostError.staleContext }
            let originalRecord = chatRecord
            let originalContext = context
            let originalTemporary = TemporaryRecord
            let originalOrigin = currentMutationOrigin
            let originalOwner = agentSessionOwner
            let originalModelID = modelTemp[selectedModelIndex].id
            guard let originalSession = originalOwner.session?.identity else { throw HanlinHostError.staleContext }
            // Keep the original writer captured before the Owner queues or awaits
            // this action. Neither a later admission nor a replacement UI can lend it authority.
            let scope = HanlinApplicationLegacyWriteAuthority.capture(for: originalRecord, in: originalContext)
            var coordinator: AgentRunCoordinator?
            var deniedThisInvocation = false
            var writeFailure: Error?
            defer {
                if let writeFailure { conversationLifetime?.rememberWriteFailure(writeFailure) }
            }
            func requireCurrentAction() throws {
                guard admitsCurrentExecutionScene, observedMutationOrigin == originalOrigin,
                      currentMutationOrigin == originalOrigin,
                      agentSessionOwner === originalOwner, originalOwner.session?.identity == originalSession,
                      modelTemp.indices.contains(selectedModelIndex),
                      modelTemp[selectedModelIndex].id == originalModelID,
                      !modelTemp[selectedModelIndex].isDeleted,
                      !isResponding,
                      sessionBridge == nil || sessionBridge?.expectedActiveSessionID == action.identity.conversationID
                else { throw HanlinHostError.staleContext }
            }
            func publish(commit: Bool) throws {
                if let writeFailure { throw writeFailure }
                do {
                    try requireCurrentAction()
                    try ChatTurnStateOperations.updateInlineAgentRun(coordinator?.run,
                        originalRunID: originalRun.id, source: source, activity: row, chatTemps: chatTemps,
                        record: originalRecord, context: originalContext, temporary: originalTemporary,
                        scope: scope, commit: commit && coordinator != nil)
                    guard let coordinator else { return }
                    if activeAgentRun?.id == coordinator.runID { activeAgentRun = coordinator.run }
                    #if HANLIN_A2UI_POC
                    a2uiPresentation?.synchronizeTools(coordinator.run, isLive: true)
                    #endif
                } catch {
                    writeFailure = error
                    throw error
                }
            }
            // Validate even an action that has not emitted a first event yet.
            try publish(commit: false)
            do {
                let result = try await originalOwner.executeInlineTool(rowID: source.id, partID: action.partID,
                    alias: alias, arguments: arguments) { event in
                        guard writeFailure == nil else { return }
                        do {
                            try requireCurrentAction()
                            if case .toolApprovalChanged(let approval) = event, approval.disposition == .notApproved {
                                deniedThisInvocation = true
                            }
                            if coordinator == nil, let latest = row.agentRun {
                                coordinator = AgentRunCoordinator(continuingActivity: latest)
                            }
                            coordinator?.consume([event])
                            try publish(commit: false)
                        } catch {
                            // The original Owner's callback is nonthrowing. Retain
                            // its first write failure and surface it at the actual await.
                            writeFailure = error
                        }
                    }
                if let writeFailure { throw writeFailure }
                coordinator?.complete()
                try publish(commit: true)
                return (try? JSONDecoder().decode(PresentationValue.self, from: Data(result.utf8))) ?? .string(result)
            } catch {
                // Never turn a denied/stale write into a fresh permit or an
                // apparently successful tool action. The Owner retains its own task.
                if let writeFailure { throw writeFailure }
                if Task.isCancelled || error as? HanlinHostError == .cancelled { coordinator?.cancel() }
                else if deniedThisInvocation { coordinator?.complete() }
                else { coordinator?.fail(error) }
                do { try publish(commit: true) }
                catch {
                    writeFailure = error
                    throw error
                }
                throw error
            }
        }
        guard let event = action.parameters["event"]?.object,
              let type = event["type"]?.string else { throw HanlinHostError.invalidArguments }
        if type == "open_url" {
            guard let destination = event["params"]?.object?["url"]?.string, let url = URL(string: destination),
                  ChatWebLink(url) != nil else { throw HanlinHostError.invalidArguments }
            return .bool(richLinkBrowser.open(url))
        }
        guard type == "continue_conversation" else { throw HanlinHostError.unknownTool }
        let arguments = try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(PresentationValue.object(event)))
        let request: HanlinHostInteractionRequest?
        if agentSessionOwner.session != nil {
            request = try agentSessionOwner.inlineInteraction(rowID: source.id, partID: action.partID,
                actionID: type, arguments: arguments)
        } else { request = nil }
        let label = event["humanFriendlyMessage"]?.string ?? String(localized: "Form submitted", bundle: HanlinLocalization.bundle)
        let data = String(decoding: try arguments.canonicalJSONData(), as: UTF8.self)
        handleMessageSending(ifObservingMode: false, continuationText: label + "\n" + data, richInteraction: request)
        return .object(["submitted": .bool(true)])
    }

    private func forkAction(for row: ChatMessages) -> (() -> Void)? {
        guard let lifetime = conversationLifetime, let openConversationFork,
              let role = row.role, ["user", "assistant", "tool"].contains(role),
              row.record === chatRecord, !row.isDeleted, !TemporaryRecord,
              !lifetime.isInvalidated, lifetime.isBound,
              let bridge = sessionBridge, !bridge.isTemporaryChat(lifetime.conversationID)
        else { return nil }
        let config = lifetime.context.configuration
        guard case .hanlin = config.storage, config.legacyWriteAuthority == nil,
              config.appIdentifier == "hanlin", config.accountIdentifier == "local-personal-library",
              config.workspaceIdentifier == "swiftdata" else { return nil }

        let sourceID = lifetime.conversationID
        let messageID = row.id
        let registration = composerRegistrationToken
        let isCurrent: @MainActor () -> Bool = {
            ownsCurrentMutationOrigin && admitsCurrentExecutionScene && !TemporaryRecord &&
                chatRecord.id == sourceID && !bridge.isTemporaryChat(sourceID) &&
                bridge.activeEndpoint?.registrationToken == registration &&
                bridge.activeEndpoint?.ownsDisplayedLifetime?(lifetime) == true &&
                !row.isDeleted && row.record === chatRecord && row.id == messageID && row.role == role
        }
        let reportFailure: @MainActor () -> Void = {
            guard isCurrent() else { return }
            persistenceFailure = (String(localized: "Branch into new chat", bundle: HanlinLocalization.bundle),
                String(localized: "Conversation unavailable", bundle: HanlinLocalization.bundle))
        }
        return {
            guard isCurrent(), pendingFork == nil, bridge.navigationPreparationID == nil,
                  bridge.navigationFailure == nil else { return }
            // Never reconstruct picker grants from transcript URLs.
            let store = HanlinLocalConversationForkStore(lifetime: lifetime)
            do {
                let namespace = try config.namespace(conversationID: sourceID, temporary: false)
                let request = HanlinConversationForkRequest(namespace: namespace, sourceID: sourceID,
                    sourceRevision: try store.currentRevision(), messageID: messageID, requestID: UUID())
                pendingFork = startOriginalDisplayedTask {
                    defer {
                        if !lifetime.isInvalidated { pendingFork = nil }
                    }
                    guard !Task.isCancelled, isCurrent() else { return }
                    do {
                        let receipt = try await store.forkConversation(request)
                        guard !Task.isCancelled, isCurrent() else { return }
                        let targetID = try request.replay(receipt, in: namespace)
                        let target = try lifetime.context.record(targetID)
                        guard isCurrent(), target.id == targetID, !target.isDeleted else {
                            throw HanlinHostError.staleContext
                        }
                        try openConversationFork(lifetime, target, targetID)
                    } catch { if !Task.isCancelled { reportFailure() } }
                }
                if pendingFork == nil { reportFailure() }
            } catch { reportFailure() }
        }
    }

    // 创建聊天信息
    private func createChatBubble(for msg: ChatMessages) -> AnyView {
        // 是否是最后一条助手消息
        let isLastAssistant = chatTemps.last(where: { $0.role == "assistant" })?.id == msg.id
        
        // 是否在最后一组助手消息中
        let lastAssistantGroupID = chatTemps
            .last(where: { $0.role == "assistant" })?
            .groupID

        let isLastAssistantGroup = (msg.role == "assistant"
            && msg.groupID == lastAssistantGroupID)
        
        // 绑定展开状态
        let reasoningExpandedBinding = Binding<Bool>(
            get: { msg.reasoningExpanded ?? false },
            set: { msg.reasoningExpanded = $0 }
        )
        let toolContentExpandedBinding = Binding<Bool>(
            get: { msg.toolContentExpanded ?? false },
            set: { msg.toolContentExpanded = $0 }
        )
        let audioExpandedBinding = Binding<Bool>(
            get: { msg.audioExpanded ?? false },
            set: { msg.audioExpanded = $0 }
        )
        
        // 计算 splitMarker（同组且都是assistant时不分隔）
        let splitMarker: Bool = {
            guard let idx = chatTemps.firstIndex(where: { $0.id == msg.id }) else { return true }
            if idx == 0 { return true }
            guard let prev = chatTemps[safe: idx - 1] else { return true }
            return !(prev.role == "assistant" && prev.groupID == msg.groupID)
        }()
        
        // —— 计算当前消息所在的连续助手组，以及该组的"中点"位置 ——
        // 安全获取 idx，如果找不到则返回 EmptyView
        guard let idx = chatTemps.firstIndex(where: { $0.id == msg.id }) else {
            return AnyView(EmptyView())
        }
        
        // 收集同组连续 assistant 的所有 message IDs
        let groupIDs: [UUID] = {
            guard msg.role == "assistant" else { return [msg.id] }
            var ids = [UUID]()
            // 向前收集
            var i = idx
            while i >= 0 {
                guard let m = chatTemps[safe: i] else { break }
                guard m.role == "assistant", m.groupID == msg.groupID else { break }
                ids.insert(m.id, at: 0)
                i -= 1
            }
            // 向后收集
            i = idx + 1
            while i < chatTemps.count {
                guard let m = chatTemps[safe: i] else { break }
                guard m.role == "assistant", m.groupID == msg.groupID else { break }
                ids.append(m.id)
                i += 1
            }
            return ids
        }()
        // 找到这一组消息在 chatTemps 中的索引
        let groupIndices = chatTemps.enumerated()
            .filter { groupIDs.contains($0.element.id) }
            .map { $0.offset }
        let isGroupCenter: Bool = {
            guard groupIndices.count > 1,
                  let first = groupIndices.first,
                  let last = groupIndices.last else { return false }
            return idx == (first + last) / 2
        }()

        let groupMessages = groupIDs.compactMap { groupID in
            chatTemps.first(where: { $0.id == groupID })
        }
        let precedingSearchMessages: [ChatMessages] = {
            guard let firstGroupIndex = groupIndices.first, firstGroupIndex > 0 else { return [] }
            var messages: [ChatMessages] = []
            var index = firstGroupIndex - 1
            while index >= 0, let candidate = chatTemps[safe: index], candidate.role == "search" {
                messages.insert(candidate, at: 0)
                index -= 1
            }
            return messages
        }()
        let storedActivityRun = (activeAgentRun?.groupID == msg.groupID ? activeAgentRun : nil)
            ?? groupMessages.lazy.compactMap { agentRunReadCache.run(for: $0) }.first
        let activityRun = storedActivityRun
            ?? LegacyAgentActivityAdapter.run(for: precedingSearchMessages + groupMessages)
        let rawMsgText = (msg.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackFinalAnswer = splitMarker && !groupMessages.contains(where: { !($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            ? (AgentTranscriptValidation.finalAnswer(in: storedActivityRun?.transcriptItems ?? [])?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            : ""
        let legacyBubbleText = !rawMsgText.isEmpty ? rawMsgText : fallbackFinalAnswer
        #if HANLIN_A2UI_POC
        let exactCanonicalBody = a2uiPresentation?.projection(uiRunID: activityRun?.id,
            rowID: msg.id, text: msg.text ?? "") != nil
        let bubbleText = exactCanonicalBody ? (msg.text ?? "") : legacyBubbleText
        #else
        let bubbleText = legacyBubbleText
        #endif
        
        let toolApproval: ChatToolApprovalPresentation? = {
            guard groupIDs.first == msg.id,
                  let pendingRowID = agentSessionOwner.pendingApprovalRowID,
                  groupIDs.contains(pendingRowID),
                  let request = agentSessionOwner.consent.pending else { return nil }
            return ChatToolApprovalPresentation.original(request) { allowed in
                agentSessionOwner.consent.answer(id: request.id, allowed: allowed)
            }
        }()

        let richContext = richMessageContext(for: msg)
        let rowStyle = HanlinConversationProfileStyle.row(msg, context: richContext,
                                                        current: currentPresentationStyle)
        // 1. 构造基础气泡
        let bubble = VStack(alignment: .leading, spacing: 8) {
        HanlinPresentationProfileStyleNotice(issues: rowStyle.issues)
        if let presentation = liveVoicePresentation,
           presentation.placement.matches(session: effectiveChatSessionID, registration: composerRegistrationToken,
                                          group: msg.groupID, row: msg.id, role: msg.role) {
            HanlinInlineVoice(presentation: presentation)
                .id(ObjectIdentifier(presentation))
        }
        if msg.role == "user", !msg.capabilityAttachments.isEmpty {
            HanlinCapabilityAttachmentSummary(attachments: msg.capabilityAttachments)
        }
        ChatBubbleView(
            temporaryRecord: TemporaryRecord,
            containerWidth: chatContainerWidth,
            id: msg.id,
            text: bubbleText,
            replyQuotes: msg.role == "user" ? msg.replyQuotes.filter { $0.conversationID == effectiveChatSessionID } : [],
            onOpenQuote: { openReplyQuote($0) },
            saveTranlatedText: msg.translatedText,
            images: msg.imageArray,
            imagesText: msg.images_text,
            reasoning: msg.reasoning?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            reasoningTime: msg.reasoningTime,
            isReasoningExpanded: reasoningExpandedBinding,
            toolContent: msg.toolContent?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            toolName: msg.toolName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            isToolContentExpanded: toolContentExpandedBinding,
            uploadDocument: msg.documentURLs,
            documentText: msg.document_text,
            resources: groupIDs.last == msg.id ? groupMessages.flatMap { $0.resources ?? [] } : msg.resources,
            prompts: msg.promptUse,
            locations: msg.locationsInfo,
            routes: msg.routeInfos,
            events: msg.events,
            htmlContent: msg.htmlContent,
            healthCards: msg.healthData,
            codeBlocks: msg.codeBlockData,
            knowledgeCard: msg.knowledgeCard,
            nativeUIBlocks: msg.nativeUIBlocks,
            agentRun: activityRun,
            toolApproval: toolApproval,
            showsAgentActivitySummary: groupIDs.first == msg.id,
            showsAllSources: groupIDs.last == msg.id,
            isAgentTranscriptOwner: false,
            isRenderedByAgentTranscript: false,
            searchEngine: msg.searchEngine,
            audioAssets: msg.audioAssets,
            isVoiceExpanded: audioExpandedBinding,
            showCanvas: msg.showCanvas ?? false,
            canvas: chatRecord.canvas,
            role: msg.role ?? "system",
            model: msg.modelDisplayName ?? "Unknown",
            modelCompany: modelTemp.first(where: { $0.name == msg.modelName })?.company ?? "UNKNOWN",
            modelIdentity: modelTemp.first(where: { $0.name == msg.modelName })?.identity ?? "model",
            modelIcon: modelTemp.first(where: { $0.name == msg.modelName })?.icon ?? "circle.dotted.circle",
            isLastAssistant: isLastAssistant,
            isLastAssistantGroup: isLastAssistantGroup,
            splitMarker: splitMarker,
            isResponding: isResponding,
            operationalState: operationalState,
            operationalDescription: operationalDescription,
            onFork: forkAction(for: msg),
            revision: HanlinMessageRevisionControls.make(for: msg, record: chatRecord,
                enabled: !isResponding && !agentSessionOwner.inlineToolIsRunning &&
                    ownsCurrentMutationOrigin && admitsCurrentExecutionScene,
                submit: { edit in handleMessageSending(ifObservingMode: false, revisionEdit: edit) },
                select: selectRevision),
            onRetry: (msg.role == "assistant" || (msg.role == "error" && msg.forkDisplayOnly != true))
                ? { retryRequest(for: msg) } : nil,
            onContinue: msg.role == "assistant" && msg.modelFinishReason == "length" ? {
                guard !isResponding else { return }
                handleMessageSending(ifObservingMode: false, continuationText: String(localized: "Continue from where the answer stopped. Preserve the previous answer and do not repeat completed actions or tool calls.", bundle: HanlinLocalization.bundle))
            } : nil,
            onDelete: { deleteMessages(for: msg, originalGroup: groupMessages) }
        )
        }
        .environment(\.nativeUIRetainedFileAccess, NativeUIRetainedFileAccess.original(
            owner: agentSessionOwner, conversation: chatRecord, conversationID: effectiveChatSessionID,
            rowIDs: Set(groupIDs), uiRunID: activityRun?.id,
            modelContext: context, temporary: TemporaryRecord || sessionBridge?.isTemporaryChat(effectiveChatSessionID) == true
        ))
        .environment(\.hanlinRichMessageContext, richContext)
        .hanlinPresentationProfileStyle(rowStyle.profile)
        .environment(\.chatAttachReplyQuote, replyQuoteAction(for: msg))
        .environment(\.chatExcerptSource, ChatExcerptSource(
            chatRecordID: chatRecord.id, messageID: msg.id, groupID: msg.groupID,
            runID: activityRun?.id, title: chatRecord.name ?? String(localized: "Conversation", bundle: HanlinLocalization.bundle)
        ))
        
        // 2. 多选模式下，只在"用户消息"或"助手中点"显示勾选框
        return AnyView(Group {
            if isMultiSelectMode {
                ZStack {
                    bubble
                        .offset(x: msg.role == "user" ? -32 : 0)
                    
                    // 仅对用户消息或助手组中点显示
                    if msg.role != "assistant"
                        || groupIDs.count == 1
                        || isGroupCenter
                    {
                        HStack {
                            Spacer()
                            Button {
                                if msg.role == "assistant" {
                                    // 全组切换
                                    let allSelected = Set(groupIDs).isSubset(of: selectedMessageIDs)
                                    if allSelected {
                                        selectedMessageIDs.subtract(groupIDs)
                                    } else {
                                        selectedMessageIDs.formUnion(groupIDs)
                                    }
                                } else {
                                    // 单条切换
                                    if selectedMessageIDs.contains(msg.id) {
                                        selectedMessageIDs.remove(msg.id)
                                    } else {
                                        selectedMessageIDs.insert(msg.id)
                                    }
                                }
                            } label: {
                                Image(systemName:
                                        (msg.role == "assistant"
                                         ? groupIDs.contains(where: { selectedMessageIDs.contains($0) })
                                         : selectedMessageIDs.contains(msg.id))
                                      ? "checkmark.circle.fill"
                                      : "circle"
                                )
                                .resizable()
                                .frame(width: 22, height: 22)
                                .foregroundColor(
                                    (msg.role == "assistant"
                                     ? groupIDs.contains(where: { selectedMessageIDs.contains($0) })
                                     : selectedMessageIDs.contains(msg.id))
                                    ? .hanlinHLGreen
                                    : .gray)
                            }
                        }
                    }
                }
            } else {
                bubble
            }
        })
    }
    
    /// A full-screen sidebar destination covers this view without ending its
    /// conversation. Only a real route departure may discard a temporary chat.
    /// Observe selection as well as disappearance because Library can choose a
    /// different conversation while this original view is already covered.
    private func discardTemporaryConversationIfUnselected() {
        guard privateChat == nil, TemporaryRecord, sessionBridge?.isTransitioningLayoutMode != true else { return }
        if let sessionBridge, sessionBridge.expectedActiveSessionID == effectiveChatSessionID { return }
        if discardedTemporarySessionID == effectiveChatSessionID {
            // unregister may have taken its final snapshot after the route
            // observer already discarded this conversation.
            sessionBridge?.clearCachedDraft(for: effectiveChatSessionID)
            return
        }
        discardedTemporarySessionID = effectiveChatSessionID
        agentSessionOwner.cancel()
        do {
            try HanlinConversationMutation.delete(chatRecord, in: context, temporary: true)
            sessionBridge?.clearCachedDraft(for: effectiveChatSessionID)
        } catch {
            discardedTemporarySessionID = nil
            print("退出时删除临时聊天记录失败: \(error)")
        }
    }

    private var draftPersistenceOrigin: ChatTurnStateOperations.MutationOrigin {
        // Temporary mode is a live user choice, not a replacement source identity.
        .init(record: chatRecord, context: context, temporary: false,
            sceneID: sessionScopeID, suppliedSceneID: executionSceneID, route: sessionBridge)
    }


    /// The opt-in host binds to the @State owner that actually renders this view.
    private func bindDisplayedConversationLifetime() {
        guard let lifetime = conversationLifetime else { return }
        let originalOwner = agentSessionOwner
        let originalRecord = chatRecord
        let originalContext = context
        let originalScene = sessionScopeID
        do {
            try lifetime.bind(owner: originalOwner, sourceID: originalScene,
                record: originalRecord, modelContext: originalContext, sceneID: originalScene,
                validate: {
                    guard retainsOriginalExecutionScene, agentSessionOwner === originalOwner,
                          chatRecord === originalRecord, context === originalContext,
                          sessionScopeID == originalScene else { throw HanlinHostError.staleContext }
                },
                retire: { retireDisplayedConversation(lifetime) })
        } catch {
            lifetime.rememberWriteFailure(error)
            lifetime.invalidate()
            persistenceFailure = (
                String(localized: "chat_save_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle), error.localizedDescription)
        }
    }

    /// This replaces the original Task at its call site; it starts no second
    /// producer. Registration and creation share one MainActor turn.
    @discardableResult
    private func startOriginalDisplayedTask(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never>? {
        let lifetime = conversationLifetime
        let taskID = UUID()
        var registered = lifetime == nil
        let task = Task { @MainActor in
            guard registered else { return }
            await HanlinConversationLifetime.withOriginalExecution(lifetime: lifetime) {
                defer { lifetime?.originalTaskFinished(taskID) }
                await operation()
            }
        }
        if let lifetime {
            do {
                try lifetime.retainOriginalTask(task, id: taskID,
                    owner: agentSessionOwner, sourceID: sessionScopeID)
                registered = true
            } catch {
                task.cancel()
                lifetime.rememberWriteFailure(error)
                return nil
            }
        }
        return task
    }

    /// Capture the actual original writers before handleCancellation clears
    /// their view references. No fresh Session or write permit is acquired.
    private func retireDisplayedConversation(_ lifetime: HanlinConversationLifetime)
        -> HanlinConversationLifetime.TerminalDrain {
        let owner = agentSessionOwner
        let api = apiManager
        let projection = activeTurnProjection
        let presentation = richPresentation
        let writer = draftWriter
        let originalDraft = composerDraft
        let originalRecord = chatRecord
        let originalContext = context
        let originalOrigin = draftPersistenceOrigin
        let originalTemporary = TemporaryRecord
        let retirement = writer?.captureRetirement(originalDraft)

        writer?.pause()
        presentation.retireSnapshotCallbacks()
        invalidateChatImport()
        cancelSourceScroll()
        renewComposerRegistration(unregister: true)
        handleCancellation()
        let producerTail = api?.retainedAgentProducerTail

        return {
            defer { writer?.retire() }
            var failure: (any Error)?
            // Continue every original cleanup even when an earlier writer failed.
            do { try await owner.invalidateAndDrain() } catch { failure = error }
            await producerTail?.value
            do { try await lifetime.drainOriginalRetirements() } catch { failure = failure ?? error }
            do { try await lifetime.drainOriginalTasks() } catch { failure = failure ?? error }
            do { try await lifetime.drainDraftTasks() } catch { failure = failure ?? error }
            do { try await lifetime.drainOriginalOperations() } catch { failure = failure ?? error }
            do { try await presentation.drainSnapshotWrites() } catch { failure = failure ?? error }
            await api?.completeAgentDiagnostics(status: "cancelled")
            do { try projection?.requireNoPersistenceFailure() } catch { failure = failure ?? error }
            do {
                guard let writer,
                      let retirement, try retirement.matches(originalDraft),
                      originalRecord === chatRecord, originalContext === context,
                      originalOrigin == draftPersistenceOrigin,
                      originalTemporary == TemporaryRecord else { throw HanlinHostError.staleContext }
                try lifetime.validateOriginalSourceForFinalWrite()
                // Terminal input admission is closed, but the ORIGINAL scene and
                // captured writer authority must still validate this final save.
                _ = try writer.flushLatest(draft: originalDraft, record: originalRecord,
                    context: originalContext, origin: originalOrigin,
                    sceneAdmitted: retainsOriginalExecutionScene,
                    temporary: originalTemporary, preview: historyPreview,
                    commitPendingConversationChanges: true)
            } catch { failure = failure ?? error }
            if let failure { throw failure }
        }
    }

    private func prepareDraftPersistence() {
        let origin = draftPersistenceOrigin
        if draftWriter == nil {
            draftWriter = HanlinDraftPersistence.CapturedWriter(draft: composerDraft, record: chatRecord,
                context: context, origin: origin,
                scope: HanlinApplicationLegacyWriteAuthority.capture(for: chatRecord, in: context), bridge: sessionBridge)
        }
        do {
            try draftWriter?.resume(draft: composerDraft, record: chatRecord, context: context,
                origin: origin, sceneAdmitted: admitsCurrentExecutionScene)
            // A task that entered before same-origin resume must be restarted.
            draftPersistenceActivation = UUID()
        } catch {
            persistenceFailure = (
                String(localized: "chat_save_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle), error.localizedDescription)
        }
    }

    private var historyPreview: String? {
        let text = message
        var preview: String?
        if !text.isEmpty {
            preview = "[\(String(localized: "Draft", bundle: HanlinLocalization.bundle))] \(text)"
        } else if let lastMessage = chatTemps.last {
            if let lastText = lastMessage.text,
               !lastText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                preview = markdownToPlainText(lastText)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "\r", with: " ")
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            } else if !lastMessage.imageArray.isEmpty {
                if chatTemps.count >= 2 {
                    let previous = chatTemps[chatTemps.count - 2]
                    let previousText = previous.text?.replacingOccurrences(of: "\n", with: " ").prefix(80)
                    preview = "[\(String(localized: "Image", bundle: HanlinLocalization.bundle))] \(previousText ?? "")"
                } else {
                    preview = "[\(String(localized: "Image", bundle: HanlinLocalization.bundle))]"
                }
            } else {
                preview = ""
            }
        }
        return preview
    }

    private func openHistory() {
        // Explicit terminal retirement owns its final throwing flush.
        guard privateChat == nil, conversationLifetime?.isInvalidated != true, !chatRecord.isDeleted else { return }
        do {
            guard let draftWriter else { throw HanlinHostError.staleContext }
            _ = try draftWriter.flushLatest(draft: composerDraft, record: chatRecord, context: context,
                origin: draftPersistenceOrigin, sceneAdmitted: admitsCurrentExecutionScene,
                temporary: TemporaryRecord, preview: historyPreview)
        } catch {
            persistenceFailure = (
                String(localized: "chat_save_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle),
                error.localizedDescription
            )
            print("Failed to save chat record updates: \(error)")
        }
    }

    private func newConversation() {
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene else {
            showClearChatError = true
            return
        }
        if isResponding { handleCancellation() }
        let clearedText = HanlinConversationMutation.originalClearedText
        do {
            guard let conversationID = chatRecord.id else { throw HanlinHostError.staleContext }
            let replacement = try agentSessionOwner.clearHistory(conversation: chatRecord,
                conversationID: conversationID, modelContext: context, temporary: TemporaryRecord,
                replacementText: clearedText)
            // Publish the success state only after the single original-store save succeeds.
            applyClearedHistory(replacement)
        } catch {
            showClearChatError = true
        }
    }

    private func applyClearedHistory(_ replacement: ChatMessages) {
        composerDraft.clearQuotes()
        guard chatTemps.count != 1 || chatTemps.first?.id != replacement.id else { return }
        allMessages = [replacement]
        loadedMessageCount = 1
        chatTemps = [replacement]
        topVisibleMessageID = replacement.id
        selectedMessageIDs.removeAll()
        isMultiSelectMode = false
        cancelSourceScroll()
        autoFollowController.invalidateLayout()
        autoFollowController.resumeFollowing(reason: "conversationCleared")
    }

    private func applyConversationChange(_ change: HanlinConversationMutation.Change) {
        switch change.kind {
        case .metadata:
            chatTitle = chatRecord.name ?? "Unknown"
            if let id = change.messageID,
               let announcement = chatRecord.messages?.first(where: { $0.id == id }),
               !chatTemps.contains(where: { $0.id == id }) { chatTemps.append(announcement) }
        case .historyCleared:
            if let id = change.messageID, let replacement = chatRecord.messages?.first(where: { $0.id == id }) {
                applyClearedHistory(replacement)
            }
        case .deleted:
            chatTemps = []
            allMessages = []
            loadedMessageCount = 0
            selectedMessageIDs.removeAll()
            cancelSourceScroll()
        }
    }

    // MARK: - Shared automatic conversation metadata
    private func autoGenerateTitleIfNeeded(fallbackModelID: UUID?) {
        let lifetime = conversationLifetime
        if lifetime != nil, !admitsCurrentExecutionScene { return }
        let taskID = UUID()
        var registered = false
        let task = HanlinConversationAutoMetadata.schedule(for: chatRecord, messages: chatTemps,
            in: context, temporary: TemporaryRecord, fallbackModelID: fallbackModelID,
            lifetime: lifetime, completion: {
                if registered { lifetime?.originalTaskFinished(taskID) }
            })
        if let lifetime {
            do {
                try lifetime.retainOriginalTask(task, id: taskID,
                    owner: agentSessionOwner, sourceID: sessionScopeID)
                registered = true
            } catch { task.cancel(); lifetime.rememberWriteFailure(error) }
        }
    }

    // 处理消息发送
    private func replyQuoteAction(for row: ChatMessages) -> (@MainActor @Sendable (String, ChatTextQuote?) -> Void)? {
        guard row.role == "assistant" else { return nil }
        let conversationID = effectiveChatSessionID
        let rowID = row.id
        let origin = currentMutationOrigin
        return { text, selection in
            guard ownsCurrentMutationOrigin, admitsCurrentExecutionScene,
                  currentMutationOrigin == origin, effectiveChatSessionID == conversationID,
                  !row.isDeleted, row.record === chatRecord,
                  chatRecord.messages?.contains(where: { $0 === row && $0.role == "assistant" }) == true,
                  let quote = HanlinMessageQuote(conversationID: conversationID, messageID: rowID,
                    text: text, sourceBlockID: selection?.sourceBlockID,
                    renderedText: selection?.renderedText, range: selection?.range) else { return }
            _ = composerDraft.attachQuote(quote)
        }
    }

    private func handleMessageSending(ifObservingMode: Bool, continuationText: String? = nil, richInteraction: HanlinHostInteractionRequest? = nil,
                                      voiceEvents: HanlinConversationTurnEvents? = nil,
                                      liveTranscript: String? = nil,
                                      revisionEdit: HanlinMessageRevisionEdit? = nil) {
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene else {
            inputPreparationError = executionSceneUnavailableMessage
            return
        }
        guard !agentSessionOwner.inlineToolIsRunning else { return }
        guard modelTemp.indices.contains(selectedModelIndex) else {
            modelSelectionError = HanlinConversationControllerError.unavailableModel.localizedDescription
            return
        }
        do {
            let access = HanlinApplicationModelAccess(context: context)
            let requestedID = chatRecord.selectedModelID ?? modelTemp[selectedModelIndex].id
            let selected = try access.model(requestedID)
            try access.requireSelectable(selected)
            modelTemp = try access.orderedModels()
            guard let index = modelTemp.firstIndex(where: { $0.id == requestedID }) else {
                throw HanlinApplicationModelConfigurationError.modelNotFound(requestedID)
            }
            selectedModelIndex = index
        } catch {
            modelSelectionError = error.localizedDescription
            return
        }
        let requestModelName = modelTemp[selectedModelIndex].name ?? "Unknown"
        let requestModelID = modelTemp[selectedModelIndex].id
        let requestModelCompany = modelTemp[selectedModelIndex].company
        let requestCapabilities = (
            search: modelTemp[selectedModelIndex].supportsSearch,
            tools: modelTemp[selectedModelIndex].supportsToolUse,
            reasoning: modelTemp[selectedModelIndex].supportsReasoning,
            voice: modelTemp[selectedModelIndex].supportsVoiceGen)
        let nativeInteraction: HanlinHostInteractionRequest?
        #if HANLIN_A2UI_POC
        let originalAction = a2uiSubmittingAction
        a2uiSubmittingAction = nil
        if let originalAction {
            guard a2uiPresentation?.isCurrent(originalAction) == true,
                  a2uiModelChoice == a2uiOriginalModelChoice else { return }
        } else { a2uiOriginalModelChoice = a2uiModelChoice }
        nativeInteraction = richInteraction ?? originalAction?.request
        #else
        nativeInteraction = richInteraction
        #endif
        if revisionEdit != nil {
            guard !isResponding, !isRetry, !isObserving, !ifObservingMode, nativeInteraction == nil,
                  continuationText == nil, voiceEvents == nil else { return }
        }
        if nativeInteraction != nil { isRetry = false; isObserving = false; retryMessagesOverride = nil }

        let capabilityAttachments: [HanlinCapabilityAttachment]
        let capabilityCatalog: [HanlinComposerCapabilityDescriptor]
        let capabilityData: Data?
        let quoteData: Data?
        do {
            let capturedQuotes = revisionEdit == nil && nativeInteraction == nil && !ifObservingMode && continuationText == nil && !isRetry
                ? HanlinDraftPersistence.liveQuotes(composerDraft.quoteSnapshot, in: chatRecord) : []
            quoteData = capturedQuotes.isEmpty ? nil : try JSONEncoder().encode(capturedQuotes)
            if let revisionEdit {
                capabilityAttachments = try revisionEdit.source.decodedCapabilityAttachments()
            } else if nativeInteraction != nil || ifObservingMode || continuationText != nil {
                capabilityAttachments = []
            } else if isRetry {
                capabilityAttachments = try (retryMessagesOverride ?? chatTemps)
                    .last(where: { $0.role == "user" })?.decodedCapabilityAttachments() ?? []
            } else {
                capabilityAttachments = composerDraft.capabilitySnapshot
            }
            capabilityCatalog = try HanlinComposerCapabilities.catalog(in: context)
            try HanlinComposerCapabilities.validate(capabilityAttachments, catalog: capabilityCatalog)
            if !capabilityAttachments.isEmpty && !requestCapabilities.tools {
                throw HanlinComposerCapabilityError.toolsUnsupported
            }
            capabilityData = capabilityAttachments.isEmpty ? nil : try JSONEncoder().encode(capabilityAttachments)
        } catch {
            capabilitySendError = error.localizedDescription
            showsCapabilitySendError = true
            return
        }

        // Capture before creating any relationship or changing the stored draft.
        // The same original scope follows this turn into its stream projection.
        let originalRecord = chatRecord
        let originalContext = context
        let originalTemporary = TemporaryRecord
        let originalOrigin = currentMutationOrigin
        let originalOwner = agentSessionOwner
        let originalConversationID = effectiveChatSessionID
        let originalSceneID = sessionScopeID
        let turnWriteScope = HanlinApplicationLegacyWriteAuthority.capture(for: originalRecord, in: originalContext)
        let turnLease: HanlinConversationRunLease
        do {
            turnLease = try .acquire(container: originalContext.container, conversationID: originalConversationID)
        } catch { return }
        
        // Prepare the existing original rows detached. Rejected admission must
        // leave the managed relationship, capability draft and visible list intact.
        let revisionPlan: HanlinMessageRevisionPlan?
        do {
            revisionPlan = try revisionEdit.map {
                try HanlinMessageRevisions.prepare($0, record: originalRecord, modelName: requestModelName,
                    modelDisplayName: modelTemp[selectedModelIndex].displayName)
            }
        } catch {
            turnLease.release()
            inputPreparationError = error.localizedDescription
            return
        }
        var userMessage: ChatMessages?
        if let revisionPlan {
            userMessage = revisionPlan.user
        } else if !ifObservingMode, !isRetry, !isObserving {
            let row = ChatMessages(
                role: "user",
                text: continuationText ?? liveTranscript ?? message,
                images: continuationText == nil ? selectedImages : [],
                reasoning: "",
                documents: continuationText == nil ? selectedDocumentURLs.map { $0.absoluteString } : [],
                modelName: modelTemp[selectedModelIndex].name,
                modelDisplayName: modelTemp[selectedModelIndex].displayName,
                timestamp: Date(),
                record: nil
            )
            if continuationText == nil && !selectedPrompts.isEmpty {
                row.promptUse = selectedPrompts.map { PromptCard(name: $0.name ?? "无名称", content: $0.content ?? "无内容") }
            }
            row.capabilityAttachmentsData = capabilityData
            row.quoteAttachmentsData = quoteData
            userMessage = row
        }
        let requestHistory = revisionPlan?.requestHistory ?? retryMessagesOverride ?? (chatTemps + [userMessage].compactMap { $0 })
        let messagesToSend = HanlinConversationStreamProjection.requestMessages(
            from: requestHistory, limit: maxMessagesNum, conversationID: originalConversationID)

        let thisGroupID = UUID()
        // 创建助手消息占位符，并保存引用以便后续高效更新
        let assistantPlaceholder = ChatMessages(
            role: "assistant",
            text: "",
            images: nil,
            reasoning: "",
            documents: nil,
            modelName: modelTemp[selectedModelIndex].name,
            modelDisplayName: modelTemp[selectedModelIndex].displayName,
            groupID: thisGroupID,
            timestamp: Date(),
            record: nil
        )
        let groupBeginMessage = assistantPlaceholder
        let agentCoordinator = AgentRunCoordinator(
            groupID: thisGroupID,
            providerID: requestModelCompany,
            modelID: requestModelName
        )
        groupBeginMessage.agentRun = agentCoordinator.run
        let awaitsQuoteSave = !originalTemporary && quoteData != nil
        do {
            if awaitsQuoteSave {
                guard userMessage != nil, draftWriter?.matches(draft: composerDraft, record: originalRecord, context: originalContext,
                    origin: draftPersistenceOrigin) == true else { throw HanlinHostError.staleContext }
            }
            if let revisionPlan {
                try HanlinMessageRevisions.commit(revisionPlan, assistant: assistantPlaceholder,
                    record: originalRecord, context: originalContext, temporary: originalTemporary, scope: turnWriteScope)
                chatTemps = revisionPlan.requestHistory + [assistantPlaceholder]
                allMessages = chatTemps
                loadedMessageCount = chatTemps.count
            } else {
                try ChatTurnStateOperations.stageSendingMessages(user: userMessage, assistant: assistantPlaceholder,
                    chatTemps: &chatTemps, record: originalRecord, context: originalContext,
                    temporary: originalTemporary,
                    clearCapabilityDraft: !ifObservingMode && !isRetry && continuationText == nil && nativeInteraction == nil,
                    quoteWriter: draftWriter, scope: turnWriteScope)
                if let privateChat {
                    if let userMessage { try privateChat.owner.admit(userMessage) }
                    try privateChat.owner.admit(assistantPlaceholder)
                    try privateChat.owner.replaceProjection(chatTemps)
                    privateChat.started = true
                }
            }
        } catch {
            turnLease.release()
            inputPreparationError = error.localizedDescription
            return
        }

        if let presentation = voiceEvents?.livePresentation,
           presentation.placement.session == originalConversationID,
           presentation.placement.registration == composerRegistrationToken {
            presentation.placement.admit(group: thisGroupID, row: assistantPlaceholder.id)
            liveVoicePresentation = presentation
        }
        voiceEvents?.admit(groupID: thisGroupID, revoke: { [weak turnLease] in turnLease?.revoke() })
        // Admission completed before publishing the original composer/run state.
        // Keep the existing batched stream persistence; do not add a startup save.
        isFeedBack.toggle()
        showPhotoSourceOptions = false
        operationalState = ""
        operationalDescription = ""
        if !ifObservingMode {
            if revisionPlan == nil && !isRetry && continuationText == nil {
                message = ""
                if nativeInteraction == nil {
                    composerDraft.clearCapabilities()
                    if !awaitsQuoteSave { composerDraft.clearQuotes() }
                }
                selectedImages.removeAll()
                selectedDocumentURLs = []
                isInputActive = false
                // The compact editor belongs to the sibling dock. Release it
                // only after the original plain user turn was actually admitted.
                if nativeInteraction == nil {
                    releaseCompactSendFocus?(originalConversationID, composerRegistrationToken)
                }
            }
        } else {
            message = ""
            selectedImages.removeAll()
            selectedDocumentURLs = []
        }
        isCancelled = false
        isObserving = ifObservingMode
        isResponding = true
        respondIndex = ifObservingMode ? 2 : 1
        autoFollowController.beginRun()
                    #if HANLIN_A2UI_POC
                    a2uiPresentation?.synchronizeTools(agentCoordinator.run, isLive: true)
                    #endif
        activeAgentCoordinator = agentCoordinator
        activeAgentRun = agentCoordinator.run
        activeAgentMessage = groupBeginMessage
        
        // 进行API请求
        let canDetach = voiceEvents?.isLive != true && conversationLifetime?.allowsWorkspaceContinuation == true &&
            !originalTemporary &&
            originalRecord.id == originalConversationID && sessionBridge?.isTemporaryChat(originalConversationID) != true
        let originalDisplayedSource = HanlinWorkspaceLifetimeBinding(conversationLifetime,
            producerRunID: canDetach ? agentCoordinator.runID : nil)
        let originalSDKRequest: HanlinAppAgentSessionOwner.Request?
        if let conversationID = originalRecord.id {
            originalSDKRequest = .init(conversation: originalRecord, conversationID: conversationID,
                sceneID: originalSceneID, rowID: assistantPlaceholder.id, uiRunID: agentCoordinator.runID,
                temporary: originalTemporary, interaction: nativeInteraction,
                displayedSource: originalDisplayedSource)
        } else { originalSDKRequest = nil }
        let requestAPIManager = APIManager(context: originalContext, agentSessionOwner: originalOwner)
        requestAPIManager.presentationInstructions = richPresentation.instructions(conversation: originalRecord, conversationID: originalConversationID)
        _ = richPresentation.state(for: assistantPlaceholder, conversation: originalRecord, conversationID: originalConversationID, context: originalContext, temporary: originalTemporary)
        self.apiManager = requestAPIManager
        
        let turnProjection = HanlinConversationStreamProjection(record: originalRecord, context: originalContext,
            messages: chatTemps, assistant: assistantPlaceholder, coordinator: agentCoordinator, lease: turnLease,
            legacyWriteScope: turnWriteScope, temporaryOwner: privateChat?.owner)
        activeTurnProjection = turnProjection
        if canDetach {
            turnLease.publish(container: originalContext.container, conversationID: originalConversationID,
                runID: agentCoordinator.runID) { [weak lifetime = conversationLifetime] in
                lifetime?.onTurnEnded?()
            }
        }
        let ownsProducer: @MainActor () -> Bool = { [weak originalOwner] in
            guard !turnLease.isRevoked, activeTurnProjection === turnProjection,
                  activeAgentCoordinator === agentCoordinator, agentSessionOwner === originalOwner,
                  originalRecord === chatRecord, originalContext === context,
                  originalTemporary == TemporaryRecord else { return false }
            return !canDetach || conversationLifetime?.canContinue(runID: agentCoordinator.runID) == true
        }
        originalOwner.onApprovalEvent = { [weak originalOwner, weak requestAPIManager] rowID, approval in
            guard let originalOwner, rowID == groupBeginMessage.id, activeTurnProjection === turnProjection,
                  activeAgentCoordinator === agentCoordinator, !turnLease.isRevoked else { return }
            do {
                guard ownsProducer(), canDetach || (admitsCurrentExecutionScene &&
                    observedMutationOrigin == originalOrigin && currentMutationOrigin == originalOrigin &&
                    (sessionBridge == nil || sessionBridge?.expectedActiveSessionID == originalConversationID))
                else { throw HanlinHostError.staleContext }
                try turnProjection.requireNoPersistenceFailure()
                agentCoordinator.consume([.toolApprovalChanged(approval)])
                try ChatTurnStateOperations.updateInlineAgentRun(agentCoordinator.run,
                    originalRunID: agentCoordinator.runID, source: groupBeginMessage, activity: groupBeginMessage,
                    chatTemps: chatTemps, record: originalRecord, context: originalContext,
                    temporary: originalTemporary, scope: turnWriteScope, commit: false)
                activeAgentRun = agentCoordinator.run
                if approval.disposition == .awaiting, originalOwner.pendingApprovalRowID == rowID,
                   originalOwner.consent.pending?.activityID == approval.id {
                    voiceEvents?.focusApproval(groupID: thisGroupID)
                }
            } catch {
                // Preserve the original nonthrowing Owner callback and retain its
                // first writer failure on the same projection checked at completion.
                turnProjection.appendPersistenceError(error)
                requestAPIManager?.cancelCurrentRequest()
            }
        }
        turnLease.onRevoke {
            guard activeTurnProjection === turnProjection else { return }
            handleCancellation()
        }

        let producer = startOriginalDisplayedTask {
            defer { turnLease.release() }
            var voiceReply: String?
            @MainActor
            func visibleVoiceText(canonical: Bool) -> String? {
                #if HANLIN_A2UI_POC
                if canonical {
                    return a2uiPresentation?.liveVoiceText(uiRunID: agentCoordinator.runID,
                                                          rowID: groupBeginMessage.id)
                }
                #endif
                guard turnProjection.assistantMessage.role == "assistant" else { return nil }
                return turnProjection.assistantMessage.text
            }
            var diagnostic: (status: String, error: (any Error)?)?
            @MainActor
            func consumeOriginalResponse() async {
                do {
                    let originalToolScope = await MCPRuntimeProvider.shared.requestScope(
                        chatID: originalConversationID,
                        temporary: originalTemporary
                    )
                    let assistantToolScope = try HanlinComposerCapabilities.scope(originalToolScope,
                        attachments: capabilityAttachments, catalog: capabilityCatalog)
                    guard ownsProducer(), !Task.isCancelled else { turnLease.revoke(); return }
                    #if HANLIN_A2UI_POC
                    if let originalAction, a2uiPresentation?.isCurrent(originalAction) != true {
                        throw HanlinHostError.staleContext
                    }
                    #endif
                    let stream: AsyncThrowingStream<StreamData, Swift.Error> = try await requestAPIManager.sendStreamRequest(
                        messages: messagesToSend,
                        modelName: requestModelName,
                        modelRecordID: requestModelID,
                        groupID: thisGroupID,
                        runID: agentCoordinator.runID,
                        ifSearch: requestCapabilities.search && ifSearch,
                        ifKnowledge: requestCapabilities.search && ifKnowledge,
                        ifToolUse: requestCapabilities.tools && (ifToolUse || !capabilityAttachments.isEmpty),
                        assistantToolScope: assistantToolScope,
                        ifThink: requestCapabilities.reasoning && ifThink,
                        ifAudio: requestCapabilities.voice && ifAudio,
                        ifPlanning: !requestCapabilities.reasoning && ifPlanning,
                        thinkingLength: thinkingLength,
                        isObservation: ifObservingMode,
                        temperature: temperature,
                        topP: topP,
                        maxTokens: maxTokens,
                        canvasData: chatRecord.canvas ?? CanvasData(),
                        selectedURLs: revisionPlan == nil && nativeInteraction == nil ? selectedURLs : [],
                        selectedPromptsContent: revisionPlan.map { $0.user.promptUse?.map(\.content) ?? [] }
                            ?? (nativeInteraction == nil ? selectedPrompts.compactMap { $0.content } : []),
                        systemMessage: useSystemMessage ? "Default" : systemMessage,
                        selectedImageSize: selectedImageSize,
                        imageReversePrompt: imageReversePrompt,
                        agentSDKRequest: originalSDKRequest
                    )

                    // 接受流式数据
                    let presentationBuffer = HanlinChatStreamBuffer { data in
                        guard !isCancelled, ownsProducer() else { turnLease.revoke(); return }
                        #if HANLIN_A2UI_POC
                        let canonical = a2uiPresentation?.hasCanonicalParts(
                            uiRunID: agentCoordinator.runID, rowID: groupBeginMessage.id) == true
                        #else
                        let canonical = false
                        #endif
                        turnProjection.messages = chatTemps
                        turnProjection.consume(data, hasCanonicalParts: canonical)
                        // A detached producer may still own its write lease. Its
                        // stream must never appear in another displayed session.
                        if let voiceEvents, voiceEvents.isLive, !Task.isCancelled,
                           activeAgentRun?.groupID == thisGroupID, admitsCurrentExecutionScene,
                           observedMutationOrigin == originalOrigin, currentMutationOrigin == originalOrigin,
                           sessionBridge == nil || sessionBridge?.expectedActiveSessionID == originalConversationID,
                           turnProjection.completionStatus != "failed" {
                            voiceEvents.update(groupID: thisGroupID,
                                               visibleReply: visibleVoiceText(canonical: canonical) ?? "")
                        }
                        activeAgentRun = agentCoordinator.run
                        #if HANLIN_A2UI_POC
                        a2uiPresentation?.synchronizeTools(agentCoordinator.run, isLive: true)
                        #endif
                        chatTemps = turnProjection.messages
                        operationalState = turnProjection.operationalState
                        operationalDescription = turnProjection.operationalDescription
                    }
                    // Deliver pending text before finalization or an error. A cancelled
                    // or replaced run is rejected by the callback's ownership guard.
                    defer { presentationBuffer.flush(); presentationBuffer.cancel() }
                    for try await data in stream {
                        try Task.checkCancellation()
                        presentationBuffer.append(data)
                    }
                    presentationBuffer.flush()

                    await MainActor.run {
                        guard ownsProducer(), !Task.isCancelled else { turnLease.revoke(); return }
                        isObserving = false
                        isResponding = false
                        respondIndex = 0
                        #if HANLIN_A2UI_POC
                        let canonical = a2uiPresentation?.hasCanonicalParts(
                            uiRunID: agentCoordinator.runID, rowID: groupBeginMessage.id) == true
                        let structured = a2uiPresentation?.hasStructuredContent(
                            uiRunID: agentCoordinator.runID, rowID: groupBeginMessage.id,
                            text: (canonical ? groupBeginMessage : turnProjection.assistantMessage).text ?? "") == true
                        #else
                        let canonical = false
                        let structured = false
                        #endif
                        do {
                            turnProjection.messages = chatTemps
                            try turnProjection.finish(hasCanonicalParts: canonical, hasStructuredContent: structured)
                            if voiceEvents != nil, turnProjection.completionStatus == "completed",
                               agentCoordinator.run.status == .completed, !turnLease.isRevoked {
                                voiceReply = visibleVoiceText(canonical: canonical)
                            }
                            if turnProjection.completionStatus == "completed", outPutFeedBackEnabled { isOutPut.toggle() }
                        } catch {
                            turnProjection.appendPersistenceError(error)
                        }
                        diagnostic = (turnProjection.completionStatus, nil)
                        #if HANLIN_A2UI_POC
                        a2uiPresentation?.synchronizeTools(agentCoordinator.run, isLive: true)
                        #endif
                        chatTemps = turnProjection.messages
                        operationalState = turnProjection.operationalState
                        operationalDescription = turnProjection.operationalDescription
                        activeAgentRun = agentCoordinator.run
                        autoFollowController.runEnded()
                        originalOwner.onApprovalEvent = nil
                        activeAgentCoordinator = nil
                        activeAgentMessage = nil
                        activeTurnProjection = nil
                        if turnProjection.completionStatus == "completed", !turnLease.isRevoked, !Task.isCancelled {
                            // Release the primary model before background metadata, especially LOCAL.
                            turnLease.release()
                            if !originalTemporary { autoGenerateTitleIfNeeded(fallbackModelID: requestModelID) }
                        }
                    }

                } catch {
                    // 响应异常处理
                    await MainActor.run {
                        guard ownsProducer(), !Task.isCancelled else { turnLease.revoke(); return }
                        turnProjection.fail(error)
                        diagnostic = ("failed", error)
                        #if HANLIN_A2UI_POC
                        a2uiPresentation?.synchronizeTools(agentCoordinator.run, isLive: true)
                        #endif
                        chatTemps = turnProjection.messages
                        operationalState = turnProjection.operationalState
                        operationalDescription = turnProjection.operationalDescription
                        activeAgentRun = agentCoordinator.run
                        autoFollowController.runEnded()
                        originalOwner.onApprovalEvent = nil
                        activeAgentCoordinator = nil
                        activeAgentMessage = nil
                        activeTurnProjection = nil
                        isResponding = false
                        respondIndex = 0
                    }
                }
            }
            await consumeOriginalResponse()
            // The original outer task remains retained through its actual inner
            // producer and diagnostics, including a cancelled predecessor.
            await requestAPIManager.retainedAgentProducerTail?.value
            if let diagnostic {
                await requestAPIManager.completeAgentDiagnostics(status: diagnostic.status, error: diagnostic.error)
            } else if Task.isCancelled {
                await requestAPIManager.completeAgentDiagnostics(status: "cancelled")
            }
            do { try turnProjection.requireNoPersistenceFailure() }
            catch {
                voiceReply = nil
                conversationLifetime?.rememberWriteFailure(error)
            }
            if let voiceEvents {
                let current = !Task.isCancelled && !isCancelled && activeAgentRun?.groupID == thisGroupID &&
                    admitsCurrentExecutionScene && observedMutationOrigin == originalOrigin &&
                    currentMutationOrigin == originalOrigin && agentSessionOwner === originalOwner &&
                    (sessionBridge == nil || sessionBridge?.expectedActiveSessionID == originalConversationID)
                let outcome = HanlinConversationTurnOutcome.resolve(persistedReply: voiceReply,
                    status: diagnostic?.status, stillCurrent: current)
                voiceEvents.finish(groupID: thisGroupID, outcome: outcome)
            }
        }
        if let producer { privateChat?.owner.trackRetirement(producer) }
        else { turnLease.revoke() }
    }

    // 打断操作
    private func handleCancellation() {
        agentSessionOwner.cancel()
        
        isFeedBack.toggle()
        isCancelled = true
        
        let cancelledAPIManager = apiManager
        cancelledAPIManager?.cancelCurrentRequest()
        // The terminal boundary captured this same API before cancellation and
        // joins its diagnostics itself. Ordinary Stop keeps its original task.
        if let cancelledAPIManager, conversationLifetime?.isInvalidated != true {
            startOriginalDisplayedTask {
                await cancelledAPIManager.completeAgentDiagnostics(status: "cancelled")
            }
        }
        // Only the original captured turn may persist an interruption. A call
        // without its projection must not capture a fresh transcript writer.
        if let projection = activeTurnProjection {
            agentSessionOwner.onApprovalEvent = nil
            projection.messages = chatTemps
            projection.cancel()
            chatTemps = projection.messages
            activeAgentRun = projection.agentCoordinator.run
            #if HANLIN_A2UI_POC
            a2uiPresentation?.synchronizeTools(projection.agentCoordinator.run, isLive: true)
            #endif
        }
        activeTurnProjection = nil
        activeAgentCoordinator = nil
        autoFollowController.runEnded()
        autoFollowController.cancelPendingScroll()
        activeAgentMessage = nil
        
        isObserving = false
        isResponding = false
        respondIndex = 0
        operationalState = ""
        operationalDescription = ""
        if isRetry {
            isRetry = false
        }
        
        apiManager = nil
        isCancelled = false
    }
    
    // 重新请求
    private func deleteMessages(for message: ChatMessages, originalGroup: [ChatMessages]) {
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene else {
            persistenceFailure = (
                String(localized: "chat_delete_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle), executionSceneUnavailableMessage)
            return
        }
        guard !isResponding, !agentSessionOwner.inlineToolIsRunning else { return }
        let writeScope = HanlinApplicationLegacyWriteAuthority.capture(for: chatRecord, in: context)
        do {
            guard try ChatTurnStateOperations.deleteMessages(
                targetMessage: message, originalGroup: originalGroup, chatTemps: &chatTemps,
                record: chatRecord, context: context, temporary: TemporaryRecord, scope: writeScope
            ) else { return }
            discardUnavailableQuotes()
        } catch {
            persistenceFailure = (
                String(localized: "chat_delete_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle),
                error.localizedDescription
            )
        }
    }

    private func discardUnavailableQuotes() {
        let quotes = composerDraft.quoteSnapshot
        let live = Set(HanlinDraftPersistence.liveQuotes(quotes, in: chatRecord).map(\.id))
        for quote in quotes where !live.contains(quote.id) { composerDraft.removeQuote(id: quote.id) }
    }

    private func selectRevision(_ target: HanlinMessageRevisionTarget) {
        guard ownsCurrentMutationOrigin, admitsCurrentExecutionScene, !isResponding,
              !agentSessionOwner.inlineToolIsRunning else { return }
        do {
            let rows = try HanlinMessageRevisions.select(target, record: chatRecord,
                context: context, temporary: TemporaryRecord)
            allMessages = rows
            loadedMessageCount = rows.count
            chatTemps = rows
            discardUnavailableQuotes()
        } catch {
            inputPreparationError = error.localizedDescription
        }
    }

    private func retryRequest(for message: ChatMessages) {
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene else {
            persistenceFailure = (
                String(localized: "chat_retry_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle), executionSceneUnavailableMessage)
            return
        }
        guard !isResponding, !agentSessionOwner.inlineToolIsRunning else { return }
        // Capture the original writer before changing either persisted rows or
        // the displayed history. A later admission cannot revive this scope.
        let writeScope = HanlinApplicationLegacyWriteAuthority.capture(for: chatRecord, in: context)
        do {
            if chatRecord.revisionArchiveData != nil {
                let edit = try HanlinMessageRevisions.retry(message, record: chatRecord)
                handleMessageSending(ifObservingMode: false, revisionEdit: edit)
                return
            }
            guard try ChatTurnStateOperations.cleanupTurnForRetry(
                targetMessage: message, chatTemps: &chatTemps, record: chatRecord,
                context: context, temporary: TemporaryRecord, scope: writeScope
            ) else { return }
            discardUnavailableQuotes()
        } catch {
            persistenceFailure = (
                String(localized: "chat_retry_failed_title", table: "ConversationPersistence",
                       bundle: HanlinLocalization.bundle),
                error.localizedDescription
            )
            return
        }

        retryMessagesOverride = nil
        isRetry = true
        handleMessageSending(ifObservingMode: isObserving)
        isRetry = false
    }

    /// Catalog imports/reordering update only the cache and its selected index.
    /// They must not reset the draft, attachments, manual modes or current run.
    private func refreshModelCatalog(_ catalog: [AllModels]) {
        guard hasLoadedModelCatalog else { return }
        HanlinModelCatalogSelection.refresh(models: &modelTemp,
            selectedModelIndex: &selectedModelIndex, selectedModelID: chatRecord.selectedModelID,
            from: catalog)
        // Publish after the State writes return. Appending or reordering other
        // rows may leave selectedModelIndex unchanged while the dock is mounted.
        HanlinModelCatalogSelection.refreshMountedEndpoint(in: sessionBridge,
            sessionID: effectiveChatSessionID, registrationToken: composerRegistrationToken,
            catalog: modelTemp,
            isReadyToSend: admitsCurrentExecutionScene && !loadHistoryMessages && !modelTemp.isEmpty)
    }

    private func selectModel(at index: Int) {
        guard ownsCurrentMutationOrigin else { return }
        guard admitsCurrentExecutionScene else {
            modelSelectionError = executionSceneUnavailableMessage
            return
        }
        guard modelTemp.indices.contains(index) else { return }
        do {
            let access = HanlinApplicationModelAccess(context: context)
            let selection = try access.selectModel(modelTemp[index].id, for: chatRecord, temporary: TemporaryRecord)
            modelTemp = try access.orderedModels()
            selectedModelIndex = selection.index
            applyModelSelectionCapabilities(selection.model)
            NotificationCenter.default.post(name: .scrollToModelIndex, object: selection.index)
        } catch {
            modelSelectionError = error.localizedDescription
        }
    }

    /// SDK selections and catalog reordering resolve the original UUID again;
    /// never let a stale integer choose another provider after a deletion.
    private func synchronizeModelSelection() {
        do {
            let access = HanlinApplicationModelAccess(context: context)
            modelTemp = try access.orderedModels()
            guard let selected = try access.selectedModel(for: chatRecord, temporary: TemporaryRecord),
                  let index = modelTemp.firstIndex(where: { $0.id == selected.id }) else {
                selectedModelIndex = -1
                return
            }
            selectedModelIndex = index
            applyModelSelectionCapabilities(selected)
        } catch {
            selectedModelIndex = -1
            modelSelectionError = error.localizedDescription
        }
    }

    private func applyModelSelectionCapabilities(_ model: AllModels) {
        if model.supportsReasoning {
            ifPlanning = false
            thinkingLength = 0
            ifThink = !model.supportReasoningChange
        } else {
            ifThink = false
        }
        ifAudio = model.supportsVoiceGen
    }
    
    /// 生成导出文本，仅保留 role == "user" 和 "assistant" 的消息
    /// - Parameters:
    ///   - format: 导出格式，目前支持 .txt 和 .json
    ///   - includeImages: 针对 JSON 格式，是否包含图片（仅在 .json 格式下生效）
    private func generateExportText(for format: ExportFormat, includeImages: Bool = true) -> String {
        let filteredMessages = chatTemps.filter { $0.role == "user" || $0.role == "assistant" }
        
        switch format {
        case .txt:
            // 文本格式：每条消息输出 "User:" 或 "Assistant:" 后跟文本内容
            var txtContent = ""
            for msg in filteredMessages {
                let roleStr = (msg.role == "user") ? "User" : msg.modelDisplayName ?? "Assistant"
                let textContent = msg.text ?? ""
                txtContent.append("\(roleStr): \(textContent)\n\n")
            }
            return txtContent
            
        case .json:
            if !includeImages {
                // 纯文本 JSON 格式：每条消息导出为 { "role": "user"/"assistant", "content": "文本内容" }
                var arrayOfObjects = [[String: String]]()
                for msg in filteredMessages {
                    let role = (msg.role == "user") ? "user" : "assistant"
                    let text = msg.text ?? ""
                    arrayOfObjects.append(["role": role, "content": text])
                }
                do {
                    let data = try JSONEncoder().encode(arrayOfObjects)
                    return String(data: data, encoding: .utf8) ?? ""
                } catch {
                    print("JSON 编码失败: \(error)")
                    return ""
                }
            } else {
                // 多模态 JSON 格式：生成 OpenAI 兼容格式
                struct ExportMessage: Codable {
                    let role: String
                    let content: [ExportContentItem]
                }
                struct ExportContentItem: Codable {
                    let type: String
                    let text: String?
                    let image_url: ImageURLItem?
                }
                struct ImageURLItem: Codable {
                    let url: String
                }
                
                var exportMessages: [ExportMessage] = []
                for msg in filteredMessages {
                    let role = (msg.role == "user") ? "user" : "assistant"
                    var contentItems: [ExportContentItem] = []
                    
                    // 添加图片项（若有）
                    let images = msg.imageArray
                    if !images.isEmpty {
                        for image in images {
                            if let imageData = image.jpegData(compressionQuality: 0.8) {
                                let base64String = imageData.base64EncodedString()
                                let imageItem = ExportContentItem(
                                    type: "image_url",
                                    text: nil,
                                    image_url: ImageURLItem(url: "data:image/jpeg;base64,\(base64String)")
                                )
                                contentItems.append(imageItem)
                            }
                        }
                    }
                    
                    // 添加文本项（若有）
                    if let text = msg.text, !text.isEmpty {
                        let textItem = ExportContentItem(
                            type: "text",
                            text: text,
                            image_url: nil
                        )
                        contentItems.append(textItem)
                    }
                    
                    let exportMsg = ExportMessage(role: role, content: contentItems)
                    exportMessages.append(exportMsg)
                }
                
                do {
                    let data = try JSONEncoder().encode(exportMessages)
                    return String(data: data, encoding: .utf8) ?? ""
                } catch {
                    print("JSON 编码失败: \(error)")
                    return ""
                }
            }
        }
    }
    
    /// 解析多模态 JSON 格式数据（包括图片）
    private func importMessages(importedMessages: [ExportMessage], request: ChatTurnStateOperations.ImportRequest) throws {
        var imported: [ChatMessages] = []
        for exportMsg in importedMessages {
            var combinedText = ""
            var images: [UIImage] = []
            // 遍历内容项，将文本项合并，并处理图片项
            for item in exportMsg.content {
                if item.type == "text", let text = item.text {
                    combinedText.append(text)
                } else if item.type == "image_url", let urlString = item.image_url?.url {
                    // 检查 base64 格式（例如 "data:image/jpeg;base64,..."）
                    if let base64String = urlString.components(separatedBy: "base64,").last,
                       let imageData = Data(base64Encoded: base64String),
                       let image = UIImage(data: imageData) {
                        images.append(image)
                    }
                }
            }
            let newMessage = ChatMessages(
                role: exportMsg.role, // role 由 JSON 数据提供
                text: combinedText,
                images: images,
                reasoning: "",
                documents: nil,
                modelName: "glm-4v-flash_hanlin",
                modelDisplayName: "Hanlin-GLM4V", // 固定使用 Hanlin-GLM4V
                timestamp: Date(),
                record: nil
            )
            imported.append(newMessage)
        }
        _ = try ChatTurnStateOperations.appendImportedMessages(imported, chatTemps: &chatTemps,
            record: request.record, context: request.context, temporary: request.origin.temporary, scope: request.scope)
    }

    /// 解析纯文本 JSON 格式数据：数组中每个对象为 { "role": "user"/"assistant", "content": "文本内容" }
    private func importSimpleMessages(simpleMessages: [[String: String]], request: ChatTurnStateOperations.ImportRequest) throws {
        var imported: [ChatMessages] = []
        for dict in simpleMessages {
            guard let role = dict["role"], let content = dict["content"] else { continue }
            let newMessage = ChatMessages(
                role: role,
                text: content,
                images: [],
                reasoning: "",
                documents: nil,
                modelName: "glm-4v-flash_hanlin",
                modelDisplayName: "Hanlin-GLM4V",
                timestamp: Date(),
                record: nil
            )
            imported.append(newMessage)
        }
        _ = try ChatTurnStateOperations.appendImportedMessages(imported, chatTemps: &chatTemps,
            record: request.record, context: request.context, temporary: request.origin.temporary, scope: request.scope)
    }
    
}

extension Notification.Name {
    static let scrollToModelIndex = Notification.Name("scrollToModelIndex")
}
