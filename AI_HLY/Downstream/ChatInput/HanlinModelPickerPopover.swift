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

    private var accentColor: Color {
        temporaryRecord ? .primary : .hanlinHLBluefont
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
        // The route and the native size change together. A second matched
        // surface/scale transition produced the visible double entrance.
        VStack(spacing: 0) {
            if coordinator.modelNavigationPath.isEmpty {
                compactRootPage
            } else {
                allModelsDestinationPage
            }
            // The native bar-item morph replaces its source. With the keyboard
            // visible the popover can cover that exact tap location. Keep the
            // existing close action at the source-facing edge on both pages so
            // a repeat tap cannot activate All Models or a catalog row.
            closeButton
        }
        // Fill the native hosting controller's actual bounds. Do not animate a
        // second fixed SwiftUI frame independently of the popover's native mask.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ViewBuilder
    private var closeButton: some View {
        if nativePopoverPresentation && showsCloseButton {
            Button {
                coordinator.close(.model)
            } label: {
                Image(systemName: "xmark")
                    .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Close", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-model-picker-close")
            .keyboardShortcut(.cancelAction)
        }
    }

    // MARK: - Stage 1: Compact Root Page

    private var compactRootPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(String(localized: "Select Model", bundle: HanlinLocalization.bundle), systemImage: "cpu")
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(accentColor)
                Spacer()
                if models.indices.contains(selectedModelIndex),
                   let current = models[safe: selectedModelIndex] {
                    Text(providerTitle(for: current.company))
                        .font(HanlinTypography.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(accentColor.opacity(0.1), in: Capsule())
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if visibleIndices.isEmpty {
                ContentUnavailableView(
                    String(localized: "No models available", bundle: HanlinLocalization.bundle),
                    systemImage: "sparkles",
                    description: Text(String(localized: "Please configure models in Settings", bundle: HanlinLocalization.bundle))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(compactFeaturedIndices, id: \.self) { index in
                            if let model = models[safe: index] {
                                modelRowButton(model: model, index: index, compact: true)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }

                Divider()
                    .padding(.horizontal, HanlinControlMetrics.pageInset)
                    .padding(.vertical, 4)

                // One action changes the page and preferred size together.
                Button {
                    searchText = ""
                    coordinator.pushModelSubroute(.allModels, reduceMotion: reduceModelMotion)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.grid.2x2")
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(accentColor)
                            .frame(width: HanlinControlMetrics.iconSize, height: HanlinControlMetrics.iconSize)
                            .background(accentColor.opacity(0.12), in: Circle())

                        Text(String(format: String(localized: "All Models (%lld)", bundle: HanlinLocalization.bundle), visibleIndices.count))
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(.primary)

                        Spacer(minLength: 4)

                        Image(systemName: "chevron.forward")
                            .font(HanlinTypography.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, HanlinControlMetrics.pageInset)
                    .padding(.vertical, 9)
                    .contentShape(.rect(cornerRadius: HanlinControlMetrics.rowCornerRadius))
                }
                .buttonStyle(.plain)
                .background(accentColor.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius))
                .padding(.horizontal, 6)
                .padding(.bottom, 8)
                .accessibilityIdentifier("hanlin-model-picker-all-models-button")
            }
        }
    }

    // MARK: - Stage 2: Expanded All Models Page (Provider Sections)

    private var allModelsDestinationPage: some View {
        let groups = providerGroups
        let resultCount = groups.reduce(0) { $0 + $1.indices.count }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: HanlinControlMetrics.rowSpacing) {
                Button {
                    coordinator.popModelSubroute(reduceMotion: reduceModelMotion)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.backward")
                            .font(HanlinTypography.subheadline.weight(.semibold))
                        Text(String(localized: "Back", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.subheadline.weight(.medium))
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(accentColor.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hanlin-model-picker-back-button")

                Spacer()

                Text(String(format: String(localized: "All Models (%lld)", bundle: HanlinLocalization.bundle), resultCount))
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 6)

            HanlinSearchField(
                text: $searchText,
                prompt: String(localized: "Search models", bundle: HanlinLocalization.bundle),
                accessibilityIdentifier: "hanlin-model-picker-search",
                tint: accentColor
            )
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(providerTitle(for: group.provider))
                                .font(HanlinTypography.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.top, 2)

                            ForEach(group.indices, id: \.self) { index in
                                if let model = models[safe: index] {
                                    modelRowButton(model: model, index: index, compact: false)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-model-picker-all-models-page")
    }

    // MARK: - Model Row

    @ViewBuilder
    private func modelRowButton(model: AllModels, index: Int, compact: Bool) -> some View {
        let isSelected = (index == selectedModelIndex)
        let coreAIEnabled = Self.coreAISelectionIsEnabled(
            for: model, runtimeAvailable: HanlinCoreAIModelCatalogAdapter.runtimeAvailable)
        Button {
            guard Self.coreAISelectionIsEnabled(for: model,
                runtimeAvailable: HanlinCoreAIModelCatalogAdapter.runtimeAvailable) else { return }
            if model.id == Self.nativeCatalogID {
                let available = Self.nativeModelIsAvailable()
                appleOnDeviceAvailable = available
                guard available else { return }
            }
            onSelectModel(index)
            coordinator.close(.model)
        } label: {
            HStack(spacing: 10) {
                modelIconView(for: model)
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(model.presentationName)
                        .font(HanlinTypography.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? accentColor : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    capabilityBadgesRow(for: model)
                }

                Spacer(minLength: 4)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(HanlinTypography.subheadline)
                        .foregroundStyle(accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, compact ? 7 : 8)
            .background(
                RoundedRectangle(cornerRadius: HanlinControlMetrics.rowCornerRadius, style: .continuous)
                    .fill(isSelected ? accentColor.opacity(0.12) : Color.clear)
            )
            .contentShape(.rect(cornerRadius: HanlinControlMetrics.rowCornerRadius))
        }
        .buttonStyle(.plain)
        .disabled(!coreAIEnabled)
        .accessibilityHint(coreAIEnabled ? "" : String(localized: "CoreAI is unavailable on this device.",
            table: "CoreAIModelSelection", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-model-picker-option-\(index)")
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
        ModelBadgeRows {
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
        Text(text)
            .lineLimit(1)
            .font(HanlinTypography.caption2.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, HanlinControlMetrics.badgeHorizontalInset)
            .padding(.vertical, HanlinControlMetrics.badgeVerticalInset)
            .background(color.opacity(0.12), in: Capsule())
    }
}

/// Wrap between whole capability pills, including in narrow RTL windows.
private struct ModelBadgeRows: Layout {
    private let spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(width: proposal.width ?? .infinity, subviews: subviews, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(width: bounds.width, subviews: subviews, origin: bounds.origin)
    }

    private func layout(width: CGFloat, subviews: Subviews, origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for badge in subviews {
            let size = badge.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            if let origin {
                badge.place(at: CGPoint(x: origin.x + x, y: origin.y + y),
                            anchor: .topLeading, proposal: ProposedViewSize(size))
            }
            usedWidth = max(usedWidth, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: usedWidth, height: y + rowHeight)
    }
}

/// Shared original provider glyph: the lab supplies only a local catalog icon.
private struct HanlinModelProviderGlyph: View {
    let model: AllModels
    let size: CGFloat
    var body: some View {
        #if HANLIN_UI_LAB
        Image(systemName: model.icon ?? "cpu")
            .resizable().scaledToFit().frame(width: size,height: size)
            .foregroundStyle(Color.hanlinHLBluefont)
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
        HStack(spacing: 5) {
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
                Text(model.presentationName)
                    .font(HanlinTypography.caption.weight(.medium))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: 132, alignment: .leading)
            } else {
                Image(systemName: "cpu")
                    .font(HanlinTypography.fixed(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(modelsEmpty
                     ? String(localized: "Loading models…", table: "ToolIdentity", bundle: HanlinLocalization.bundle)
                     : String(localized: "Choose model", table: "ToolIdentity", bundle: HanlinLocalization.bundle))
                    .font(HanlinTypography.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
            }
            Image(systemName: "chevron.up.chevron.down")
                .font(HanlinTypography.fixed(size: 9, weight: .bold))
                .foregroundStyle(accent.opacity(0.75))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(minHeight: 28)
        .background(
            (temporaryRecord ? Color.primary : Color.hanlinHLBlue).opacity(isOpen ? 0.2 : 0.11),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .stroke(accent.opacity(isOpen ? 0.45 : 0.22), lineWidth: 0.7)
        )
    }
}
#if HANLIN_UI_LAB
private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
#endif
