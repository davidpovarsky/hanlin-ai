import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import SwiftData

// MARK: - 主视图
struct PromptRepoView: View {
    @Query(sort: [SortDescriptor(\PromptRepo.position, order: .forward)]) private var promptTemps: [PromptRepo]
    @Environment(\.modelContext) private var modelContext
    
    @State private var showRenameDialog: Bool = false
    @State private var selectedItem: PromptRepo?
    @State private var showDetail: Bool = false
    @State private var searchText: String = ""
    
    var body: some View {
        List {
            if filteredPrompts.isEmpty {
                Section {
                    ContentUnavailableView {
                        VStack(spacing: 12) {
                            HanlinLivelyIconBadge(symbol: "text.bubble.fill", palette: .azureSky, size: 50)
                            Text(String(localized: "提示词库", bundle: HanlinLocalization.bundle))
                        }
                    } description: {
                        Text(String(localized: "在提示词库中提前编辑好提示词，在群聊中快速应用，提升对话效率并保持聊天记录的简洁清晰。", bundle: HanlinLocalization.bundle))
                    } actions: {
                        Button {
                            createAndOpenPrompt()
                        } label: {
                            Label(String(localized: "新增", bundle: HanlinLocalization.bundle), systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section {
                    ForEach(filteredPrompts, id: \.id) { item in
                        promptRow(for: item)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { deleteItem(item) } label: {
                                    Label(String(localized: "删除", bundle: HanlinLocalization.bundle), systemImage: "trash")
                                }
                                .tint(.hanlinHLRed)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button { startRenaming(item) } label: {
                                    Label(String(localized: "编辑标题", bundle: HanlinLocalization.bundle), systemImage: "pencil")
                                }
                                .tint(.hanlinHLBlue)
                            }
                            .contextMenu {
                                Button {
                                    selectedItem = item
                                    showDetail = true
                                } label: {
                                    Label(String(localized: "编辑内容", bundle: HanlinLocalization.bundle), systemImage: "square.and.pencil")
                                }
                                Button { startRenaming(item) } label: {
                                    Label(String(localized: "编辑标题", bundle: HanlinLocalization.bundle), systemImage: "pencil")
                                }
                                Button(role: .destructive) { deleteItem(item) } label: {
                                    Label(String(localized: "删除", bundle: HanlinLocalization.bundle), systemImage: "trash")
                                }
                            }
                    }
                    .onMove(perform: move)
                } footer: {
                    if searchText.isEmpty {
                        Text(String(localized: "在提示词库中提前编辑好提示词，在群聊中快速应用，提升对话效率并保持聊天记录的简洁清晰。", bundle: HanlinLocalization.bundle))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "提示词库", bundle: HanlinLocalization.bundle))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-prompt-library")
        .searchable(text: $searchText, prompt: String(localized: "搜索提示词", bundle: HanlinLocalization.bundle))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    createAndOpenPrompt()
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(String(localized: "新增", bundle: HanlinLocalization.bundle))
                }
            }
        }
        .sheet(isPresented: $showRenameDialog) {
            if let item = selectedItem {
                PromptTitleEditView(
                    title: Binding(
                        get: { item.presentation().name },
                        set: { item.editName($0) }
                    ),
                    isPresented: $showRenameDialog
                )
                .presentationDetents([.height(220), .medium])
                .onDisappear { try? modelContext.save() }
            }
        }
        .sheet(isPresented: $showDetail) {
            if let item = selectedItem {
                PromptDetailView(
                    title: Binding(
                        get: { item.presentation().name },
                        set: { item.editName($0) }
                    ),
                    content: Binding(
                        get: { item.presentation().content },
                        set: { item.editContent($0) }
                    ),
                    showDetail: $showDetail
                )
                .presentationDetents([.large])
                .onDisappear { try? modelContext.save() }
            }
        }
    }

    private func createAndOpenPrompt() {
        let newPosition = (promptTemps.first?.position ?? 0) - 1
        let newPrompt = PromptRepo(name: ComposerTemplateCopy.text("new.title"), content: "", position: newPosition)
        modelContext.insert(newPrompt)
        try? modelContext.save()
        selectedItem = newPrompt
        showDetail = true
    }

    private var filteredPrompts: [PromptRepo] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return promptTemps }
        let lowerSearch = trimmed.lowercased()
        return promptTemps.filter {
            let name = $0.presentation().name
            let content = $0.presentation().content
            return name.lowercased().contains(lowerSearch)
                || name.toPinyin().lowercased().contains(lowerSearch)
                || content.lowercased().contains(lowerSearch)
        }
    }

    private func promptRow(for item: PromptRepo) -> some View {
        Button {
            selectedItem = item
            showDetail = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                HanlinLivelyIconBadge(symbol: "text.bubble.fill", palette: .azureSky, size: 36)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(highlightedName(for: item))
                            .font(HanlinTypography.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(formattedDate(item.timestamp))
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(item.presentation().content.isEmpty
                         ? String(localized: "暂无内容", bundle: HanlinLocalization.bundle)
                         : item.presentation().content)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var prompts = promptTemps
        prompts.move(fromOffsets: source, toOffset: destination)
        for index in prompts.indices {
            prompts[index].position = index
        }
        try? modelContext.save()
    }

    private func deleteItem(_ item: PromptRepo) {
        modelContext.delete(item)
        let remaining = promptTemps.filter { $0.id != item.id }
        for index in remaining.indices {
            remaining[index].position = index
        }
        try? modelContext.save()
    }

    private func startRenaming(_ item: PromptRepo) {
        selectedItem = item
        showRenameDialog = true
    }

    private func highlightedName(for prompt: PromptRepo) -> AttributedString {
        let name = prompt.presentation().name
        var attributedString = AttributedString(name)
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSearch.isEmpty else { return attributedString }

        let lowerSearch = trimmedSearch.lowercased()
        let lowerName = name.lowercased()
        var matchFound = false
        var searchRange = lowerName.startIndex..<lowerName.endIndex
        while let range = lowerName.range(of: lowerSearch, options: .caseInsensitive, range: searchRange) {
            let nsRange = NSRange(range, in: name)
            if let attrRange = Range(nsRange, in: attributedString) {
                attributedString[attrRange].foregroundColor = .hanlinHLBlue
            }
            searchRange = range.upperBound..<lowerName.endIndex
            matchFound = true
        }

        if !matchFound {
            let pinyin = name.toPinyin()
            let lowerPinyin = pinyin.lowercased()
            if let rangeInPinyin = lowerPinyin.range(of: lowerSearch, options: .caseInsensitive) {
                var mapping: [Range<Int>] = []
                var currentIndex = 0
                for char in name {
                    let length = String(char).toPinyin().count
                    mapping.append(currentIndex..<currentIndex+length)
                    currentIndex += length
                }
                let startOffset = lowerPinyin.distance(from: lowerPinyin.startIndex, to: rangeInPinyin.lowerBound)
                let endOffset = lowerPinyin.distance(from: lowerPinyin.startIndex, to: rangeInPinyin.upperBound)
                for (i, charRange) in mapping.enumerated() where charRange.overlaps(startOffset..<endOffset) {
                    let charIndex = name.index(name.startIndex, offsetBy: i)
                    let nsRange = NSRange(charIndex...charIndex, in: name)
                    if let attrRange = Range(nsRange, in: attributedString) {
                        attributedString[attrRange].foregroundColor = .hanlinHLBlue
                    }
                }
            }
        }
        return attributedString
    }
}

// MARK: 编辑标题的视图
struct PromptTitleEditView: View {
    @Binding var title: String
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "标题", bundle: HanlinLocalization.bundle))) {
                    TextField(String(localized: "请输入新的标题", bundle: HanlinLocalization.bundle), text: $title)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle(String(localized: "编辑标题", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                        isPresented = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                        isPresented = false
                    }
                }
            }
        }
    }
}

// MARK: 多行输入抽屉 (Modern iOS 26 Native Editor)
struct PromptDetailView: View {
    @Environment(\.modelContext) private var modelContext
    var title: Binding<String>? = nil
    @Binding var content: String
    @Binding var showDetail: Bool
    @FocusState private var isTextFocused: Bool

    @State private var estimatedTokens: Int = 0
    @State private var showClearAlert: Bool = false
    @State private var original: String = ""
    @State private var showErrorAlert: Bool = false
    @State private var errorMessage: String = ""

    @State private var isOptimizing: Bool = false
    @State private var optimized: Bool = false
    @State private var optimizedMessage: String = ""

    @State private var translated: Bool = false
    @State private var isTranslating: Bool = false
    @State private var translatedMessage: String = ""

    @State private var ocred: Bool = false
    @State private var isOCR: Bool = false
    @State private var ocrImage: UIImage? = nil
    @State private var showImagePicker = false
    @State private var showCameraPicker = false

    private var isProcessingAI: Bool {
        isOptimizing || isTranslating || isOCR
    }

    var body: some View {
        NavigationStack {
            Form {
                if let title {
                    Section(String(localized: "标题", bundle: HanlinLocalization.bundle)) {
                        TextField(String(localized: "请输入新的标题", bundle: HanlinLocalization.bundle), text: title)
                    }
                }

                Section {
                    TextEditor(text: $content)
                        .focused($isTextFocused)
                        .frame(minHeight: 240)
                        .onChange(of: content) {
                            estimatedTokens = estimateTokens(for: content)
                            if optimized && content != optimizedMessage { optimized = false }
                            if translated && content != translatedMessage { translated = false }
                        }
                } footer: {
                    HStack(spacing: 8) {
                        if isProcessingAI {
                            ProgressView().controlSize(.mini)
                        }
                        Text("\(content.count) 字", bundle: HanlinLocalization.bundle)
                        Text("·")
                        Text("约 \(estimatedTokens) tokens", bundle: HanlinLocalization.bundle)
                    }
                    .font(HanlinTypography.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(title?.wrappedValue.isEmpty == false ? (title?.wrappedValue ?? "") : String(localized: "编辑内容", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            optimizeMessage()
                        } label: {
                            Label(
                                optimized ? String(localized: "恢复原文", bundle: HanlinLocalization.bundle) : String(localized: "优化", bundle: HanlinLocalization.bundle),
                                systemImage: optimized ? "arrow.uturn.backward" : "wand.and.stars"
                            )
                        }
                        .disabled(isProcessingAI || content.isEmpty)

                        Button {
                            translateMessage()
                        } label: {
                            Label(
                                translated ? String(localized: "恢复原文", bundle: HanlinLocalization.bundle) : String(localized: "翻译", bundle: HanlinLocalization.bundle),
                                systemImage: translated ? "arrow.uturn.backward" : "translate"
                            )
                        }
                        .disabled(isProcessingAI || content.isEmpty)

                        Divider()

                        Button {
                            showCameraPicker = true
                        } label: {
                            Label(String(localized: "拍摄照片", bundle: HanlinLocalization.bundle), systemImage: "camera")
                        }
                        .disabled(isProcessingAI)

                        Button {
                            showImagePicker = true
                        } label: {
                            Label(String(localized: "相册选择", bundle: HanlinLocalization.bundle), systemImage: "photo")
                        }
                        .disabled(isProcessingAI)

                        if !content.isEmpty {
                            Divider()
                            Button(role: .destructive) {
                                showClearAlert = true
                            } label: {
                                Label(String(localized: "清空", bundle: HanlinLocalization.bundle), systemImage: "trash")
                            }
                        }
                    } label: {
                        if isProcessingAI {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(hanlin: "Done") {
                        showDetail = false
                    }
                }
            }
            .alert(String(localized: "确认清空所有文本？", bundle: HanlinLocalization.bundle), isPresented: $showClearAlert) {
                Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
                Button(String(localized: "清空", bundle: HanlinLocalization.bundle), role: .destructive) { content = "" }
            }
            .alert(String(localized: "错误", bundle: HanlinLocalization.bundle), isPresented: $showErrorAlert) {
                Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
            .sheet(isPresented: $showCameraPicker) {
                OCRImagePicker(ocrImage: $ocrImage, sourceType: .camera)
                    .background(.black)
            }
            .sheet(isPresented: $showImagePicker) {
                OCRImagePicker(ocrImage: $ocrImage, sourceType: .photoLibrary)
                    .ignoresSafeArea()
            }
            .onChange(of: ocrImage) {
                if ocrImage != nil { processOCR() }
            }
            .onAppear {
                estimatedTokens = estimateTokens(for: content)
                if content.isEmpty { isTextFocused = true }
            }
        }
    }

    private func optimizeMessage() {
        Task {
            if optimized {
                if !original.isEmpty { content = original }
                optimized = false
            } else if !content.isEmpty {
                isOptimizing = true
                original = content
                do {
                    let optimizer = SystemOptimizer(context: modelContext)
                    optimizedMessage = try await optimizer.optimizePrompt(inputPrompt: content)
                    content = optimizedMessage
                    optimized = true
                } catch {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                }
                isOptimizing = false
            }
        }
    }

    private func translateMessage() {
        Task {
            if translated {
                if !original.isEmpty { content = original }
                translated = false
            } else if !content.isEmpty {
                isTranslating = true
                original = content
                do {
                    let optimizer = SystemOptimizer(context: modelContext)
                    translatedMessage = try await optimizer.translatePrompt(inputPrompt: content)
                    content = translatedMessage
                    translated = true
                } catch {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                }
                isTranslating = false
            }
        }
    }

    private func estimateTokens(for text: String) -> Int {
        let wordCount = text.split { $0.isWhitespace || $0.isPunctuation }.count
        return Int(ceil(Double(wordCount) * 1.2))
    }

    private func processOCR() {
        Task {
            guard let image = ocrImage else { return }
            ocred = false
            isOCR = true
            original = content
            do {
                let optimizer = SystemOptimizer(context: modelContext)
                let ocrMessage = try await optimizer.ocrPrompt(inputImage: image)
                if !content.isEmpty { content.append("\n") }
                content.append(ocrMessage)
                ocred = true
            } catch {
                errorMessage = error.localizedDescription
                showErrorAlert = true
            }
            ocrImage = nil
            isOCR = false
        }
    }
}
