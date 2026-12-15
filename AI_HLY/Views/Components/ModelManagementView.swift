import HanlinLocalization
import HanlinChatUI
//
//  ModelManagementView.swift
//  AI_HLY
//
//  Created by Claude on 2025/1/17.
//

import SwiftUI
import SwiftData

// MARK: - 模型管理视图
struct ModelManagementView: View {
    let apiKey: APIKeys
    var configurationOverride: ModelRefreshProviderConfiguration? = nil
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var allModels: [AllModels]

    @State private var apiModels: [APIModelResponse] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showError = false
    @ScaledMetric(relativeTo: .body) private var size_30: CGFloat = 30
    @State private var showAPIKeyError = false
    @State private var apiKeyErrorMessage = ""
    @State private var showProbeSheet = false
    @State private var probeItems: [CapabilityProbeItem] = []

    // 获取该厂商已添加的模型
    private var companyModels: [AllModels] {
        allModels.filter { model in
            model.company == apiKey.company &&
            model.identity?.lowercased() == "model"
        }
    }

    // 检查模型是否已添加
    private func isModelAdded(_ modelId: String) -> Bool {
        let fullName = modelId + "_repeat_" + (apiKey.company ?? "")
        let normalizedId = restoreBaseModelName(from: modelId)
        return allModels.contains { model in
            guard model.company == apiKey.company else { return false }
            guard model.identity?.lowercased() == "model" else { return false }
            let modelName = model.name ?? ""
            let displayName = model.displayName ?? modelName
            if modelName == fullName {
                return true
            }
            let normalizedModelName = restoreBaseModelName(from: modelName)
            let normalizedDisplayName = restoreBaseModelName(from: displayName)
            return normalizedModelName == normalizedId || normalizedDisplayName == normalizedId
        }
    }

    // 获取已添加模型的完整名称
    private func getAddedModelName(_ modelId: String) -> String? {
        let fullName = modelId + "_repeat_" + (apiKey.company ?? "")
        let normalizedId = restoreBaseModelName(from: modelId)
        return allModels.first { model in
            guard model.company == apiKey.company else { return false }
            guard model.identity?.lowercased() == "model" else { return false }
            let modelName = model.name ?? ""
            let displayName = model.displayName ?? modelName
            if modelName == fullName {
                return true
            }
            let normalizedModelName = restoreBaseModelName(from: modelName)
            let normalizedDisplayName = restoreBaseModelName(from: displayName)
            return normalizedModelName == normalizedId || normalizedDisplayName == normalizedId
        }?.name
    }

    private func displayNameForAddedModel(_ model: AllModels) -> String {
        let displayName = model.displayName ?? model.name ?? "Unknown"
        if model.identity == "agent" {
            let baseName = restoreBaseModelName(from: model.name ?? displayName)
            return "\(displayName)(\(baseName))"
        }
        return restoreBaseModelName(from: displayName)
    }

    var body: some View {
        HanlinProviderModelManagementView(
            autoProbeCapabilities: Binding(
                get: { apiKey.autoProbeCapabilities },
                set: {
                    apiKey.autoProbeCapabilities = $0
                    saveChanges()
                }
            ),
            discoveredModels: apiModels.map { model in
                HanlinDiscoveredProviderModel(
                    id: model.id,
                    providerTitle: model.owned_by.flatMap { $0.isEmpty ? nil : $0 } ?? getCompanyName(for: apiKey),
                    isAdded: isModelAdded(model.id)
                )
            },
            addedModels: companyModels.map { model in
                HanlinAddedProviderModel(id: model.id, name: model.name ?? "",
                                         displayName: model.displayName ?? model.name ?? "")
            },
            providerIcon: apiKey.from == .custom ? "defaultIcon" : getCompanyIcon(for: apiKey.company ?? "Unknown"),
            isLoading: isLoading,
            refresh: fetchModels,
            addModel: { identifier in
                guard let model = apiModels.first(where: { $0.id == identifier }) else { return }
                await addModel(model)
            },
            removeDiscoveredModel: { identifier in
                guard let modelName = getAddedModelName(identifier) else { return }
                removeModelByName(modelName)
            },
            close: { dismiss() }
        ) { identifier in
            if let model = companyModels.first(where: { $0.id == identifier }) {
                ModelRowView(
                    model: model,
                    size_30: size_30,
                    highlightDisplayName: highlightDisplayName(for:),
                    priceText: priceText(for:),
                    priceColor: priceColor(for:),
                    hasValidAPIKey: hasValidAPIKey(for:),
                    saveChanges: { saveChanges() },
                    onDelete: { removeModel(model) },
                    showAPIKeyError: $showAPIKeyError,
                    errorMessage: $apiKeyErrorMessage
                )
            }
        }
        .alert(String(localized: "错误", bundle: HanlinLocalization.bundle), isPresented: $showError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(errorMessage ?? String(localized: "未知错误", bundle: HanlinLocalization.bundle))
        }
        .alert(String(localized: "API Key 缺失", bundle: HanlinLocalization.bundle), isPresented: $showAPIKeyError) {
            Button(String(localized: "确定", bundle: HanlinLocalization.bundle), role: .cancel) {}
        } message: {
            Text(apiKeyErrorMessage)
        }
        .sheet(isPresented: $showProbeSheet) {
            CapabilityProbeSheet(
                items: probeItems,
                onClose: { showProbeSheet = false }
            )
        }
        .onAppear {
            Task {
                await fetchModels()
            }
        }
    }

    private func updateProbeItem(step: ModelCapabilityProbeStep, status: ModelCapabilityProbeStatus, message: String?) {
        if let index = probeItems.firstIndex(where: { $0.step == step }) {
            probeItems[index].status = status
            probeItems[index].message = message
        }
    }

    private func highlightDisplayName(for model: AllModels) -> AnyView {
        AnyView(
            ScrollView(.horizontal, showsIndicators: false) {
                Text(displayNameForAddedModel(model))
                    .font(HanlinTypography.subheadline)
            }
        )
    }

    private func hasValidAPIKey(for model: AllModels) -> Bool {
        if model.company?.uppercased() == "LOCAL" {
            return true
        }
        guard let company = model.company,
              let key = configurationOverride?.apiKey ?? apiKey.resolvedKey else {
            return false
        }
        return company == apiKey.company && !company.isEmpty && !key.isEmpty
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
            try modelContext.save()
        } catch {
            print("保存更改失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 获取模型列表
    private func fetchModels() async {
        isLoading = true
        errorMessage = nil

        do {
            apiModels = try await ModelRefreshService.fetchModelsFromAPI(apiKey: apiKey, configurationOverride: configurationOverride)
            let existing = (try? modelContext.fetch(FetchDescriptor<AllModels>())) ?? []
            for entry in apiModels {
                if let metadata = entry.catalogMetadata {
                    for model in existing { ModelRefreshService.applyCatalogMetadata(metadata, to: model) }
                }
            }
            try modelContext.save()
            // 按字母顺序排序
            apiModels.sort { $0.id < $1.id }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }

        isLoading = false
    }

    // MARK: - 添加模型
    private func addModel(_ model: APIModelResponse) async {
        guard let company = apiKey.company else {
            errorMessage = "添加失败: 无效的厂商"
            showError = true
            return
        }

        if apiKey.autoProbeCapabilities && company.uppercased() != "OPENROUTER" {
            showProbeSheet = true
            probeItems = ModelCapabilityProbeStep.allCases.map { step in
                CapabilityProbeItem(step: step, status: .pending, message: nil)
            }
            do {
                let result = try await ModelRefreshService.probeModelCapabilities(
                    modelId: model.id,
                    company: company,
                    context: modelContext,
                    configurationOverride: configurationOverride,
                    update: { step, status, message in
                        updateProbeItem(step: step, status: status, message: message)
                    }
                )
                try ModelRefreshService.addModelToDatabase(
                    modelId: model.id,
                    displayName: model.id,
                    company: company,
                    context: modelContext,
                    capabilities: result.capabilities,
                    catalogMetadata: model.catalogMetadata
                )
            } catch {
                errorMessage = "添加失败: \(error.localizedDescription)"
                showError = true
            }
        } else {
            do {
                try ModelRefreshService.addModelToDatabase(
                    modelId: model.id,
                    displayName: model.id,
                    company: company,
                    context: modelContext,
                    catalogMetadata: model.catalogMetadata
                )
            } catch {
                errorMessage = "添加失败: \(error.localizedDescription)"
                showError = true
            }
        }
    }

    // MARK: - 删除模型（通过模型对象）
    private func removeModel(_ model: AllModels) {
        // 只能删除非系统预置的模型
        if !model.systemProvision {
            modelContext.delete(model)
            do {
                try modelContext.save()
            } catch {
                errorMessage = "删除失败: \(error.localizedDescription)"
                showError = true
            }
        } else {
            errorMessage = "系统预置模型无法删除"
            showError = true
        }
    }

    // MARK: - 删除模型（通过名称）
    private func removeModelByName(_ modelName: String) {
        do {
            try ModelRefreshService.removeModelFromDatabase(
                modelName: modelName,
                context: modelContext
            )
        } catch {
            errorMessage = "删除失败: \(error.localizedDescription)"
            showError = true
        }
    }
}

// MARK: - 快速模型刷新按钮
struct QuickModelRefreshButton: View {
    let apiKey: APIKeys
    @State private var showModelManagement = false

    var body: some View {
        Button {
            showModelManagement = true
        } label: {
            HStack {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text(String(localized: "刷新模型列表", bundle: HanlinLocalization.bundle))
            }
        }
        .sheet(isPresented: $showModelManagement) {
            ModelManagementView(apiKey: apiKey)
        }
    }
}

struct CapabilityProbeItem: Identifiable, Equatable {
    let id = UUID()
    let step: ModelCapabilityProbeStep
    var status: ModelCapabilityProbeStatus
    var message: String?
}

struct CapabilityProbeSheet: View {
    let items: [CapabilityProbeItem]
    let onClose: () -> Void

    var body: some View {
        HanlinCapabilityProbeSheet(items: items.map { item in
            HanlinCapabilityProbeRow(id: item.step.id, title: title(item.step),
                                     status: phase(item.status), message: item.message)
        }, onClose: onClose)
    }

    private func title(_ step: ModelCapabilityProbeStep) -> String {
        switch step {
        case .textGen: String(localized: "文本生成", bundle: HanlinLocalization.bundle)
        case .vision: String(localized: "视觉理解", bundle: HanlinLocalization.bundle)
        case .reasoning: String(localized: "深度思考", bundle: HanlinLocalization.bundle)
        case .reasoningControl: String(localized: "思考模式可控", bundle: HanlinLocalization.bundle)
        case .toolUse: String(localized: "工具使用", bundle: HanlinLocalization.bundle)
        case .imageGen: String(localized: "图像生成", bundle: HanlinLocalization.bundle)
        case .voiceGen: String(localized: "语音生成", bundle: HanlinLocalization.bundle)
        }
    }

    private func phase(_ status: ModelCapabilityProbeStatus) -> HanlinCapabilityProbePhase {
        switch status {
        case .pending: .pending
        case .running: .running
        case .success: .success
        case .failure: .failure
        }
    }
}
