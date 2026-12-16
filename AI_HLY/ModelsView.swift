import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
//
//  ModelSync.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 12/2/25.
//

import SwiftUI
import SwiftData

struct ModelsView: View {
    var isPresentedInSheet: Bool
    @Query private var models: [AllModels]
    @Query private var apiKeys: [APIKeys]
    @Environment(\.modelContext) private var context
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 30

    @State private var showLocalModelDownloadView = false
    @State private var showCoreAIModelImportView = false
    @State private var showAddAgentView = false
    @State private var showOnlineModelView = false
    @State private var modelToDelete: AllModels?
    @State private var showDeleteAlert = false
    @State private var showAPIKeyError = false
    @State private var errorMessage = ""

    init(isPresentedInSheet: Bool = false) {
        self.isPresentedInSheet = isPresentedInSheet
    }

    private var modelsByID: [UUID: AllModels] {
        Dictionary(models.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var entries: [HanlinModelsCatalogEntry] {
        let visibleCompanies = Set(apiKeys.filter { !$0.isHidden }.compactMap { $0.company })
        return models.map { model in
            HanlinModelsCatalogEntry(
                id: model.id,
                displayName: model.displayName,
                identity: model.identity,
                position: model.position,
                isProviderVisible: HanlinCoreAIModelCatalogAdapter.isNative(model)
                    || model.company.map(visibleCompanies.contains) == true
            )
        }
    }

    var body: some View {
        let modelsByID = self.modelsByID
        HanlinModelsCatalogView(
            entries: entries,
            showsDone: isPresentedInSheet,
            searchAlias: { $0.toPinyin() },
            onAppear: initializeModelStates,
            onReorder: updateModelOrder,
            onRestoreOrder: { resetModelPositionToDefault(context: context) },
            showAPIKeyError: $showAPIKeyError,
            errorMessage: errorMessage,
            addActions: { addActions },
            row: { entry, searchText in
                if let model = modelsByID[entry.id] {
                    ModelRowView(
                        model: model,
                        size_30: iconSize,
                        highlightDisplayName: { _ in
                            HanlinModelsCatalogName(displayName: entry.displayName, searchText: searchText)
                        },
                        priceText: HanlinModelsCatalogPrice.label,
                        priceColor: HanlinModelsCatalogPrice.color,
                        hasValidAPIKey: hasValidAPIKey,
                        saveChanges: saveChanges,
                        onDelete: {
                            modelToDelete = model
                            showDeleteAlert = true
                        },
                        showAPIKeyError: $showAPIKeyError,
                        errorMessage: $errorMessage
                    )
                }
            }
        )
        .alert(String(localized: "确定要删除此模型吗？", bundle: HanlinLocalization.bundle),
               isPresented: $showDeleteAlert, presenting: modelToDelete) { model in
            Button(String(localized: "取消", bundle: HanlinLocalization.bundle), role: .cancel) {}
            Button(String(localized: "删除", bundle: HanlinLocalization.bundle), role: .destructive) {
                deleteModel(model)
            }
        }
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

    @ViewBuilder
    private var addActions: some View {
        Button {
            showOnlineModelView = true
        } label: {
            Label(String(localized: "添加在线模型", bundle: HanlinLocalization.bundle), systemImage: "link.badge.plus")
        }
        .accessibilityIdentifier("hanlin-models-add-online-model")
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
    }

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
    
    private func updateModelOrder(_ orderedIDs: [UUID]) {
        let modelsByID = self.modelsByID
        for (index, id) in orderedIDs.enumerated() {
            guard let model = modelsByID[id] else { continue }
            model.position = model.identity == "agent" ? index + 1000 : index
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
    
    private func saveChanges() {
        do {
            try context.save()
        } catch {
            print("保存更改失败: \(error.localizedDescription)")
        }
    }
}

/// Shared by the app catalogue and the provider's existing model-management flow.
/// SwiftData, provider-key validation and app-specific editing stay here.
struct ModelRowView<Title: View>: View {
    let model: AllModels
    let size_30: CGFloat
    let highlightDisplayName: (AllModels) -> Title
    let priceText: (Int16) -> String
    let priceColor: (Int16) -> Color
    let hasValidAPIKey: (AllModels) -> Bool
    let saveChanges: () -> Void
    let onDelete: () -> Void
    @Binding var showAPIKeyError: Bool
    @Binding var errorMessage: String

    var body: some View {
        let isCoreAI = HanlinCoreAIModelCatalogAdapter.isNative(model)
        let icon: HanlinModelsCatalogIcon = if model.identity == "model" {
            isCoreAI ? .coreAI : .providerAsset(getCompanyIcon(for: model.company ?? "Unknown"))
        } else {
            .agent(symbol: model.icon ?? "circle.dotted.circle")
        }
        let priceTier = model.catalogPriceTier
        HanlinModelsCatalogRow(
            id: model.id,
            name: model.displayName ?? model.name,
            icon: icon,
            iconSize: size_30,
            baseModelName: model.identity == "agent"
                ? restoreBaseModelName(from: model.name ?? "Unknown") : nil,
            badges: .init(
                tools: model.supportsToolUse, vision: model.supportsMultimodal,
                text: model.supportsTextGen, imageGeneration: model.hasVerifiedImageOutput,
                voice: model.supportsVoiceGen, reasoning: model.supportsReasoning,
                local: model.company?.uppercased() == "LOCAL"
            ),
            priceLabel: model.catalogPriceDescription ?? priceText(priceTier),
            priceColor: priceColor(priceTier),
            deviceRuntimeAvailable: !isCoreAI || HanlinCoreAIModelCatalogAdapter.runtimeAvailable,
            isVisible: !model.isHidden,
            onVisibilityChange: changeVisibility,
            onDelete: model.systemProvision ? nil : onDelete,
            title: { highlightDisplayName(model) },
            editor: { EditModelSheetView(model: model) }
        )
    }

    private func changeVisibility(_ isVisible: Bool) {
        guard hasValidAPIKey(model) else {
            let modelName = model.displayName ?? String(localized: "Model", bundle: HanlinLocalization.bundle)
            errorMessage = String(localized: "A valid API key is required for \(modelName). Add one in Settings.",
                                  bundle: HanlinLocalization.bundle)
            showAPIKeyError = true
            return
        }
        model.isHidden = !isVisible
        saveChanges()
    }
}
