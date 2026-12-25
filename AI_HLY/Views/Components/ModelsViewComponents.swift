import HanlinLocalization
import HanlinChatCore
import HanlinHostContracts
//
//  ModelsViewComponents.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 12/2/25.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct AddOnlineModelView: View {
    @Binding var isPresented: Bool
    @Environment(\.modelContext) private var context
    
    @Query(filter: #Predicate<APIKeys> {
        $0.company != nil &&
        $0.company != "LOCAL" &&
        $0.company != "HANLIN" &&
        $0.company != "HANLIN_OPEN" &&
        $0.isHidden == false
    })
    var apiKeys: [APIKeys]
    
    @Query var allModels: [AllModels]
    
    @State private var name: String = ""
    @State private var displayName: String = ""
    @State private var icon: String = "airplane.circle"
    @State private var price: Int16 = 0
    @State private var isHidden: Bool = false
    @State private var supportsTextGen: Bool = true
    @State private var supportsMultimodal: Bool = false
    @State private var supportsReasoning: Bool = false
    @State private var supportsReasoningChange: Bool = false
    @State private var supportsToolUse: Bool = false
    @State private var supportsImageGen: Bool = false
    @State private var selectedCompany: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var showProbeSheet = false
    @State private var probeItems: [CapabilityProbeItem] = []
    @State private var isProbing = false
    
    let availableIcons = getIconList()
    
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "基本信息", bundle: HanlinLocalization.bundle))) {
                    TextField(String(localized: "系统名称（用于API请求，参考官方API）", bundle: HanlinLocalization.bundle), text: $name)
                    TextField(String(localized: "显示名称（自定义）", bundle: HanlinLocalization.bundle), text: $displayName)
                    
                    HStack(spacing: 10) {
                        Image(systemName: "building.2")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)

                        Picker(String(localized: "模型厂商", bundle: HanlinLocalization.bundle), selection: $selectedCompany) {
                            ForEach(apiKeys, id: \.company) { apiKey in
                                Text(getCompanyName(for: apiKey))
                                    .tag(apiKey.company ?? "Unknown")
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
                
                Section(header: Text(String(localized: "价格", bundle: HanlinLocalization.bundle))) {
                    HStack(spacing: 10) {
                        Image(systemName: "yensign")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Picker(String(localized: "价格", bundle: HanlinLocalization.bundle), selection: $price) {
                            Text(String(localized: "免费", bundle: HanlinLocalization.bundle)).tag(Int16(0))
                            Text(String(localized: "廉价 (≤0.001/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(1))
                            Text(String(localized: "适中 (0.001-0.006/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(2))
                            Text(String(localized: "昂贵 (≥0.006/千tokens)", bundle: HanlinLocalization.bundle)).tag(Int16(3))
                        }
                        .pickerStyle(.menu)
                    }
                }
                
                Section(header: Text(String(localized: "功能支持", bundle: HanlinLocalization.bundle))) {
                    HStack(spacing: 10) {
                        Image(systemName: "eye.slash")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "默认隐藏模型", bundle: HanlinLocalization.bundle), isOn: $isHidden)
                    }
                    
                    // 自动模型能力探测按钮
                    Button {
                        Task {
                            await startProbe()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "wand.and.stars")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 20, height: 20)
                            Text(String(localized: "自动模型能力探测", bundle: HanlinLocalization.bundle))
                            Spacer()
                            if isProbing {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedCompany.isEmpty || isProbing)
                    
                    Text(String(localized: "注意：自动模型能力探测中可能有一定的API费用消耗", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundColor(.secondary)
                    
                    HStack(spacing: 10) {
                        Image(systemName: "character")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "支持文本生成", bundle: HanlinLocalization.bundle), isOn: $supportsTextGen)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "支持视觉理解", bundle: HanlinLocalization.bundle), isOn: $supportsMultimodal)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "atom")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "支持深度思考", bundle: HanlinLocalization.bundle), isOn: $supportsReasoning)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "lightbulb")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "思考模式可控", bundle: HanlinLocalization.bundle), isOn: $supportsReasoningChange)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "hammer")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "支持工具使用", bundle: HanlinLocalization.bundle), isOn: $supportsToolUse)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "camera.aperture")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundColor(.hanlinHLBluefont)
                        Toggle(String(localized: "图像生成模型", bundle: HanlinLocalization.bundle), isOn: $supportsImageGen)
                    }
                }
                .tint(.hanlinHLBlue)
            }
            .navigationTitle(String(localized: "添加在线模型", bundle: HanlinLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                        isPresented = false
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                        saveModel()
                    }
                }
            }
            .alert(String(localized: "错误", bundle: HanlinLocalization.bundle), isPresented: $showAlert) {
                Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
            .sheet(isPresented: $showProbeSheet) {
                CapabilityProbeSheet(
                    items: probeItems,
                    onClose: { showProbeSheet = false }
                )
            }
        }
    }
    
    /// 获取当前最大 position 并 +1
    private var nextPosition: Int {
        return (allModels.map { $0.position ?? 999 }.max() ?? 0) + 1
    }
    
    /// 开始自动探测
    private func startProbe() async {
        let baseName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseName.isEmpty, !selectedCompany.isEmpty else { return }
        
        // 初始化探测项
        probeItems = ModelCapabilityProbeStep.allCases.map { step in
            CapabilityProbeItem(step: step, status: .pending, message: nil)
        }
        
        isProbing = true
        showProbeSheet = true
        
        do {
            let summary = try await ModelRefreshService.probeModelCapabilities(
                modelId: baseName,
                company: selectedCompany,
                context: context
            ) { step, status, message in
                // 更新探测状态
                Task { @MainActor in
                    if let index = probeItems.firstIndex(where: { $0.step == step }) {
                        probeItems[index].status = status
                        probeItems[index].message = message
                    }
                }
            }
            
            // 根据探测结果更新开关
            await MainActor.run {
                supportsTextGen = summary.capabilities.supportsTextGen
                supportsMultimodal = summary.capabilities.supportsMultimodal
                supportsReasoning = summary.capabilities.supportsReasoning
                supportsReasoningChange = summary.capabilities.supportReasoningChange
                supportsToolUse = summary.capabilities.supportsToolUse
                supportsImageGen = summary.capabilities.supportsImageGen
                isProbing = false
            }
        } catch {
            await MainActor.run {
                alertMessage = "探测失败: \(error.localizedDescription)"
                showAlert = true
                isProbing = false
            }
        }
    }
    
    private func saveModel() {
        // 清除前后空格
        let baseName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        // 系统语言（简单检测，只识别前缀 "zh"）
        let isChinese = Locale.current.language.languageCode?.identifier == "zh"

        // 必填项校验
        guard !baseName.isEmpty else {
            alertMessage = isChinese ? "请填写系统名称！" : "Please enter the system name!"
            showAlert = true
            return
        }

        guard !baseDisplayName.isEmpty else {
            alertMessage = isChinese ? "请填写显示名称！" : "Please enter the display name!"
            showAlert = true
            return
        }

        guard !selectedCompany.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            alertMessage = isChinese ? "请选择模型厂商！" : "Please select a model vendor!"
            showAlert = true
            return
        }

        // Keep the routing identifier unique; the display name is the user's label.
        let uniqueUUID = UUID().uuidString
        let trimmedName = baseName + "_repeat_\(uniqueUUID)"
        let trimmedDisplayName = baseDisplayName
        
        // 设置厂商信息
        let finalCompany: String = {
            if selectedCompany.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return apiKeys.first?.company ?? "Unknown"
            }
            return selectedCompany
        }()
        
        let finalIdentity = "model"
        
        // 创建新模型
        let newModel = AllModels(
            name: trimmedName,
            displayName: trimmedDisplayName,
            identity: finalIdentity,
            position: nextPosition,
            company: finalCompany,
            price: price,
            isHidden: isHidden,
            supportsSearch: true,
            supportsTextGen: supportsTextGen,
            supportsMultimodal: supportsMultimodal,
            supportsReasoning: supportsReasoning,
            supportReasoningChange: supportsReasoningChange,
            supportsImageGen: supportsImageGen,
            supportsToolUse: supportsToolUse,
            systemProvision: false
        )
        
        context.insert(newModel)
        
        do {
            try context.save()
        } catch {
            alertMessage = isChinese ? "保存失败: \(error.localizedDescription)" : "Failed to save: \(error.localizedDescription)"
            showAlert = true
            return
        }
        
        isPresented = false
    }
}

// 本地模型结构
struct LocalModelInfo {
    var name: String
    var displayName: String
    var space: String
    var icon: String
    var url_model: String
    var url_hugging: String
}

enum DownloadSource: String, CaseIterable {
    case modelscope = "魔塔社区"
    case huggingface = "HuggingFace"
}

struct LocalModelDownloadView: View {
    @Environment(\.modelContext) private var context
    @StateObject private var downloadManager = DownloadManager.shared
    @State private var selectedSource: DownloadSource = .modelscope
    
    @Query var apiKeys: [APIKeys]
    
    @State private var availableModels: [LocalModelInfo] = [
        LocalModelInfo(
            name: "Qwen3-0.6B-Q4_K_M",
            displayName: "Qwen3-0.6B-Q4_K_M",
            space: "484.22MB",
            icon: "qwen",
            url_model: "https://modelscope.cn/models/lmstudio-community/Qwen3-0.6B-GGUF/resolve/master/Qwen3-0.6B-Q4_K_M.gguf",
            url_hugging: "https://huggingface.co/lmstudio-community/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf?download=true"
        ),
        LocalModelInfo(
            name: "Qwen3-1.7B-Q4_K_M",
            displayName: "Qwen3-1.7B-Q4_K_M",
            space: "1.28GB",
            icon: "qwen",
            url_model: "https://modelscope.cn/models/lmstudio-community/Qwen3-1.7B-GGUF/resolve/master/Qwen3-1.7B-Q4_K_M.gguf",
            url_hugging: "https://huggingface.co/lmstudio-community/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf?download=true"
        ),
        LocalModelInfo(
            name: "Qwen3-4B-Q4_K_M",
            displayName: "Qwen3-4B-Q4_K_M",
            space: "2.10GB",
            icon: "qwen",
            url_model: "https://modelscope.cn/models/lmstudio-community/Qwen3-4B-GGUF/resolve/master/Qwen3-4B-Q4_K_M.gguf",
            url_hugging: "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf?download=true"
        ),
        LocalModelInfo(
            name: "Gemma-3-1B-Q4_K_M",
            displayName: "Gemma-3-1B-Q4_K_M",
            space: "806MB",
            icon: "google",
            url_model: "https://modelscope.cn/models/lmstudio-community/gemma-3-1b-it-GGUF/resolve/master/gemma-3-1b-it-Q4_K_M.gguf",
            url_hugging: "https://huggingface.co/lmstudio-community/gemma-3-1b-it-GGUF/resolve/main/gemma-3-1b-it-Q4_K_M.gguf?download=true"
        ),
        LocalModelInfo(
            name: "Gemma-3-4B-Q4_K_M",
            displayName: "Gemma-3-4B-Q4_K_M",
            space: "2.49GB",
            icon: "google",
            url_model: "https://modelscope.cn/models/lmstudio-community/gemma-3-4b-it-GGUF/resolve/master/gemma-3-4b-it-Q4_K_M.gguf",
            url_hugging: "https://huggingface.co/lmstudio-community/gemma-3-4b-it-GGUF/resolve/main/gemma-3-4b-it-Q4_K_M.gguf?download=true"
        )
    ]
    
    @State private var downloadingModel: String?
    @State private var downloadProgress: [String: Double] = [:]
    @State private var isDownloading = false
    @Query(filter: #Predicate<AllModels> { $0.company == "LOCAL" }) private var localModels: [AllModels]
    @Query var allModels: [AllModels]
    
    @State private var isShowingFileImporter = false
    @State private var selectedFileURL: URL?
    @State private var isShowingRenameDialog = false
    @State private var newModelName: String = ""
    @State private var showConflictAlert = false
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .center) {
                        Image(systemName: "externaldrive")
                            .font(HanlinTypography.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.hanlinHLBluefont)
                            .padding()
                        
                        Text(String(localized: "本地模型还属于测试阶段，暂不支持视觉功能等，输出也可能存在问题，将在后期修复优化。如果下载后需要删除，可以直接在模型列表进行删除，本地文件会随之一起删除。模型文件来自于魔塔社区或HuggingFace，本软件对模型输出结果不负有任何责任。请结合自己的设备性能合理下载，若超出设备承受能力，可能会出现闪退、卡死等现象。", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.bottom)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                
                Section(header: Text(String(localized: "快速下载本地模型", bundle: HanlinLocalization.bundle))) {
                    Picker(String(localized: "下载源", bundle: HanlinLocalization.bundle), selection: $selectedSource) {
                        ForEach(DownloadSource.allCases, id: \.self) { source in
                            Text(source.rawValue)
                        }
                    }
                    ForEach(availableModels, id: \.name) { model in
                        HStack {
                            Image(hanlinAsset: model.icon)
                                .resizable()
                                .frame(width: 40, height: 40)
                            
                            VStack(alignment: .leading) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(model.displayName)
                                        .font(HanlinTypography.headline)
                                }
                                Text(model.space)
                                    .font(HanlinTypography.caption)
                            }
                            
                            Spacer()
                            
                            DownloadButtonView(
                                model: model,
                                progress: downloadManager.downloadProgress[model.name],
                                isDownloaded: isModelDownloaded(model.name),
                                onDownload: {
                                    let selectedURL = (selectedSource == .modelscope) ? model.url_model : model.url_hugging
                                    downloadManager.downloadModel(model, from: selectedURL)
                                },
                                onCancel: {
                                    downloadManager.cancelDownload(for: model)
                                }
                            )
                        }
                    }
                }
                
                Section(header: Text(String(localized: "上传 GGUF 文件以使用本地模型", bundle: HanlinLocalization.bundle))){
                    Button(action: {
                        isShowingFileImporter = true
                    }) {
                        HStack {
                            Image(systemName: "externaldrive.badge.plus")
                            Text(String(localized: "上传本地模型文件(.gguf)", bundle: HanlinLocalization.bundle))
                        }
                    }
                    .fileImporter(
                        isPresented: $isShowingFileImporter,
                        allowedContentTypes: [UTType(filenameExtension: "gguf")!],
                        allowsMultipleSelection: false
                    ) { result in
                        switch result {
                        case .success(let urls):
                            if let url = urls.first {
                                // 默认名称取自文件名（不含扩展名）
                                newModelName = url.deletingPathExtension().lastPathComponent
                                selectedFileURL = url
                                isShowingRenameDialog = true
                            }
                        case .failure(let error):
                            print("选择文件失败: \(error.localizedDescription)")
                        }
                    }
                    .sheet(isPresented: $isShowingRenameDialog) {
                        RenameModelView(newModelName: $newModelName, onCancel: {
                            isShowingRenameDialog = false
                            selectedFileURL = nil
                        }, onConfirm: {
                            // 检查名称冲突：查询本地数据库中是否已存在相同名称
                            if localModels.contains(where: { $0.name == newModelName }) ||
                                allModels.contains(where: { $0.name == newModelName }) {
                                showConflictAlert = true
                            } else {
                                guard let fileURL = selectedFileURL else { return }
                                // 开始拷贝，设置加载状态
                                DispatchQueue.global(qos: .userInitiated).async {
                                    let destinationURL = getModelDirectory().appendingPathComponent("\(newModelName).gguf")
                                    do {
                                        let fileManager = FileManager.default
                                        if fileManager.fileExists(atPath: destinationURL.path) {
                                            try fileManager.removeItem(at: destinationURL)
                                        }
                                        try fileManager.copyItem(at: fileURL, to: destinationURL)
                                        
                                        // 构造新的数据库模型（这里可根据需要调整属性）
                                        let newModel = AllModels(
                                            name: newModelName,
                                            displayName: newModelName,
                                            identity: "model",
                                            position: nextPosition,
                                            company: "LOCAL",
                                            price: 0,
                                            systemProvision: false
                                        )
                                        
                                        DispatchQueue.main.async {
                                            context.insert(newModel)
                                            try? context.save()
                                            print("本地模型存入数据库: \(newModelName)")
                                            isShowingRenameDialog = false
                                            selectedFileURL = nil
                                        }
                                    } catch {
                                        DispatchQueue.main.async {
                                            print("文件复制失败: \(error.localizedDescription)")
                                        }
                                    }
                                }
                            }
                        })
                        .alert(isPresented: $showConflictAlert) {
                            Alert(title: Text(String(localized: "名称冲突", bundle: HanlinLocalization.bundle)),
                                  message: Text(String(localized: "模型名称已存在，请修改名称后重试。", bundle: HanlinLocalization.bundle)),
                                  dismissButton: .default(Text(String(localized: "确定", bundle: HanlinLocalization.bundle))))
                        }
                    }
                }
                
            }
            .navigationTitle(String(localized: "本地模型(Beta)", bundle: HanlinLocalization.bundle))
            .onReceive(NotificationCenter.default.publisher(for: .downloadCompleted)) { notification in
                if let modelName = notification.object as? String {
                    saveModelToDatabase(name: modelName)
                }
            }
        }
    }
    
    /// 判断模型是否已下载
    private func isModelDownloaded(_ modelName: String) -> Bool {
        return localModels.contains(where: { $0.name == modelName })
    }
    
    private var nextPosition: Int {
        return (allModels.map { $0.position ?? 999 }.max() ?? 0) + 1
    }
    
    /// 存入数据库
    private func saveModelToDatabase(name: String) {
        
        guard let model = availableModels.first(where: { $0.name == name }) else { return }
        
        let newModel = AllModels(
            name: model.name,
            displayName: model.displayName,
            identity: "model",
            position: nextPosition,
            company: "LOCAL",
            price: 0,
            systemProvision: false
        )
        
        if model.name.contains("DeepSeek-R1") {
            newModel.supportsReasoning = true
        }
        
        // 插入本地模型
        context.insert(newModel)
        
        // 更新 "LOCAL" 相关的 APIKeys，将 isHidden 设为 false
        for apiKey in apiKeys where apiKey.company == "LOCAL" {
            apiKey.isHidden = false
        }
        
        try? context.save()
        print("模型存入数据库: \(model.name)，并更新 LOCAL 相关 APIKeys")
    }
}

/// 用于名称编辑的子视图
struct RenameModelView: View {
    @Binding var newModelName: String
    var onCancel: () -> Void
    var onConfirm: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                
                Text(String(localized: "请输入模型名称", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.fixed(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                    .padding(.horizontal)
                
                TextField(String(localized: "模型名称", bundle: HanlinLocalization.bundle), text: $newModelName)
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                    .padding(.horizontal)
                
                HStack(spacing: 20) {
                    Button(action: onCancel) {
                        Text(String(localized: "取消", bundle: HanlinLocalization.bundle))
                            .foregroundColor(.hanlinHLBlue)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.hanlinHLBlue.opacity(0.2))
                            .cornerRadius(20)
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: onConfirm) {
                        Text(String(localized: "确定", bundle: HanlinLocalization.bundle))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.hanlinHLBlue)
                            .cornerRadius(20)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)
                
                Text(String(localized: "由于需要拷贝模型文件，上传后根据上传的模型大小，等待一段时间后才会在数据库中看见上传的本地模型。", bundle: HanlinLocalization.bundle))
                    .padding(.horizontal)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding()
            .navigationTitle(String(localized: "编辑模型名称", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct DownloadButtonView: View {
    var model: LocalModelInfo
    var progress: Double?
    var isDownloaded: Bool
    var onDownload: () -> Void
    var onCancel: () -> Void
    
    var body: some View {
        HStack {
            
            if let pro = progress {
                Text("\(Int(pro))%", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.caption)
                    .foregroundColor(.hanlinHLBluefont)
            }
            
            if isDownloaded {
                Text(String(localized: "已下载", bundle: HanlinLocalization.bundle))
                    .foregroundColor(.gray)
                    .font(HanlinTypography.caption)
            } else {
                Button(action: {
                    if progress == nil {
                        onDownload() // 开始下载
                    } else {
                        onCancel() // 取消下载
                    }
                }) {
                    ZStack(alignment: .center) {
                        if let progress = progress {
                            Image(systemName: "pause.circle")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .foregroundColor(.hanlinHLBluefont)
                            
                            Circle()
                                .stroke(Color(.systemGray5), lineWidth: 4)
                                .frame(width: 27, height: 27)
                            
                            Circle()
                                .trim(from: 0, to: CGFloat(progress / 100))
                                .stroke(Color.hanlinHLBluefont, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 27, height: 27)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 31, height: 31)
                                .foregroundColor(.hanlinHLBluefont)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AddAgentView: View {
    @Binding var isPresented: Bool
    @Environment(\.modelContext) private var modelContext
    
    @Query(filter: #Predicate<AllModels> {
        $0.identity == "model" &&
        $0.supportsTextGen == true
    })
    var baseModel: [AllModels]
    
    @Query var apiKeys: [APIKeys]
    
    @Query var allModels: [AllModels]
    
    @State private var displayName: String = ""
    @State private var icon: String = "circle.dotted.circle"
    @State private var characterDesign: String = ""
    @State private var isHidden: Bool = false
    @State private var selectedModel: AllModels? = nil
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var showIconSheet: Bool = false
    @State private var isFeedBack: Bool = false
    @State private var voiceExpanded: Bool = false
    @State private var inputExpanded: Bool = false
    @State private var promptAutofill = HanlinAgentPromptAutofill()
    private var autoFilling: Bool { promptAutofill.isRunning }
    private var autoFilled: Bool { promptAutofill.canUndo(for: promptAutofillSnapshot) }

    @Query(filter: #Predicate<ChatRecords> { $0.agentCreationDraftData != nil },
           sort: \ChatRecords.lastEdited, order: .reverse) private var authoringRecords: [ChatRecords]
    @SceneStorage("hanlin.new-agent.authoring-conversation") private var lastConversation = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var draftHandle: HanlinNewAgentDrafts.Handle?
    @State private var lastPersisted: HanlinNewAgentDrafts.Value?
    @State private var authoringGoal = ""
    @State private var pendingReview: HanlinAgentCreationResult?
    @State private var unavailableModelID: UUID?
    @State private var loaded = false
    @State private var closed = false
    @State private var authoringSource: HanlinAgentAuthoringSource?
    @State private var generatedProfileID: UUID?
    @State private var saveRequest: UUID?
    @State private var agentConfiguration = HanlinAgentProfile(
        name: "", model: .init(provider: "", modelID: ""))

    private var agentProfileBinding: Binding<HanlinAgentProfile> {
        Binding(get: {
            var result = agentConfiguration
            result.name = displayName
            result.icon = icon
            result.instructions = characterDesign
            if let selectedModel {
                result.model = .init(provider: selectedModel.company ?? "", modelID: restoreBaseModelName(from: selectedModel.name ?? ""))
            }
            return result
        }, set: { updated in
            agentConfiguration = updated
            displayName = updated.name
            icon = updated.icon
            characterDesign = updated.instructions
            selectedModel = baseModel.first {
                $0.company == updated.model.provider && restoreBaseModelName(from: $0.name ?? "") == updated.model.modelID
            }
        })
    }

    private var promptAutofillSnapshot: HanlinAgentPromptAutofill.Snapshot? {
        guard loaded, !closed, saveRequest == nil else { return nil }
        return .init(context: ObjectIdentifier(modelContext), row: nil,
                     profileID: agentConfiguration.id, name: displayName,
                     instructions: characterDesign)
    }

    let availableIcons = getIconList()
    
    var filteredBaseModel: [AllModels] {
        let visibleCompanies = Set(apiKeys.filter { !$0.isHidden }.compactMap { $0.company })
        return baseModel.filter { model in
            if HanlinCoreAIModelCatalogAdapter.isNative(model) { return true }
            if let company = model.company {
                return visibleCompanies.contains(company)
            }
            return false
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                let available = authoringRecords.filter { record in
                    record.id != draftHandle?.id && HanlinNewAgentDrafts.openDraftName(record) != nil
                }
                if !available.isEmpty {
                    Section(HanlinAgentEditorText.string("Saved drafts")) {
                        ForEach(available) { record in
                            if let id = record.id, let name = HanlinNewAgentDrafts.openDraftName(record) {
                                Button(name) { switchDraft(to: id) }
                            }
                        }
                    }
                }
                // 头像区域
                Section {
                    HStack {
                        Spacer()
                        Button(action: {
                            showIconSheet = true
                        }) {
                            Image(systemName: icon)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 80, height: 80)
                                .clipShape(Circle())
                                .overlay(
                                    Group {
                                        gradient(for: 0)
                                        .mask(
                                            Image(systemName: icon)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 80, height: 80)
                                        )
                                    }
                                )
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                
                // 智能体名称
                Section(header: Text(String(localized: "智能体名称", bundle: HanlinLocalization.bundle))) {
                    TextField(String(localized: "输入名称", bundle: HanlinLocalization.bundle), text: $displayName)
                        .accessibilityIdentifier("hanlin-agent-editor-name")
                }
                
                // 智能体名称与人物设定
                Section(header: Text(String(localized: "智能体设定", bundle: HanlinLocalization.bundle))) {
                    
                    TextEditor(text: $characterDesign)
                        .frame(height: 150)
                    
                    HStack(spacing: 8) {
                        
                        Button(action: {
                            isFeedBack.toggle()
                            guard let snapshot = promptAutofillSnapshot else { return }
                            if let original = promptAutofill.takeUndo(for: snapshot) {
                                characterDesign = original
                            } else {
                                promptAutofill.begin(snapshot)
                            }
                        }) {
                            if autoFilling {
                                
                                ProgressView() // 显示加载指示器
                                    .frame(width: 25, height: 25)
                                    .background(Capsule().fill(Color(.hanlinHLBluefont).opacity(0.1)))
                                Text(String(localized: "正在填写", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(.hanlinHLBluefont)
                                
                            } else if autoFilled {
                                
                                Image(systemName: "arrow.uturn.backward.circle")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 25, height: 25)
                                    .foregroundColor(.hanlinHLBluefont)
                                
                                Text(String(localized: "撤销填写", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(.hanlinHLBluefont)
                                
                            } else {
                                
                                Image(systemName: "pencil.circle")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 25, height: 25)
                                    .foregroundColor(displayName.isEmpty ? .gray : .hanlinHLBluefont)
                                
                                Text(String(localized: "自动填写", bundle: HanlinLocalization.bundle))
                                    .font(HanlinTypography.caption)
                                    .foregroundColor(displayName.isEmpty ? .gray : .hanlinHLBluefont)
                                
                            }
                        }
                        .disabled(autoFilling || displayName.isEmpty)
                        .buttonStyle(.plain)
                        .hanlinFeedback(.impact, trigger: isFeedBack)
                        
                        Spacer()
                        
                        Text(String(localized: "输入工具", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundColor(.gray)
                        
                        Button(action: {
                            isFeedBack.toggle()
                            voiceExpanded.toggle()
                        }) {
                            Image(systemName: "microphone.circle")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 25, height: 25)
                                .foregroundColor(.hanlinHLBluefont)
                        }
                        .buttonStyle(.plain)
                        .hanlinFeedback(.impact, trigger: isFeedBack)
                        
                        Button(action: {
                            isFeedBack.toggle()
                            inputExpanded.toggle()
                        }) {
                            Image(systemName: inputExpanded ? "chevron.down.circle" : "chevron.up.circle")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 25, height: 25)
                                .foregroundColor(.hanlinHLBluefont)
                                .symbolEffect(.bounce, value: inputExpanded)
                        }
                        .buttonStyle(.plain)
                        .hanlinFeedback(.impact, trigger: isFeedBack)
                    }
                }
                
                // 基座模型选择
                Section(header: Text(String(localized: "基础模型", bundle: HanlinLocalization.bundle))) {
                    Picker(String(localized: "选择基础模型", bundle: HanlinLocalization.bundle), selection: $selectedModel) {
                        ForEach(filteredBaseModel, id: \.id) { model in
                            Text(model.presentationName)
                                .tag(model as AllModels?)
                        }
                    }
                    .accessibilityIdentifier("hanlin-agent-base-model-picker")
                    if let model = selectedModel {
                        BaseModelCardView(model: model)
                    } else if unavailableModelID != nil {
                        Text(HanlinAgentEditorText.string("The saved base model is unavailable.")).foregroundStyle(.secondary)
                    }
                }
                
                HanlinAgentCreationSection(model: selectedModel, profile: agentProfileBinding.wrappedValue,
                    authoringConversation: { try persistDraft().id }, goal: $authoringGoal, result: $pendingReview) { result in
                    promptAutofill.invalidate()
                    agentProfileBinding.wrappedValue = result.proposal.profile
                    generatedProfileID = result.proposal.profile.id
                    authoringSource = result.source
                }
                .id(agentConfiguration.id)

                Section {
                    NavigationLink {
                        HanlinAgentConfigurationView(profile: agentProfileBinding)
                    } label: {
                        Label(HanlinAgentEditorText.string("Agent configuration"), systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("hanlin-agent-configuration")
                }

                // 默认隐藏设置
                Section(header: Text(String(localized: "显示设置", bundle: HanlinLocalization.bundle))) {
                    Toggle(String(localized: "默认隐藏智能体", bundle: HanlinLocalization.bundle), isOn: $isHidden)
                }
                .tint(.hanlinHLBlue)
                if draftHandle != nil {
                    Button(HanlinAgentEditorText.string("Discard draft"), role: .destructive) { discardDraft() }
                        .accessibilityIdentifier("hanlin-agent-add-discard-draft")
                }
            }
            .accessibilityIdentifier("hanlin-agent-add-form")
            .onAppear { restorePreviousDraft() }
            .task(id: promptAutofill.request?.id) {
                guard let request = promptAutofill.request else { return }
                await promptAutofill.run(request, current: { promptAutofillSnapshot },
                    operation: { name in
                        try await SystemOptimizer(context: modelContext).autoFillCharacterPrompt(inputName: name)
                    }, apply: { characterDesign = $0 }, reportError: showDraftError)
            }
            .task(id: currentDraft) {
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    try persistChanges()
                } catch {
                    if !Task.isCancelled { showDraftError(error) }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { do { try persistChanges() } catch { showDraftError(error) } }
            }
            .onDisappear {
                promptAutofill.invalidate()
                do { try persistChanges() } catch { showDraftError(error) }
            }
            .interactiveDismissDisabled(loaded && !closed && lastPersisted != currentDraft)
            .disabled(saveRequest != nil)
            .navigationTitle(String(localized: "添加智能体", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(HanlinAgentEditorText.string("Close")) {
                        do {
                            try persistChanges()
                            promptAutofill.invalidate()
                            closed = true
                            isPresented = false
                        } catch { showDraftError(error) }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                        if saveRequest == nil {
                            promptAutofill.invalidate()
                            saveRequest = UUID()
                        }
                    }
                }
            }
            .task(id: saveRequest) {
                guard saveRequest != nil else { return }
                await saveModel()
                saveRequest = nil
            }
            .alert(String(localized: "错误", bundle: HanlinLocalization.bundle), isPresented: $showAlert) {
                Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .sheet(isPresented: $showIconSheet) {
                IconSelectionView(icons: availableIcons, selectedIcon: $icon)
            }
            // 辅助输入 Sheet（文本输入）
            .sheet(isPresented: $inputExpanded) {
                BottomSheetView(message: $characterDesign, isExpanded: $inputExpanded)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            // 辅助输入 Sheet（语音输入）
            .sheet(isPresented: $voiceExpanded) {
                VoiceInputView(message: $characterDesign, voiceExpanded: $voiceExpanded)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }
    
    private var currentDraft: HanlinNewAgentDrafts.Value {
        let profile = agentProfileBinding.wrappedValue
        return .init(profile: profile, selectedModelID: selectedModel?.id ?? unavailableModelID, hidden: isHidden,
            goal: authoringGoal, review: pendingReview, source: generatedProfileID == profile.id ? authoringSource : nil)
    }

    private func persistDraft() throws -> HanlinNewAgentDrafts.Handle {
        guard loaded, !closed else { throw HanlinAgentProfileError.revisionConflict }
        let draft = currentDraft
        if let draftHandle, draft == lastPersisted {
            guard try HanlinNewAgentDrafts.load(draftHandle.id, in: modelContext.container)?.0 == draftHandle else {
                throw HanlinAgentProfileError.revisionConflict
            }
            return draftHandle
        }
        let handle = try HanlinNewAgentDrafts.save(draft, replacing: draftHandle, in: modelContext.container)
        draftHandle = handle
        lastPersisted = draft
        lastConversation = handle.id.uuidString
        return handle
    }

    private func persistChanges() throws {
        if loaded && !closed && lastPersisted != currentDraft { _ = try persistDraft() }
    }

    private func restorePreviousDraft() {
        guard !loaded else { return }
        lastPersisted = currentDraft
        if let id = UUID(uuidString: lastConversation) {
            do { try restoreDraft(id) } catch { lastConversation = ""; showDraftError(error) }
        }
        loaded = true
    }

    private func restoreDraft(_ id: UUID) throws {
        guard let (handle, draft) = try HanlinNewAgentDrafts.load(id, in: modelContext.container) else {
            lastConversation = ""
            return
        }
        promptAutofill.invalidate()
        agentProfileBinding.wrappedValue = draft.profile
        selectedModel = baseModel.first { $0.id == draft.selectedModelID && !$0.isDeleted }
        unavailableModelID = selectedModel == nil ? draft.selectedModelID : nil
        isHidden = draft.hidden
        authoringGoal = draft.goal
        pendingReview = draft.review
        authoringSource = draft.source
        generatedProfileID = draft.source == nil ? nil : draft.profile.id
        draftHandle = handle
        lastPersisted = currentDraft
        lastConversation = id.uuidString
    }

    private func switchDraft(to id: UUID) {
        do {
            try persistChanges()
            try restoreDraft(id)
        } catch { showDraftError(error) }
    }

    private func discardDraft() {
        guard let draftHandle else { return }
        do {
            try HanlinNewAgentDrafts.discard(draftHandle, in: modelContext.container)
            promptAutofill.invalidate()
            closed = true
            lastConversation = ""
            isPresented = false
        } catch { showDraftError(error) }
    }

    private func showDraftError(_ error: Error) {
        alertMessage = error.localizedDescription
        showAlert = true
    }

    /// 获取当前最大 position 并 +1
    private var nextPosition: Int {
        return (allModels.map { $0.position ?? 999 }.max() ?? 0) + 1
    }
    
    private func saveModel() async {
        guard let base = selectedModel else {
            alertMessage = HanlinAgentEditorText.string("Choose a base model.")
            showAlert = true
            return
        }
        var profile = agentProfileBinding.wrappedValue
        profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.instructions = profile.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.icon = profile.icon.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let handle = try persistDraft()
            let source = profile.id == generatedProfileID ? authoringSource : nil
            if source != nil {
                guard let host = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                    throw HanlinAgentProfileError.invalid(HanlinAgentEditorText.string("Agent creation is unavailable in this workspace."))
                }
                let report = try await host.validateAgentDraft(profile)
                guard report.canSave else {
                    throw HanlinAgentProfileError.invalid(report.findings.filter(\.blocksSave).map(\.explanation).joined(separator: "\n"))
                }
            }
            try Task.checkCancellation()
            guard !closed, saveRequest != nil, draftHandle == handle else { throw CancellationError() }
            try HanlinNewAgentDrafts.commit(handle, profile: profile, in: modelContext.container) { transaction in
                let id = base.id
                let matches = try transaction.fetch(FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == id }))
                guard matches.count == 1, let current = matches.first, current.identity == "model",
                      !current.isDeleted else { throw HanlinAgentProfileError.revisionConflict }
                return try HanlinAgentEditorPersistence.makeRow(profile: profile, base: current,
                    position: nextPosition, hidden: isHidden,
                    cachePolicyJSON: HanlinModelPromptCachePreferences.encode(current.promptCachePolicy),
                    source: source, context: transaction)
            }
            closed = true
            lastConversation = ""
            isPresented = false
        } catch {
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }
}

// MARK: - 图标选择 Sheet 视图
struct IconSelectionView: View {
    let icons: [String]
    @Binding var selectedIcon: String
    @Environment(\.dismiss) var dismiss
    
    // 使用自适应网格展示图标
    let columns = [
        GridItem(.adaptive(minimum: 70))
    ]
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(icons, id: \.self) { icon in
                        Button(action: {
                            selectedIcon = icon
                            dismiss()
                        }) {
                            Image(systemName: icon)
                                .resizable()
                                .scaledToFit()
                                .foregroundColor(.gray)
                                .frame(width: 50, height: 50)
                                .padding()
                                .cornerRadius(10)
                                .overlay(
                                    Group {
                                        if selectedIcon == icon {
                                            gradient(for: 0)
                                            .mask(
                                                Image(systemName: icon)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(width: 50, height: 50)
                                            )
                                        }
                                    }
                                )
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(String(localized: "选择图标", bundle: HanlinLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct EditModelSheetView: View {
    let model: AllModels
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var editedAgentProfile: HanlinAgentProfile?
    @State private var agentDraftLoaded = false
    @State private var agentEditorClosed = false
    @State private var agentDraftHistoryRevision: UInt64?
    @State private var agentDraftRevision: UInt64?
    @State private var lastPersistedAgentProfile: HanlinAgentProfile?

    private func agentProfileBinding(_ initial: HanlinAgentProfile) -> Binding<HanlinAgentProfile> {
        Binding(get: {
            var result = editedAgentProfile ?? initial
            result.name = editedDisplayName
            result.summary = editedBriefDescription
            result.instructions = editedCharacterDesign
            if let selectedBaseModel {
                result.model = .init(provider: selectedBaseModel.company ?? "", modelID: restoreBaseModelName(from: selectedBaseModel.name ?? ""))
            }
            return result
        }, set: { updated in
            editedAgentProfile = updated
            editedDisplayName = updated.name
            editedBriefDescription = updated.summary
            editedCharacterDesign = updated.instructions
            selectedBaseModel = baseModels.first {
                $0.company == updated.model.provider && restoreBaseModelName(from: $0.name ?? "") == updated.model.modelID
            }
        })
    }

    // 模型信息
    @State private var editedDisplayName: String
    @State private var editedBriefDescription: String
    @State private var editedCharacterDesign: String

    @State private var explicitCacheSelection: HanlinPromptCachePolicySelection? = nil
    @State private var showSaveError = false
    @State private var saveErrorMessage = ""

    // 基座模型选择
    @Query(filter: #Predicate<AllModels> {
        $0.identity == "model" && $0.supportsTextGen == true
    })
    private var baseModels: [AllModels]
    @Query var allModels: [AllModels]

    @Query private var apiKeys: [APIKeys]
    @State private var selectedBaseModel: AllModels? = nil
    @State private var selectedCopyBaseModel: AllModels? = nil

    private var filteredBaseModels: [AllModels] {
        let visibleCompanies = Set(apiKeys.filter { !$0.isHidden }.compactMap { $0.company })
        return baseModels.filter { model in
            if HanlinCoreAIModelCatalogAdapter.isNative(model) { return true }
            if let company = model.company {
                return visibleCompanies.contains(company)
            }
            return false
        }
    }

    // 辅助输入状态
    @State private var isFeedBack: Bool = false
    @State private var voiceExpanded: Bool = false
    @State private var inputExpanded: Bool = false
    @State private var promptAutofill = HanlinAgentPromptAutofill()
    private var autoFilling: Bool { promptAutofill.isRunning }
    private var autoFilled: Bool { promptAutofill.canUndo(for: promptAutofillSnapshot) }

    // 功能支持状态
    @State private var editedSupportsTextGen: Bool
    @State private var editedSupportsMultimodal: Bool
    @State private var editedSupportsReasoning: Bool
    @State private var editedSupportsReasoningChange: Bool
    @State private var editedSupportsToolUse: Bool
    @State private var editedSupportsImageGen: Bool

    init(model: AllModels) {
        self.model = model
        _editedAgentProfile = State(initialValue: model.agentProfile)
        var initialDraft = model.agentProfile
        initialDraft?.name = HanlinModelDisplayName.clean(model.displayName ?? "")
        initialDraft?.summary = model.briefDescription ?? ""
        initialDraft?.instructions = model.characterDesign ?? ""
        _lastPersistedAgentProfile = State(initialValue: initialDraft)
        _editedDisplayName = State(initialValue: HanlinModelDisplayName.clean(model.displayName ?? ""))
        _editedBriefDescription = State(initialValue: model.briefDescription ?? "")
        _editedCharacterDesign = State(initialValue: model.characterDesign ?? "")
        _editedSupportsTextGen = State(initialValue: model.supportsTextGen)
        _editedSupportsMultimodal = State(initialValue: model.supportsMultimodal)
        _editedSupportsReasoning = State(initialValue: model.supportsReasoning)
        _editedSupportsReasoningChange = State(initialValue: model.supportReasoningChange)
        _editedSupportsToolUse = State(initialValue: model.supportsToolUse)
        _editedSupportsImageGen = State(initialValue: model.supportsImageGen)
    }

    var body: some View {
        NavigationStack {
            Form {
                // 名称编辑
                Section(header: Text(model.identity == "agent" ? String(localized: "编辑智能体名称", bundle: HanlinLocalization.bundle) : String(localized: "编辑模型名称", bundle: HanlinLocalization.bundle))) {
                    TextField(model.identity == "agent" ? String(localized: "智能体名称", bundle: HanlinLocalization.bundle) : String(localized: "模型名称", bundle: HanlinLocalization.bundle), text: $editedDisplayName)
                }

                // 功能支持开关（模型专用）
                if model.identity?.lowercased() == "model", model.systemProvision == false, model.company != "LOCAL" {
                    Section(header: Text(String(localized: "功能支持", bundle: HanlinLocalization.bundle))) {
                        Toggle(String(localized: "支持文本生成", bundle: HanlinLocalization.bundle), isOn: $editedSupportsTextGen).iconLabel("character")
                        Toggle(String(localized: "支持视觉理解", bundle: HanlinLocalization.bundle), isOn: $editedSupportsMultimodal).iconLabel("photo.on.rectangle.angled")
                        Toggle(String(localized: "支持深度思考", bundle: HanlinLocalization.bundle), isOn: $editedSupportsReasoning).iconLabel("atom")
                        Toggle(String(localized: "思考模式可控", bundle: HanlinLocalization.bundle), isOn: $editedSupportsReasoningChange).iconLabel("lightbulb")
                        Toggle(String(localized: "支持工具使用", bundle: HanlinLocalization.bundle), isOn: $editedSupportsToolUse).iconLabel("hammer")
                        Toggle(String(localized: "图像生成模型", bundle: HanlinLocalization.bundle), isOn: $editedSupportsImageGen).iconLabel("camera.aperture")
                    }
                    .tint(.hanlinHLBlue)
                }
                
                if showsPromptCacheSettings {
                    promptCacheSettingsSection
                }

                // 智能体人物概述
                if model.identity == "agent" {
                    Section(header: Text(String(localized: "编辑智能体描述", bundle: HanlinLocalization.bundle))) {
                        TextField(HanlinAgentEditorText.string("Summary"), text: $editedBriefDescription, axis: .vertical)
                    }
                }

                // 智能体人物设定
                if model.identity == "agent" {
                    Section(header: Text(String(localized: "编辑智能体设定", bundle: HanlinLocalization.bundle))) {
                        TextEditor(text: $editedCharacterDesign)
                            .frame(height: 150)
                        autoFillAndInputToolbar
                    }
                }
                
                // 智能体可选基座模型
                if model.identity == "agent" {
                    Section(header: Text(String(localized: "编辑基础模型", bundle: HanlinLocalization.bundle))) {
                        Picker(String(localized: "选择基础模型", bundle: HanlinLocalization.bundle), selection: $selectedBaseModel) {
                            ForEach(filteredBaseModels, id: \.id) { model in
                                Text(model.presentationName)
                                    .tag(model as AllModels?)
                            }
                        }
                        .accessibilityIdentifier("hanlin-agent-edit-base-model-picker")

                        if let model = selectedBaseModel {
                            BaseModelCardView(model: model)
                        }
                    }
                }
                
                if let profile = editedAgentProfile {
                    Section {
                        NavigationLink {
                            HanlinAgentConfigurationView(profile: agentProfileBinding(profile), existingModel: model,
                                historyActions: .init(prepare: prepareAgentVersionChange,
                                    didSave: didSaveAgentVersion, persistDraft: {
                                        do { try persistAgentDraftChanges() }
                                        catch { showAgentDraftError(error); throw error }
                                    }))
                        } label: {
                            Label(HanlinAgentEditorText.string("Agent configuration"), systemImage: "slider.horizontal.3")
                        }
                        .accessibilityIdentifier("hanlin-agent-configuration")
                    }
                }

                // 复制智能体
                if model.identity == "agent" {
                    Section(header: Text(String(localized: "复制智能体", bundle: HanlinLocalization.bundle))) {
                        Text(String(localized: "通过选择新的基础模型复制该智能体", bundle: HanlinLocalization.bundle))
                        Picker(String(localized: "选择基础模型", bundle: HanlinLocalization.bundle), selection: $selectedCopyBaseModel) {
                            Text(HanlinAgentEditorText.string("Do not create a copy")).tag(nil as AllModels?)
                            ForEach(filteredBaseModels, id: \.id) { model in
                                Text(model.presentationName)
                                    .tag(model as AllModels?)
                            }
                        }

                        if let model = selectedCopyBaseModel {
                            BaseModelCardView(model: model)
                        }
                    }
                }

                if agentDraftRevision != nil {
                    Section {
                        if let draft = currentAgentDraft, let live = model.agentProfile,
                           draft.revision != live.revision {
                            Text(HanlinAgentEditorText.string("This draft is based on an older agent version. Your draft is preserved; discard it to load the current version."))
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("hanlin-agent-edit-stale-draft")
                        }
                        Button(HanlinAgentEditorText.string("Discard draft"), role: .destructive) {
                            discardAgentDraft()
                        }
                        .accessibilityIdentifier("hanlin-agent-edit-discard-draft")
                    } footer: {
                        Text(HanlinAgentEditorText.string("Changes are saved as a draft. Save the agent to apply them."))
                    }
                }
            }
            .accessibilityIdentifier("hanlin-agent-edit-form")
            .task(id: promptAutofill.request?.id) {
                guard let request = promptAutofill.request else { return }
                await promptAutofill.run(request, current: { promptAutofillSnapshot },
                    operation: { name in
                        try await SystemOptimizer(context: modelContext).autoFillCharacterPrompt(inputName: name)
                    }, apply: { editedCharacterDesign = $0 }, reportError: showAgentDraftError)
            }
            .task(id: currentAgentDraft) {
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    try persistAgentDraftChanges()
                } catch {
                    if !Task.isCancelled { showAgentDraftError(error) }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { do { try persistAgentDraftChanges() } catch { showAgentDraftError(error) } }
            }
            .onDisappear {
                promptAutofill.invalidate()
                do { try persistAgentDraftChanges() } catch { showAgentDraftError(error) }
            }
            .interactiveDismissDisabled(model.identity == "agent" && !agentEditorClosed
                && lastPersistedAgentProfile != currentAgentDraft)
            .navigationTitle(model.identity == "agent" ? String(localized: "编辑智能体", bundle: HanlinLocalization.bundle) : String(localized: "编辑模型", bundle: HanlinLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.identity == "agent" ? HanlinAgentEditorText.string("Close")
                           : String(localized: "取消", bundle: HanlinLocalization.bundle)) {
                        do {
                            try persistAgentDraftChanges()
                            promptAutofill.invalidate()
                            agentEditorClosed = true
                            dismiss()
                        } catch { showAgentDraftError(error) }
                    }
                    .accessibilityIdentifier("hanlin-agent-edit-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存", bundle: HanlinLocalization.bundle)) {
                        // Validate both rows before mutating any existing fields.
                        // A preserved policy keeps its original serialized value.
                        let cacheMutation = cachePolicyMutation
                        let validatedModelCachePolicyJSON: String?
                        let validatedCopyCachePolicyJSON: String?
                        do {
                            if case .preset(let preset) = explicitCacheSelection {
                                guard availableCachePresets.contains(preset) else {
                                    throw HanlinChatError.invalidRequest(String(
                                        localized: "This cache option is no longer available for this provider and model. Choose another option.",
                                        bundle: HanlinLocalization.bundle
                                    ))
                                }
                            }
                            if case .replace(let policy) = cacheMutation {
                                validatedModelCachePolicyJSON = try HanlinModelPromptCachePreferences.encode(policy)
                            } else {
                                validatedModelCachePolicyJSON = nil
                            }
                            if model.identity == "agent", let selectedCopyBaseModel {
                                validatedCopyCachePolicyJSON = try HanlinModelPromptCachePreferences.encode(
                                    selectedCopyBaseModel.promptCachePolicy
                                )
                            } else {
                                validatedCopyCachePolicyJSON = nil
                            }
                        } catch {
                            saveErrorMessage = error.localizedDescription
                            showSaveError = true
                            return
                        }
                        if model.identity == "agent" {
                            do {
                                try persistAgentDraftChanges()
                                guard agentDraftLoaded, let profile = editedAgentProfile else {
                                    _ = try model.agentProfileSnapshot()
                                    throw HanlinAgentProfileError.invalid(HanlinAgentEditorText.string("Could not load agent profile."))
                                }
                                try HanlinAgentEditorPersistence.save(
                                    profile: agentProfileBinding(profile).wrappedValue, row: model,
                                    base: selectedBaseModel, copyBase: selectedCopyBaseModel,
                                    copyPosition: nextPosition, cacheMutation: cacheMutation,
                                    cachePolicyJSON: validatedModelCachePolicyJSON,
                                    copyCachePolicyJSON: validatedCopyCachePolicyJSON,
                                    draftHistoryRevision: agentDraftRevision == nil ? nil : agentDraftHistoryRevision,
                                    draftRevision: agentDraftRevision, context: modelContext)
                                promptAutofill.invalidate()
                                agentEditorClosed = true
                                dismiss()
                            } catch {
                                saveErrorMessage = error.localizedDescription
                                showSaveError = true
                            }
                            return
                        }
                        if case .replace = cacheMutation {
                            model.promptCachePolicyJSON = validatedModelCachePolicyJSON
                        }
                        model.displayName = editedDisplayName
                        if model.identity == "model", model.company != "LOCAL" {
                            model.supportsTextGen = editedSupportsTextGen
                            model.supportsMultimodal = editedSupportsMultimodal
                            model.supportsReasoning = editedSupportsReasoning
                            model.supportReasoningChange = editedSupportsReasoningChange
                            model.supportsToolUse = editedSupportsToolUse
                            model.supportsImageGen = editedSupportsImageGen
                        }
                        do {
                            try modelContext.save()
                            dismiss()
                        } catch {
                            saveErrorMessage = error.localizedDescription
                            showSaveError = true
                        }
                    }
                }
            }
            .alert(String(localized: "Could not save model", bundle: HanlinLocalization.bundle), isPresented: $showSaveError) {
                Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
            } message: {
                Text(saveErrorMessage)
            }
            .sheet(isPresented: $inputExpanded) {
                BottomSheetView(message: $editedCharacterDesign, isExpanded: $inputExpanded)
            }
            .sheet(isPresented: $voiceExpanded) {
                VoiceInputView(message: $editedCharacterDesign, voiceExpanded: $voiceExpanded)
            }
            .onAppear { loadAgentDraft() }
        }
    }
    
    private var promptAutofillSnapshot: HanlinAgentPromptAutofill.Snapshot? {
        guard agentDraftLoaded, !agentEditorClosed, !model.isDeleted,
              model.modelContext === modelContext, let profile = currentAgentDraft else { return nil }
        return .init(context: ObjectIdentifier(modelContext), row: ObjectIdentifier(model),
                     profileID: profile.id, name: editedDisplayName,
                     instructions: editedCharacterDesign)
    }

    private var currentAgentDraft: HanlinAgentProfile? {
        guard model.identity == "agent", let profile = editedAgentProfile else { return nil }
        return agentProfileBinding(profile).wrappedValue
    }

    private func loadAgentDraft() {
        guard model.identity == "agent", !agentDraftLoaded else { return }
        do {
            guard !model.isDeleted, model.modelContext === modelContext,
                  let current = try model.agentProfileSnapshot() else { throw HanlinHostError.staleContext }
            let history = try model.agentVersionHistory()
            promptAutofill.invalidate()
            agentDraftHistoryRevision = history.revision
            agentDraftRevision = history.draft?.revision
            agentProfileBinding(current).wrappedValue = history.draft?.profile ?? current
            lastPersistedAgentProfile = currentAgentDraft
            agentDraftLoaded = true
        } catch { showAgentDraftError(error) }
    }

    private func persistAgentDraftChanges() throws {
        guard model.identity == "agent", !agentEditorClosed,
              let profile = currentAgentDraft, profile != lastPersistedAgentProfile else { return }
        guard agentDraftLoaded, let expectedHistoryRevision = agentDraftHistoryRevision else { throw HanlinHostError.staleContext }
        let history = try HanlinAgentEditorPersistence.stageDraft(profile, row: model,
            expectedHistoryRevision: expectedHistoryRevision, expectedDraftRevision: agentDraftRevision,
            context: modelContext)
        guard let saved = history.draft else { throw HanlinHostError.invalidRecord }
        agentDraftHistoryRevision = history.revision
        agentDraftRevision = saved.revision
        // Original protected inputs may replace literals with durable references.
        // Keep the form aligned with the exact draft that Save will consume.
        agentProfileBinding(profile).wrappedValue = saved.profile
        lastPersistedAgentProfile = currentAgentDraft
    }

    private func prepareAgentVersionChange(_ selection: HanlinAgentEditorHistorySelection) throws -> HanlinAgentProfileHistory {
        guard agentDraftLoaded, !agentEditorClosed, let profile = currentAgentDraft,
              let application = HanlinApplicationContextRegistry.context(for: modelContext.container),
              application.modelContainer.mainContext === modelContext else { throw HanlinHostError.staleContext }
        let history = try HanlinAgentEditorPersistence.prepareVersionChange(
            profile: profile, lastPersistedProfile: lastPersistedAgentProfile,
            row: model, selection: selection, editorHistoryRevision: agentDraftHistoryRevision,
            editorDraftRevision: agentDraftRevision, context: modelContext)
        // Staging is already durable even if the following version action fails.
        // Preserve these new tokens and the original protected draft values.
        agentDraftHistoryRevision = history.revision
        agentDraftRevision = history.draft?.revision
        if let draft = history.draft { agentProfileBinding(profile).wrappedValue = draft.profile }
        lastPersistedAgentProfile = currentAgentDraft
        return history
    }

    private func didSaveAgentVersion(_ current: HanlinAgentProfile, _ history: HanlinAgentProfileHistory) {
        promptAutofill.invalidate()
        agentDraftHistoryRevision = history.revision
        agentDraftRevision = history.draft?.revision
        // A retained draft keeps its original base revision after Restore. Only
        // an editor without a draft follows the newly restored live profile.
        agentProfileBinding(current).wrappedValue = history.draft?.profile ?? current
        lastPersistedAgentProfile = currentAgentDraft
    }

    private func discardAgentDraft() {
        guard let expectedHistoryRevision = agentDraftHistoryRevision,
              let expectedDraftRevision = agentDraftRevision else { return }
        do {
            let history = try HanlinAgentEditorPersistence.discardDraft(row: model,
                expectedHistoryRevision: expectedHistoryRevision, expectedDraftRevision: expectedDraftRevision,
                context: modelContext)
            promptAutofill.invalidate()
            guard let current = try model.agentProfileSnapshot() else { throw HanlinHostError.staleContext }
            agentDraftHistoryRevision = history.revision
            agentDraftRevision = nil
            agentProfileBinding(current).wrappedValue = current
            selectedCopyBaseModel = nil
            explicitCacheSelection = nil
            lastPersistedAgentProfile = currentAgentDraft
        } catch { showAgentDraftError(error) }
    }

    private func showAgentDraftError(_ error: Error) {
        saveErrorMessage = error.localizedDescription
        showSaveError = true
    }

    private var isEditableCacheAgent: Bool {
        model.identity?.lowercased() == "agent"
    }

    private var cacheSettingsModel: AllModels {
        isEditableCacheAgent ? (selectedBaseModel ?? model) : model
    }

    private var showsPromptCacheSettings: Bool {
        guard model.identity?.lowercased() == "model" || isEditableCacheAgent else { return false }
        let supportsText = isEditableCacheAgent ? cacheSettingsModel.supportsTextGen : editedSupportsTextGen
        // Keep a pending selection visible after a provider change so an
        // unsupported choice can be replaced with inheritance or preservation.
        return supportsText && (!availableCachePresets.isEmpty || explicitCacheSelection != nil)
    }

    private var availableCachePresets: [HanlinPromptCachePreset] {
        let cacheModel = cacheSettingsModel
        let providers = apiKeys.filter { $0.company == cacheModel.company }
        let provider = providers.count == 1 ? providers.first : nil
        return HanlinPromptCachePreset.available(
            company: cacheModel.company,
            apiType: provider?.apiType.rawValue,
            endpoint: provider?.requestURL.flatMap(URL.init(string:)),
            modelID: cacheModel.name ?? ""
        )
    }

    private var cachePolicyMutation: HanlinPromptCachePolicyMutation {
        guard model.identity?.lowercased() == "model" || isEditableCacheAgent else { return .preserve }
        let base = isEditableCacheAgent ? selectedBaseModel : nil
        return HanlinPromptCachePolicyMutation.resolve(
            originalModelID: model.name ?? "",
            originalCompany: model.company,
            selectedBaseModelID: base.map { $0.name ?? "" },
            selectedBaseCompany: base?.company,
            selectedBasePolicy: base?.promptCachePolicy,
            selection: explicitCacheSelection
        )
    }

    private var cachePolicySelection: HanlinPromptCachePolicySelection {
        if let explicitCacheSelection { return explicitCacheSelection }
        if case .replace = cachePolicyMutation { return .inheritBase }
        if let preset = HanlinPromptCachePreset.matching(model.promptCachePolicy),
           availableCachePresets.contains(preset) {
            return .preset(preset)
        }
        return .preserveSaved
    }

    private var cachePolicyBinding: Binding<HanlinPromptCachePolicySelection> {
        Binding(
            get: { cachePolicySelection },
            set: { explicitCacheSelection = $0 }
        )
    }

    private var promptCacheSettingsSection: some View {
        Section {
            Picker(String(localized: "Cache policy", bundle: HanlinLocalization.bundle), selection: cachePolicyBinding) {
                if isEditableCacheAgent, selectedBaseModel != nil {
                    Text(String(localized: "Use selected base model policy", bundle: HanlinLocalization.bundle))
                        .tag(HanlinPromptCachePolicySelection.inheritBase)
                }
                ForEach(availableCachePresets, id: \.self) { preset in
                    Text(cachePresetTitle(preset)).tag(HanlinPromptCachePolicySelection.preset(preset))
                }
                if isEditableCacheAgent || cachePolicySelection == .preserveSaved
                    || HanlinPromptCachePreset.matching(model.promptCachePolicy) == nil {
                    Text(String(
                        localized: HanlinPromptCachePreset.matching(model.promptCachePolicy) == nil
                            ? "Custom policy (unchanged)" : "Saved policy (unchanged)",
                        bundle: HanlinLocalization.bundle
                    ))
                        .tag(HanlinPromptCachePolicySelection.preserveSaved)
                }
                if case .preset(let preset) = cachePolicySelection, !availableCachePresets.contains(preset) {
                    Text(cachePresetTitle(preset))
                        .tag(HanlinPromptCachePolicySelection.preset(preset))
                        .disabled(true)
                }
            }
        } header: {
            Text(String(localized: "Prompt cache", bundle: HanlinLocalization.bundle))
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(cachePresetExplanation)
                Text(String(
                    localized: "Only supported options are shown. Cache writes and longer lifetimes may have different costs; the provider decides whether a request can be reused.",
                    bundle: HanlinLocalization.bundle
                ))
            }
        }
    }

    private func cachePresetTitle(_ preset: HanlinPromptCachePreset) -> String {
        switch preset {
        case .automatic: String(localized: "Automatic (recommended)", bundle: HanlinLocalization.bundle)
        case .providerDefault: String(localized: "Provider defaults", bundle: HanlinLocalization.bundle)
        case .noExplicitCaching: String(localized: "No explicit cache controls", bundle: HanlinLocalization.bundle)
        case .anthropicOneHour: String(localized: "Anthropic: 1 hour", bundle: HanlinLocalization.bundle)
        case .openAITwentyFourHours: String(localized: "OpenAI: up to 24 hours", bundle: HanlinLocalization.bundle)
        case .openAIExplicitThirtyMinutes: String(localized: "Explicit cache: 30 minutes", bundle: HanlinLocalization.bundle)
        case .openAIExplicitTwelveHours: String(localized: "Explicit cache: 12 hours", bundle: HanlinLocalization.bundle)
        }
    }

    private var cachePresetExplanation: String {
        switch cachePolicySelection {
        case .preserveSaved:
            String(localized: "Keep the policy currently saved on this model or agent.", bundle: HanlinLocalization.bundle)
        case .inheritBase:
            String(localized: "Use the selected base model's saved cache policy.", bundle: HanlinLocalization.bundle)
        case .preset(let preset):
            switch preset {
            case .automatic:
                String(localized: "Use \(HanlinHostNames.current.assistant)'s automatic caching policy for this provider.", bundle: HanlinLocalization.bundle)
            case .providerDefault:
                String(localized: "Use the provider's defaults without \(HanlinHostNames.current.assistant)'s cache hints.", bundle: HanlinLocalization.bundle)
            case .noExplicitCaching:
                String(localized: "Send no explicit cache controls. The provider may still use automatic caching.", bundle: HanlinLocalization.bundle)
            case .anthropicOneHour, .openAITwentyFourHours, .openAIExplicitThirtyMinutes, .openAIExplicitTwelveHours:
                String(localized: "Request this cache lifetime for reusable context. Availability and billing follow the provider's rules.", bundle: HanlinLocalization.bundle)
            }
        }
    }

    /// 获取当前最大 position 并 +1
    private var nextPosition: Int {
        return (allModels.map { $0.position ?? 999 }.max() ?? 0) + 1
    }

    // 辅助输入工具栏
    private var autoFillAndInputToolbar: some View {
        HStack(spacing: 8) {
            Button(action: {
                isFeedBack.toggle()
                guard let snapshot = promptAutofillSnapshot else { return }
                if let original = promptAutofill.takeUndo(for: snapshot) {
                    editedCharacterDesign = original
                } else {
                    promptAutofill.begin(snapshot)
                }
            }) {
                if autoFilling {
                    
                    ProgressView() // 显示加载指示器
                        .frame(width: 25, height: 25)
                        .background(Capsule().fill(Color(.hanlinHLBluefont).opacity(0.1)))
                    Text(String(localized: "正在填写", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundColor(.hanlinHLBluefont)
                    
                } else if autoFilled {
                    
                    Image(systemName: "arrow.uturn.backward.circle")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 25, height: 25)
                        .foregroundColor(.hanlinHLBluefont)
                    
                    Text(String(localized: "撤销填写", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundColor(.hanlinHLBluefont)
                    
                } else {
                    
                    Image(systemName: "pencil.circle")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 25, height: 25)
                        .foregroundColor(editedDisplayName.isEmpty ? .gray : .hanlinHLBluefont)
                    
                    Text(String(localized: "自动填写", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundColor(editedDisplayName.isEmpty ? .gray : .hanlinHLBluefont)
                    
                }
            }
            .disabled(autoFilling || editedDisplayName.isEmpty)
            .buttonStyle(.plain)
            .hanlinFeedback(.impact, trigger: isFeedBack)

            Spacer()

            Text(String(localized: "输入工具", bundle: HanlinLocalization.bundle))
                .font(HanlinTypography.caption)
                .foregroundColor(.gray)

            Button(action: {
                isFeedBack.toggle()
                voiceExpanded.toggle()
            }) {
                Image(systemName: "microphone.circle")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 25, height: 25)
                    .foregroundColor(.hanlinHLBluefont)
            }
            .buttonStyle(.plain)
            .hanlinFeedback(.impact, trigger: isFeedBack)
            
            Button(action: {
                isFeedBack.toggle()
                inputExpanded.toggle()
            }) {
                Image(systemName: inputExpanded ? "chevron.down.circle" : "chevron.up.circle")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 25, height: 25)
                    .foregroundColor(.hanlinHLBluefont)
                    .symbolEffect(.bounce, value: inputExpanded)
            }
            .buttonStyle(.plain)
            .hanlinFeedback(.impact, trigger: isFeedBack)
        }
    }
}

// MARK: - Toggle Row Label 辅助扩展
private extension View {
    func iconLabel(_ systemName: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemName)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundColor(.hanlinHLBluefont)
            self
        }
    }
}

struct BaseModelCardView: View {
    let model: AllModels

    private var isCoreAI: Bool { HanlinCoreAIModelCatalogAdapter.isNative(model) }

    var body: some View {
        HStack {
            if isCoreAI {
                Image(systemName: "cpu")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
            } else {
                Image(hanlinAsset: getCompanyIcon(for: model.company ?? "UNKNOWN"))
                    .resizable()
                    .frame(width: 30, height: 30)
            }

            VStack(alignment: .leading) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(model.presentationName)
                        .font(HanlinTypography.subheadline)
                }
                HStack(spacing: 6) {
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

                    Text(priceText(for: model.price))
                        .font(HanlinTypography.caption)
                        .foregroundColor(priceColor(for: model.price))
                }
                if isCoreAI && !HanlinCoreAIModelCatalogAdapter.runtimeAvailable {
                    Text(String(localized: "CoreAI is unavailable on this device.",
                                table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
        }
        .padding(6)
    }
}
