import HanlinLocalization
//
//  SettingsViewComponents.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 11/2/25.
//

import SwiftUI
import HanlinChatUI
import HanlinPresentationKit
import SwiftData
import MarkdownUI
import Foundation

// MARK: 用户信息界面
struct UserInfoView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var users: [UserInfo]

    @State private var name: String = ""
    @State private var userInfo: String = ""
    @State private var userRequirements: String = ""
    @State private var hasLoaded = false
    @State private var showSaveError = false
    @State private var saveErrorMessage = ""

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    HanlinLivelyIconBadge(symbol: "person.fill", palette: .cobalt, size: 36)
                    TextField(String(localized: "请输入你的昵称", bundle: HanlinLocalization.bundle), text: $name)
                }
            } header: {
                Text(String(localized: "模型应该怎么称呼你？", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "设定个性化内容，使得模型在对话时了解你的需求与偏好，更好的进行回复。", bundle: HanlinLocalization.bundle))
            }

            Section(header: Text(String(localized: "做一段自我介绍吧！", bundle: HanlinLocalization.bundle))) {
                TextEditor(text: $userInfo)
                    .frame(minHeight: 110)
            }

            Section {
                TextEditor(text: $userRequirements)
                    .frame(minHeight: 140)
            } header: {
                Text(String(localized: "模型需要注意什么？", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "注意：用户信息的设置会让模型的回复更符合你的习惯，但是会消耗更多的tokens。", bundle: HanlinLocalization.bundle))
            }
        }
        .formStyle(.grouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "用户信息", bundle: HanlinLocalization.bundle))
        .onAppear { loadUserInfo() }
        .onChange(of: name) { _, _ in if hasLoaded { persistUserInfo() } }
        .onChange(of: userInfo) { _, _ in if hasLoaded { persistUserInfo() } }
        .onChange(of: userRequirements) { _, _ in if hasLoaded { persistUserInfo() } }
        .onDisappear { if hasLoaded { persistUserInfo() } }
        .alert(String(localized: "保存失败", bundle: HanlinLocalization.bundle), isPresented: $showSaveError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(saveErrorMessage.isEmpty ? String(localized: "您的用户信息更新失败！", bundle: HanlinLocalization.bundle) : saveErrorMessage)
        }
    }

    private func loadUserInfo() {
        guard !hasLoaded else { return }
        if let existingUser = users.first {
            name = existingUser.name ?? ""
            userInfo = existingUser.userInfo ?? ""
            userRequirements = existingUser.userRequirements ?? ""
        }
        hasLoaded = true
    }

    private func persistUserInfo() {
        if let existingUser = users.first {
            existingUser.name = name
            existingUser.userInfo = userInfo
            existingUser.userRequirements = userRequirements
            existingUser.timestamp = Date()
        } else {
            let newUser = UserInfo(name: name, userInfo: userInfo, userRequirements: userRequirements, timestamp: Date())
            modelContext.insert(newUser)
        }
        do {
            try modelContext.save()
        } catch {
            saveErrorMessage = error.localizedDescription
            showSaveError = true
        }
    }
}

// MARK: 反馈设置界面
struct FeedBackView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var users: [UserInfo] // 从数据库获取用户信息
    
    @State private var outPutFeedBack: Bool = true

    var body: some View {
        Form {
            Section {
                Toggle(String(localized: "文本内容生成反馈", bundle: HanlinLocalization.bundle), isOn: Binding(
                    get: { outPutFeedBack },
                    set: { outPutFeedBack = $0 }))
                .tint(.hanlinHLBlue)
            }
        }
        .navigationTitle(String(localized: "触感反馈", bundle: HanlinLocalization.bundle))
        .onAppear {
            loadUserInfo()
        }
        .onDisappear {
            saveUserInfo()
        }
    }
    
    /// **加载数据库中的用户信息**
    private func loadUserInfo() {
        if let existingUser = users.first {
            DispatchQueue.main.async {
                self.outPutFeedBack = existingUser.outPutFeedBack
            }
        }
    }
    
    private func saveUserInfo() {
        if let existingUser = users.first {
            existingUser.outPutFeedBack = outPutFeedBack
        } else {
            let newUser = UserInfo(outPutFeedBack: outPutFeedBack)
            modelContext.insert(newUser)
        }

        do {
            try modelContext.save()
        } catch {
            print("保存失败：\(error.localizedDescription)")
        }
    }
}

// MARK: 软件信息界面
struct VersionInfoView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.hanlinHLBlue.opacity(0.2), Color.hanlinHLPurple.opacity(0.2)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                
                Spacer()
                
                Image(hanlinAsset: "applogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 140, height: 140)
                    .cornerRadius(20)
                    
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Hanlin")
                    .font(HanlinTypography.largeTitle)
                    .bold()
                    .foregroundColor(.primary)
                
                Text("版本：\(getAppVersion())", bundle: HanlinLocalization.bundle)
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                
                Divider()
                    .frame(width: 200)
                    .background(Color.gray.opacity(0.5))
                
                Text(String(localized: "软件含有AI生成信息，请注意鉴别", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                Text(String(localized: "本软件对生成结果不负有任何责任", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                Text(String(localized: "Thank you for using Hanlin", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                Spacer()
                
                VStack(spacing: 8) {
                    Text(String(localized: "项目创建于2025年2月·新加坡", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.footnote)
                        .foregroundColor(.secondary)
                    
                    Text(String(localized: "© 2026 Hylic.AI 保留所有权利", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
        }
        .navigationTitle(String(localized: "软件信息", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
    }
    
    /// 获取 App 版本号
    private func getAppVersion() -> String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return version
        }
        return "Unknown"
    }
}

// 选择向量模型
struct SelectEmbeddingModelView: View {
    // 查询用户信息记录（假设只有一个用户记录）
    @Query var userInfos: [UserInfo]
    // 查询 APIKeys 记录
    @Query var apiKeys: [APIKeys]
    @Environment(\.modelContext) private var modelContext
    
    // 获取支持的向量模型列表
    private var models: [EmbeddingModel] {
        getEmbeddingModelList()
    }
    
    @State private var loadingModel: String? = nil
    @State private var errorMessage: String = ""
    @State private var showError: Bool = false
    
    var body: some View {
        List {
            Section {
                ForEach(models, id: \.name) { model in
                    let isSelected = userInfos.first?.chooseEmbeddingModel == model.name
                    Button {
                        toggleModel(model: model, newValue: !isSelected)
                    } label: {
                        HStack(spacing: 12) {
                            Image(hanlinAsset: getCompanyIcon(for: model.company))
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(HanlinModelNameFormatter.cleanedDisplayName(model.displayName))
                                    .font(HanlinTypography.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if model.price > 0 {
                                    Text("¥\(String(format: "%.4f", model.price))/Ktokens", bundle: HanlinLocalization.bundle)
                                        .font(HanlinTypography.caption)
                                        .foregroundStyle(.orange)
                                } else {
                                    Text(String(localized: "免费", bundle: HanlinLocalization.bundle))
                                        .font(HanlinTypography.caption)
                                        .foregroundStyle(.green)
                                }
                            }

                            Spacer(minLength: 8)

                            if loadingModel == model.name {
                                ProgressView().controlSize(.small)
                            } else if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.hanlinHLBlue)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text(String(localized: "选择向量模型（仅启用一个）", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "向量模型将被用于知识背包文档索引的构建与知识背包查找功能，优秀的向量模型能带来精确、全面的查找效果，提高信息的召回率。", bundle: HanlinLocalization.bundle))
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "向量模型", bundle: HanlinLocalization.bundle))
        .alert(errorMessage, isPresented: $showError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) { }
        }
    }
    
    /// 切换当前向量模型启用状态，仅允许启用一个模型，并检查对应 APIKeys 是否配置有效 key
    private func toggleModel(model: EmbeddingModel, newValue: Bool) {
        loadingModel = model.name
        
        DispatchQueue.main.async {
            guard let user = userInfos.first else {
                errorMessage = "未找到用户信息"
                showError = true
                loadingModel = nil
                return
            }
            
            if newValue {
                // 检查对应厂商的 APIKeys 配置
                if let keyRecord = apiKeys.first(where: { $0.company == model.company }) {
                    if keyRecord.resolvedKey?.isEmpty ?? true {
                        errorMessage = "\(model.displayName) 需要配置 API Key 才能启用。"
                        showError = true
                        loadingModel = nil
                        return
                    }
                } else {
                    errorMessage = "\(model.displayName) 需要配置 API Key 才能启用。"
                    showError = true
                    loadingModel = nil
                    return
                }
                // 启用当前模型
                user.chooseEmbeddingModel = model.name
            } else {
                if let defaultModel = models.first {
                    user.chooseEmbeddingModel = defaultModel.name
                }
            }
            
            do {
                try modelContext.save()
            } catch {
                errorMessage = "保存失败: \(error.localizedDescription)"
                showError = true
            }
            loadingModel = nil
        }
    }
}

/// 选择语音模型界面
struct SelectTTSModelView: View {
    // 查询用户信息记录（假设只有一条 UserInfo 记录）
    @Query var userInfos: [UserInfo]
    // 查询 APIKeys 记录
    @Query var apiKeys: [APIKeys]
    @Environment(\.modelContext) private var modelContext
    
    // 获取支持的语音模型列表
    private var models: [EmbeddingModel] {
        getTTSModelList()
    }
    
    @State private var loadingModel: String? = nil
    @State private var errorMessage: String = ""
    @State private var showError: Bool = false
    
    var body: some View {
        List {
            Section {
                ForEach(models, id: \.name) { model in
                    let isSelected = userInfos.first?.textToSpeechModel == model.name
                    Button {
                        toggleModel(model: model, newValue: !isSelected)
                    } label: {
                        HStack(spacing: 12) {
                            Image(hanlinAsset: getCompanyIcon(for: model.company))
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(HanlinModelNameFormatter.cleanedDisplayName(model.displayName))
                                    .font(HanlinTypography.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if model.price > 0 {
                                    Text(String(format: String(localized: "¥%.4f/分钟", bundle: HanlinLocalization.bundle), model.price))
                                        .font(HanlinTypography.caption)
                                        .foregroundStyle(.orange)
                                } else {
                                    Text(String(localized: "免费", bundle: HanlinLocalization.bundle))
                                        .font(HanlinTypography.caption)
                                        .foregroundStyle(.green)
                                }
                            }

                            Spacer(minLength: 8)

                            if loadingModel == model.name {
                                ProgressView().controlSize(.small)
                            } else if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.hanlinHLBlue)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text(String(localized: "选择语音模型（仅启用一个）", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "语音模型将用于合成语音。选择 Siri 模型可使用本地合成，而选择大模型合成将通过 API 请求生成语音，后者需要配置有效的 API Key。", bundle: HanlinLocalization.bundle))
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "语音模型", bundle: HanlinLocalization.bundle))
        .alert(errorMessage, isPresented: $showError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) { }
        }
    }
    
    /// 切换当前语音模型启用状态，仅允许启用一个模型
    private func toggleModel(model: EmbeddingModel, newValue: Bool) {
        loadingModel = model.name
        
        DispatchQueue.main.async {
            guard let user = userInfos.first else {
                errorMessage = "未找到用户信息"
                showError = true
                loadingModel = nil
                return
            }
            
            if newValue {
                // 如果选择的是非 Siri 模型，则检查对应厂商 APIKeys 的配置
                if model.name.lowercased() != "siri" {
                    if let keyRecord = apiKeys.first(where: { $0.company == model.company }) {
                        if keyRecord.resolvedKey?.isEmpty ?? true {
                            errorMessage = "\(model.displayName) 需要配置 API Key 才能启用。"
                            showError = true
                            loadingModel = nil
                            return
                        }
                    } else {
                        errorMessage = "\(model.displayName) 需要配置 API Key 才能启用。"
                        showError = true
                        loadingModel = nil
                        return
                    }
                }
                // 保存选择
                user.textToSpeechModel = model.name
            } else {
                if let defaultModel = models.first {
                    user.textToSpeechModel = defaultModel.name
                }
            }
            
            do {
                try modelContext.save()
            } catch {
                errorMessage = "保存失败: \(error.localizedDescription)"
                showError = true
            }
            loadingModel = nil
        }
    }
}


// MARK: 更新信息界面
struct UpdateNote: Identifiable, Codable {
    var id = UUID()
    let version: String
    let releaseDate: String
    let content: String

    // 指定只解码 version、releaseDate、content 三个字段，忽略 id
    private enum CodingKeys: String, CodingKey {
        case version, releaseDate, content
    }
}

struct UpdateNotesView: View {
    
    @State private var updateNotes: [UpdateNote] = []
    
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.hanlinHLBlue.opacity(0.2), Color.hanlinHLPurple.opacity(0.2)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(updateNotes) { note in
                        UpdateNoteCard(note: note)
                    }
                }
                .padding(.horizontal, 5)
            }
        }
        .navigationTitle(String(localized: "更新说明", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadUpdateNotes()
        }
    }
    
    // 解析 JSON 文件
    func loadUpdateNotes() {
        let currentLanguage = Locale.preferredLanguages.first ?? "zh-Hans"
        let languageKey = currentLanguage.hasPrefix("zh") ? "zh-Hans" : "en"
        
        // 读取 JSON 数据
        if let url = HanlinApplicationResources.bundle.url(forResource: "UpdateNotes", withExtension: "json") {
            do {
                let data = try Data(contentsOf: url)
                let jsonResult = try JSONDecoder().decode([String: [UpdateNote]].self, from: data)
                updateNotes = jsonResult[languageKey] ?? []
            } catch {
                print("JSON 解析失败：\(error)")
            }
        }
    }
}

struct UpdateNoteCard: View {
    let note: UpdateNote
    var body: some View {
        VStack(alignment: .leading, spacing: 5) { // 确保 VStack 内部左对齐
            Text(note.version)
                .font(HanlinTypography.title3)
                .bold()
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .leading) // 强制左对齐

            Text(note.releaseDate)
                .font(HanlinTypography.subheadline)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading) // 强制左对齐

            Markdown(note.content)
                .foregroundColor(.primary)
                .padding(.top, 5)
                .frame(maxWidth: .infinity, alignment: .leading) // Markdown 文字左对齐
        }
        .padding()
        .frame(maxWidth: UIScreen.main.bounds.width * 0.9, alignment: .leading)
        .background(.thinMaterial)
        .background(.background.opacity(0.2))
        .cornerRadius(20)
    }
}

// MARK: 软件介绍界面
// 数据模型
struct SoftwareSection: Identifiable {
    let id = UUID()
    let title: String
    let content: String
}

struct SoftwareIntroView: View {
    var body: some View { HanlinHelpView(topic: .guide, showsDone: false) }
}

struct ContactUsView: View {
    var body: some View { HanlinSupportView() }
}

// MARK: 通用设置界面
struct GeneralSettingsView: View {
    @State private var isPushed: Bool = false

    var body: some View {
        List {
            Section {
                HanlinSettingsHeroHeader(
                    title: String(localized: "通用", bundle: HanlinLocalization.bundle),
                    subtitle: String(localized: "通用设置包含语言和触感反馈等基础配置项。", bundle: HanlinLocalization.bundle),
                    symbol: "gearshape.fill",
                    palette: .slate
                )
            }

            Section {
                Button(action: openLanguageSettings) {
                    HStack {
                        HanlinSettingsRowLabel(
                            title: String(localized: "语言设置", bundle: HanlinLocalization.bundle),
                            symbol: "globe",
                            palette: .oceanBlue
                        )
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                NavigationLink(destination: FeedBackView().onAppear { isPushed = true }.onDisappear { isPushed = false }) {
                    HanlinSettingsRowLabel(
                        title: String(localized: "触感反馈", bundle: HanlinLocalization.bundle),
                        symbol: "iphone.gen3.radiowaves.left.and.right",
                        palette: .cobalt
                    )
                }

                ChatMotionPresetPicker()
            }
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "通用", bundle: HanlinLocalization.bundle))
    }

    /// 打开系统的"语言与地区"设置
    private func openLanguageSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString),
              UIApplication.shared.canOpenURL(url) else {
            return
        }
        UIApplication.shared.open(url)
    }

}

// 优化模型选择
struct SelectOptimizationModelView: View {
    @Environment(\.modelContext) private var modelContext
    
    // 查询所有基础模型
    @Query private var allModels: [AllModels]
    // 查询所有 APIKeys
    @Query private var allAPIKeys: [APIKeys]
    
    @State private var selectedTextModel: AllModels?
    @State private var selectedVisualModel: AllModels?
    
    // 控制保存成功弹窗
    @State private var showSaveSuccessAlert = false
    @State private var showSaveErrorAlert = false
    
    // 判断某个模型对应的公司是否存在有效的 APIKey
    private func hasValidAPIKey(for model: AllModels) -> Bool {
        guard let company = model.company, !company.isEmpty else { return false }
        return allAPIKeys.first(where: { ($0.company ?? "") == company && !($0.resolvedKey?.isEmpty ?? true) }) != nil
    }
    
    // 过滤出符合文本优化要求的模型
    private var textOptimizationModels: [AllModels] {
        allModels.filter {
            ($0.identity == "model") &&
            ($0.company != "LOCAL") &&
            ($0.supportsTextGen == true) &&
            hasValidAPIKey(for: $0)
        }
    }

    // 过滤出符合视觉优化要求的模型
    private var visualOptimizationModels: [AllModels] {
        allModels.filter {
            ($0.identity == "model") &&
            ($0.supportsMultimodal == true) &&
            ($0.supportsTextGen == true) &&
            ($0.company != "LOCAL") &&
            hasValidAPIKey(for: $0)
        }
    }
    
    var body: some View {
        Form {
            Section {
                Picker(selection: $selectedTextModel) {
                    ForEach(textOptimizationModels, id: \.id) { model in
                        Text(HanlinModelNameFormatter.cleanedDisplayName(model.displayName))
                            .tag(model as AllModels?)
                    }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "选择文本优化模型", bundle: HanlinLocalization.bundle))
                            if let model = selectedTextModel {
                                HStack(spacing: 6) {
                                    Text(model.supportsMultimodal
                                         ? String(localized: "视觉", bundle: HanlinLocalization.bundle)
                                         : String(localized: "文本", bundle: HanlinLocalization.bundle))
                                        .foregroundStyle(model.supportsMultimodal ? .teal : .secondary)
                                    Text("·").foregroundStyle(.tertiary)
                                    Text(priceText(for: model.price))
                                        .foregroundStyle(priceColor(for: model.price))
                                }
                                .font(HanlinTypography.caption)
                            }
                        }
                    } icon: {
                        if let model = selectedTextModel {
                            Image(hanlinAsset: getCompanyIcon(for: model.company ?? "UNKNOWN"))
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        } else {
                            HanlinLivelyIconBadge(symbol: "wand.and.stars", palette: .oceanBlue, size: 30)
                        }
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text(String(localized: "文本优化模型", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "文本优化模型将被广泛用于软件的提示词优化、文章内容优化、联网搜索提问优化、知识背包检索优化、图片生成提示词优化、自动生成群聊标题、自动生成智能体设定、翻译文本等功能上，优秀的文本优化模型能带来更好的产品体验。", bundle: HanlinLocalization.bundle))
            }

            Section {
                Picker(selection: $selectedVisualModel) {
                    ForEach(visualOptimizationModels, id: \.id) { model in
                        Text(HanlinModelNameFormatter.cleanedDisplayName(model.displayName))
                            .tag(model as AllModels?)
                    }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "选择视觉优化模型", bundle: HanlinLocalization.bundle))
                            if let model = selectedVisualModel {
                                HStack(spacing: 6) {
                                    Text(String(localized: "视觉", bundle: HanlinLocalization.bundle))
                                        .foregroundStyle(.teal)
                                    Text("·").foregroundStyle(.tertiary)
                                    Text(priceText(for: model.price))
                                        .foregroundStyle(priceColor(for: model.price))
                                }
                                .font(HanlinTypography.caption)
                            }
                        }
                    } icon: {
                        if let model = selectedVisualModel {
                            Image(hanlinAsset: getCompanyIcon(for: model.company ?? "UNKNOWN"))
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        } else {
                            HanlinLivelyIconBadge(symbol: "eye.fill", palette: .sapphire, size: 30)
                        }
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text(String(localized: "视觉优化模型", bundle: HanlinLocalization.bundle))
            } footer: {
                Text(String(localized: "视觉优化模型将被广泛用于软件的联网搜索提问优化、知识背包检索优化、图片生成提示词优化、OCR扫描文本、文本及推理模型分析图片等功能上，优秀的视觉优化模型能带来更好的产品体验。", bundle: HanlinLocalization.bundle))
            }
        }
        .formStyle(.grouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(String(localized: "优化模型", bundle: HanlinLocalization.bundle))
        .onAppear {
            if let user = try? modelContext.fetch(FetchDescriptor<UserInfo>()).first {
                if let textModel = textOptimizationModels.first(where: { $0.name == user.optimizationTextModel }) {
                    selectedTextModel = textModel
                }
                if let visualModel = visualOptimizationModels.first(where: { $0.name == user.optimizationVisualModel }) {
                    selectedVisualModel = visualModel
                }
            }
        }
        .onChange(of: selectedTextModel) { _, newValue in
            guard let newValue, let user = try? modelContext.fetch(FetchDescriptor<UserInfo>()).first else { return }
            if user.optimizationTextModel != newValue.name {
                user.optimizationTextModel = newValue.name ?? user.optimizationTextModel
                do { try modelContext.save() } catch { showSaveErrorAlert = true }
            }
        }
        .onChange(of: selectedVisualModel) { _, newValue in
            guard let newValue, let user = try? modelContext.fetch(FetchDescriptor<UserInfo>()).first else { return }
            if user.optimizationVisualModel != newValue.name {
                user.optimizationVisualModel = newValue.name ?? user.optimizationVisualModel
                do { try modelContext.save() } catch { showSaveErrorAlert = true }
            }
        }
        .alert(String(localized: "保存失败", bundle: HanlinLocalization.bundle), isPresented: $showSaveErrorAlert) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) { }
        } message: {
            Text(String(localized: "您的优化模型更新失败！", bundle: HanlinLocalization.bundle))
        }
    }
}
