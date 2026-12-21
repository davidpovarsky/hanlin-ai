import HanlinLocalization
import HanlinPresentationKit
import SwiftUI

/// Unified Scripting-inspired Icon & Color Picker shared across the entire app
/// (Knowledge docs, Chats, Agents, MCP servers, Skills, MiniApps, and the live Component Catalog).
public struct HanlinUnifiedIconPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let navigationTitle: String
    private let showsColorPicker: Bool
    private let titlePlaceholder: String?
    private let titleBinding: Binding<String>?
    private let onDone: (() -> Void)?

    @Binding private var selectedSymbol: String
    @Binding private var selectedColor: Color
    @State private var searchOrCustomSymbol = ""

    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 6)
    private let symbolColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)

    public init(
        title: String = String(localized: "Choose Icon", bundle: HanlinLocalization.bundle),
        selectedSymbol: Binding<String>,
        selectedColor: Binding<Color> = .constant(HanlinBadgePalette.oceanBlue.swatchColor),
        showsColorPicker: Bool = true,
        editableTitle: Binding<String>? = nil,
        titlePlaceholder: String? = nil,
        onDone: (() -> Void)? = nil
    ) {
        self.navigationTitle = title
        self._selectedSymbol = selectedSymbol
        self._selectedColor = selectedColor
        self.showsColorPicker = showsColorPicker
        self.titleBinding = editableTitle
        self.titlePlaceholder = titlePlaceholder
        self.onDone = onDone
    }

    private var normalizedQuery: String {
        searchOrCustomSymbol.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredCategories: [HanlinIconCategory] {
        guard !normalizedQuery.isEmpty else { return HanlinIconCatalog.categories }
        let query = normalizedQuery.lowercased()
        return HanlinIconCatalog.categories.compactMap { category in
            let titleMatches = localizedCategoryTitle(category).lowercased().contains(query)
                || category.localizationKey.lowercased().contains(query)
            let symbols = titleMatches
                ? category.symbols
                : category.symbols.filter { $0.lowercased().contains(query) }
            return symbols.isEmpty ? nil : HanlinIconCategory(
                id: category.id,
                localizationKey: category.localizationKey,
                symbols: symbols
            )
        }
    }

    private var customSymbolCandidate: String? {
        guard !normalizedQuery.isEmpty,
              HanlinIconCatalog.isValidSymbol(normalizedQuery),
              !HanlinIconCatalog.categories.flatMap(\.symbols).contains(normalizedQuery)
        else { return nil }
        return normalizedQuery
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    previewHeader
                    if showsColorPicker {
                        colorPaletteCard
                    }
                    symbolPickerCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(String(localized: "Cancel", bundle: HanlinLocalization.bundle))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onDone?()
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HanlinBadgePalette.oceanBlue.accentColor)
                    .accessibilityLabel(String(localized: "Done", bundle: HanlinLocalization.bundle))
                }
            }
        }
    }

    private var previewHeader: some View {
        VStack(spacing: 14) {
            HanlinLivelyIconBadge(
                symbol: HanlinIconCatalog.isValidSymbol(selectedSymbol) ? selectedSymbol : "sparkles",
                tintColor: selectedColor,
                size: 64
            )
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: selectedSymbol)

            if let titleBinding {
                TextField(
                    titlePlaceholder ?? String(localized: "请输入标题", bundle: HanlinLocalization.bundle),
                    text: titleBinding
                )
                .font(HanlinTypography.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var colorPaletteCard: some View {
        LazyVGrid(columns: colorColumns, spacing: 14) {
            ForEach(HanlinBadgePalette.allCases) { palette in
                let swatch = palette.swatchColor
                let isChosen = colorsApproximatelyEqual(selectedColor, swatch)
                Button {
                    selectedColor = swatch
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [palette.topColor, palette.bottomColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 36, height: 36)
                        if isChosen {
                            Circle()
                                .strokeBorder(Color(.systemBackground), lineWidth: 2.5)
                                .frame(width: 30, height: 30)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }

            ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 44, height: 44)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var symbolPickerCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(
                    String(localized: "Search or enter SF Symbol name", bundle: HanlinLocalization.bundle),
                    text: $searchOrCustomSymbol
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit {
                    if let candidate = customSymbolCandidate {
                        selectedSymbol = candidate
                    }
                }
                if !searchOrCustomSymbol.isEmpty {
                    Button {
                        searchOrCustomSymbol = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let candidate = customSymbolCandidate {
                Button {
                    selectedSymbol = candidate
                } label: {
                    HStack(spacing: 12) {
                        HanlinLivelyIconBadge(symbol: candidate, tintColor: selectedColor, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(candidate)
                                .font(HanlinTypography.body.monospaced().weight(.medium))
                                .foregroundStyle(.primary)
                            Text(String(localized: "Use custom SF Symbol", bundle: HanlinLocalization.bundle))
                                .font(HanlinTypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(HanlinBadgePalette.oceanBlue.accentColor)
                    }
                    .padding(10)
                    .background(HanlinBadgePalette.oceanBlue.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            ForEach(filteredCategories) { category in
                VStack(alignment: .leading, spacing: 10) {
                    Text(localizedCategoryTitle(category))
                        .font(HanlinTypography.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: symbolColumns, spacing: 12) {
                        ForEach(category.symbols, id: \.self) { symbol in
                            if HanlinIconCatalog.isValidSymbol(symbol) {
                                let isSelected = selectedSymbol == symbol
                                Button {
                                    selectedSymbol = symbol
                                } label: {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isSelected ? selectedColor.opacity(0.16) : Color.clear)
                                        Image(systemName: symbol)
                                            .font(.system(size: 20, weight: .medium))
                                            .symbolRenderingMode(.hierarchical)
                                            .foregroundStyle(isSelected ? selectedColor : Color.secondary)
                                    }
                                    .frame(width: 44, height: 44)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(isSelected ? selectedColor : Color.clear, lineWidth: 1.5)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                                .accessibilityIdentifier("hanlin-icon-symbol-" + symbol)
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func localizedCategoryTitle(_ category: HanlinIconCategory) -> String {
        String(localized: String.LocalizationValue(category.localizationKey), bundle: HanlinLocalization.bundle)
    }

    private func colorsApproximatelyEqual(_ lhs: Color, _ rhs: Color) -> Bool {
        #if canImport(UIKit)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard UIColor(lhs).getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              UIColor(rhs).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        else { return false }
        return abs(r1 - r2) < 0.05 && abs(g1 - g2) < 0.05 && abs(b1 - b2) < 0.05
        #else
        return false
        #endif
    }
}
