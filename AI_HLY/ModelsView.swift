import HanlinLocalization
//
//  ModelSync.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 12/2/25.
//

import HanlinPlatformContracts
import SwiftUI
import SwiftData

struct ModelsView: View {
    var isPresentedInSheet: Bool = false
    @Environment(\.dismiss) private var dismiss
    // MARK: - 数据源与状态变量
    @Query var models: [AllModels] // 从数据库获取所有模型数据
    @Query var apiKeys: [APIKeys] // 读取所有 API Keys
    @State private var searchText: String = ""
    @ScaledMetric(relativeTo: .body) var size_30: CGFloat = 30
    @Environment(\.modelContext) private var context
    
    @State private var isEditing: Bool = false
    @State private var showLocalModelDownloadView = false
    @State private var showCoreAIModelImportView = false
    @State private var showAddAgentView = false
    @State private var showOnlineModelView = false
    @State private var modelToDelete: AllModels?
    @State private var showDeleteAlert: Bool = false
    @State private var isApplying = false
    @State private var showAPIKeyError = false
    @State private var errorMessage = ""
    
    // 编辑相关
    @State private var showEditDialog = false
    
    // 其他交互状态
    @State private var isFeedBack: Bool = false
    @State private var isSuccess: Bool = false
    
    @State private var selectedIdentity: String = "model"
    
    // MARK: - 筛选与排序
    var filteredModels: [AllModels] {
        // 1. 根据 API Key 可见性筛选
        let visibleCompanies = Set(apiKeys.filter { !$0.isHidden }.compactMap { $0.company })
        var filtered = models.filter { model in
            if HanlinCoreAIModelCatalogAdapter.isNative(model) { return true }
            if let company = model.company {
                return visibleCompanies.contains(company)
            }
            return false
        }
        
        // 2. 根据 Picker 选择的身份过滤
        filtered = filtered.filter { model in
            if let identity = model.identity, !identity.isEmpty {
                if selectedIdentity.lowercased() == "agent" {
                    return identity.lowercased() != "model"
                } else {
                    return identity.lowercased() == selectedIdentity.lowercased()
                }
            } else {
                return selectedIdentity.lowercased() == "none"
            }
        }
        
        // 3. 根据搜索词进行筛选与排序
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSearch.isEmpty {
            return filtered.sorted { ($0.position ?? 0) < ($1.position ?? 0) }
        } else {
            let lowercasedSearch = trimmedSearch.lowercased()
            return filtered.filter { model in
                guard let displayName = model.displayName, !displayName.isEmpty else { return false }
                let pinyinName = displayName.toPinyin()
                let lowerDisplayName = displayName.lowercased()
                let lowerPinyinName = pinyinName.lowercased()
                return lowerDisplayName.contains(lowercasedSearch) ||
                       lowerPinyinName.contains(lowercasedSearch)
            }
            .sorted { ($0.position ?? 0) < ($1.position ?? 0) }
        }
    }
    
    // MARK: - View Body
    var body: some View {
        NavigationStack {
            VStack {
                HanlinHostList {
                    modelsListSection
                }
            }
            .navigationTitle(selectedIdentity.lowercased() == "agent" ? String(localized: "智能体", bundle: HanlinLocalization.bundle) : String(localized: "模型", bundle: HanlinLocalization.bundle))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-models-list")
            .safeAreaInset(edge: .bottom) {
                // 底部额外留白区域
                Color.clear.frame(height: 75)
            }
            .searchable(text: $searchText, prompt: selectedIdentity.lowercased() == "agent" ? String(localized: "搜索智能体", bundle: HanlinLocalization.bundle) : String(localized: "搜索模型", bundle: HanlinLocalization.bundle))
            .toolbar {
                if isPresentedInSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "完成", bundle: HanlinLocalization.bundle)) {
                            dismiss()
                        }
                        .accessibilityIdentifier("hanlin-models-done")
                    }
                }
                // 中间 Picker 选择身份
                ToolbarItem(placement: .principal) {
                    Picker(String(localized: "身份选择", bundle: HanlinLocalization.bundle), selection: $selectedIdentity) {
                        Text(String(localized: "模型", bundle: HanlinLocalization.bundle)).tag("model")
                        Text(String(localized: "智能体", bundle: HanlinLocalization.bundle)).tag("agent")
                            .accessibilityIdentifier("hanlin-models-identity-agent")
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .frame(width: 200)
                    .accessibilityIdentifier("hanlin-models-identity-picker")
                }
                // 右侧编辑按钮
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { isEditing.toggle() }) {
                        Image(systemName: isEditing ? "checkmark.circle" : "line.3.horizontal")
                    }
                }
                // 左侧新增按钮
                ToolbarItem(placement: .navigationBarLeading) {
                    if isEditing {
                        Button {
                            resetModelPositionToDefault(context: context)
                        } label: {
                            Label(String(localized: "恢复默认排序", bundle: HanlinLocalization.bundle), systemImage: "arrow.up.arrow.down")
                        }
                    } else {
                        Menu {
                            Button {
                                showOnlineModelView = true
                            } label: {
                                Label(String(localized: "添加在线模型", bundle: HanlinLocalization.bundle), systemImage: "link.badge.plus")
                            }
                            Button {
                                showLocalModelDownloadView = true
                            } label: {
                                Label(String(localized: "添加本地模型", bundle: HanlinLocalization.bundle), systemImage: "externaldrive.badge.plus")
                            }
                            .accessibilityIdentifier("hanlin-models-add-local-model")
                            Button {
                                showCoreAIModelImportView = true
                            } label: {
                                Label(HanlinCoreAIModelImportText.string("Import Core AI model"), systemImage: "cpu")
                            }
                            .accessibilityIdentifier("hanlin-models-import-coreai")
                            Button {
                                showAddAgentView = true
                            } label: {
                                Label(String(localized: "添加新智能体", bundle: HanlinLocalization.bundle), systemImage: "person.badge.plus")
                            }
                            .accessibilityIdentifier("hanlin-models-add-agent")
                            NavigationLink(destination: APIKeysView()) {
                                Label(String(localized: "模型厂商设置", bundle: HanlinLocalization.bundle), systemImage: "key.2.on.ring")
                            }
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityIdentifier("hanlin-models-add-menu")
                    }
                }
            }
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            // 删除确认弹窗
            .alert(String(localized: "确定要删除此模型吗？", bundle: HanlinLocalization.bundle), isPresented: $showDeleteAlert, presenting: modelToDelete) { model in
                Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
                Button(String(localized: "删除", bundle: HanlinLocalization.bundle), role: .destructive) {
                    deleteModel(model)
                }
            }
            // Sheet 弹窗
            .sheet(isPresented: $showOnlineModelView) {
                AddOnlineModelView(isPresented: $showOnlineModelView)
            }
            .sheet(isPresented: $showLocalModelDownloadView) {
                LocalModelDownloadView()
            }
            .sheet(isPresented: $showCoreAIModelImportView) {
                HanlinCoreAIModelImportView()
            }
            .sheet(isPresented: $showAddAgentView) {
                AddAgentView(isPresented: $showAddAgentView)
            }
        }
    }
    
    // MARK: - 模型列表区块
    private var modelsListSection: some View {
        ForEach(filteredModels, id: \.id) { model in
            ModelRowView(
                model: model,
                size_30: size_30,
                highlightDisplayName: highlightDisplayName(for:),
                priceText: priceText(for:),
                priceColor: priceColor(for:),
                hasValidAPIKey: hasValidAPIKey(for:),
                saveChanges: { saveChanges() },
                onDelete: {
                    modelToDelete = model
                    showDeleteAlert = true
                },
                showAPIKeyError: $showAPIKeyError,
                errorMessage: $errorMessage,
                provider: apiKeys.first { $0.company == model.company }
            )
        }
        .onMove(perform: moveModel)
        .onAppear {
            initializeModelStates()
        }
        .alert(String(localized: "API Key 缺失", bundle: HanlinLocalization.bundle), isPresented: $showAPIKeyError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }
    
    /// 将 displayName 中与搜索词匹配的部分高亮显示
    private func highlightDisplayName(for model: AllModels) -> AnyView {
        // 如果 displayName 不存在或为空，直接返回 “Unknown”
        guard let displayName = model.displayName, !displayName.isEmpty else {
            return AnyView(
                Text("Unknown", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.headline)
                    .foregroundColor(.primary)
            )
        }
        
        // 可变富文本
        var attributedName = AttributedString(displayName)
        
        // 去除搜索词前后空格
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 如果搜索词不为空，则循环查找并高亮
        if !trimmedSearch.isEmpty {
            let lowerDisplayName = displayName.lowercased()
            let lowerSearch = trimmedSearch.lowercased()
            
            // 从头到尾循环查找所有匹配区间
            var startIndex = lowerDisplayName.startIndex
            while let range = lowerDisplayName.range(
                of: lowerSearch,
                options: .caseInsensitive,
                range: startIndex..<lowerDisplayName.endIndex
            ) {
                // 将 String.Range 转成 NSRange，再映射到 AttributedString
                let nsRange = NSRange(range, in: displayName)
                if let attrRange = Range<AttributedString.Index>(nsRange, in: attributedName) {
                    // 设置高亮颜色 (请确保 .hlBlue 在项目中存在或自行替换成别的颜色)
                    attributedName[attrRange].foregroundColor = .hanlinHLBlue
                }
                // 继续向后搜索
                startIndex = range.upperBound
            }
        }
        
        // 返回富文本视图
        return AnyView(
            Text(attributedName)
                .font(HanlinTypography.headline)
        )
    }
    
    // MARK: - 数据更新方法
    private func initializeModelStates() {
        var hasChanges = false
        for model in models {
            let hasKey = hasValidAPIKey(for: model)
            if !hasKey && !model.isHidden {
                model.isHidden = true
                hasChanges = true
            }
        }
        if hasChanges { saveChanges() }
    }
    
    private func moveModel(from source: IndexSet, to destination: Int) {
        var reorderedModels = filteredModels
        reorderedModels.move(fromOffsets: source, toOffset: destination)
        for (index, model) in reorderedModels.enumerated() {
            var positionIndex = index
            if model.identity == "agent" {
                positionIndex = index + 1000
            }
            model.position = positionIndex
        }
        do {
            try context.save()
        } catch {
            print("移动模型保存失败: \(error.localizedDescription)")
        }
    }
    
    private func deleteModel(_ model: AllModels) {
        guard model.systemProvision == false else {
            errorMessage = "\(model.displayName ?? "模型") 为系统预置模型，无法删除。"
            showAPIKeyError = true
            return
        }
        if model.company == "LOCAL", let modelPath = getLocalModelPath(for: model.name ?? "Unknown") {
            do {
                let fileManager = FileManager.default
                if fileManager.fileExists(atPath: modelPath) {
                    try fileManager.removeItem(atPath: modelPath)
                    print("已删除本地模型文件: \(modelPath)")
                } else {
                    print("文件不存在，无需删除: \(modelPath)")
                }
            } catch {
                print("删除本地模型文件失败: \(error.localizedDescription)")
            }
        }
        context.delete(model)
        do {
            try context.save()
        } catch {
            print("数据库删除失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 辅助方法
    private func hasValidAPIKey(for model: AllModels) -> Bool {
        if HanlinCoreAIModelCatalogAdapter.isNative(model) {
            // Credential-free visibility only; the producer owns runtime/resource admission.
            return true
        }
        if model.company?.uppercased() == "LOCAL" {
            return true // 本地模型无需 API Key
        }
        return apiKeys.contains { $0.company == model.company && !($0.resolvedKey?.isEmpty ?? true) }
    }
    
    private func priceText(for price: Int16) -> String {
        if price < 0 { return String(localized: "Price unknown", bundle: HanlinLocalization.bundle) }
        if price == 4 { return String(localized: "Paid", bundle: HanlinLocalization.bundle) }
        let currentLanguage = Locale.preferredLanguages.first ?? "zh-Hans"
        if currentLanguage.hasPrefix("zh") {
            switch price {
            case 0: return "免费"
            case 1: return "廉价"
            case 2: return "适中"
            default: return "昂贵"
            }
        } else {
            switch price {
            case 0: return "Free"
            case 1: return "Cheap"
            case 2: return "Moderate"
            default: return "Expensive"
            }
        }
    }
    
    private func priceColor(for price: Int16) -> Color {
        if price < 0 { return .secondary }
        switch price {
        case 0: return .green
        case 1: return .yellow
        case 2: return .orange
        default: return .red
        }
    }
    
    private func saveChanges() {
        do {
            try context.save()
        } catch {
            print("保存更改失败: \(error.localizedDescription)")
        }
    }
}


// 新建一个独立的行视图，负责展示模型信息及编辑 sheet 控制
struct ModelRowView: View {
    let model: AllModels
    let size_30: CGFloat
    let highlightDisplayName: (AllModels) -> AnyView
    let priceText: (Int16) -> String
    let priceColor: (Int16) -> Color
    let hasValidAPIKey: (AllModels) -> Bool
    let saveChanges: () -> Void
    let onDelete: () -> Void
    @Binding var showAPIKeyError: Bool
    @Binding var errorMessage: String
    /// Given where the list mixes providers, to mark the models of a shared account.
    var provider: APIKeys? = nil

    // 每行自己维护 sheet 展示状态
    @State private var showEditSheet = false
    @State private var isFeedBack: Bool = false

    private var isCoreAI: Bool { HanlinCoreAIModelCatalogAdapter.isNative(model) }

    var body: some View {
        HStack {
            if model.identity == "model" {
                if isCoreAI {
                    Image(systemName: "cpu")
                        .resizable()
                        .scaledToFit()
                        .frame(width: size_30, height: size_30)
                        .accessibilityHidden(true)
                } else {
                    Image(hanlinAsset: getCompanyIcon(for: model.company ?? "Unknown"))
                        .resizable()
                        .frame(width: size_30, height: size_30)
                }
            } else {
                Image(systemName: model.icon ?? "circle.dotted.circle")
                    .resizable()
                    .scaledToFill()
                    .frame(width: size_30, height: size_30)
                    .clipShape(Circle())
                    .overlay(
                        Group {
                            gradient(for: 0)
                            .mask(
                                Image(systemName: model.icon ?? "circle.dotted.circle")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: size_30, height: size_30)
                            )
                        }
                    )
            }

            VStack(alignment: .leading) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        highlightDisplayName(model)
                        if model.identity == "agent" {
                            let baseName = restoreBaseModelName(from: model.name ?? "Unknown")
                            Text("基于\(baseName)模型", bundle: HanlinLocalization.bundle)
                                .font(HanlinTypography.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
                HStack {
                    
                    if model.supportsToolUse {
                        Text(String(localized: "工具", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLBrown)
                    }
                    
                    if model.supportsMultimodal {
                        Text(String(localized: "视觉", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLTeal)
                    } else if model.supportsTextGen {
                        Text(String(localized: "文本", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.gray)
                    }
                    
                    if model.hasVerifiedImageOutput {
                        Text(String(localized: "生图", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLGreen)
                    }
                    
                    if model.supportsVoiceGen {
                        Text(String(localized: "语音", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLPink)
                    }
                    
                    if model.supportsReasoning {
                        Text(String(localized: "思考", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLPurple)
                    }
                    
                    if isCoreAI || model.company?.uppercased() == "LOCAL" {
                        Text(isCoreAI
                             ? String(localized: "On-Device", table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle)
                             : String(localized: "本地", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.hanlinHLOrange)
                    }
                    
                    Text(model.catalogPriceDescription ?? priceText(model.catalogPriceTier))
                        .font(HanlinTypography.caption)
                        .foregroundColor(priceColor(model.catalogPriceTier))
                }
                if let provider { HanlinSharedAccountBadge(provider: provider) }
                if isCoreAI && !HanlinCoreAIModelCatalogAdapter.runtimeAvailable {
                    Text(String(localized: "CoreAI is unavailable on this device.",
                                table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .hanlinSecondaryForeground()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            
            Toggle(hanlin: "", isOn: Binding(
                get: { !model.isHidden },
                set: { newValue in
                    if hasValidAPIKey(model) {
                        model.isHidden = !newValue
                        saveChanges()
                    } else {
                        let fallback = HanlinLocalization.bundle.preferredLocalizations.first == "he"
                            ? String(localized: "Model", bundle: HanlinLocalization.bundle) : "模型"
                        errorMessage = String(localized: "\(model.displayName ?? fallback) 需要有效的 API Key，请前往设置中添加。", bundle: HanlinLocalization.bundle)
                        showAPIKeyError = true
                    }
                }
            ))
            .labelsHidden()
            .hanlinHostTint(or: .hanlinHLBlue)
        }
        .padding(5)
        .accessibilityIdentifier("hanlin-model-row-\(model.id.uuidString.lowercased())")
        // 左滑编辑和右滑删除操作
        .swipeActions(edge: .trailing) {
            if model.systemProvision == false {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label(String(localized: "删除", bundle: HanlinLocalization.bundle), systemImage: "trash")
                }
                .tint(Color(.hanlinHLRed))
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                // 直接打开本行的编辑 sheet
                showEditSheet = true
            } label: {
                Label(String(localized: "编辑", bundle: HanlinLocalization.bundle), systemImage: "square.and.pencil")
            }
            .tint(Color(.hanlinHLBlue))
            .accessibilityIdentifier("hanlin-model-edit-\(model.id.uuidString.lowercased())")
        }
        // 本行独立的编辑 sheet
        .sheet(isPresented: $showEditSheet) {
            EditModelSheetView(model: model)
        }
    }
}
