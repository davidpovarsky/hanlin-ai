import HanlinPlatformContracts
import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
//
//  HanlinModelPickerPopover.swift
//  AI_HLY
//
//  Compact anchored model picker with one native size transition into a
//  searchable provider-grouped catalog. UIKit owns the presentation geometry.
//

import SwiftUI
import SwiftData
#if canImport(HanlinAgentCore)
import HanlinAgentCore
#endif

@MainActor
struct HanlinModelPickerPopover: View {
    #if HANLIN_UI_LAB
    // Only the data source is substituted in the offline UI consumer.
    // The entire original picker and its native presentation are shared.
    let providers: [APIKeys]
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var providers: [APIKeys]
    #endif
    @Bindable var coordinator: HanlinComposerPopupCoordinator
    let models: [AllModels]
    @Binding var selectedModelIndex: Int
    let onSelectModel: (Int) -> Void
    let temporaryRecord: Bool
    let ifToolUse: Bool
    let ifThink: Bool
    let ifAudio: Bool
    // Embedded hosts own their layout and do not send a native resize acknowledgement.
    var nativePopoverPresentation = true
    var showsCloseButton = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var searchText: String = ""
    #if HANLIN_UI_LAB && targetEnvironment(simulator)
    @State private var measuredQAPopoverSize: CGSize = .zero
    #endif
    @State private var appleOnDeviceAvailable = false
    @Environment(\.scenePhase) private var scenePhase

    private var reduceModelMotion: Bool { reduceMotion || !nativePopoverPresentation }

    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    private var accentColor: Color {
        appearance.resolvedComposerControlAccent(hostAccent:hostSurface.accent,
            fallback:temporaryRecord ? .primary : .hanlinHLBluefont)
    }

    // SDK owns registration and identity; this view only projects visibility.
    private static var nativeCatalogID: UUID? {
        #if canImport(HanlinAgentCore)
        HanlinAppleModelCatalogAdapter.catalogID
        #else
        nil
        #endif
    }

    private static func nativeModelIsAvailable() -> Bool {
        #if canImport(HanlinAgentCore)
        HanlinAppleOnDeviceProvider.availability == .available
        #else
        false
        #endif
    }

    /// Return original array indices so saved useModel selections never shift.
    static func visibleModelIndices(_ models: [AllModels], nativeID: UUID?, nativeAvailable: Bool,
                                    providers: [APIKeys]? = nil) -> [Int] {
        var includedNative = false
        return models.indices.filter { index in
            let model = models[index]
            guard !model.isHidden else { return false }
            guard let nativeID, model.id == nativeID else {
                // Native CoreAI resources do not have a network APIKeys row.
                if HanlinCoreAIModelCatalogAdapter.isNative(model) { return true }
                guard let providers else { return true }
                let matching = providers.filter { $0.company == model.company }
                return matching.count == 1 && !matching[0].isHidden
            }
            guard nativeAvailable, !includedNative else { return false }
            includedNative = true
            return true
        }.sorted { (models[$0].position ?? 0) < (models[$1].position ?? 0) }
    }

    /// Runtime presence is only a local UI gate. Original model admission still
    /// validates the selected row; this does not claim resource readiness.
    static func coreAISelectionIsEnabled(for model: AllModels, runtimeAvailable: Bool) -> Bool {
        !HanlinCoreAIModelCatalogAdapter.isNative(model) || runtimeAvailable
    }

    private var visibleIndices: [Int] {
        Self.visibleModelIndices(models, nativeID: Self.nativeCatalogID,
                                 nativeAvailable: appleOnDeviceAvailable, providers: providers)
    }

    /// Preserve featured/current rows and expose the one available local row.
    static func compactFeaturedIndices(_ models: [AllModels], selectedModelIndex: Int,
                                       nativeID: UUID?, nativeAvailable: Bool,
                                       providers: [APIKeys]? = nil) -> [Int] {
        let visible = visibleModelIndices(models, nativeID: nativeID, nativeAvailable: nativeAvailable,
                                          providers: providers)
        var result = Array(visible.prefix(4))
        if visible.contains(selectedModelIndex), !result.contains(selectedModelIndex) {
            result.insert(selectedModelIndex, at: 0)
            result = Array(result.prefix(4))
        }
        if let native = visible.first(where: { models[$0].id == nativeID }), !result.contains(native) {
            result.append(native)
        }
        return result
    }

    private var compactFeaturedIndices: [Int] {
        Self.compactFeaturedIndices(models, selectedModelIndex: selectedModelIndex,
                                    nativeID: Self.nativeCatalogID, nativeAvailable: appleOnDeviceAvailable,
                                    providers: providers)
    }

    private var filteredAllIndices: [Int] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return visibleIndices }
        let lower = trimmed.lowercased()
        return visibleIndices.filter { idx in
            let m = models[idx]
            let display = m.presentationName.lowercased()
            let rawName = (m.name ?? "").lowercased()
            let company = (m.company ?? "").lowercased()
            let provider = providerTitle(for: m.company).lowercased()
            #if HANLIN_UI_LAB
            let pinyin = ((m.displayName ?? "").applyingTransform(.toLatin, reverse: false) ?? "").lowercased()
            #else
            let pinyin = (m.displayName ?? "").toPinyin().lowercased()
            #endif
            return display.contains(lower) || rawName.contains(lower) || company.contains(lower)
                || provider.contains(lower) || pinyin.contains(lower)
        }
    }

    static func providerTitle(company: String?, providers: [APIKeys]) -> String {
        let code = company ?? ""
        if code.uppercased() == "COREAI" { return "Core AI" }
        if code.uppercased() == "APPLE" { return "Apple" }
        let provider = providers.first { $0.company == code }
        let name = provider?.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let unknown = String(localized: "Unknown", bundle: HanlinLocalization.bundle)
        let fallback = name.isEmpty || name.caseInsensitiveCompare(code) == .orderedSame ? unknown : name
        if provider?.from == .custom || code.uppercased().hasPrefix("CUSTOM_") { return fallback }
        return HanlinLocalization.bundle.localizedString(
            forKey: "company_\(code.uppercased())", value: fallback, table: "Localizable")
    }

    private func providerTitle(for company: String?) -> String {
        Self.providerTitle(company: company, providers: providers)
    }

    private struct ProviderGroup: Identifiable {
        let provider: String
        let indices: [Int]
        var id: String { provider }
    }

    private var providerGroups: [ProviderGroup] {
        var order: [String] = []
        var grouped: [String: [Int]] = [:]
        for idx in filteredAllIndices {
            let provider = models[idx].company ?? ""
            if grouped[provider] == nil {
                order.append(provider)
                grouped[provider] = []
            }
            grouped[provider]?.append(idx)
        }
        return order.map { ProviderGroup(provider: $0, indices: grouped[$0] ?? []) }
    }

    var body: some View {
        HanlinModelPickerContent(
            isCatalogOpen: !coordinator.modelNavigationPath.isEmpty,
            selectedProviderTitle: models[safe: selectedModelIndex].map { providerTitle(for: $0.company) },
            visibleCount: coordinator.modelNavigationPath.isEmpty ? visibleIndices.count : 0,
            compactFeaturedIndices: coordinator.modelNavigationPath.isEmpty ? compactFeaturedIndices : [],
            groups: coordinator.modelNavigationPath.isEmpty ? [] : providerGroups.map {
                .init(id: $0.id, title: providerTitle(for: $0.provider), indices: $0.indices)
            },
            searchText: $searchText,
            showsCloseButton: nativePopoverPresentation && showsCloseButton,
            accentColor: accentColor,
            onShowAll: { coordinator.pushModelSubroute(.allModels, reduceMotion: reduceModelMotion) },
            onBack: { coordinator.popModelSubroute(reduceMotion: reduceModelMotion) },
            onClose: { coordinator.close(.model) }
        ) { index, compact in
            if let model = models[safe: index] {
                modelRowButton(model: model, index: index, compact: compact)
            }
        }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .onChange(of: coordinator.modelNavigationPath) { _, newPath in
            if !newPath.isEmpty {
                coordinator.modelDestinationDisappeared = false
                if !coordinator.modelFrameExpanded {
                    coordinator.modelFrameExpanded = true
                }
            } else {
                coordinator.handleModelNavPathChange(reduceMotion: reduceModelMotion)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-model-picker-popover")
        #if HANLIN_UI_LAB && targetEnvironment(simulator)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            if ProcessInfo.processInfo.arguments.contains("-LabModelControlFixture"),
               measuredQAPopoverSize != size {
                measuredQAPopoverSize = size
            }
        }
        .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-LabModelControlFixture")
            ? "layout-\(Int(measuredQAPopoverSize.width.rounded()))x\(Int(measuredQAPopoverSize.height.rounded()))"
            : "")
        #endif
        .accessibilityAction(.escape) { coordinator.close(.model) }
        .onAppear { appleOnDeviceAvailable = Self.nativeModelIsAvailable() }
        .onChange(of: coordinator.isModelPresented) { _, isPresented in
            if isPresented { appleOnDeviceAvailable = Self.nativeModelIsAvailable() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appleOnDeviceAvailable = Self.nativeModelIsAvailable() }
        }
        #if !HANLIN_UI_LAB
        .task { await ModelRefreshService.refreshOpenRouterMetadata(in: modelContext) }
        #endif
    }

    // MARK: - Model Row

    @ViewBuilder
    private func modelRowButton(model: AllModels, index: Int, compact: Bool) -> some View {
        let isSelected = (index == selectedModelIndex)
        let coreAIEnabled = Self.coreAISelectionIsEnabled(
            for: model, runtimeAvailable: HanlinCoreAIModelCatalogAdapter.runtimeAvailable)
        HanlinModelPickerRow(
            title: model.presentationName, isSelected: isSelected, compact: compact,
            isEnabled: coreAIEnabled, accentColor: accentColor,
            accessibilityHint: coreAIEnabled ? "" : String(localized: "CoreAI is unavailable on this device.",
                table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle),
            accessibilityID: "hanlin-model-picker-option-\(index)",
            onSelect: {
                guard Self.coreAISelectionIsEnabled(for: model,
                    runtimeAvailable: HanlinCoreAIModelCatalogAdapter.runtimeAvailable) else { return }
                if model.id == Self.nativeCatalogID {
                    let available = Self.nativeModelIsAvailable()
                    appleOnDeviceAvailable = available
                    guard available else { return }
                }
                onSelectModel(index)
                coordinator.close(.model)
            }
        ) {
            modelIconView(for: model)
        } badges: {
            capabilityBadgesRow(for: model)
        }
    }

    @ViewBuilder
    private func modelIconView(for model: AllModels) -> some View {
        if model.id == Self.nativeCatalogID {
            Image(systemName: "apple.intelligence")
                .font(HanlinTypography.title3)
                .foregroundStyle(accentColor)
        } else if model.identity == "model" {
            if HanlinCoreAIModelCatalogAdapter.isNative(model) {
                Image(systemName: "cpu")
                    .font(HanlinTypography.title3)
                    .foregroundStyle(accentColor)
            } else {
                HanlinModelProviderGlyph(model: model, size: 22)
            }
        } else {
            HanlinToolIdentityIcon(key: HanlinToolIdentityKey.agent(model.id.uuidString.lowercased()),
                                   symbol: model.icon ?? "circle.dotted.circle", size: 20)
        }
    }

    @ViewBuilder
    private func capabilityBadgesRow(for model: AllModels) -> some View {
        HanlinModelBadgeRows {
            if model.supportsToolUse {
                badgePill(String(localized: "Tools", bundle: HanlinLocalization.bundle), color: ifToolUse ? .hanlinHLBrown : .secondary)
            }
            if model.supportsMultimodal {
                badgePill(String(localized: "Vision", bundle: HanlinLocalization.bundle), color: .hanlinHLTeal)
            }
            if model.supportsReasoning {
                badgePill(String(localized: "Thinking", bundle: HanlinLocalization.bundle), color: ifThink ? .hanlinHLPurple : .secondary)
            }
            if model.hasVerifiedImageOutput {
                badgePill(String(localized: "Image", bundle: HanlinLocalization.bundle), color: .hanlinHLGreen)
            }
            if model.supportsVoiceGen {
                badgePill(String(localized: "Voice", bundle: HanlinLocalization.bundle), color: ifAudio ? .hanlinHLPink : .secondary)
            }
            if HanlinCoreAIModelCatalogAdapter.isNative(model) {
                badgePill(String(localized: "On-Device", table: "CoreAIModelSelection",
                    bundle: HanlinLocalization.bundle), color: .hanlinHLOrange)
                if !HanlinCoreAIModelCatalogAdapter.runtimeAvailable {
                    badgePill(String(localized: "Unavailable", table: "CoreAIModelSelection",
                        bundle: HanlinLocalization.bundle), color: .secondary)
                }
            } else if model.company?.uppercased() == "LOCAL" {
                badgePill(String(localized: "On-Device", bundle: HanlinLocalization.bundle), color: .hanlinHLOrange)
            }
            if model.catalogPriceTier == 0 {
                badgePill(String(localized: "Free", bundle: HanlinLocalization.bundle), color: .green)
            } else if model.catalogPriceTier < 0 {
                badgePill(String(localized: "Price unknown", bundle: HanlinLocalization.bundle), color: .secondary)
            }
        }
    }

    private func badgePill(_ text: String, color: Color) -> some View {
        HanlinModelBadgePill(text, color: color)
    }
}

/// Shared original provider glyph: the lab supplies only a local catalog icon.
private struct HanlinModelProviderGlyph: View {
    let model: AllModels
    let size: CGFloat
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    var body: some View {
        #if HANLIN_UI_LAB
        Image(systemName: model.icon ?? "cpu")
            .resizable().scaledToFit().frame(width: size,height: size)
            .foregroundStyle(appearance.resolvedComposerControlAccent(hostAccent:hostSurface.accent,fallback:.hanlinHLBluefont))
        #else
        Image(hanlinAsset: getCompanyIcon(for: model.company ?? "Unknown"))
            .renderingMode(.original).resizable().scaledToFit()
            .frame(width: size,height: size)
        #endif
    }
}

/// The existing production composer's capsule label, shared with the lab.
/// No alternate model-button appearance.
struct HanlinModelCapsuleLabel: View {
    let model: AllModels?
    let modelsEmpty: Bool
    let temporaryRecord: Bool
    let isOpen: Bool
    let accent: Color
    var body: some View {
        HanlinChatUI.HanlinModelCapsuleLabel(
            modelTitle: model?.presentationName, modelsEmpty: modelsEmpty,
            temporaryRecord: temporaryRecord, isOpen: isOpen, accent: accent
        ) {
            if let model {
                if model.identity == "model" {
                    if HanlinCoreAIModelCatalogAdapter.isNative(model) {
                        Image(systemName: "cpu")
                            .font(HanlinTypography.fixed(size: 13, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 16, height: 16)
                    } else {
                        HanlinModelProviderGlyph(model: model, size: 16)
                    }
                } else {
                    HanlinToolIdentityIcon(key: HanlinToolIdentityKey.agent(model.id.uuidString.lowercased()),
                                           symbol: model.icon ?? "circle.dotted.circle", size: 16)
                }
            }
        }
    }
}
#if HANLIN_UI_LAB
private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
#endif
