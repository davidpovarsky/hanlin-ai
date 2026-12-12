import HanlinLocalization
//
//  KnowledgeWritingView.swift
//  AI_Hanlin
//
//  Created by 哆啦好多梦 on 28/3/25.
//

import SwiftUI
import MarkdownUI
import SwiftData

struct KnowledgeWritingView: View {
    private typealias KnowledgeSnapshot = HanlinKnowledgeEmbeddingSnapshot

    private struct OCRImageAcquisition {
        let id: UUID
        let binding: KnowledgeSnapshot.Binding
    }
    @Environment(\.modelContext) private var modelContext
    var knowledgeRecord: KnowledgeRecords
    var fromSheet: Bool = false
    @Query var allApiKeys: [APIKeys]
    @State private var message: String
    @FocusState private var isTextFocused: Bool
        
    @ScaledMetric(relativeTo: .body) var size_30: CGFloat = 36
    @ScaledMetric(relativeTo: .body) var size_20: CGFloat = 20
        
    @State private var estimatedTokens: Int = 0
    @State private var showAlert: Bool = false
    @State private var original: String = ""
    @State private var showErrorAlert: Bool = false
    @State private var errorMessage: String = ""
        
    @State private var isOptimizing: Bool = false
    @State private var optimized: Bool = false
    @State private var optimizedMessage: String = ""
        
    @State private var translated: Bool = false
    @State private var isTranslating: Bool = false
    @State private var translatedMessage: String = ""
    @State private var activeTextTransformationID: UUID? = nil
        
    @State private var ocred: Bool = false
    @State private var isOCR: Bool = false
    @State private var activeOCRRequestID: UUID? = nil
    @State private var ocrImage: UIImage? = nil
    @State private var activeOCRImageAcquisitionID: UUID? = nil
    @State private var cameraOCRImageAcquisition: OCRImageAcquisition? = nil
    @State private var libraryOCRImageAcquisition: OCRImageAcquisition? = nil
    @State private var ocrImageDelivery: (id: UUID, acquisition: OCRImageAcquisition)? = nil
    @State private var showPhotoSourceOptions = false // 控制 ActionSheet
    @State private var isSourceOptionsVisible = false // 控制 ActionSheet
    @State private var showImagePicker = false // 控制相册
    @State private var showCameraPicker = false // 控制相机
    
    @State private var isDocument: Bool = false
    @State private var activeDocumentImport: (id: UUID, url: URL?)? = nil
    @State private var documented: Bool = false
    @State private var selectedDocumentURL: URL?
    @State private var showDocumentPicker: Bool = false
    
    @State private var isWeb: Bool = false
    @State private var activeWebImportID: UUID? = nil
    @State private var importsArePresented = false
    @State private var webDocumented: Bool = false
    @State private var webInput: String = ""
    @State private var showWebInput: Bool = false
    @State private var isWebInputVisible: Bool = false
    
    @State private var isFeedBack: Bool = false
    @State private var isSelect: Bool = false
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var pendingSaveID: UUID? = nil
    @State private var draftBaseline: KnowledgeSnapshot.DraftBaseline
    @State private var presentedBinding: KnowledgeSnapshot.Binding? = nil
    @State private var ignoredReloadText: KnowledgeSnapshot.ExactText? = nil
    @State private var canReloadDraft = false
    
    @State private var isViewLoaded = false
    @State private var isEditMode = true
        
    @State private var isEditingTitle: Bool = false
    @State private var newKnowledgeTitle: String = ""
    
    @State private var isEmbedding = false
    @State private var embeddingTask: Task<Void, Never>? = nil
    @State private var activeEmbeddingSnapshot: KnowledgeSnapshot? = nil
    @State private var embeddingCompleted = false
    @State private var selectedEmbeddingModel: EmbeddingModel? = nil
    @State private var embeddingModels: [EmbeddingModel] = getEmbeddingModelList()
    @State private var visibleEmbeddingModels: [EmbeddingModel] = []
    
    init(knowledgeRecord: KnowledgeRecords, fromSheet: Bool = false) {
        self.knowledgeRecord = knowledgeRecord
        self.fromSheet = fromSheet
        let originalContent = knowledgeRecord.content ?? ""
        let originalBinding = KnowledgeSnapshot.Binding(
            recordID: knowledgeRecord.id,
            recordIdentity: ObjectIdentifier(knowledgeRecord),
            contextIdentity: knowledgeRecord.modelContext.map { ObjectIdentifier($0) }
        )
        _message = State(initialValue: originalContent)
        _draftBaseline = State(initialValue: .init(binding: originalBinding, content: originalContent))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // MARK: — 编辑区
            textEditorSection()
                .padding(.horizontal, 12)
                .onChange(of: KnowledgeSnapshot.ExactText(message)) { _, newValue in
                    if ignoredReloadText == newValue {
                        ignoredReloadText = nil
                        return
                    }
                    ignoredReloadText = nil
                    invalidateEmbeddingForInputChange()
                    scheduleDraftSave()
                }
            
            // MARK: — 按钮区（叠加在编辑区上方）
            VStack {
                if isEditMode {
                    buttonActions()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    VStack(spacing: 12) {
                        // 向量化构建按钮
                        Button(action: startEmbedding) {
                            Group {
                                if isEmbedding {
                                    ProgressView()
                                } else if knowledgeRecord.isEmbedding || embeddingCompleted {
                                    Label(String(localized: "已成功构建向量", bundle: HanlinLocalization.bundle), systemImage: "checkmark.circle.fill")
                                } else {
                                    Label(String(localized: "构建以允许聊天召回", bundle: HanlinLocalization.bundle), systemImage: "compass.drawing")
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .foregroundColor((knowledgeRecord.isEmbedding || embeddingCompleted) ? .hanlinHLGreen : .hanlinHLBluefont)
                        }
                        .buttonStyle(.plain)
                        .background((knowledgeRecord.isEmbedding || embeddingCompleted)
                                    ? Color.hanlinHLGreen.opacity(0.1)
                                    : Color.hanlinHLBluefont.opacity(0.1))
                        .cornerRadius(20)
                        .disabled(isEmbedding || knowledgeRecord.isEmbedding)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        
                        // 嵌入模型滑动选择
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(visibleEmbeddingModels) { model in
                                        Button {
                                            isSelect.toggle()
                                            selectedEmbeddingModel = model
                                            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                                                proxy.scrollTo(model.id, anchor: .center)
                                            }
                                        } label: {
                                            embeddingModelButton(for: model,
                                                                 isSelected: selectedEmbeddingModel?.id == model.id)
                                        }
                                        .hanlinFeedback(.selection, trigger: isSelect)
                                    }
                                }
                            }
                            .cornerRadius(20)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                }
            }
            .padding(12)
            .background(
                GlassView(style: .systemThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .shadow(color: .hanlinHLBlue, radius: 1)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            .offset(y: (isViewLoaded || !isEditMode) ? 0 : 60)
            .opacity((isViewLoaded || !isEditMode) ? 1 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showPhotoSourceOptions)
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showWebInput)
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isViewLoaded || !isEditMode)
        }
        .toolbar(.hidden, for: .tabBar)
        // MARK: — 生命周期 & 导航
        .onAppear {
            bindCurrentKnowledgePresentation()
            importsArePresented = true
            estimatedTokens = estimateTokens(for: message)
            NotificationCenter.default.post(name: .hideTabBar, object: true)
            isEditMode = message.isEmpty
            isViewLoaded = isEditMode
            embeddingCompleted = knowledgeRecord.isEmbedding
            
            visibleEmbeddingModels = embeddingModels.filter { model in
                if let key = allApiKeys.first(where: { $0.company == model.company })?.resolvedKey,
                   !key.isEmpty {
                    return true
                }
                return false
            }
            selectedEmbeddingModel = selectedEmbeddingModel ?? visibleEmbeddingModels.first
        }
        .onDisappear {
            cancelPendingDraftSave()
            cancelEmbeddingRun()
            if presentedBinding == knowledgeBinding {
                importsArePresented = false
                retireKnowledgeImports()
                retireOCRRequest()
                retireOCRImageAcquisition()
                retireTextTransformation()
            }
            _ = saveVisibleDraft(showFailure: false)
            NotificationCenter.default.post(name: .hideTabBar, object: fromSheet ? true : false)
        }
        .onChange(of: knowledgeBinding) { _, binding in
            bindCurrentKnowledgePresentation()
            if draftBaseline.binding != binding {
                presentKnowledgeFailure(
                    hasLiveKnowledgeRecord ? "knowledge.lifecycle.conflict" : "knowledge.lifecycle.unavailable",
                    allowsReload: hasLiveKnowledgeRecord
                )
            }
        }
        .onChange(of: selectedEmbeddingModel?.id) { _, _ in
            invalidateEmbeddingForInputChange()
        }
        .alert(lifecycleText("knowledge.lifecycle.error.title"), isPresented: $showErrorAlert) {
            if canReloadDraft {
                Button(lifecycleText("knowledge.lifecycle.reload"), role: .destructive) {
                    reloadCurrentKnowledgeDraft()
                }
            }
            Button(
                lifecycleText(canReloadDraft ? "knowledge.lifecycle.keepDraft" : "knowledge.lifecycle.dismiss"),
                role: .cancel
            ) {
                canReloadDraft = false
            }
        } message: {
            Text(errorMessage)
        }
        .onChange(of: showErrorAlert) { _, isPresented in
            if !isPresented { canReloadDraft = false }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ZStack {
                    // 普通模式标题
                    Text(knowledgeRecord.name)
                        .font(HanlinTypography.headline)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .opacity(isEditingTitle ? 0 : 1)
                        .onTapGesture {
                            newKnowledgeTitle = knowledgeRecord.name
                            isEditingTitle = true
                        }
                    // 编辑模式标题
                    TextField(String(localized: "请输入知识名称", bundle: HanlinLocalization.bundle), text: $newKnowledgeTitle, onCommit: {
                        if renameKnowledgeRecord(to: newKnowledgeTitle) {
                            isEditingTitle = false
                        }
                    })
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(width: UIScreen.main.bounds.width * 0.4)
                    .multilineTextAlignment(.center)
                    .opacity(isEditingTitle ? 1 : 0)
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    if isEditMode {
                        cancelPendingDraftSave()
                        guard saveVisibleDraft() else { return }
                    }
                    withAnimation {
                        isEditMode.toggle()
                        isViewLoaded = isEditMode
                    }
                } label: {
                    Text(isEditMode ? String(localized: "保存", bundle: HanlinLocalization.bundle) : String(localized: "编辑", bundle: HanlinLocalization.bundle))
                        .foregroundColor(.hanlinHLBluefont)
                }
            }
        }
    }
    
    // 重命名知识文档
    private func renameKnowledgeRecord(to baseName: String) -> Bool {
        if !baseName.isEmpty, baseName != knowledgeRecord.name {
            let predicate = #Predicate<KnowledgeRecords> { rec in
                rec.name == baseName ||
                rec.name.starts(with: "\(baseName)_")
            }
            let descriptor = FetchDescriptor<KnowledgeRecords>(predicate: predicate)
            let matches = (try? modelContext.fetch(descriptor)) ?? []
            let conflicts = matches.filter { $0.id != knowledgeRecord.id }

            var maxIndex = 0
            for rec in conflicts {
                let name = rec.name
                if name == baseName {
                    maxIndex = max(maxIndex, 1)
                } else if name.hasPrefix("\(baseName)_") {
                    let suffix = name.dropFirst(baseName.count + 1)
                    if let num = Int(suffix) {
                        maxIndex = max(maxIndex, num + 1)
                    }
                }
            }

            let finalName = maxIndex > 0
                ? "\(baseName)_\(maxIndex)"
                : baseName

            knowledgeRecord.name  = finalName
            newKnowledgeTitle     = finalName
        }
        do {
            // An equal title may be a retry after a failed save. Always persist.
            try modelContext.save()
            return true
        } catch {
            errorMessage = error.localizedDescription
            canReloadDraft = false
            showErrorAlert = true
            return false
        }
    }
    
    private func embeddingModelButton(for model: EmbeddingModel, isSelected: Bool) -> some View {
        HStack(spacing: 8) {
            if isSelected {
                Image(hanlinAsset: getCompanyIcon(for: model.company))
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .scaleEffect(1.2)
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isSelected)
            } else {
                Image(hanlinAsset: getCompanyIcon(for: model.company))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .scaleEffect(1.0)
                    .foregroundColor(Color(.systemGray))
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isSelected)
            }

            if isSelected {
                Text(model.displayName)
                    .font(HanlinTypography.caption)
                    .foregroundColor(.hanlinHLBluefont)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
                
                if model.price > 0 {
                    Text(String(format: "¥%.4f/Ktokens", model.price))
                        .font(HanlinTypography.caption)
                        .foregroundColor(.orange)
                        .transition(.opacity)
                } else {
                    Text(String(localized: "免费", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundColor(.green)
                        .transition(.opacity)
                }
            }
        }
        .padding(10)
        .background(isSelected ? Color.hanlinHLBluefont.opacity(0.1) : Color(.systemGray).opacity(0.1))
        .cornerRadius(20)
        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: isSelected)
    }

    // MARK: - 输入框区域
    @ViewBuilder
    private func textEditorSection() -> some View {
        if isEditMode {
            TextEditor(text: $message)
                .focused($isTextFocused)
                .scrollContentBackground(.hidden)
                .padding(.bottom, 66)
                .onChange(of: message) {
                    DispatchQueue.main.async {
                        estimatedTokens = estimateTokens(for: message)
                    }
                }
        } else {
            ScrollView {
                Markdown(message)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.bottom, 150)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 按钮区域
    @ViewBuilder
    private func buttonActions() -> some View {
        VStack {
            if showWebInput {
                VStack {
                    Text(String(localized: "请输入网页 URL", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption.bold())
                        .foregroundColor(.hanlinHLBluefont)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    HStack {
                        TextField(String(localized: "网页地址", bundle: HanlinLocalization.bundle), text: $webInput)
                            .padding(.leading, 12)
                            .frame(height: 44)
                            .submitLabel(.send)
                            .onSubmit {
                                isFeedBack.toggle()
                                if !webInput.isEmpty && !webDocumented {
                                    processWeb()
                                }
                            }
                            .disabled(isWeb)
                            .background(Color(.systemBackground))
                            .cornerRadius(20)
                            .padding(.bottom, 6)
                        
                        Button(action: {
                            if isWeb {
                                
                            } else {
                                isFeedBack.toggle()
                                if !webInput.isEmpty && !webDocumented {
                                    processWeb()
                                }
                            }
                        }) {
                            Image(systemName: "arrowtriangle.up.circle.fill")
                                .resizable()
                                .frame(width: 44, height: 44)
                                .foregroundColor(isWeb ? .gray : .hanlinHLBluefont)
                        }
                        .padding(.bottom, 6)
                        .hanlinFeedback(.impact, trigger: isFeedBack)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            HStack {
                optimizeButton()
                translateButton()
                ocrButton()
                documentButton()
                webButton()
                clearButton()
                Spacer()
                tokenCounter()
            }
            if showPhotoSourceOptions {
                Text(String(localized: "选择OCR的图片来源", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption.bold())
                    .foregroundColor(.hanlinHLBluefont)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                sourceSelector
            }
        }
        .onChange(of: showPhotoSourceOptions) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                isSourceOptionsVisible = showPhotoSourceOptions
            }
        }
        .onChange(of: showWebInput) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                isWebInputVisible = showWebInput
            }
        }
        .hanlinFeedback(.impact, trigger: isFeedBack)
    }

    // MARK: - 优化按钮
    private func optimizeButton() -> some View {
        Button(action: optimizeMessage) {
            if isOptimizing {
                ProgressView() // 显示加载指示器
                    .frame(width: size_30, height: size_30)
                    .background(Capsule().fill(Color(.systemGray4)))
            } else if optimized {
                Image(systemName: "arrow.uturn.backward.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            } else {
                Image(systemName: "m.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            }
        }
        .disabled(isOptimizing || isTranslating)
        .frame(width: size_30, height: size_30)
        .onChange(of: message) {
            if optimized && (message != optimizedMessage) {
                optimized = false
            } else if message == optimizedMessage , !message.isEmpty {
                optimized = true
            }
        }
    }

    // MARK: - 翻译按钮
    private func translateButton() -> some View {
        Button(action: translateMessage) {
            if isTranslating {
                ProgressView() // 显示加载指示器
                    .frame(width: size_30, height: size_30)
                    .background(Capsule().fill(Color(.systemGray4)))
            } else if translated {
                Image(systemName: "arrow.uturn.backward.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            } else {
                Image(hanlinAsset: "translate_circle")
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            }
        }
        .disabled(isOptimizing || isTranslating)
        .frame(width: size_30, height: size_30)
        .onChange(of: message) {
            if translated && (message != translatedMessage) {
                translated = false
            } else if message == translatedMessage , !message.isEmpty {
                translated = true
            }
        }
    }

    // MARK: - OCR 按钮
    private func ocrButton() -> some View {
        Button(action: {
            isFeedBack.toggle()
            if ocred {
                message = original
                ocred = false
            } else {
                showPhotoSourceOptions.toggle()
            }
        }) {
            if isOCR {
                ProgressView() // 显示加载指示器
                    .frame(width: size_30, height: size_30)
                    .background(Capsule().fill(Color(.systemGray4)))
            } else if ocred {
                Image(systemName: "arrow.uturn.backward.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            } else {
                Image(systemName: isSourceOptionsVisible ? "xmark.circle" :"viewfinder.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(isSourceOptionsVisible ? .hanlinHLRed : Color(.systemGray))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .disabled(isOptimizing || isTranslating)
        .frame(width: size_30, height: size_30)
        .onChange(of: ocrImageDelivery?.id) { _, deliveryID in
            guard let deliveryID, let delivery = ocrImageDelivery,
                  delivery.id == deliveryID,
                  isCurrentOCRImageAcquisition(delivery.acquisition) else { return }
            processOCR(binding: delivery.acquisition.binding) // 进行 OCR 处理
        }
    }
    
    // MARK: - 文档按钮
    private func documentButton() -> some View {
        Button(action: {
            isFeedBack.toggle()
            if documented {
                // 撤销文档解析结果
                message = original
                documented = false
            } else {
                // 打开文档选择器前，清理旧状态
                documented = false
                selectedDocumentURL = nil
                showDocumentPicker.toggle()
            }
        }) {
            if isDocument {
                ProgressView()
                    .frame(width: size_30, height: size_30)
                    .background(Capsule().fill(Color(.systemGray4)))
            } else if documented {
                Image(systemName: "arrow.uturn.backward.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            } else {
                Image(systemName: "document.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            }
        }
        .disabled(isOptimizing || isTranslating)
        .frame(width: size_30, height: size_30)
        .sheet(isPresented: $showDocumentPicker, onDismiss: {
            // 文件选择器关闭时若 selectedDocumentURL 不为 nil 且未处理则调用处理函数
            if selectedDocumentURL != nil && !documented {
                processDocument()
            }
        }) {
            SingleDocumentPicker(selectedDocumentURL: $selectedDocumentURL)
        }
        .onChange(of: selectedDocumentURL) { oldValue, newValue in
            if let request = activeDocumentImport, request.url != selectedDocumentURL {
                activeDocumentImport = nil
                isDocument = false
            }
            // 当 URL 变化且不为 nil 时，自动触发处理（解决首次不解析问题）
            if newValue != nil && newValue != oldValue && selectedDocumentURL == newValue &&
                !documented && !isDocument {
                processDocument()
            }
        }
    }
    
    // MARK: 网页按钮
    private func webButton() -> some View {
        Button(action: {
            isFeedBack.toggle()
            if webDocumented {
                message = original
                webDocumented = false
            } else {
                showWebInput.toggle()
            }
        }) {
            if isWeb {
                ProgressView()
                    .frame(width: size_30, height: size_30)
                    .background(Capsule().fill(Color(.systemGray4)))
            } else if webDocumented {
                Image(systemName: "arrow.uturn.backward.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(Color(.systemGray))
            } else {
                Image(systemName: isWebInputVisible ? "xmark.circle" :"link.circle")
                    .resizable()
                    .frame(width: size_30, height: size_30)
                    .foregroundColor(isWebInputVisible ? .hanlinHLRed : Color(.systemGray))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .disabled(isOptimizing || isTranslating)
        .frame(width: size_30, height: size_30)
    }

    // MARK: - 清空按钮
    private func clearButton() -> some View {
        Button(action: {
            isFeedBack.toggle()
            showAlert = true
        }) {
            Image(systemName: "trash.circle")
                .resizable()
                .frame(width: size_30, height: size_30)
                .foregroundColor(Color(.systemGray))
        }
        .alert(String(localized: "确认清空所有文本？", bundle: HanlinLocalization.bundle), isPresented: $showAlert) {
            Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) { }
            Button(String(localized: "清空", bundle: HanlinLocalization.bundle), role: .destructive) { message = "" }
        }
    }

    // MARK: - 计算 Token 数量
    private func tokenCounter() -> some View {
        VStack(alignment: .trailing) {
            Text("\(message.count) 字", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption).foregroundColor(.gray)
            Text("约 \(estimatedTokens) tokens", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption).foregroundColor(.gray)
        }
    }
    
    // MARK: 网页解析
    private func processWeb() {
        guard activeWebImportID == nil, !isWeb else { return }
        let binding = knowledgeBinding
        guard isCurrentImportPresentation(binding: binding) else { return }
        let requestID = UUID()
        let input = webInput
        let exactInput = KnowledgeSnapshot.ExactText(input)
        activeWebImportID = requestID
        isWeb = true
        Task { @MainActor in
            defer {
                if activeWebImportID == requestID {
                    activeWebImportID = nil
                    isWeb = false
                }
            }
            guard isCurrentWebImport(requestID, binding: binding) else { return }
            guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "请输入有效的网页 URL"
                showErrorAlert = true
                return
            }
            // 支持多 URL 输入：按空格或换行分隔
            let urls = input.components(separatedBy: CharacterSet.whitespacesAndNewlines).filter { !$0.isEmpty }
            let webPages = await fetchWebPageContent(from: urls)
            guard isCurrentWebImport(requestID, binding: binding) else { return }
            var webContentCombined = ""
            for webPage in webPages {
                webContentCombined.append("\(webPage.content.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            // Imports append to the live draft; Undo must preserve intervening edits.
            original = message
            message.append("\n" + webContentCombined)
            webDocumented = true
            
            if KnowledgeSnapshot.ExactText(webInput) == exactInput {
                webInput = ""
            }
        }
    }
    
    // MARK: 文档解析
    private func processDocument() {
        guard activeDocumentImport == nil, !isDocument else { return }
        let binding = knowledgeBinding
        guard isCurrentImportPresentation(binding: binding) else { return }
        let requestID = UUID()
        let selectedURL = selectedDocumentURL
        activeDocumentImport = (id: requestID, url: selectedURL)
        isDocument = true
        Task { @MainActor in
            defer {
                if activeDocumentImport?.id == requestID {
                    activeDocumentImport = nil
                    isDocument = false
                }
            }
            guard isCurrentDocumentImport(requestID, binding: binding, url: selectedURL) else { return }

            guard let fileURL = selectedURL else {
                errorMessage = "请先选择文件"
                showErrorAlert = true
                return
            }

            // 检查文件大小（防止超大文件导致崩溃）
            guard let fileSize = try? FileManager.default
                .attributesOfItem(atPath: fileURL.path)[.size] as? Int64 else {
                errorMessage = "无法读取文件信息"
                showErrorAlert = true
                return
            }

            let maxFileSize: Int64 = 10 * 1024 * 1024  // 10MB 限制
            if fileSize > maxFileSize {
                let sizeMB = Double(fileSize) / 1024.0 / 1024.0
                errorMessage = String(format: "文件过大（%.1fMB），最大支持 10MB", sizeMB)
                showErrorAlert = true
                return
            }

            documented = false

            do {
                let documentContent = try await extractContent(from: fileURL)
                guard isCurrentDocumentImport(requestID, binding: binding, url: selectedURL) else { return }
                original = message
                message.append("\n" + documentContent)
                documented = true
                selectedDocumentURL = nil  // 清空已处理的 URL
            } catch {
                guard isCurrentDocumentImport(requestID, binding: binding, url: selectedURL) else { return }
                errorMessage = error.localizedDescription
                showErrorAlert = true
            }
        }
    }

    private func isCurrentImportPresentation(binding: KnowledgeSnapshot.Binding) -> Bool {
        !Task.isCancelled &&
            importsArePresented &&
            presentedBinding == binding &&
            knowledgeBinding == binding &&
            hasLiveKnowledgeRecord
    }

    private func isCurrentWebImport(_ requestID: UUID, binding: KnowledgeSnapshot.Binding) -> Bool {
        activeWebImportID == requestID && isCurrentImportPresentation(binding: binding)
    }

    private func isCurrentDocumentImport(
        _ requestID: UUID,
        binding: KnowledgeSnapshot.Binding,
        url: URL?
    ) -> Bool {
        activeDocumentImport?.id == requestID &&
            selectedDocumentURL == url &&
            isCurrentImportPresentation(binding: binding)
    }

    private func retireKnowledgeImports() {
        activeWebImportID = nil
        activeDocumentImport = nil
        isWeb = false
        isDocument = false
    }

    // MARK: - 文本优化
    private func optimizeMessage() {
        guard activeTextTransformationID == nil, !isOptimizing, !isTranslating,
              presentedBinding == knowledgeBinding else { return }
        guard hasLiveKnowledgeRecord else {
            presentKnowledgeFailure("knowledge.lifecycle.unavailable")
            return
        }
        isFeedBack.toggle()
        if optimized {
            if !original.isEmpty {
                message = original
            }
            optimized = false
            return
        }

        let requestID = UUID()
        let binding = knowledgeBinding
        let input = message
        let exactInput = KnowledgeSnapshot.ExactText(input)
        activeTextTransformationID = requestID
        optimized = false
        isOptimizing = true

        Task {
            defer {
                if activeTextTransformationID == requestID {
                    activeTextTransformationID = nil
                    isOptimizing = false
                }
            }
            guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
            if input.isEmpty {
                original = input
                knowledgeRecord.isEmbedding = false
                embeddingCompleted = false
                return
            }
            do {
                let optimizer = SystemOptimizer(context: modelContext)
                let result = try await optimizer.optimizeContent(inputContent: input)
                guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
                original = input
                optimizedMessage = result
                message = result
                optimized = true
                knowledgeRecord.isEmbedding = false
                embeddingCompleted = false
            } catch {
                guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
                errorMessage = error.localizedDescription
                canReloadDraft = false
                showErrorAlert = true
                knowledgeRecord.isEmbedding = false
                embeddingCompleted = false
            }
        }
    }

    // MARK: - 翻译
    private func translateMessage() {
        guard activeTextTransformationID == nil, !isOptimizing, !isTranslating,
              presentedBinding == knowledgeBinding else { return }
        guard hasLiveKnowledgeRecord else {
            presentKnowledgeFailure("knowledge.lifecycle.unavailable")
            return
        }
        isFeedBack.toggle()
        if translated {
            if !original.isEmpty {
                message = original
            }
            translated = false
            return
        }

        let requestID = UUID()
        let binding = knowledgeBinding
        let input = message
        let exactInput = KnowledgeSnapshot.ExactText(input)
        activeTextTransformationID = requestID
        translated = false
        isTranslating = true

        Task {
            defer {
                if activeTextTransformationID == requestID {
                    activeTextTransformationID = nil
                    isTranslating = false
                }
            }
            guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
            if input.isEmpty {
                original = input
                return
            }
            do {
                let optimizer = SystemOptimizer(context: modelContext)
                let result = try await optimizer.translatePrompt(inputPrompt: input)
                guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
                original = input
                translatedMessage = result
                message = result
                translated = true
            } catch {
                guard isCurrentTextTransformation(requestID, binding: binding, input: exactInput) else { return }
                errorMessage = error.localizedDescription
                canReloadDraft = false
                showErrorAlert = true
            }
        }
    }

    private func isCurrentTextTransformation(
        _ requestID: UUID,
        binding: KnowledgeSnapshot.Binding,
        input: KnowledgeSnapshot.ExactText
    ) -> Bool {
        !Task.isCancelled &&
            activeTextTransformationID == requestID &&
            presentedBinding == binding &&
            knowledgeBinding == binding &&
            hasLiveKnowledgeRecord &&
            KnowledgeSnapshot.ExactText(message) == input
    }

    private func retireTextTransformation() {
        activeTextTransformationID = nil
        isOptimizing = false
        isTranslating = false
    }

    // MARK: - Token 计算
    private func estimateTokens(for text: String) -> Int {
        let wordCount = text.split { $0.isWhitespace || $0.isPunctuation }.count
        return Int(ceil(Double(wordCount) * 1.2))
    }
    
    // MARK: OCR 扫描
    private func processOCR(binding: KnowledgeSnapshot.Binding) {
        guard isCurrentImportPresentation(binding: binding) else { return }
        guard let image = ocrImage else {
            retireOCRRequest()
            errorMessage = "请先选择或拍摄一张图片"
            showErrorAlert = true
            return
        }
        let requestID = UUID()
        activeOCRRequestID = requestID
        ocred = false
        isOCR = true
        Task { @MainActor in
            defer {
                if activeOCRRequestID == requestID {
                    activeOCRRequestID = nil
                    isOCR = false
                }
            }
            guard isCurrentOCRRequest(requestID, binding: binding) else { return }
            do {
                let optimizer = SystemOptimizer(context: modelContext)
                let ocrMessage = try await optimizer.ocrPrompt(inputImage: image)
                guard isCurrentOCRRequest(requestID, binding: binding) else { return }
                original = message
                message.append("\n")
                message.append(ocrMessage)
                ocred = true
            } catch {
                guard isCurrentOCRRequest(requestID, binding: binding) else { return }
                errorMessage = error.localizedDescription // 捕获错误信息
                showErrorAlert = true // 显示错误弹窗
            }
        }
    }

    private func isCurrentOCRRequest(_ requestID: UUID, binding: KnowledgeSnapshot.Binding) -> Bool {
        activeOCRRequestID == requestID && isCurrentImportPresentation(binding: binding)
    }

    private func retireOCRRequest() {
        activeOCRRequestID = nil
        isOCR = false
    }

    private func beginOCRImageAcquisition() -> OCRImageAcquisition? {
        let binding = knowledgeBinding
        guard !showCameraPicker, !showImagePicker,
              isCurrentImportPresentation(binding: binding) else { return nil }
        let acquisition = OCRImageAcquisition(id: UUID(), binding: binding)
        activeOCRImageAcquisitionID = acquisition.id
        ocrImageDelivery = nil
        return acquisition
    }

    private func isCurrentOCRImageAcquisition(_ acquisition: OCRImageAcquisition) -> Bool {
        activeOCRImageAcquisitionID == acquisition.id &&
            isCurrentImportPresentation(binding: acquisition.binding)
    }

    private func ocrImageBinding(for acquisition: OCRImageAcquisition) -> Binding<UIImage?> {
        Binding(
            get: { isCurrentOCRImageAcquisition(acquisition) ? ocrImage : nil },
            set: { image in
                guard isCurrentOCRImageAcquisition(acquisition) else { return }
                ocrImage = image
                ocrImageDelivery = image.map { _ in (id: UUID(), acquisition: acquisition) }
            }
        )
    }

    private func retireOCRImageAcquisition() {
        activeOCRImageAcquisitionID = nil
        ocrImageDelivery = nil
    }
    
    // MARK: 资源选择区域
    private var sourceSelector: some View {
        HStack(spacing: 6) {
            Button(action: {
                guard let acquisition = beginOCRImageAcquisition() else { return }
                cameraOCRImageAcquisition = acquisition
                isFeedBack.toggle()
                showCameraPicker = true
            }) {
                VStack {
                    Image(systemName: "camera.circle")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundColor(.hanlinHLBluefont)
                        .symbolEffect(.bounce, value: showCameraPicker)
                    Text(String(localized: "拍摄照片", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption.bold())
                        .foregroundColor(.hanlinHLBluefont)
                        .padding(.top, 3)
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(Color.hanlinHLBlue.opacity(0.1))
                .cornerRadius(size_20)
            }
            .hanlinFeedback(.impact, trigger: isFeedBack)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showPhotoSourceOptions)
            // 打开相机
            .sheet(isPresented: $showCameraPicker) {
                if let acquisition = cameraOCRImageAcquisition {
                    OCRImagePicker(ocrImage: ocrImageBinding(for: acquisition), sourceType: .camera)
                        .background(.black)
                }
            }
            
            Button(action: {
                guard let acquisition = beginOCRImageAcquisition() else { return }
                libraryOCRImageAcquisition = acquisition
                isFeedBack.toggle()
                showImagePicker = true
            }) {
                VStack {
                    Image(systemName: "photo.circle")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundColor(.hanlinHLBluefont)
                        .symbolEffect(.bounce, value: showImagePicker)
                    Text(String(localized: "相册选择", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption.bold())
                        .foregroundColor(.hanlinHLBluefont)
                        .padding(.top, 3)
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(Color.hanlinHLBlue.opacity(0.1))
                .cornerRadius(size_20)
            }
            .hanlinFeedback(.impact, trigger: isFeedBack)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showPhotoSourceOptions)
            // 打开相册
            .sheet(isPresented: $showImagePicker) {
                if let acquisition = libraryOCRImageAcquisition {
                    OCRImagePicker(ocrImage: ocrImageBinding(for: acquisition), sourceType: .photoLibrary)
                        .ignoresSafeArea()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .transition(.opacity.combined(with: .move(edge: .top)))
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: showPhotoSourceOptions)
    }
    
    private var knowledgeBinding: KnowledgeSnapshot.Binding {
        .init(
            recordID: knowledgeRecord.id,
            recordIdentity: ObjectIdentifier(knowledgeRecord),
            contextIdentity: ObjectIdentifier(modelContext)
        )
    }

    private var hasLiveKnowledgeRecord: Bool {
        !knowledgeRecord.isDeleted &&
            knowledgeRecord.modelContext === modelContext &&
            !modelContext.deletedModelsArray.contains {
                ($0 as? KnowledgeRecords) === knowledgeRecord
            }
    }

    private func lifecycleText(_ key: String) -> String {
        NSLocalizedString(
            key, tableName: "KnowledgeEmbeddingLifecycle",
            bundle: HanlinLocalization.bundle, comment: ""
        )
    }

    private func presentKnowledgeFailure(_ key: String, allowsReload: Bool = false) {
        guard presentedBinding == knowledgeBinding else { return }
        errorMessage = lifecycleText(key)
        canReloadDraft = allowsReload
        showErrorAlert = true
    }

    private func cancelPendingDraftSave() {
        guard presentedBinding == knowledgeBinding else { return }
        clearPendingDraftSave()
    }

    private func clearPendingDraftSave() {
        pendingSaveID = nil
        saveTask?.cancel()
        saveTask = nil
    }

    private func cancelEmbeddingRun() {
        guard presentedBinding == knowledgeBinding else { return }
        clearEmbeddingRun()
    }

    private func invalidateEmbeddingForInputChange() {
        guard presentedBinding == knowledgeBinding else { return }
        guard let snapshot = activeEmbeddingSnapshot else {
            embeddingCompleted = false
            return
        }
        // A delayed change notification must not cancel a newer run which
        // already captured and saved this exact input and model.
        if !snapshot.isCurrent(in: currentEmbeddingState(isCancelled: false)) {
            clearEmbeddingRun()
        }
    }

    private func clearEmbeddingRun() {
        activeEmbeddingSnapshot = nil
        embeddingTask?.cancel()
        embeddingTask = nil
        isEmbedding = false
        embeddingCompleted = false
    }

    private func bindCurrentKnowledgePresentation() {
        let binding = knowledgeBinding
        guard presentedBinding != binding else { return }
        // Only real appearance/rebind callbacks update this shared identity.
        // Old task and disappear captures cannot claim a newer presentation.
        clearPendingDraftSave()
        clearEmbeddingRun()
        retireKnowledgeImports()
        retireOCRRequest()
        retireOCRImageAcquisition()
        retireTextTransformation()
        presentedBinding = binding
    }

    private func scheduleDraftSave() {
        guard presentedBinding == knowledgeBinding else { return }
        cancelPendingDraftSave()
        let saveID = UUID()
        let binding = knowledgeBinding
        pendingSaveID = saveID
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled,
                  pendingSaveID == saveID,
                  presentedBinding == binding else { return }
            _ = saveVisibleDraft()
            if pendingSaveID == saveID {
                pendingSaveID = nil
                saveTask = nil
            }
        }
    }

    @discardableResult
    private func saveVisibleDraft(showFailure: Bool = true) -> Bool {
        guard presentedBinding == knowledgeBinding else { return false }
        let state = KnowledgeSnapshot.DraftState(
            binding: knowledgeBinding,
            presentedBinding: presentedBinding,
            persistedContent: knowledgeRecord.content ?? "",
            visibleContent: message,
            isLiveRecord: hasLiveKnowledgeRecord
        )
        do {
            let savedBaseline = try draftBaseline.saving(in: state) {
                if KnowledgeSnapshot.ExactText(state.persistedContent) !=
                    KnowledgeSnapshot.ExactText(state.visibleContent) {
                    knowledgeRecord.content = state.visibleContent
                    knowledgeRecord.lastEdited = Date()
                    knowledgeRecord.isEmbedding = false
                    embeddingCompleted = false
                }
                // Equality may be a retry after a failed save. Always persist.
                try modelContext.save()
            }
            draftBaseline = savedBaseline
            return true
        } catch KnowledgeSnapshot.DraftBaseline.SaveError.changed {
            cancelEmbeddingRun()
            if showFailure {
                presentKnowledgeFailure("knowledge.lifecycle.conflict", allowsReload: true)
            }
        } catch KnowledgeSnapshot.DraftBaseline.SaveError.unavailable {
            cancelEmbeddingRun()
            if showFailure {
                presentKnowledgeFailure(
                    hasLiveKnowledgeRecord ? "knowledge.lifecycle.conflict" : "knowledge.lifecycle.unavailable",
                    allowsReload: hasLiveKnowledgeRecord
                )
            }
        } catch {
            cancelEmbeddingRun()
            if showFailure {
                presentKnowledgeFailure("knowledge.lifecycle.save.failed")
            }
        }
        return false
    }

    private func reloadCurrentKnowledgeDraft() {
        cancelPendingDraftSave()
        cancelEmbeddingRun()
        guard presentedBinding == knowledgeBinding, hasLiveKnowledgeRecord else {
            presentKnowledgeFailure("knowledge.lifecycle.unavailable")
            return
        }
        let currentContent = knowledgeRecord.content ?? ""
        let replacement = KnowledgeSnapshot.ExactText(currentContent)
        ignoredReloadText = KnowledgeSnapshot.ExactText(message) == replacement ? nil : replacement
        // Explicit reload opens a new draft from the current original record.
        // It does not save or claim that pending context changes are persisted.
        draftBaseline = .init(binding: knowledgeBinding, content: currentContent)
        message = currentContent
        canReloadDraft = false
        showErrorAlert = false
    }

    private func currentEmbeddingState(isCancelled: Bool) -> KnowledgeSnapshot.CurrentState {
        .init(
            activeRunID: activeEmbeddingSnapshot?.runID,
            binding: knowledgeBinding,
            presentedBinding: presentedBinding,
            persistedContent: knowledgeRecord.content ?? "",
            visibleContent: message,
            selectedModelID: selectedEmbeddingModel?.id,
            isLiveRecord: hasLiveKnowledgeRecord,
            isCancelled: isCancelled
        )
    }

    private func startEmbedding() {
        guard !isEmbedding else { return }
        cancelPendingDraftSave()
        guard saveVisibleDraft(), !knowledgeRecord.isEmbedding else { return }
        guard let model = selectedEmbeddingModel else {
            presentKnowledgeFailure("knowledge.lifecycle.model.missing")
            return
        }
        guard let apiInfo = allApiKeys.first(where: { $0.company == model.company }) else {
            presentKnowledgeFailure("knowledge.lifecycle.provider.missing")
            return
        }

        let snapshot = KnowledgeSnapshot(
            runID: UUID(), binding: knowledgeBinding, content: message, modelID: model.id
        )
        activeEmbeddingSnapshot = snapshot
        isEmbedding = true
        embeddingCompleted = false

        embeddingTask = Task {
            defer {
                if snapshot.ownsRun(in: currentEmbeddingState(isCancelled: Task.isCancelled)) {
                    activeEmbeddingSnapshot = nil
                    embeddingTask = nil
                    isEmbedding = false
                }
            }
            do {
                guard snapshot.isCurrent(in: currentEmbeddingState(isCancelled: Task.isCancelled)) else {
                    return
                }
                let refinedChunks = HanlinKnowledgeChunking.chunks(from: snapshot.content)

                // Each batch still uses the original provider API and limits.
                let batchSize = 10
                var embeddings: [[Float]] = []
                for i in stride(from: 0, to: refinedChunks.count, by: batchSize) {
                    guard snapshot.isCurrent(in: currentEmbeddingState(isCancelled: Task.isCancelled)) else {
                        return
                    }
                    let end = min(i + batchSize, refinedChunks.count)
                    let batch = Array(refinedChunks[i..<end])
                    let batchEmbeddings = try await generateEmbeddings(
                        for: batch,
                        modelName: model.name,
                        apiKey: try HanlinAppProviderCredentials.shared.resolve(apiInfo) ?? "",
                        apiURL: model.requestURL
                    )
                    guard snapshot.isCurrent(in: currentEmbeddingState(isCancelled: Task.isCancelled)) else {
                        return
                    }
                    embeddings.append(contentsOf: batchEmbeddings)
                }

                // No await separates this admission from the original mutation.
                // The original API already rejects partial batch counts; this
                // final defensive count check now also precedes every deletion.
                let decision = try snapshot.publishing(
                    in: currentEmbeddingState(isCancelled: Task.isCancelled),
                    chunkCount: refinedChunks.count,
                    embeddingCount: embeddings.count
                ) {
                    if let oldChunks = knowledgeRecord.chunks {
                        for chunk in oldChunks {
                            modelContext.delete(chunk)
                        }
                        knowledgeRecord.chunks?.removeAll()
                    } else {
                        knowledgeRecord.chunks = []
                    }

                    for (index, chunk) in refinedChunks.enumerated() {
                        let vector = embeddings[index]
                        let chunkModel = KnowledgeChunk(
                            text: chunk,
                            vector: vector,
                            knowledgeRecord: knowledgeRecord
                        )
                        knowledgeRecord.chunks?.append(chunkModel)
                    }

                    knowledgeRecord.isEmbedding = true
                    knowledgeRecord.lastEdited = Date()
                    do {
                        try modelContext.save()
                    } catch {
                        // A failed original save must not leave a success badge.
                        // Pending model changes remain under SwiftData authority.
                        knowledgeRecord.isEmbedding = false
                        throw error
                    }
                }
                switch decision {
                case .publish:
                    if snapshot.ownsRun(in: currentEmbeddingState(isCancelled: Task.isCancelled)) {
                        embeddingCompleted = true
                    }
                case .superseded:
                    break
                case .incomplete:
                    presentKnowledgeFailure("knowledge.lifecycle.result.incomplete")
                }
            } catch {
                guard snapshot.isCurrent(in: currentEmbeddingState(isCancelled: Task.isCancelled)) else {
                    return
                }
                embeddingCompleted = false
                presentKnowledgeFailure("knowledge.lifecycle.index.failed")
            }
        }
    }
}
