import HanlinLocalization
//
//  ChatViewBottom.swift
//  AI_HLY
//
//  Created by Codex on 3/7/25.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit
import HanlinPresentationKit
import HanlinChatUI
import HanlinPlatformContracts


struct InputTextField: UIViewRepresentable {

    // MARK: – Public API
    @Binding var text: String
    var placeholder: String = String(localized: "Message", bundle: HanlinLocalization.bundle)
    var onPasteImage: ((UIImage) -> Void)?
    var onPasteText: ((String) -> Void)?
    var onPasteFile: ((URL) -> Void)?
    var onSendMessage: (() -> Void)?
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 16

    // 用于检测 @mention，便于整块删除；若也不需要，可连同相关代码一起删
    private static let mentionRegex =
        try! NSRegularExpression(pattern: "@[^\\s]+", options: [])

    // MARK: – 内部 UITextField
    final class InnerTextField: UITextField {

        var onPasteText: ((String) -> Void)?
        var onPasteImage: ((UIImage) -> Void)?
        var onPasteFile: ((URL) -> Void)?

        override func paste(_ sender: Any?) {
            let pasteboard = UIPasteboard.general
            
            // 图片优先
            if let img = pasteboard.image {
                onPasteImage?(img)
                return
            }
            
            // 粘贴文件 URL
            if let fileURL = pasteboard.url {
                onPasteFile?(fileURL)
                return
            }
            
            if pasteboard.hasStrings {
                super.paste(sender)
                return
            }
            
            // 粘贴文件
            let extMapping: [String: String] = [
                UTType.pdf.identifier: "pdf",
                UTType.commaSeparatedText.identifier: "csv",
                UTType.pythonScript.identifier: "py",
                UTType.plainText.identifier: "txt",
                UTType.json.identifier: "json",
                UTType.log.identifier: "log",
                UTType.html.identifier: "html",
                UTType(filenameExtension: "docx")?.identifier ?? "org.openxmlformats.wordprocessingml.document": "docx",
                UTType(filenameExtension: "xlsx")?.identifier ?? "org.openxmlformats.spreadsheetml.sheet": "xlsx",
                UTType(filenameExtension: "pptx")?.identifier ?? "org.openxmlformats.presentationml.presentation": "pptx",
                UTType(filenameExtension: "md")?.identifier ?? "net.daringfireball.markdown": "md"
            ]
            
            for item in pasteboard.items {
                for (uti, value) in item {
                    guard let data = value as? Data,
                          let ext = extMapping[uti] else { continue }
                    
                    let tmpURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("\(UUID().uuidString).\(ext)")
                    do {
                        try data.write(to: tmpURL)
                        DispatchQueue.main.async {
                            self.onPasteFile?(tmpURL)
                        }
                    } catch {
                        print("写入临时文件失败：\(error)")
                    }
                    return
                }
            }
            
            // 回退到默认粘贴
            super.paste(sender)
        }

        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            if action == #selector(paste(_:)) {
                return true
            }
            return super.canPerformAction(action, withSender: sender)
        }

        override var intrinsicContentSize: CGSize {
            let s = super.intrinsicContentSize
            return .init(width: UIView.noIntrinsicMetric,
                         height: max(40, s.height))
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            returnKeyType = .send
        }

        required init?(coder: NSCoder) {
            fatalError("InputTextField 不支持 XIB/Storyboard")
        }
    }

    // MARK: – Coordinator
    final class Coordinator: NSObject, UITextFieldDelegate {

        let parent: InputTextField
        var lastSynced = ""

        init(parent: InputTextField) { self.parent = parent }

        // 删除时整块移除 @xxx
        func textField(_ tf: UITextField,
                       shouldChangeCharactersIn range: NSRange,
                       replacementString str: String) -> Bool {

            guard str.isEmpty else { return true }     // 仅处理删除

            let raw = tf.text ?? ""
            let ns  = raw as NSString
            if let m = Self.matchContaining(index: range.location, in: raw) {
                tf.text      = ns.replacingCharacters(in: m.range, with: "")
                parent.text  = tf.text ?? ""
                lastSynced   = parent.text
                // 让系统自行维护光标，不做额外处理
                return false
            }
            return true
        }

        // 普通输入同步到 @Binding
        func textFieldDidChangeSelection(_ tf: UITextField) {
            guard tf.markedTextRange == nil else { return } // 拼音阶段忽略
            let cur = tf.text ?? ""
            if cur != lastSynced {
                DispatchQueue.main.async {
                    self.parent.text = cur
                    self.lastSynced = cur
                }
            }
        }

        func textFieldShouldReturn(_ tf: UITextField) -> Bool {
            parent.onSendMessage?()
            return true
        }

        // MARK: – Utils
        private static func matchContaining(index: Int,
                                            in text: String) -> NSTextCheckingResult? {
            let ns   = text as NSString
            let full = NSRange(location: 0, length: ns.length)
            return InputTextField.mentionRegex
                .matches(in: text, options: [], range: full)
                .first { NSLocationInRange(index, $0.range) }
        }
    }

    // MARK: – UIViewRepresentable
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> InnerTextField {
        let tf = InnerTextField()
        tf.delegate        = context.coordinator
        tf.onPasteImage    = onPasteImage
        tf.onPasteFile     = onPasteFile
        tf.placeholder     = placeholder
        tf.font            = .systemFont(ofSize: fontSize)
        tf.borderStyle     = .none
        tf.setContentHuggingPriority(.required, for: .horizontal)
        tf.setContentCompressionResistancePriority(.required, for: .horizontal)
        return tf
    }

    func updateUIView(_ uiView: InnerTextField, context: Context) {
        // 拼音候选阶段不更新
        guard uiView.markedTextRange == nil else {
            uiView.placeholder = placeholder
            return
        }

        // 外部 Binding 更新：仅简单同步，不再做光标位置计算
        if uiView.text != text {
            uiView.text = text
            context.coordinator.lastSynced = text
        }
        uiView.placeholder = placeholder
    }
}


/// Retain the actual Canvas origin while native sheet presentation can temporarily
/// unmount the conversation endpoint or change the model-list indices.
struct HanlinCanvasPresentation: Identifiable {
    let id = UUID()
    let record: ChatRecords
    let model: AllModels

    init?(record: ChatRecords, models: [AllModels], selectedModelIndex: Int) {
        guard record.canvas?.content.isEmpty == false,
              models.indices.contains(selectedModelIndex) else { return nil }
        self.record = record
        self.model = models[selectedModelIndex]
    }
}

/// The original control is shared by the transcript overlay and the canvas row.
/// Its host must contain its hit region; drawing above a sibling composer with a
/// negative offset can leave a visible, accessible button outside that host.
struct HanlinFollowLatestButton: View {
    let isTemporaryRecord: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 16
    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) {
            visualLabel
        }
        .buttonStyle(.plain)
        .frame(width: 36, height: 36)
        .contentShape(.interaction, Circle())
        .accessibilityLabel(Text(String(localized: HanlinLocalization.resource(
            "Scroll to latest message", locale: locale))))
        .accessibilityIdentifier("hanlin-chat-follow-latest")
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var visualLabel: some View {
        Image(systemName: "arrow.down")
            .font(HanlinTypography.fixed(size: fontSize, weight: .medium))
            .foregroundColor(isTemporaryRecord ? .primary : .hanlinHLBluefont)
            .frame(width: 36, height: 36)
            .clipShape(Circle())
            .background(
                GlassView(style: .systemUltraThinMaterial)
                    .clipShape(Circle())
                    .shadow(color: isTemporaryRecord ? .primary : .hanlinHLBlue, radius: 1)
            )
            .contentShape(Circle())
    }
}

private struct HanlinComposerFilePreview: Identifiable {
    let id = UUID()
    let file: URL
}

/// Gives the model button the available width while keeping the action targets together.
private struct AccessibilityComposerControlLayout: Layout {
    let modelRowHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = HanlinMorphStyle.inputControlHitSize
        let actionsWidth = CGFloat(max(0, subviews.count - 1)) * (height + HanlinMorphStyle.inputControlsSpacing)
        let modelWidth = subviews.first?.sizeThatFits(.unspecified).width ?? 0
        return CGSize(width: proposal.width ?? max(actionsWidth, modelWidth), height: modelRowHeight + height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let model = subviews.first else { return }
        let modelSize = model.sizeThatFits(.init(width: bounds.width, height: modelRowHeight))
        let modelWidth = min(bounds.width, modelSize.width)
        model.place(at: CGPoint(x: bounds.minX + modelWidth / 2, y: bounds.minY + modelRowHeight / 2),
                    anchor: .center, proposal: .init(width: modelWidth, height: modelRowHeight))

        let actions = subviews.dropFirst()
        let budget = HanlinMorphGeometry.controlRowBudget(width: bounds.width, fixedControlCount: actions.count,
                                                          spacing: HanlinMorphStyle.inputControlsSpacing)
        let height = HanlinMorphStyle.inputControlHitSize
        for (index, action) in actions.enumerated() {
            let x = bounds.maxX - CGFloat(actions.count - index - 1) * (budget.controlWidth + budget.spacing)
                - budget.controlWidth / 2
            action.place(at: CGPoint(x: x, y: bounds.minY + modelRowHeight + height / 2),
                         anchor: .center, proposal: .init(width: budget.controlWidth, height: height))
        }
    }
}

struct ChatViewBottom: View {
    var chatRecord: ChatRecords
    let modelTemp: [AllModels]
    let TemporaryRecord: Bool
    let respondIndex: Int
    let onSelectModel: (Int) -> Void
    let onSendUser: () -> Void
    var onVoiceSend: (@MainActor (String, HanlinConversationTurnEvents) -> Void)? = nil
    var onVoiceCancel: (@MainActor (UUID) -> Void)? = nil
    struct LiveAdmission {
        let sessionID: UUID
        let modelID: UUID
        let record: ChatRecords
        let receipt: HanlinHomeLiveReceipt
    }

    var onRequestHomeLive: (@MainActor () -> LiveAdmission?)? = nil
    var liveRegistration: UUID? = nil
    var validateLiveEndpoint: (@MainActor () throws -> Bool)? = nil
    let onSendObserve: () -> Void
    let onCancel: () -> Void

    @Binding var selectedModelIndex: Int
    @Binding var showScrollToBottomButton: Bool
    @Binding var needScrollToBottomButton: Bool
    @Binding var isMultiSelectMode: Bool
    @Binding var selectedMessageIDs: Set<UUID>
    @Binding var chatTemps: [ChatMessages]

    @Binding var showTemperatureSlider: Bool
    @Binding var temperature: Double
    @Binding var showTopPSlider: Bool
    @Binding var topP: Double
    @Binding var showMaxTokensSlider: Bool
    @Binding var maxTokens: Int
    @Binding var showMaxMessagesNumSlider: Bool
    @Binding var maxMessagesNum: Int

    @Binding var message: String
    @Binding var selectedImages: [UIImage]
    @Binding var selectedDocumentURLs: [URL]
    @Binding var selectedURLs: [String]
    @Binding var selectedPrompts: [PromptRepo]
    @Binding var showPhotoSourceOptions: Bool

    @Binding var showModelSuggestions: Bool
    @Binding var filteredModels: [AllModels]

    @Binding var isResponding: Bool
    @Binding var isFeedBack: Bool

    @Binding var ifKnowledge: Bool
    @Binding var ifSearch: Bool
    @Binding var ifToolUse: Bool
    @Binding var ifThink: Bool
    @Binding var ifAudio: Bool
    @Binding var ifPlanning: Bool
    @Binding var thinkingLength: Int

    @Binding var showKnowledgeAlert: Bool
    @Binding var knowledgeAlertMessage: String
    @Binding var showSearchAlert: Bool

    @Binding var selectedImageSize: String
    @Binding var imageReversePrompt: String

    var isInputActive: FocusState<Bool>.Binding
    var dockContextKey: String? = nil
    /// Both workspace hosts supply their current, keyboard-adjusted viewport.
    var availableWorkspaceSize: CGSize = .zero
    /// A retained compact workspace yields accessibility to its visible history.
    var isWorkspaceObscured: Bool = false
    var onNativeEditorLifecycle: ((UITextView, NativeMultilineTextEditor.LifecycleEvent) -> Void)? = nil
    var onModelPopoverPresentationChange: (@MainActor (UUID, Bool) -> Void)? = nil
    /// Synchronous read from the same owner written by the message Binding.
    var readCurrentMessageState: (() -> NativeMultilineTextEditor.TextState?)? = nil
    var validatePolishOwner: (() throws -> Void)? = nil
    /// The same draft consumed by send; choosing a capability never changes catalog settings.
    var capabilityDraft: HanlinComposerDraft? = nil
    var composerCapabilities: [HanlinComposerCapabilityDescriptor] = []

    @Environment(\.hanlinHostSurface) private var hostSurface
    @Environment(\.hanlinOriginalThinkingOverlayController) private var thinkingOverlay
    @Environment(\.hanlinOriginalThinkingControlEnabled) private var quickThinkingEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.locale) private var thinkingLocale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var accessibleModelLineHeight: CGFloat = 16
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hanlinCapabilityCustomPanelProvider) private var capabilityCustomPanels
    @Query(sort: [SortDescriptor(\PromptRepo.position, order: .forward)]) private var promptTemps: [PromptRepo]
    @Query private var userInfos: [UserInfo]

    @State private var isViewLoaded = false
    @State private var canvasPresentation: HanlinCanvasPresentation?
    @State private var toolsManagementDestination: HanlinToolsManagementDestination?
    @State private var inputExpanded = false
    @State private var polishRequest: HanlinPolish.Request?
    @State private var showModelMenuSheet = false
    @State private var voiceExpanded = false
    @State private var liveSessionID: UUID?
    @State private var liveVoiceOwner: HanlinLivePresentation?
    @State private var pendingLive: LiveAdmission?
    @State private var presentedHomeLive: LiveAdmission?
    @State private var homePermissionDenied = false
    @Environment(\.openURL) private var liveOpenURL
    @State private var pendingRegistration: UUID?
    @Environment(\.scenePhase) private var liveScenePhase
    @Query private var liveProviders: [APIKeys]
    @State private var liveUnavailable = false
    @State private var showImagePicker = false
    @State private var showCameraPicker = false
    @State private var showDocumentPicker = false
    @State private var documentPreview: HanlinComposerFilePreview?
    @State private var showShareInbox = false
    @State private var miniAppsLaunchSession = NativeAppsLaunchSession()
    @State private var promptEditor = HanlinPromptEditorAnchor()
    @State private var editingCapabilityID: UUID?
    @State private var capabilityQuery: HanlinComposerCapabilityQuery?
    @State private var capabilitySelectionRequest: NativeMultilineTextEditor.SelectionRequest?
    @State private var capabilityFocusReturn: (contextKey: String, selection: NativeMultilineTextEditor.SelectionRequest)?
    @State private var shareDraftContext: String?
    @State private var isSourceOptionsVisible = false
    @State private var debounceWorkItem: DispatchWorkItem?
    @State private var selectedViewImage: UIImage?
    @State private var isImageViewerPresented: Bool = false
    @State private var isSelect = false
    @State private var textEditorHeight: CGFloat = HanlinMorphStyle.editorMinimumHeight
    @State private var compactEditorHeight: CGFloat = HanlinMorphStyle.editorMinimumHeight
    @State private var measuredAttachmentPreviewHeight: CGFloat = 0
    @State private var measuredMorphToolbarHeight: CGFloat = 44
    @State private var popupCoordinator = HanlinComposerPopupCoordinator()
    @State private var selectedMCPCountForChat: Int = 0
    @State private var capabilityMCPProvider = MCPRuntimeProvider.shared
    @State private var activeMCPCountContext: MCPCountContext?
    @State private var toolCatalogReady = false
    @State private var capabilityUpdateError: String?
    @State private var showEmbeddingSettingSheet: Bool = false
    @State private var isEmbeddingModelError: Bool = false
    @State private var sessionFallbackChatID = UUID()

    @State private var attachmentFailure: String?

    private func privateAttachmentOwner() throws -> HanlinTemporaryConversationOwner {
        guard TemporaryRecord, !isResponding, let id = chatRecord.id,
              let application = HanlinApplicationContextRegistry.context(for: context.container),
              let owner = try? application.temporaryConversationOwner(id),
              owner.record === chatRecord, owner.context === context else { throw CancellationError() }
        return owner
    }

    private var pickedDocuments: Binding<[URL]> {
        guard TemporaryRecord else { return $selectedDocumentURLs }
        return Binding(get: { selectedDocumentURLs }, set: { urls in
            do { selectedDocumentURLs = try privateAttachmentOwner().stageDocuments(urls) }
            catch { attachmentFailure = error.localizedDescription }
        })
    }

    private func pasteDocument(_ url: URL) {
        guard TemporaryRecord, url.isFileURL else { selectedDocumentURLs.append(url); return }
        do {
            let files = try privateAttachmentOwner().stageDocuments([url])
            selectedDocumentURLs.append(contentsOf: files)
        } catch { attachmentFailure = error.localizedDescription }
    }

    private func pasteDocumentData(_ data: Data, _ suffix: String) {
        do {
            let file = try privateAttachmentOwner().stagePaste(data, extension: suffix)
            selectedDocumentURLs.append(file)
        } catch { attachmentFailure = error.localizedDescription }
    }

    private var effectiveDockContextKey: String {
        dockContextKey ?? chatRecord.id?.uuidString ?? sessionFallbackChatID.uuidString
    }

    private var effectiveMCPChatID: UUID {
        chatRecord.id ?? sessionFallbackChatID
    }

    private typealias MCPCountContext = HanlinComposerRefreshContext

    private var mcpCountContext: MCPCountContext {
        MCPCountContext(chatID: effectiveMCPChatID, temporary: TemporaryRecord,
            selectionRevision: capabilityMCPProvider.selectionRevision(chatID: effectiveMCPChatID, temporary: TemporaryRecord),
            globallyEnabled: capabilityMCPProvider.configuration.isEnabled,
            serverStates: capabilityMCPProvider.servers.map { "\($0.id.uuidString):\($0.isGloballyEnabled):\($0.isEnabledForNewChats)" })
    }

    static func shouldEnableSend(
        message: String,
        selectedImagesCount: Int,
        selectedDocumentsCount: Int,
        selectedPromptsCount: Int,
        selectedCapabilitiesCount: Int = 0,
        isResponding: Bool = false
    ) -> Bool {
        guard !isResponding else { return false }
        let hasText = !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasText || selectedImagesCount > 0 || selectedDocumentsCount > 0 || selectedPromptsCount > 0 || selectedCapabilitiesCount > 0
    }

    @ScaledMetric(relativeTo: .body) var size_16: CGFloat = 16
    @ScaledMetric(relativeTo: .body) var size_20: CGFloat = 20
    @ScaledMetric(relativeTo: .body) var size_32: CGFloat = 32
    @ScaledMetric(relativeTo: .body) var size_30: CGFloat = 30
    @ScaledMetric(relativeTo: .body) var size_40: CGFloat = 40
    @ScaledMetric(relativeTo: .body) var size_44: CGFloat = 44
    // A preview opens at full size. Scaling these non-text tiles with the
    // body font can leave less than one row for the accessible tool list.
    private let imagePreviewSide: CGFloat = 80

    let buttonHeight: CGFloat = 36

    var body: some View {
        composerSurface
    }

    private var composerSurface: some View {
        VStack {
            // Canvas is persistent content. A transient follow-latest button
            // must not change the measured composer height or transcript range.
            if chatRecord.canvas?.content.isEmpty == false && !isMultiSelectMode
            {
                HStack(spacing: 12) {
                    Spacer()

                    if chatRecord.canvas?.content.isEmpty == false {
                        Button(action: {
                            canvasPresentation = HanlinCanvasPresentation(record: chatRecord,
                                models: modelTemp, selectedModelIndex: selectedModelIndex)
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "pencil.and.outline")
                                    .font(HanlinTypography.fixed(size: size_16, weight: .medium))
                                Text("画布 \(chatRecord.canvas?.title ?? "")", bundle: HanlinLocalization.bundle)
                                    .font(HanlinTypography.fixed(size: size_16, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                            .frame(height: buttonHeight)
                            .padding(.horizontal, 10)
                            .clipShape(Capsule())
                            .background(
                                GlassView(style: .systemUltraThinMaterial)
                                    .clipShape(Capsule())
                                    .shadow(color: TemporaryRecord ? .primary : .hanlinHLBlue, radius: 1)
                            )
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(
                            .spring(response: 0.5, dampingFraction: 0.7),
                            value: chatRecord.canvas?.content.isEmpty == false
                        )
                        .accessibilityIdentifier("hanlin-canvas-open")
                        .disabled(!modelTemp.indices.contains(selectedModelIndex))
                    }

                    if showScrollToBottomButton { followLatestButton }
                }
                .offset(y: isViewLoaded ? 0 : 60) // 初次进入时滑入
                .opacity(isViewLoaded ? 1 : 0)    // 初次进入时淡入
                .animation(.spring(response: 0.5, dampingFraction: 0.7, blendDuration: 0.4), value: isViewLoaded)
                .padding(.horizontal, 15)
            }

            // 多选模式工具栏 + 底部输入面板
            buildMultiSelectAndInputControls()
        }
        // Morph can remove its measured pages during a viewport change.
        .sheet(item: $toolsManagementDestination) { destination in
            HanlinToolsManagementSheet(destination: destination)
        }
        .sheet(item: $canvasPresentation) { presentation in
            AICanvasView(
                canvas: Binding(
                    get: { presentation.record.canvas ?? CanvasData() },
                    set: {
                        presentation.record.canvas = $0
                        try? context.save()
                    }
                ),
                model: presentation.model
            )
        }
        .sheet(item: $polishRequest) { request in
            PolishView(initialText: request.input) { replacement in
                try validatePolishOwner?()
                guard polishRequest?.id == request.id, !isResponding, !isWorkspaceObscured,
                      let current = readCurrentMessageState?(),
                      current.text.utf8.elementsEqual(request.text.utf8),
                      let edit = request.edit(replacement, context: effectiveDockContextKey,
                          owner: current.ownerID, revision: current.revision) else {
                    throw HanlinComposerInputCommitError.replaced
                }
                polishRequest = nil
                message = edit.text
                capabilitySelectionRequest = .init(text: edit.text, range: edit.selection, ownerID: current.ownerID)
            }
        }
        .onChange(of: liveRegistration) { _, registration in
            if let owner = liveVoiceOwner, owner.placement.registration != registration {
                voiceExpanded = false
            }
            resolvePendingLive()
        }
        .onChange(of: voiceExpanded) { _, active in
            guard !active, liveVoiceOwner != nil else { return }
            abandonPresentedHomeLive()
            liveVoiceOwner = nil
            liveSessionID = nil
            if homePermissionDenied { liveUnavailable = true }
        }
        .onChange(of: readyLiveID) { _, _ in resolvePendingLive() }
        .onChange(of: canEnterLive) { _, _ in resolvePendingLive() }
        .onChange(of: liveScenePhase) { _, phase in
            if phase != .active { cancelPendingLive() }
            // The system permission prompt itself can make the scene inactive.
            if phase == .background { abandonPresentedHomeLive() }
        }
        .onDisappear {
            cancelPendingLive()
            abandonPresentedHomeLive()
        }
        .task(id: pendingLive?.sessionID) {
            guard let id = pendingLive?.sessionID else { return }
            resolvePendingLive()
            // A missing mount must terminate. Time is never evidence of readiness.
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard pendingLive?.sessionID == id else { return }
            resolvePendingLive(cancelled: true)
        }
        .alert(String(localized: "Live unavailable", table: "ComposerLive", bundle: HanlinLocalization.bundle),
               isPresented: $liveUnavailable) {
            if homePermissionDenied {
                Button(String(localized: "Settings", bundle: HanlinLocalization.bundle)) {
                    homePermissionDenied = false
                    if let url = URL(string: UIApplication.openSettingsURLString) { liveOpenURL(url) }
                }
            }
            Button(String(localized: "OK", bundle: HanlinLocalization.bundle), role: .cancel) {
                homePermissionDenied = false
            }
        }
        .background {
            if voiceExpanded, let owner = liveVoiceOwner,
               owner.placement.registration == liveRegistration,
               owner.placement.session.uuidString == effectiveDockContextKey {
                voiceContent(owner)
                    .id(ObjectIdentifier(owner))
            }
        }
        .sheet(isPresented: Binding(
            get: { voiceExpanded && liveVoiceOwner == nil },
            set: { if liveVoiceOwner == nil { voiceExpanded = $0 } }
        )) {
            voiceContent(nil)
                .id(effectiveDockContextKey)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCameraPicker) {
            ImagePicker(selectedImages: $selectedImages, sourceType: .camera, maxImageNumber: 5)
                .background(.black)
        }
        .sheet(isPresented: $showImagePicker) {
            ImagePicker(selectedImages: $selectedImages, sourceType: .photoLibrary, maxImageNumber: 5)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showDocumentPicker) {
            DocumentPicker(selectedDocumentURLs: pickedDocuments, asCopy: !TemporaryRecord)
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $documentPreview) { preview in
            HanlinFileQuickLook(file: preview.file,
                closeLabel: String(localized: "Close", bundle: HanlinLocalization.bundle))
        }
        .onChange(of: selectedDocumentURLs) { _, documents in
            if let preview = documentPreview, !documents.contains(preview.file) {
                documentPreview = nil
            }
        }
        .alert(Text("App Error", tableName: "NavonHost"), isPresented: Binding(
            get: { attachmentFailure != nil }, set: { if !$0 { attachmentFailure = nil } })) {
            Button(hanlin: "OK") { attachmentFailure = nil }
        } message: { Text(attachmentFailure ?? "") }
        .sheet(isPresented: $showShareInbox) {
            NavigationStack {
                ChavrusaShareInboxView(platform: .shared, useInChat: { batchID in
                    guard let originalContext = shareDraftContext,
                          originalContext == effectiveDockContextKey, showShareInbox, !isResponding else {
                        throw CancellationError()
                    }
                    let owner = TemporaryRecord ? try privateAttachmentOwner() : nil
                    let slots = 5 - selectedDocumentURLs.count
                    let prepared: HanlinSharedDraft
                    if let owner {
                        prepared = try await owner.preparePrivateDraft(batchID: batchID, availableFileSlots: slots)
                    } else {
                        prepared = try await ChavrusaShareInbox.shared.prepareDraft(
                            batchID: batchID, availableFileSlots: slots)
                    }
                    do {
                        try Task.checkCancellation()
                        guard showShareInbox, originalContext == effectiveDockContextKey, !isResponding else {
                            throw CancellationError()
                        }
                        if let owner {
                            guard try privateAttachmentOwner() === owner else { throw CancellationError() }
                        }
                        guard selectedDocumentURLs.count + prepared.files.count <= 5 else {
                            throw ChavrusaShareDraftError.fileLimit
                        }
                        if !prepared.text.isEmpty {
                            message = message.isEmpty ? prepared.text : message + "\n\n" + prepared.text
                        }
                        selectedDocumentURLs.append(contentsOf: prepared.files)
                        showShareInbox = false
                        shareDraftContext = nil
                    } catch {
                        await ChavrusaShareInbox.shared.discardPreparedDraft(prepared)
                        throw error
                    }
                })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(hanlin: "Cancel") { showShareInbox = false; shareDraftContext = nil }
                            .accessibilityIdentifier("hanlin-share-inbox-cancel")
                    }
                }
            }
        }
        .sheet(isPresented: $showEmbeddingSettingSheet) {
            NavigationStack {
                SelectEmbeddingModelView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button(hanlin: "完成") {
                                showEmbeddingSettingSheet = false
                            }
                        }
                    }
            }
        }
        .alert(Text("知识背包错误", bundle: HanlinLocalization.bundle), isPresented: $showKnowledgeAlert) {
            if isEmbeddingModelError {
                Button(hanlin: "前往设置") {
                    showEmbeddingSettingSheet = true
                }
            }
            Button(hanlin: "取消", role: .cancel) { }
        } message: {
            Text(knowledgeAlertMessage)
        }
        .alert(Text("未启用搜索引擎", bundle: HanlinLocalization.bundle), isPresented: $showSearchAlert) {
            Button(hanlin: "确定", role: .cancel) { }
        } message: {
            Text("当前未启用任何搜索引擎，请前往 设置-工具-搜索设置 中开启。", bundle: HanlinLocalization.bundle)
        }
        .onAppear {
            syncDockGeometryAndContext()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { // **延迟 0.3 秒触发动画**
                withAnimation {
                    isViewLoaded = true
                }
            }
        }
        .onChange(of: effectiveDockContextKey) { _, newKey in
            polishRequest = nil
            documentPreview = nil
            showShareInbox = false
            shareDraftContext = nil
            toolsManagementDestination = nil
            editingCapabilityID = nil
            capabilityQuery = nil
            capabilitySelectionRequest = nil
            capabilityFocusReturn = nil
            showModelSuggestions = false
            filteredModels = []
            if pendingLive?.sessionID.uuidString != newKey { cancelPendingLive() }
            else { resolvePendingLive() }
            if liveSessionID?.uuidString != newKey {
                abandonPresentedHomeLive()
                voiceExpanded = false
            }
            inputExpanded = false
            popupCoordinator.dockState.handleContextKeyChange(newKey)
            popupCoordinator.closeAll()
        }
        .onChange(of: capabilityDraft?.snapshot.ownerID) { _, _ in
            polishRequest = nil
            editingCapabilityID = nil
            capabilityQuery = nil
            capabilitySelectionRequest = nil
            capabilityFocusReturn = nil
            showModelSuggestions = false
            filteredModels = []
        }
        .onChange(of: availableWorkspaceSize) { _, newSize in
            if newSize.height > 160 {
                popupCoordinator.dockState.availableHeight = newSize.height
            }
            if newSize.width > 120 && newSize.height > 120 {
                popupCoordinator.measuredContainerSize = newSize
            }
        }
        .onChange(of: textEditorHeight) { _, newHeight in
            guard newHeight.isFinite, newHeight > 1 else { return }
            popupCoordinator.dockState.measuredInputHeight = newHeight
            if !inputExpanded, abs(compactEditorHeight - newHeight) > 1 { compactEditorHeight = newHeight }
        }
        .onChange(of: attachmentOverheadHeightEstimate) { _, newOverhead in
            if newOverhead == 0 { measuredAttachmentPreviewHeight = 0 }
            popupCoordinator.dockState.attachmentOverheadHeight = max(measuredAttachmentPreviewHeight, newOverhead)
        }
        .onDisappear {
            debounceWorkItem?.cancel()
            cancelCapabilityFocusReturn()
        }
        .onChange(of: isInputActive.wrappedValue) { previousFocus, focused in
            #if DEBUG || HANLIN_TESTING
            if ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" {
                print("HANLIN_COMPOSER_HOST_FOCUS event=binding-change before=\(previousFocus) after=\(focused)")
            }
            #endif
            popupCoordinator.dockState.handleInputFocusChange(focused, preserveExpandedDrawer: true)
        }
        .onChange(of: isMultiSelectMode) {
            isViewLoaded = !isMultiSelectMode
        }
        .onChange(of: showPhotoSourceOptions) { _, newValue in
            if newValue && popupCoordinator.activePopup != .general {
                popupCoordinator.open(.general, isInputCurrentlyFocused: isInputActive.wrappedValue)
            } else if !newValue && popupCoordinator.activePopup == .general {
                popupCoordinator.close(.general)
            }
            isSourceOptionsVisible = newValue
        }
        .onChange(of: popupCoordinator.activePopup) { _, newPopup in
            let isGeneral = (newPopup == .general)
            if showPhotoSourceOptions != isGeneral {
                showPhotoSourceOptions = isGeneral
            }
            isSourceOptionsVisible = isGeneral
            // Keep the model button anchored while its popover zooms. Resigning
            // the editor here also animates the keyboard and moves that source.
            if newPopup == .model { thinkingOverlay?.dismiss(reduceMotion: reduceMotion) }
            if newPopup == .general || newPopup == .tools {
                isInputActive.wrappedValue = false
            }
        }
        .task(id: mcpCountContext) {
            let request = mcpCountContext
            if activeMCPCountContext?.chatID != request.chatID || activeMCPCountContext?.temporary != request.temporary {
                selectedMCPCountForChat = 0
                capabilityUpdateError = nil
            }
            activeMCPCountContext = request
            NativeToolCatalog.shared.ensureBuiltinsRegistered()
            toolCatalogReady = true
            await refreshSelectedMCPCount(request)
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ComposerHeightPreferenceKey.self, value: proxy.size.height)
            }
        )
    }

    private var followLatestButton: some View {
        HanlinFollowLatestButton(isTemporaryRecord: TemporaryRecord) {
            needScrollToBottomButton.toggle()
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showScrollToBottomButton)
    }

    /// 底部动画触发状态集合
    private struct BottomAnimationState: Equatable {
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

    private var bottomAnimationState: BottomAnimationState {
        let model = modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex] : nil

        return BottomAnimationState(
            lastID: chatTemps.last?.id,
            ifSearch: ifSearch,
            ifKnowledge: ifKnowledge,
            selectedURLsIsEmpty: selectedURLs.isEmpty,
            selectedPromptsCount: selectedPrompts.count,
            selectedImagesIsEmpty: selectedImages.isEmpty,
            selectedDocumentString: selectedDocumentURLs.isEmpty,
            showPhotoSourceOptions: showPhotoSourceOptions,
            isInputActive: isInputActive.wrappedValue,
            showModelSuggestions: showModelSuggestions,
            showVisualSuggestion: model.map { !$0.supportsMultimodal && $0.company != "LOCAL" } ?? false,
            showImageSize: model?.supportsImageGen == true
        )
    }

    // MARK: - 多选模式工具栏 + 底部控制面板
    private func buildMultiSelectAndInputControls() -> some View {
        ZStack(alignment: .bottom) {
            if isMultiSelectMode {
                HStack {
                    Button(action: {
                        // 遍历 selectedMessageIDs 删除对应消息
                        for id in selectedMessageIDs {
                            if let index = chatTemps.firstIndex(where: { $0.id == id }) {
                                let msg = chatTemps[index]
                                context.delete(msg)
                                chatTemps.remove(at: index)
                            }
                        }
                        do {
                            try context.save()
                        } catch {
                            print("删除多选消息失败: \(error)")
                        }
                        // 清空选中记录并退出多选模式
                        selectedMessageIDs.removeAll()
                        isMultiSelectMode = false
                        isViewLoaded = true
                    }) {
                        Image(systemName: "trash.circle.fill")
                            .resizable()
                            .frame(width: size_40, height: size_40)
                            .foregroundColor(selectedMessageIDs.isEmpty ? .gray : .hanlinHLRed)
                            .cornerRadius(20)
                    }
                    .disabled(selectedMessageIDs.isEmpty)

                    Spacer()

                    Button(action: {
                        isMultiSelectMode = false
                        isViewLoaded = true
                    }) {
                        Image(systemName: "checkmark.circle.fill")
                            .resizable()
                            .frame(width: size_40, height: size_40)
                            .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                            .cornerRadius(20)
                    }
                }
                .padding(12)
                .background(
                    GlassView(style: .systemUltraThinMaterial) // 毛玻璃背景
                        .clipShape(RoundedRectangle(cornerRadius: 26))
                        .shadow(color: TemporaryRecord ? .primary : .hanlinHLBlue, radius: 1)
                )
                .padding(.vertical, 3)
                .padding(.horizontal, 15)
                .transition(.offset(y: 60).combined(with: .opacity)
                    .animation(.spring(response: 0.5, dampingFraction: 0.7, blendDuration: 0.4)))
            }

            VStack(spacing: 0) {
                VStack {
                    if showTemperatureSlider {
                        TemperaturePicker(value: $temperature)
                            .accessibilityIdentifier("hanlin-temperature-overlay")
                            .onChange(of: temperature) {
                                chatRecord.temperature = temperature
                                do {
                                    try context.save()
                                } catch {
                                    print("保存 temperature 失败：\(error.localizedDescription)")
                                }
                            }
                    }
                    if showTopPSlider {
                        TopPPicker(value: $topP)
                            .onChange(of: topP) {
                                chatRecord.topP = topP
                                do {
                                    try context.save()
                                } catch {
                                    print("保存 temperature 失败：\(error.localizedDescription)")
                                }
                            }
                    }
                    if showMaxTokensSlider {
                        MaxTokensPicker(value: $maxTokens)
                            .onChange(of: maxTokens) {
                                chatRecord.maxTokens = maxTokens
                                do {
                                    try context.save()
                                } catch {
                                    print("保存 maxTokens 失败：\(error.localizedDescription)")
                                }
                            }
                    }
                    if showMaxMessagesNumSlider {
                        MaxMessagesNumPicker(value: $maxMessagesNum)
                            .onChange(of: maxMessagesNum) {
                                chatRecord.maxMessagesNum = maxMessagesNum
                                do {
                                    try context.save()
                                } catch {
                                    print("保存 maxMessagesNum 失败：\(error.localizedDescription)")
                                }
                            }
                    }
                }
                .padding(.horizontal, 15)
                .transition(.move(edge: .top))

                morphComposer
                    .opacity(isMultiSelectMode ? 0 : 1)
                    .allowsHitTesting(!isMultiSelectMode)
                    .accessibilityHidden(isMultiSelectMode)
            }
        }
    }

    // MARK: 输入区域与抽屉视图
    private var morphExpanded: Binding<Bool> {
        // Read the observable owner while composing this view, before the
        // custom Binding moves its getter into the shared Morph child.
        let expanded = popupCoordinator.activePopup == .general || popupCoordinator.activePopup == .tools
        return Binding(
            get: { expanded },
            set: { expanded in
                if expanded {
                    if popupCoordinator.activePopup != .general && popupCoordinator.activePopup != .tools {
                        popupCoordinator.open(.general, isInputCurrentlyFocused: isInputActive.wrappedValue)
                    }
                } else if popupCoordinator.activePopup == .general || popupCoordinator.activePopup == .tools {
                    if let popup = popupCoordinator.activePopup { popupCoordinator.close(popup) }
                    restoreCapabilityFocusAfterClosingDrawer()
                }
            }
        )
    }

    private var morphPage: Binding<ComposerMorphRoute?> {
        let page = popupCoordinator.morphRoute
        return Binding(
            get: { page },
            set: { page in
                guard page == nil else { return }
                popupCoordinator.returnFromMorphPage()
            }
        )
    }

    private var morphAvailableHeight: CGFloat {
        availableWorkspaceSize.height.isFinite ? max(0, availableWorkspaceSize.height) : 0
    }

    private var minimumComposerLineHeight: CGFloat {
        NativeMultilineTextEditor.minimumLineHeight(surface: hostSurface, dynamicTypeSize: dynamicTypeSize)
    }

    private var composerFixedControlCount: Int { showsQuickThinking ? 3 : 2 }

    private var hasComposerAccessoriesBesidesSuggestions: Bool {
        !selectedImages.isEmpty || !selectedDocumentURLs.isEmpty || !selectedURLs.isEmpty
            || !selectedPrompts.isEmpty || !attachedCapabilities.isEmpty || !(capabilityDraft?.quotes.isEmpty ?? true)
            || !capabilityConfigurationsAreValid
    }

    private var morphComposer: some View {
        let presentation = HanlinMorphPresentation(
            isExpanded: popupCoordinator.activePopup == .general || popupCoordinator.activePopup == .tools,
            activePage: popupCoordinator.morphRoute)
        let model = currentModelSnapshot
        let visibleCapabilities = detachedCapabilities(for: model)
        let availableHeight = morphAvailableHeight
        let minimumLineHeight = minimumComposerLineHeight
        let fixedControlCount = composerFixedControlCount
        let accessibleModelRowHeight = max(HanlinMorphStyle.inputControlHitSize,
                                           (accessibleModelLineHeight * 2).rounded(.up) + 8)
        // Keep a full editor line and the action targets in short keyboard viewports.
        let modelRowFits = availableHeight >= minimumLineHeight
            + accessibleModelRowHeight + HanlinMorphStyle.inputControlHitSize * 2
        let modelRowHeight = dynamicTypeSize.isAccessibilitySize && !presentation.isExpanded && modelRowFits
            ? accessibleModelRowHeight : 0
        let controlWidth = presentation.isExpanded || modelRowHeight > 0 ? nil : HanlinMorphGeometry.controlsSideWidth(
            availableWidth: availableWorkspaceSize.width,
            availableHeight: availableHeight,
            minimumLineHeight: minimumLineHeight,
            fixedControlCount: fixedControlCount)
        // Keep one full native line when the accessibility action page is open.
        let usesCompactPanelEditor = dynamicTypeSize.isAccessibilitySize && presentation.isExpanded && !inputExpanded
        let naturalEditorHeight = usesCompactPanelEditor ? minimumLineHeight : compactEditorHeight
        let hasOtherAccessories = hasComposerAccessoriesBesidesSuggestions
        let hasAccessories = hasOtherAccessories || !filteredCapabilitySuggestions.isEmpty
            || (showModelSuggestions && !filteredModels.isEmpty)
        let layout = HanlinMorphGeometry.layout(
            availableHeight: availableHeight - modelRowHeight,
            accessoryNaturalHeight: hasAccessories
                ? (measuredAttachmentPreviewHeight > 1 ? measuredAttachmentPreviewHeight : attachmentOverheadHeightEstimate) : 0,
            capabilitiesHeight: 0,
            naturalEditorHeight: naturalEditorHeight,
            toolbarHeight: measuredMorphToolbarHeight,
            isPanelExpanded: presentation.isExpanded,
            isEditorExpanded: inputExpanded,
            minimumLineHeight: minimumLineHeight,
            controlsBesideEditor: controlWidth != nil)
        let visibleAccessoryHeight = layout.accessoryHeight
        return VStack(spacing: HanlinMorphStyle.hostSpacing) {
            if hasAccessories, visibleAccessoryHeight > 1 {
                let scrollingAccessories = ScrollView(.vertical,
                    showsIndicators: measuredAttachmentPreviewHeight > visibleAccessoryHeight) {
                    composerInputAccessories
                }
                if hasOtherAccessories {
                    scrollingAccessories.frame(height: visibleAccessoryHeight)
                } else {
                    // Give a fitting suggestion row its full hit area above the editor.
                    ViewThatFits(in: .vertical) {
                        composerInputAccessories.fixedSize(horizontal: false, vertical: true)
                        scrollingAccessories
                    }
                    .frame(height: visibleAccessoryHeight, alignment: .top)
                }
            }
            HanlinMorphComposer(
                isExpanded: morphExpanded,
                activePage: morphPage,
                presentation: presentation,
                availableHeight: availableHeight,
                accessoryHeight: layout.hostOverhead,
                inputHeight: layout.inputHeight + modelRowHeight,
                inputSpacingScale: layout.inputSpacingScale,
                title: { page in
                    switch page {
                    case nil: return String(localized: "Action Center", bundle: HanlinLocalization.bundle)
                    case .general(.search): return String(localized: "Search & Knowledge", bundle: HanlinLocalization.bundle)
                    case .general(.thinking): return String(localized: "Thinking & Planning", bundle: HanlinLocalization.bundle)
                    case .general(.creative): return String(localized: "Creative & Audio", bundle: HanlinLocalization.bundle)
                    case .general(.prompts): return String(localized: "Prompt Templates", bundle: HanlinLocalization.bundle)
                    case .general(.parameters): return String(localized: "Model Parameters", bundle: HanlinLocalization.bundle)
                    case .general(.imageSize): return String(localized: "Image Settings", bundle: HanlinLocalization.bundle)
                    case .general(.miniApps): return String(localized: "hanlin.morph.miniAppsTitle", bundle: HanlinLocalization.bundle)
                    case .general(.capabilities): return String(localized: "hanlin.composer.capabilities.title", bundle: HanlinLocalization.bundle)
                    case .tools(.none): return String(localized: "Tools, Skills & MCP", bundle: HanlinLocalization.bundle)
                    case .tools(.some(.toolsCatalog)): return String(localized: "Tools", bundle: HanlinLocalization.bundle)
                    case .tools(.some(.skillsCenter)): return String(localized: "Skills", bundle: HanlinLocalization.bundle)
                    case .tools(.some(.mcpServers)): return String(localized: "MCP Servers", bundle: HanlinLocalization.bundle)
                    }
                },
                subtitle: { _ in "" },
                backIdentifier: { page in
                    switch page {
                    case .general: return "hanlin-general-subpage-back"
                    case .tools: return "hanlin-tools-subpage-back"
                    }
                },
                onOpen: { isInputActive.wrappedValue = false },
                onBackgroundTap: {
                    showTemperatureSlider = false
                    showTopPSlider = false
                    showMaxTokensSlider = false
                    showMaxMessagesNumSlider = false
                },
                onToolbarHeightChange: { height in
                    if height.isFinite, height > 1, abs(measuredMorphToolbarHeight - height) > 1 { measuredMorphToolbarHeight = height }
                },
                isEnabled: true,
                capabilityConfirmation: capabilityConfirmation,
                home: { generalDrawerView(model: model, enabledCapabilities: visibleCapabilities, morphHomeOnly: true) },
                detail: { route in
                    switch route {
                    case .general: generalDrawerView(model: model, enabledCapabilities: visibleCapabilities)
                    case .tools: toolsDrawerView(model: model, enabledCapabilities: visibleCapabilities)
                    }
                },
                input: {
                    inputFieldSection(layout: layout, sideWidth: controlWidth, modelRowHeight: modelRowHeight,
                                      usesCompactPanelEditor: usesCompactPanelEditor,
                                      minimumLineHeight: minimumLineHeight, naturalEditorHeight: naturalEditorHeight)
                }
            )
            .frame(minWidth: 0, maxWidth: .infinity)
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: inputExpanded)
        }
        .onChange(of: popupCoordinator.dockState.mode) { _, mode in
            popupCoordinator.syncFromDockModeChange(mode)
        }
        .alert(String(localized: "Could not update capability", bundle: HanlinLocalization.bundle), isPresented: Binding(
            get: { capabilityUpdateError != nil },
            set: { if !$0 { capabilityUpdateError = nil } }
        )) {
            Button(String(localized: "OK", bundle: HanlinLocalization.bundle), role: .cancel) { capabilityUpdateError = nil }
        } message: {
            Text(capabilityUpdateError ?? "")
        }
    }

    private func syncDockGeometryAndContext() {
        popupCoordinator.dockState.handleContextKeyChange(effectiveDockContextKey)
        popupCoordinator.dockState.measuredInputHeight = textEditorHeight
        popupCoordinator.dockState.updateKeyboardOverlap(0)
        popupCoordinator.dockState.attachmentOverheadHeight = max(measuredAttachmentPreviewHeight, attachmentOverheadHeightEstimate)
        if availableWorkspaceSize.height > 160 {
            popupCoordinator.dockState.availableHeight = availableWorkspaceSize.height
        }
        if availableWorkspaceSize.width > 120 && availableWorkspaceSize.height > 120 {
            popupCoordinator.measuredContainerSize = availableWorkspaceSize
        }
    }

    private var attachmentOverheadHeightEstimate: CGFloat {
        var overhead: CGFloat = 0
        if !selectedImages.isEmpty { overhead += 108 }
        if !selectedDocumentURLs.isEmpty { overhead += 58 }
        if !selectedURLs.isEmpty { overhead += 48 }
        if !selectedPrompts.isEmpty { overhead += 52 }
        if !attachedCapabilities.isEmpty { overhead += 60 }
        if !capabilityConfigurationsAreValid { overhead += 32 }
        if !filteredCapabilitySuggestions.isEmpty || (showModelSuggestions && !filteredModels.isEmpty) { overhead += 48 }
        return overhead
    }

    private func generalDrawerView(model: HanlinComposerActionBridge.ModelCapabilitySnapshot,
                                   enabledCapabilities: [HanlinDetachedCapability],
                                   morphHomeOnly: Bool = false) -> some View {
        HanlinComposerGeneralActionsView(
            coordinator: popupCoordinator,
            capability: model,
            temporaryRecord: TemporaryRecord,
            isResponding: isResponding,
            canObserve: canObserveCurrentChat,
            selectedImages: $selectedImages,
            selectedDocumentURLs: $selectedDocumentURLs,
            onInsertPrompt: insertPrompt,
            availablePrompts: filteredPromptTemps,
            onOpenCamera: { showCameraPicker = true },
            onOpenPhotoLibrary: { showImagePicker = true },
            onOpenDocumentPicker: { showDocumentPicker = true },
            onOpenShareInbox: {
                shareDraftContext = effectiveDockContextKey
                showShareInbox = true
            },
            miniAppsSession: miniAppsLaunchSession,
            capabilityDraft: capabilityDraft,
            composerCapabilities: composerCapabilities,
            editingCapabilityID: $editingCapabilityID,
            onAttachCapability: { attachCapability($0, actionID: $1) },
            ifSearch: $ifSearch,
            ifKnowledge: $ifKnowledge,
            ifThink: $ifThink,
            thinkingLength: $thinkingLength,
            ifPlanning: $ifPlanning,
            ifAudio: $ifAudio,
            selectedImageSize: $selectedImageSize,
            imageReversePrompt: $imageReversePrompt,
            checkSearchAvailability: { checkSearchAvailability() },
            checkEmbeddingAvailability: { checkEmbeddingAvailability() },
            showSearchAlert: $showSearchAlert,
            showKnowledgeAlert: $showKnowledgeAlert,
            onOpenEmbeddingSettings: { showEmbeddingSettingSheet = true },
            temperature: $temperature,
            topP: $topP,
            maxTokens: $maxTokens,
            maxMessagesNum: $maxMessagesNum,
            onSaveParameters: {
                if chatRecord.modelContext != nil {
                    chatRecord.temperature = temperature
                    chatRecord.topP = topP
                    chatRecord.maxTokens = maxTokens
                    chatRecord.maxMessagesNum = maxMessagesNum
                    try? context.save()
                }
            },
            onExpandEditor: { if !message.isEmpty { inputExpanded = true } },
            onSendObserve: { onSendObserve() },
            embeddedInDrawer: true,
            embeddedInMorph: true,
            morphHomeOnly: morphHomeOnly,
            enabledCapabilities: enabledCapabilities
        )
        .environment(\.hanlinCapabilityCustomPanelProvider, capabilityCustomPanels)
    }

    private func toolsDrawerView(model: HanlinComposerActionBridge.ModelCapabilitySnapshot,
                                 enabledCapabilities: [HanlinDetachedCapability]) -> some View {
        HanlinComposerToolsRootView(
            coordinator: popupCoordinator,
            chatID: effectiveMCPChatID,
            temporaryRecord: TemporaryRecord,
            capability: model,
            ifToolUse: $ifToolUse,
            embeddedInDrawer: true,
            embeddedInMorph: true,
            enabledCapabilities: enabledCapabilities,
            capabilityDraft: capabilityDraft,
            composerCapabilities: composerCapabilities,
            onAttachCapability: { attachCapability($0, actionID: $1) },
            onPresentManagement: { toolsManagementDestination = $0 }
        )
        .environment(\.hanlinCapabilityCustomPanelProvider, capabilityCustomPanels)
    }

    // Keep live attachment, prompt, suggestion and mode views together so a
    // downstream composer host can position them without copying their state.
    private var composerInputAccessories: some View {
        VStack(spacing: 6) {
            if let draft = capabilityDraft {
                ForEach(draft.quotes) { quote in
                    HanlinMessageQuoteView(quote: quote, onOpen: { draft.requestQuoteNavigation(quote) },
                        onRemove: { draft.removeQuote(id: quote.id) })
                }
            }
            imagePreviewSection
            documentPreviewSection
            linkPreviewSection
            promptSection
            HanlinCapabilityAttachmentChips(
                attachments: attachedCapabilities, capabilities: composerCapabilities,
                onEdit: { openCapabilityConfiguration($0) },
                onRemove: { capabilityDraft?.removeCapability(id: $0) })
            if !capabilityConfigurationsAreValid {
                Label(String(localized: "hanlin.composer.capabilities.reviewSettings", bundle: HanlinLocalization.bundle),
                      systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
                    .accessibilityIdentifier("hanlin-capability-validation-error")
            }
            modelSuggestionSection
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            guard newHeight.isFinite, newHeight > 1, abs(measuredAttachmentPreviewHeight - newHeight) > 1 else { return }
            measuredAttachmentPreviewHeight = newHeight
            popupCoordinator.dockState.attachmentOverheadHeight = max(newHeight, attachmentOverheadHeightEstimate)
        }
    }

    private var currentModelSnapshot: HanlinComposerActionBridge.ModelCapabilitySnapshot {
        let model = modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex] : nil
        return HanlinComposerActionBridge.capabilitySnapshot(for: model)
    }

    private func activeChips(for model: HanlinComposerActionBridge.ModelCapabilitySnapshot) -> [HanlinComposerActiveChip] {
        HanlinComposerActionBridge.activeModeChips(
            capability: model,
            ifSearch: ifSearch,
            ifKnowledge: ifKnowledge,
            ifThink: ifThink,
            thinkingLength: thinkingLength,
            ifPlanning: ifPlanning,
            ifAudio: ifAudio,
            ifToolUse: ifToolUse,
            activeMCPServerCount: selectedMCPCountForChat,
            selectedImageSize: selectedImageSize
        )
    }

    private func detachedCapabilities(for model: HanlinComposerActionBridge.ModelCapabilitySnapshot) -> [HanlinDetachedCapability] {
        let catalog = NativeToolCatalog.shared
        let enabledEntries = toolCatalogReady ? catalog.allEntries().filter { catalog.isEffectivelyEnabled($0) } : []
        let eligibleSkills = HanlinSkillCatalog.shared.allSkills().contains { SkillStore.shared.isSkillEnabled(id: $0.id) }
        let eligibleRuntimes = enabledEntries.contains { $0.categories.contains("runtime") && $0.categories.contains("code") }
        return HanlinDetachedCapability.enabled(
            from: activeChips(for: model), mcpEnabled: capabilityMCPProvider.configuration.isEnabled,
            hasModel: model.hasModel,
            toolUseEnabled: ifToolUse && model.supportsToolUse,
            toolsEligible: !enabledEntries.isEmpty, skillsEligible: eligibleSkills, runtimesEligible: eligibleRuntimes
        )
    }

    private func refreshSelectedMCPCount(_ request: MCPCountContext) async {
        await capabilityMCPProvider.loadIfNeeded(startHost: false)
        await HanlinComposerSelectionRefresh.perform(
            request: request,
            current: { activeMCPCountContext },
            revision: { capabilityMCPProvider.selectionRevision(chatID: request.chatID, temporary: request.temporary) },
            read: { try await capabilityMCPProvider.readSelection(chatID: request.chatID, temporary: request.temporary) },
            publish: { result in
                switch result {
                case .success(let selection):
                    selectedMCPCountForChat = capabilityMCPProvider.servers.filter { selection.contains($0.id) && $0.isGloballyEnabled }.count
                case .failure(let error):
                    capabilityUpdateError = error.localizedDescription
                }
            }
        )
    }

    // MARK: - 图片预览区域
    private var imagePreviewSection: some View {
        Group {
            if !selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(selectedImages.indices, id: \.self) { index in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: selectedImages[index])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: imagePreviewSide, height: imagePreviewSide)
                                    .clipShape(RoundedRectangle(cornerRadius: 15))
                                    .onTapGesture {
                                        selectedViewImage = selectedImages[index] // 记录当前选中的图片
                                        isImageViewerPresented = true // 触发大图预览
                                    }
                                Button(action: {
                                    isFeedBack.toggle()
                                    selectedImages.remove(at: index)
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: min(size_20, HanlinControlMetrics.minimumHitTarget)))
                                        .foregroundColor(Color(.hanlinHLRed))
                                        .background(.background)
                                        .clipShape(Circle())
                                        .frame(width: HanlinControlMetrics.minimumHitTarget,
                                               height: HanlinControlMetrics.minimumHitTarget)
                                        // Keep the thumbnail center available for preview.
                                        .contentShape(Circle())
                                }
                                .accessibilityIdentifier("hanlin-remove-image-attachment")
                                .hanlinFeedback(.impact, trigger: isFeedBack)
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("hanlin-composer-image-attachment")
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                        ZStack(alignment: .center) {
                            Menu {
                                Button(action: {
                                    isFeedBack.toggle()
                                    showPhotoSourceOptions = true
                                    showCameraPicker = true
                                }) {
                                    Label(hanlin: "拍摄照片", systemImage: "camera")
                                }
                                Button(action: {
                                    isFeedBack.toggle()
                                    showPhotoSourceOptions = true
                                    showImagePicker = true
                                }) {
                                    Label(hanlin: "相册选择", systemImage: "photo")
                                }
                            } label: {
                                VStack {
                                    Image(systemName: "plus.circle")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 30, height: 30)
                                        .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                                        .symbolEffect(.bounce, value: showImagePicker)
                                }
                                .padding(12)
                                .frame(width: imagePreviewSide, height: imagePreviewSide)
                                .background(TemporaryRecord ? Color.primary.opacity(0.1) : Color.hanlinHLBlue.opacity(0.1))
                                .cornerRadius(size_20)
                            }
                            .hanlinFeedback(.impact, trigger: isFeedBack)
                        }
                    }
                    .padding(6)
                    .sheet(isPresented: $isImageViewerPresented) { // 全屏预览大图
                        if let images = selectedViewImage {
                            ImageViewer(image: images, isPresented: $isImageViewerPresented)
                        }
                    }
                }
                .background(.background.opacity(0.6))
                .cornerRadius(20)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - 文件预览区域
    private var documentPreviewSection: some View {
        Group {
            if !selectedDocumentURLs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(selectedDocumentURLs, id: \.self) { document in
                            HStack {
                                Button {
                                    guard selectedDocumentURLs.contains(document) else { return }
                                    documentPreview = HanlinComposerFilePreview(file: document)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.text")
                                            .foregroundColor(TemporaryRecord ? .primary : Color(.hanlinHLBluefont))
                                            .font(HanlinTypography.footnote)
                                        Text(document.lastPathComponent)
                                            .font(HanlinTypography.footnote)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    .frame(minHeight: HanlinControlMetrics.minimumHitTarget)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(document.lastPathComponent)
                                .accessibilityIdentifier("hanlin-preview-document-attachment")
                                Button(action: {
                                    isFeedBack.toggle()
                                    if let index = selectedDocumentURLs.firstIndex(of: document) {
                                        selectedDocumentURLs.remove(at: index)
                                    }
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(Color(.hanlinHLRed))
                                }
                                .accessibilityIdentifier("hanlin-remove-document-attachment")
                                .hanlinFeedback(.impact, trigger: isFeedBack)
                            }
                            .padding(6)
                            .background(.background.opacity(0.6))
                            .cornerRadius(20)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("hanlin-composer-document-attachment")
                        }
                    }
                }
                .cornerRadius(20)
                .padding(.top, 12)
                .padding(.horizontal, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - 链接预览区域
    private var linkPreviewSection: some View {
        let model = modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex] : nil
        return Group {
            if !selectedURLs.isEmpty, model?.company != "LOCAL" {
                HStack {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(selectedURLs, id: \.self) { url in
                                HStack {
                                    Image(systemName: "link")
                                        .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                                        .font(HanlinTypography.footnote)
                                    Text(url)
                                        .font(HanlinTypography.footnote)
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Button(action: {
                                        isFeedBack.toggle()
                                        if let range = message.range(of: url) {
                                            message.removeSubrange(range) // 从 message 中删除 URL
                                        }
                                        selectedURLs.removeAll { $0 == url } // 从解析出的链接中删除
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(Color(.hanlinHLRed))
                                    }
                                    .hanlinFeedback(.impact, trigger: isFeedBack)
                                }
                                .padding(6)
                                .background(.background.opacity(0.6))
                                .cornerRadius(20)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                            }
                        }
                    }
                    .cornerRadius(20)
                }
                .padding(.top, 12)
                .padding(.horizontal, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - 提示词显示区域
    private var promptSection: some View {
        Group {
            if !selectedPrompts.isEmpty {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(selectedPrompts, id: \.id) { item in
                                HStack(spacing: 6) {
                                    // 使用自定义图片作为提示词图标
                                    Image(hanlinAsset: "prompt")
                                        .renderingMode(.template)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 20, height: 20)
                                        .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                                    Text(item.name ?? "未命名提示词")
                                        .font(HanlinTypography.body)
                                        .foregroundColor(TemporaryRecord ? .primary : .hanlinHLBluefont)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Button(action: {
                                        isFeedBack.toggle()
                                        message.append(item.content ?? "")
                                        removePrompt(item)
                                    }) {
                                        Image(systemName: "pencil.circle.fill")
                                            .foregroundColor(Color(.hanlinHLGreen))
                                    }
                                    .hanlinFeedback(.impact, trigger: isFeedBack)
                                    Button(action: {
                                        isFeedBack.toggle()
                                        removePrompt(item)
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(Color(.hanlinHLRed))
                                    }
                                    .hanlinFeedback(.impact, trigger: isFeedBack)
                                }
                                .padding(12)
                                .background(TemporaryRecord ? Color.primary.opacity(0.1) : Color.hanlinHLBlue.opacity(0.1))
                                .cornerRadius(20)
                            }
                        }
                    }
                    .cornerRadius(20)
                }
                .padding(.top, 12)
                .padding(.horizontal, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - Caret-aware capability and model suggestions
    private var modelSuggestionSection: some View {
        let capabilities = filteredCapabilitySuggestions
        let models = showModelSuggestions ? filteredModels : []
        return Group {
            if !capabilities.isEmpty || !models.isEmpty {
                // A fitting row already has room for every native target.
                // Only overflow needs a second scroll view inside the accessories.
                ViewThatFits(in: .horizontal) {
                    suggestionRow(capabilities: capabilities, models: models)
                        .fixedSize(horizontal: true, vertical: false)
                    ScrollView(.horizontal, showsIndicators: false) {
                        suggestionRow(capabilities: capabilities, models: models)
                    }
                    .accessibilityIdentifier("hanlin-composer-capability-suggestions")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func suggestionRow(capabilities: [HanlinComposerCapabilityDescriptor], models: [AllModels]) -> some View {
        HStack(spacing: 8) {
            ForEach(capabilities) { capability in
                Button {
                    attachCapability(capability, actionID: nil, replacing: capabilityQuery)
                } label: {
                    Label {
                        Text(capability.composerDisplayName)
                    } icon: {
                        HanlinToolIdentityIcon(capability: capability, size: 18)
                    }
                    .font(.footnote)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("hanlin-capability-suggestion-\(capability.id)")
            }
            ForEach(models, id: \.id) { model in
                Button {
                    replaceComposerQuery(with: "@\(model.presentationName) ")
                    showModelSuggestions = false
                    isFeedBack.toggle()
                } label: {
                    Label(model.presentationName, systemImage: "brain")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("hanlin-model-mention-\(model.presentationName)")
            }
        }
        .padding(.horizontal, 12)
    }

    // MARK: - 输入栏及底部按钮区域
    private func inputFieldSection(layout: HanlinMorphGeometry.Layout, sideWidth: CGFloat?, modelRowHeight: CGFloat,
                                   usesCompactPanelEditor: Bool, minimumLineHeight: CGFloat,
                                   naturalEditorHeight: CGFloat) -> some View {
        let editorMinimum = inputExpanded ? layout.editorHeight : HanlinMorphStyle.editorMinimumHeight
        let editorMaximum = inputExpanded || usesCompactPanelEditor
            ? layout.editorHeight : layout.editorMaximumHeight
        let diagnosticLayout: [String: Double]?
        #if targetEnvironment(simulator)
        if HanlinDynamicTypeAcceptanceProbe.isEnabled {
            // Capture the exact local values used below, before UIKit calls back.
            // Use the same layout values as the rendered composer.
            diagnosticLayout = [
                "availableWidth": Double(availableWorkspaceSize.width),
                "availableHeight": Double(morphAvailableHeight),
                "minimumLineHeight": Double(minimumLineHeight),
                "capabilitiesHeight": 0,
                "naturalEditorHeight": Double(naturalEditorHeight),
                "measuredCompactEditorHeight": Double(compactEditorHeight),
                "editorHeight": Double(layout.editorHeight),
                "editorMaximumHeight": Double(layout.editorMaximumHeight),
                "nativeEditorMinimum": Double(editorMinimum),
                "nativeEditorMaximum": Double(editorMaximum),
                "inputHeight": Double(layout.inputHeight + modelRowHeight),
                "inputSpacingScale": Double(layout.inputSpacingScale),
                "hostOverhead": Double(layout.hostOverhead),
                "accessoryHeight": Double(layout.accessoryHeight),
                "isEditorExpanded": inputExpanded ? 1 : 0,
                "controlsBesideEditor": sideWidth == nil ? 0 : 1
            ]
        } else {
            diagnosticLayout = nil
        }
        #else
        diagnosticLayout = nil
        #endif
        let editor = nativeComposerEditor(editorMinimum: editorMinimum, editorMaximum: editorMaximum,
                                          diagnosticLayout: diagnosticLayout)
        return arrangedComposerInput(editor: editor, layout: layout, sideWidth: sideWidth,
                                     modelRowHeight: modelRowHeight)
            .accessibilityHidden(isWorkspaceObscured)
    }

    private func arrangedComposerInput(editor: NativeMultilineTextEditor, layout: HanlinMorphGeometry.Layout,
                                       sideWidth: CGFloat?, modelRowHeight: CGFloat) -> some View {
        let inputArrangement = sideWidth == nil
            ? AnyLayout(VStackLayout(spacing: HanlinMorphStyle.inputControlsSpacing * layout.inputSpacingScale))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: HanlinMorphStyle.inputControlsSpacing))
        let field = decoratedComposerEditor(editor, layout: layout)
        let controls = composerInputControls(spacingScale: layout.inputSpacingScale, modelRowHeight: modelRowHeight)
        return inputArrangement {
            field
            controls.frame(width: sideWidth)
        }
        .frame(minHeight: HanlinMorphStyle.launcherSize)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-composer-surface")
    }

    private func decoratedComposerEditor(_ editor: NativeMultilineTextEditor,
                                          layout: HanlinMorphGeometry.Layout) -> some View {
        let showsExpansionControl = !message.isEmpty
        return focusedComposerEditor(editor, height: layout.editorHeight)
            // Hide the SwiftUI accessibility leaf as well as the native editor.
            // The workspace keeps the same editor, draft and keyboard owner mounted.
            .accessibilityHidden(isWorkspaceObscured)
            // The corner button never intercepts the native selection/caret area.
            .padding(.trailing, showsExpansionControl ? HanlinMorphStyle.inputControlHitSize : 0)
            .padding(.horizontal, HanlinMorphStyle.inputEditorHorizontalInset)
            .padding(.top, HanlinMorphStyle.inputTopInset * layout.inputSpacingScale)
            .overlay(alignment: .topTrailing) {
                if showsExpansionControl {
                    composerExpandEditorControl
                        .padding(.trailing, 3)
                        .padding(.top, 2)
                }
            }
            .onChange(of: message) { composerMessageChanged() }
    }

    private func focusedComposerEditor(_ editor: NativeMultilineTextEditor, height: CGFloat) -> some View {
        editor
            .frame(height: height)
            .focused(isInputActive)
            .accessibilityIdentifier("hanlin-chat-input")
    }

    private func composerMessageChanged() {
        let focusText = capabilityFocusReturn?.selection.text
            ?? (capabilitySelectionRequest?.requestsFocus == true ? capabilitySelectionRequest?.text : nil)
        if let focusText, !focusText.utf8.elementsEqual(message.utf8) {
            cancelCapabilityFocusReturn()
        }
        if message.isEmpty {
            inputExpanded = false
            compactEditorHeight = HanlinMorphStyle.editorMinimumHeight
            capabilityQuery = nil
            showModelSuggestions = false
            filteredModels = []
        }
        popupCoordinator.dockState.handleDraftTextChange(message)
        debounceWorkItem?.cancel()
        // Persistence still has one owner; this is only local lookup.
        let draft = message
        let work = DispatchWorkItem {
            guard message == draft else { return }
            updateModelSuggestions()
            extractURLs(from: draft)
        }
        debounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func nativeComposerEditor(editorMinimum: CGFloat, editorMaximum: CGFloat,
                                      diagnosticLayout: [String: Double]?) -> NativeMultilineTextEditor {
        let pasteData: ((Data, String) -> Void)?
        if TemporaryRecord {
            pasteData = { (data: Data, suffix: String) -> Void in
                self.pasteDocumentData(data, suffix)
            }
        } else {
            pasteData = nil
        }
        return NativeMultilineTextEditor(
            text: $message,
            textHeight: $textEditorHeight,
            placeholderText: String(localized: "Input", bundle: HanlinLocalization.bundle),
            minHeight: editorMinimum,
            maxHeight: editorMaximum,
            usesAutomaticLineLimits: !inputExpanded,
            onPasteImage: { selectedImages.append($0) },
            onPasteFile: pasteDocument,
            onPasteFileData: pasteData,
            onSendMessage: {
                if Self.shouldEnableSend(
                    message: message,
                    selectedImagesCount: selectedImages.count,
                    selectedDocumentsCount: selectedDocumentURLs.count,
                    selectedPromptsCount: selectedPrompts.count,
                    selectedCapabilitiesCount: attachedCapabilities.count + (capabilityDraft?.quotes.count ?? 0),
                    isResponding: isResponding
                ) && capabilityConfigurationsAreValid { onSendUser() }
            },
            onMentionTriggered: { updateModelSuggestions() },
            onFocusChange: { focused in
                #if DEBUG || HANLIN_TESTING
                if ProcessInfo.processInfo.environment["HANLIN_COMPOSER_EDIT_DIAGNOSTICS"] == "1" {
                    print("HANLIN_COMPOSER_HOST_FOCUS event=native-callback nativeFocused=\(focused) boundFocused=\(isInputActive.wrappedValue)")
                }
                #endif
                if focused { capabilityFocusReturn = nil }
                popupCoordinator.dockState.handleInputFocusChange(focused, preserveExpandedDrawer: true)
            },
            onLifecycleEvent: { view, event in
                promptEditor.observe(view, event: event)
                onNativeEditorLifecycle?(view, event)
                #if targetEnvironment(simulator)
                if case .attached = event, let diagnosticLayout {
                    HanlinDynamicTypeAcceptanceProbe.observeComposerLayout(view, fields: diagnosticLayout)
                }
                #endif
            },
            readCurrentTextState: readCurrentMessageState,
            onCapabilityQueryChange: { query in
                if capabilityQuery != query {
                    capabilityQuery = query
                    updateModelSuggestions()
                }
            },
            selectionRequest: capabilitySelectionRequest
        )
    }

    private var composerActionSize: CGFloat { HanlinMorphStyle.sendButtonSize }

    private func composerInputControls(spacingScale: CGFloat, modelRowHeight: CGFloat) -> some View {
        let usesModelRow = modelRowHeight > 0
        let layout = usesModelRow
            ? AnyLayout(AccessibilityComposerControlLayout(modelRowHeight: modelRowHeight))
            : AnyLayout(HanlinComposerControlLayout(adjacentToModel: showsQuickThinking ? 1 : 0))
        return layout {
            composerModelControl(showsFullAccessibilityTitle: usesModelRow)
                .frame(height: usesModelRow ? modelRowHeight : HanlinMorphStyle.inputControlHitSize)
            if let thinkingOverlay, showsQuickThinking {
                HanlinThinkingDepthButton(
                    fraction: HanlinQuickThinkingSelection.fraction(
                        .init(enabled: ifThink, length: thinkingLength),
                        canDisable: currentModelSnapshot.supportReasoningChange),
                    label: String(localized: "Thinking Depth", bundle: HanlinLocalization.bundle, locale: thinkingLocale),
                    value: quickThinkingLabel,
                    controller: thinkingOverlay
                ) {
                    guard quickThinkingEnabled, !isResponding, !isWorkspaceObscured else { return }
                    popupCoordinator.close(.model)
                    thinkingOverlay.toggle(reduceMotion: reduceMotion, reduceTransparency: reduceTransparency)
                }
                .disabled(!quickThinkingEnabled || isResponding || isWorkspaceObscured)
                .accessibilityIdentifier("hanlin-composer-thinking-shortcut")
            }
            composerMicrophoneControl
            composerPrimaryControl
                .frame(width: HanlinMorphStyle.inputControlHitSize, height: HanlinMorphStyle.inputControlHitSize)
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .frame(height: HanlinMorphStyle.inputControlHitSize + modelRowHeight)
        .padding(.horizontal, HanlinMorphStyle.inputControlsInset)
        .padding(.bottom, HanlinMorphStyle.inputControlsInset * spacingScale)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-composer-quick-bar")
        .accessibilityHidden(isWorkspaceObscured)
    }

    private var showsQuickThinking: Bool {
        thinkingOverlay != nil && currentModelSnapshot.supportsReasoning
            && currentModelSnapshot.supportsThinkingLengthMenu
    }

    private var quickThinkingLabel: String {
        let key: String.LocalizationValue
        switch HanlinQuickThinkingSelection.display(.init(enabled: ifThink, length: thinkingLength),
            canDisable: currentModelSnapshot.supportReasoningChange) {
        case -1: key = "Off"
        case 1: key = "Brief"
        case 2: key = "Medium"
        case 3: key = "Deep"
        default: key = "Default"
        }
        return String(localized: key, bundle: HanlinLocalization.bundle, locale: thinkingLocale)
    }

    private func beginPolish() {
        guard !isResponding, !isWorkspaceObscured, polishRequest == nil,
              let current = readCurrentMessageState?(),
              let selection = promptEditor.selection(in: current.text) else { return }
        polishRequest = .init(context: effectiveDockContextKey, owner: current.ownerID,
                              revision: current.revision, text: current.text, selection: selection)
    }

    private var composerExpandEditorControl: some View {
        Button {
            isFeedBack.toggle()
            inputExpanded.toggle()
        } label: {
            Image(systemName: inputExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(HanlinTypography.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: HanlinMorphStyle.inputControlHitSize, height: HanlinMorphStyle.inputControlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(inputExpanded ? String(localized: "Collapse", bundle: HanlinLocalization.bundle) : String(localized: "Expand Long Text Editor", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-composer-expand-editor")
        .contextMenu {
            Button(String(localized: "即时润色", bundle: HanlinLocalization.bundle),
                   systemImage: "wand.and.stars", action: beginPolish)
                .disabled(isResponding)
                .accessibilityIdentifier("hanlin-composer-polish")
        }
        .accessibilityAction(named: Text("即时润色", bundle: HanlinLocalization.bundle), beginPolish)
        .hanlinFeedback(.impact, trigger: isFeedBack)
    }

    private func composerModelControl(showsFullAccessibilityTitle: Bool) -> some View {
        let accent: Color = TemporaryRecord ? .primary : .hanlinHLBluefont
        let isModelOpen = popupCoordinator.isModelPresented
        let chooseModel = String(localized: "Choose model", table: "ToolIdentity", bundle: HanlinLocalization.bundle)
        let modelTitle = modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex].presentationName
            : (modelTemp.isEmpty
               ? String(localized: "Loading models…", table: "ToolIdentity", bundle: HanlinLocalization.bundle)
               : chooseModel)
        return HanlinModelZoomPopover(
            presentation: popupCoordinator,
            presentationID: popupCoordinator.modelPresentationGeneration,
            contentSize: popupCoordinator.modelPopoverSize,
            onResizeCompleted: { generation, size in
                popupCoordinator.modelFrameResizeDidComplete(presentationID: generation, size: size)
            },
            onPresentationChange: onModelPopoverPresentationChange
        ) {
            Button {
                isFeedBack.toggle()
                popupCoordinator.toggle(.model, isInputCurrentlyFocused: isInputActive.wrappedValue)
            } label: {
                if dynamicTypeSize.isAccessibilitySize {
                    accessibleComposerModelLabel(title: showsFullAccessibilityTitle ? modelTitle : nil, accent: accent)
                } else {
                    composerModelCapsuleLabel(isOpen: isModelOpen, accent: accent)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: modelTitle))
            .accessibilityHint(Text(verbatim: chooseModel))
            .accessibilityIdentifier("hanlin-composer-model-picker")
            .hanlinFeedback(.selection, trigger: isSelect)
        } content: {
            HanlinModelPickerPopover(
                coordinator: popupCoordinator,
                models: modelTemp,
                selectedModelIndex: $selectedModelIndex,
                onSelectModel: { index in
                    isSelect.toggle()
                    onSelectModel(index)
                },
                temporaryRecord: TemporaryRecord,
                ifToolUse: ifToolUse,
                ifThink: ifThink,
                ifAudio: ifAudio
            )
        }
    }

    private var composerMicrophoneControl: some View {
        Button(action: {
            isFeedBack.toggle()
            if let owner = liveVoiceOwner {
                owner.expand()
                return
            }
            guard pendingLive == nil else { cancelPendingLive(); return }
            liveSessionID = nil
            voiceExpanded = true
        }) {
            Image(systemName: "microphone")
                .font(HanlinTypography.fixed(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: HanlinMorphStyle.inputControlHitSize, height: HanlinMorphStyle.inputControlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "开始录音", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-chat-mic")
        .hanlinFeedback(.impact, trigger: isFeedBack)
    }

    static func requiresLiveForm(_ model: AllModels) -> Bool {
        guard model.identity == "agent" else { return false }
        guard let profile = model.agentProfile else { return true }
        return profile.home.kind == .openUI
    }

    private var canEnterLive: Bool {
        liveScenePhase == .active && !isResponding && !isWorkspaceObscured && !isMultiSelectMode
            && message.isEmpty && (readCurrentMessageState?()?.text.isEmpty ?? true)
            && polishRequest == nil && !showShareInbox && !hasComposerAccessoriesBesidesSuggestions
            && modelTemp.indices.contains(selectedModelIndex)
            && !modelTemp[selectedModelIndex].isHidden && modelTemp[selectedModelIndex].supportsTextGen
            && (!chatTemps.isEmpty || !Self.requiresLiveForm(modelTemp[selectedModelIndex]))
    }

    private var readyLiveID: UUID? {
        guard canEnterLive, liveRegistration != nil, onVoiceSend != nil, onVoiceCancel != nil,
              let id = chatRecord.id, effectiveDockContextKey == id.uuidString else { return nil }
        return id
    }

    private func voiceContent(_ owner: HanlinLivePresentation?) -> some View {
        let displayedReceipt = presentedHomeLive?.receipt
        let presented = Binding<Bool>(
            get: { voiceExpanded && liveVoiceOwner === owner },
            set: { if liveVoiceOwner === owner { voiceExpanded = $0 } }
        )
        return VoiceInputView(message: $message, voiceExpanded: presented,
                live: owner != nil, presentation: owner,
                onVoiceSend: isMultiSelectMode || isResponding || !capabilityConfigurationsAreValid ||
                    !selectedImages.isEmpty || !selectedDocumentURLs.isEmpty || !selectedURLs.isEmpty || !selectedPrompts.isEmpty ||
                    !attachedCapabilities.isEmpty || !(capabilityDraft?.quotes.isEmpty ?? true) ? nil : voiceSubmission,
                onVoiceCancel: onVoiceCancel,
                onLiveDenied: {
                    guard let displayedReceipt, presentedHomeLive?.receipt === displayedReceipt else { return }
                    homePermissionDenied = true
                    abandonPresentedHomeLive()
                })
    }

    private var voiceSubmission: (@MainActor (String, HanlinConversationTurnEvents) -> Void)? {
        guard let send = onVoiceSend else { return nil }
        guard let request = presentedHomeLive else { return send }
        return { text, events in
            guard presentedHomeLive?.receipt === request.receipt, liveSessionID == request.sessionID,
                  chatRecord === request.record, events.admittedGroupID == nil else { return }
            send(text, events)
            if events.admittedGroupID != nil {
                request.receipt.turnAdmitted()
                if presentedHomeLive?.receipt === request.receipt { presentedHomeLive = nil }
            }
        }
    }

    private func abandonPresentedHomeLive() {
        guard let request = presentedHomeLive else { return }
        presentedHomeLive = nil
        voiceExpanded = false
        request.receipt.abandon()
    }

    private func cancelPendingLive(report: Bool = false) {
        guard let request = pendingLive else { return }
        pendingLive = nil
        pendingRegistration = nil
        request.receipt.abandon()
        if report { liveUnavailable = true }
    }

    private func resolvePendingLive(cancelled: Bool = false) {
        guard let request = pendingLive else { return }
        if !cancelled && effectiveDockContextKey == "new" { return }
        let matchingModel = modelTemp.indices.contains(selectedModelIndex)
            && modelTemp[selectedModelIndex].id == request.modelID
        let disposition = HanlinLiveAdmissionDecision.resolve(
            ownsRoute: effectiveDockContextKey == request.sessionID.uuidString && liveScenePhase == .active,
            registered: liveRegistration != nil,
            matchesRegistration: pendingRegistration == nil || pendingRegistration == liveRegistration,
            matchesSource: chatRecord === request.record && matchingModel && !TemporaryRecord,
            acceptsInput: canEnterLive, ready: readyLiveID == request.sessionID, cancelled: cancelled)
        switch disposition {
        case .waitForMount:
            if let liveRegistration { pendingRegistration = liveRegistration }
        case .reject: cancelPendingLive(report: true)
        case .start: startLive(request.sessionID)
        }
    }

    private func startLive(_ id: UUID) {
        guard readyLiveID == id, !voiceExpanded, let liveRegistration,
              let validateLiveEndpoint, (try? validateLiveEndpoint()) == true,
              VoiceInputView.supportsLiveRecognition,
              HanlinDefaultChatPolicy.creationModelIndex(in: modelTemp, providers: liveProviders,
                  selectedModelID: modelTemp[selectedModelIndex].id) != nil else {
            cancelPendingLive()
            liveUnavailable = true
            return
        }
        presentedHomeLive = pendingLive
        pendingLive = nil
        pendingRegistration = nil
        liveSessionID = id
        liveVoiceOwner = HanlinLivePresentation(session: id, registration: liveRegistration)
        voiceExpanded = true
    }

    private var composerPrimaryControl: some View {
        let action = HanlinComposerPrimaryAction.resolve(isResponding: isResponding,
            hasText: !message.isEmpty, hasAttachments: hasComposerAccessoriesBesidesSuggestions,
            canStartLive: canEnterLive && pendingLive == nil && (readyLiveID != nil || onRequestHomeLive != nil))
        return Group {
            if pendingLive != nil && action != .stop {
                Button { cancelPendingLive() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: composerActionSize, height: composerActionSize)
                }
                .accessibilityLabel(String(localized: "Cancel", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-live-admission-cancel")
            } else if action == .stop {
                Button(action: onCancel) {
                    Image(systemName: "stop.fill")
                        .font(HanlinTypography.fixed(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: composerActionSize, height: composerActionSize)
                        .background(Color.hanlinHLRed, in: Circle())
                }
                .accessibilityLabel(String(localized: "Stop", table: "ComposerLive", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-chat-stop")
                .animation(.spring(response: 0.4, dampingFraction: 0.78), value: isResponding)
            } else if action == .send {
                let sendEnabled = Self.shouldEnableSend(
                    message: message,
                    selectedImagesCount: selectedImages.count,
                    selectedDocumentsCount: selectedDocumentURLs.count,
                    selectedPromptsCount: selectedPrompts.count,
                    selectedCapabilitiesCount: attachedCapabilities.count + (capabilityDraft?.quotes.count ?? 0),
                    isResponding: isResponding
                ) && capabilityConfigurationsAreValid
                Button(action: onSendUser) {
                    Image(systemName: "arrow.up")
                        .font(HanlinTypography.fixed(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: composerActionSize, height: composerActionSize)
                        .background(sendButtonColor, in: Circle())
                }
                .accessibilityLabel(String(localized: "Send", table: "ComposerLive", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-chat-send")
                .animation(.spring(response: 0.4, dampingFraction: 0.78), value: sendEnabled)
                .disabled(!sendEnabled)
                .opacity(sendEnabled ? 1 : 0.42)
            } else {
                let enabled = action == .live
                Button {
                    guard enabled else { return }
                    if let owner = liveVoiceOwner {
                        owner.expand()
                        return
                    }
                    guard VoiceInputView.supportsLiveRecognition else {
                        liveUnavailable = true
                        return
                    }
                    if let id = readyLiveID { startLive(id) }
                    else if let request = onRequestHomeLive?() { pendingLive = request }
                    else { liveUnavailable = true }
                } label: {
                    Image(systemName: "waveform")
                        .font(HanlinTypography.fixed(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: composerActionSize, height: composerActionSize)
                        .background(sendButtonColor, in: Circle())
                }
                .accessibilityLabel(String(localized: "Live", table: "ComposerLive", bundle: HanlinLocalization.bundle))
                .accessibilityIdentifier("hanlin-chat-live")
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.42)
            }
        }
        .buttonStyle(.plain)
        .hanlinFeedback(.impact, trigger: isFeedBack)
    }

    private func accessibleComposerModelLabel(title: String?, accent: Color) -> some View {
        HStack(spacing: 6) {
            if let title {
                Text(verbatim: title)
                    .font(HanlinTypography.caption.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Image(systemName: "chevron.up.chevron.down")
                .font(HanlinTypography.fixed(size: 14, weight: .semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(accent)
        .padding(.horizontal, 8)
        .frame(minWidth: HanlinMorphStyle.inputControlHitSize, minHeight: HanlinMorphStyle.inputControlHitSize)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func composerModelCapsuleLabel(isOpen: Bool, accent: Color) -> some View {
        HanlinModelCapsuleLabel(
            model: modelTemp.indices.contains(selectedModelIndex) ? modelTemp[selectedModelIndex] : nil,
            modelsEmpty: modelTemp.isEmpty, temporaryRecord: TemporaryRecord,
            isOpen: isOpen, accent: accent
        )
    }

    private var canObserveCurrentChat: Bool {
        chatTemps.filter { $0.role == "assistant" }.count >= 2
            || !selectedImages.isEmpty
            || !selectedDocumentURLs.isEmpty
            || !selectedPrompts.isEmpty
    }

    private var sendButtonColor: Color {
        TemporaryRecord ? .primary : HanlinMorphStyle.azure
    }

    private func checkSearchAvailability() -> Bool {
        do {
            let keys = try context.fetch(FetchDescriptor<SearchKeys>())
            return keys.contains(where: { $0.isUsing })
        } catch {
            return false
        }
    }

    private func checkEmbeddingAvailability() -> Bool {
        do {
            let userF = FetchDescriptor<UserInfo>()
            guard let u = try context.fetch(userF).first,
                  let m = u.chooseEmbeddingModel, !m.isEmpty else {
                knowledgeAlertMessage = "当前没有启用向量模型，请前往“设置-模型-向量模型”中启用向量模型。"
                isEmbeddingModelError = true
                return false
            }
            let kf = FetchDescriptor<KnowledgeChunk>()
            if try context.fetch(kf).isEmpty {
                knowledgeAlertMessage = "当前没有知识内容或知识内容没有进行向量化，请前往知识背包中添加知识内容并选择模型对其向量化。"
                isEmbeddingModelError = false
                return false
            }
            return true
        } catch {
            return false
        }
    }

    private func attachSampleImageForAcceptance() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
        let sampleImage = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        selectedImages.append(sampleImage)
        showPhotoSourceOptions = false
    }

    private func attachSampleDocumentForAcceptance() {
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("sample-attachment.txt")
        try? "Sample attachment document content for UI acceptance.".write(
            to: tmpURL,
            atomically: true,
            encoding: .utf8
        )
        selectedDocumentURLs.append(tmpURL)
        showPhotoSourceOptions = false
    }

    // 过滤掉已经选中的 Prompt
    private var filteredPromptTemps: [PromptRepo] {
        promptTemps.filter { prompt in
            !selectedPrompts.contains(where: { $0.id == prompt.id })
        }
    }

    // Insert into the live draft only. The outgoing message already carries this text.
    private func insertPrompt(_ content: String) {
        let state = readCurrentMessageState?()
        guard let edit = promptEditor.inserting(content, into: state?.text ?? message) else { return }
        message = edit.text
        capabilitySelectionRequest = .init(text: edit.text, range: edit.selection, ownerID: state?.ownerID)
        capabilityQuery = nil
        popupCoordinator.closeAll()
        isInputActive.wrappedValue = true
    }

    // 从 selectedPrompts 中移除，同时恢复到 promptTemps
    private func removePrompt(_ prompt: PromptRepo) {
        selectedPrompts.removeAll(where: { $0.id == prompt.id })
    }

    private var attachedCapabilities: [HanlinCapabilityAttachment] {
        capabilityDraft?.capabilityAttachments ?? []
    }

    private var capabilityConfirmation: HanlinCapabilityConfirmation? {
        guard case .general(.capabilities)? = morphPage.wrappedValue,
              let attachment = attachedCapabilities.first(where: { $0.id == editingCapabilityID }),
              let descriptor = composerCapabilities.first(where: { $0.id == attachment.reference.id })
        else { return nil }
        return .init(id: attachment.id, isEnabled: isValid(attachment, descriptor: descriptor)) {
            editingCapabilityID = nil
        }
    }

    private func isValid(_ attachment: HanlinCapabilityAttachment,
                         descriptor: HanlinComposerCapabilityDescriptor) -> Bool {
        guard descriptor.validationIssues(for: attachment).isEmpty else { return false }
        return descriptor.configuration?.panels.allSatisfy { panel in
            guard let panelID = panel.customViewID else { return true }
            return capabilityCustomPanels?.supports(panelID, for: descriptor.reference) == true
        } ?? true
    }

    private var capabilityConfigurationsAreValid: Bool {
        attachedCapabilities.allSatisfy { attachment in
            guard let descriptor = composerCapabilities.first(where: { $0.id == attachment.reference.id }) else { return false }
            return isValid(attachment, descriptor: descriptor)
        }
    }

    private var filteredCapabilitySuggestions: [HanlinComposerCapabilityDescriptor] {
        guard capabilityDraft != nil, let query = capabilityQuery,
              query.replacingToken(in: message) != nil else { return [] }
        return Array(HanlinCapabilityPicker.matchingCapabilities(
            composerCapabilities, query: query.query
        ).prefix(10))
    }

    private func attachCapability(_ capability: HanlinComposerCapabilityDescriptor,
                                  actionID: String?,
                                  replacing query: HanlinComposerCapabilityQuery? = nil) {
        guard let capabilityDraft else { return }
        var returnSelection: NativeMultilineTextEditor.SelectionRequest? = nil
        if let query {
            guard let text = query.replacingToken(in: message) else { return }
            message = text
            let selection = NativeMultilineTextEditor.SelectionRequest(
                text: text, range: query.selectionAfterReplacing(),
                ownerID: readCurrentMessageState?()?.ownerID)
            capabilitySelectionRequest = selection
            returnSelection = selection
        }
        cancelCapabilityFocusReturn()
        let id = capabilityDraft.attach(capability.makeAttachment(actionID: actionID))
        capabilityQuery = nil
        showModelSuggestions = false
        filteredModels = []
        if capability.configuration != nil || !capability.actions.isEmpty,
           let attachment = capabilityDraft.capabilityAttachments.first(where: { $0.id == id }) {
            openCapabilityConfiguration(attachment, returningTo: returnSelection)
        }
    }

    private func cancelCapabilityFocusReturn() {
        capabilityFocusReturn = nil
        // A declined focus request must not reappear after the host leaves or
        // starts a different edit. Ordinary caret-only requests remain intact.
        if capabilitySelectionRequest?.requestsFocus == true {
            capabilitySelectionRequest = nil
        }
    }

    private func restoreCapabilityFocusAfterClosingDrawer() {
        let pending = capabilityFocusReturn
        capabilityFocusReturn = nil
        guard let pending, pending.contextKey == effectiveDockContextKey,
              !isWorkspaceObscured, !isMultiSelectMode,
              !popupCoordinator.isModelPresented else { return }
        let request = pending.selection
        let current = readCurrentMessageState?()
        guard request.ownerID == nil || request.ownerID == current?.ownerID,
              request.text.utf8.elementsEqual((current?.text ?? message).utf8) else { return }
        capabilitySelectionRequest = .init(text: request.text, range: request.range,
                                           ownerID: request.ownerID, requestsFocus: true)
        isInputActive.wrappedValue = true
    }

    private func openCapabilityConfiguration(_ attachment: HanlinCapabilityAttachment,
                                            returningTo selection: NativeMultilineTextEditor.SelectionRequest? = nil) {
        // Only a validated suggestion carries an editor-origin return intent.
        // Opening an existing attachment must not reuse an older caret request.
        cancelCapabilityFocusReturn()
        capabilityFocusReturn = selection.map { (effectiveDockContextKey, $0) }
        editingCapabilityID = attachment.id
        popupCoordinator.open(.general, isInputCurrentlyFocused: isInputActive.wrappedValue)
        popupCoordinator.navigateToGeneralSubpage(.capabilities)
    }

    private func replaceComposerQuery(with replacement: String) {
        guard let query = capabilityQuery,
              let text = query.replacingToken(in: message, with: replacement) else { return }
        message = text
        capabilitySelectionRequest = .init(text: text, range: query.selectionAfterReplacing(with: replacement),
                                           ownerID: readCurrentMessageState?()?.ownerID)
        capabilityQuery = nil
    }

    private func updateModelSuggestions() {
        guard let query = capabilityQuery, query.trigger == .mention,
              query.replacingToken(in: message) != nil else {
            showModelSuggestions = false
            filteredModels = []
            return
        }
        filteredModels = Array(modelTemp.filter {
            query.query.isEmpty || $0.presentationName.localizedStandardContains(query.query)
        }.prefix(8))
        showModelSuggestions = !filteredModels.isEmpty
    }

    // 实时检测并更新 URL 数组
    private func extractURLs(from text: String) {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return }

        let matches = detector.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count))

        // 利用 Set 去重，提取 URL 字符串
        let extractedURLs = Set(matches.compactMap { match -> String? in
            if let range = Range(match.range, in: text) {
                return String(text[range])
            }
            return nil
        })

        // 将去重后的 URL 转换为数组并排序
        let uniqueURLs = Array(extractedURLs).sorted()

        // 在主线程更新 selectedURLs
        DispatchQueue.main.async {
            self.selectedURLs = uniqueURLs
        }
    }
}
