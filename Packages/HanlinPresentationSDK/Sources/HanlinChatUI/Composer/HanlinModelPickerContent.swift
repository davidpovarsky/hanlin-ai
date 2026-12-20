#if canImport(UIKit) && canImport(SwiftUI)
import SwiftUI
import HanlinLocalization

private extension HanlinLocalization {
    /// A host can switch its chat language independently of the device language.
    static func modelPickerBundle(for locale: Locale) -> Bundle {
        let resources = HanlinLocalization.bundle
        guard let code = Bundle.preferredLocalizations(from: resources.localizations,
            forPreferences: [locale.identifier]).first,
            let path = resources.path(forResource: code, ofType: "lproj") else { return resources }
        return Bundle(path: path) ?? resources
    }
}

import HanlinPresentationKit

/// A host-projected section. Indices are opaque to the UI: the host retains identity and selection authority.
public struct HanlinModelPickerSection: Identifiable {
    public let id: String
    public let title: String
    public let indices: [Int]
    public init(id: String, title: String, indices: [Int]) {
        self.id = id
        self.title = title
        self.indices = indices
    }
}

/// Original compact and catalog picker pages. No SwiftData, provider or application dependency.
/// A native popup host or a custom presenter supplies the route and actions.
@MainActor
public struct HanlinModelPickerContent<Row: View>: View {
    private let isCatalogOpen: Bool
    private let selectedProviderTitle: String?
    private let visibleCount: Int
    private let compactFeaturedIndices: [Int]
    private let groups: [HanlinModelPickerSection]
    @Binding private var searchText: String
    private let showsCloseButton: Bool
    private let explicitAccentColor: Color?
    @Environment(\.locale) private var locale
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    private var accentColor: Color {
        appearance.resolvedComposerControlAccent(explicit:explicitAccentColor,hostAccent:hostSurface.accent)
    }
    private let onShowAll: () -> Void
    private let onBack: () -> Void
    private let onClose: () -> Void
    private let row: (Int, Bool) -> Row

    public init(isCatalogOpen: Bool, selectedProviderTitle: String?, visibleCount: Int,
                compactFeaturedIndices: [Int], groups: [HanlinModelPickerSection],
                searchText: Binding<String>, showsCloseButton: Bool = false,
                accentColor: Color? = nil,
                onShowAll: @escaping () -> Void, onBack: @escaping () -> Void,
                onClose: @escaping () -> Void, @ViewBuilder row: @escaping (Int, Bool) -> Row) {
        self.isCatalogOpen = isCatalogOpen
        self.selectedProviderTitle = selectedProviderTitle
        self.visibleCount = visibleCount
        self.compactFeaturedIndices = compactFeaturedIndices
        self.groups = groups
        self._searchText = searchText
        self.showsCloseButton = showsCloseButton
        self.explicitAccentColor = accentColor
        self.onShowAll = onShowAll
        self.onBack = onBack
        self.onClose = onClose
        self.row = row
    }

    public var body: some View {
        // The route and the native size change together. A second matched
        // surface/scale transition produced the visible double entrance.
        VStack(spacing: 0) {
            if !isCatalogOpen {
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
    }

    @ViewBuilder
    private var closeButton: some View {
        if showsCloseButton {
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Close", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale))
            .accessibilityIdentifier("hanlin-model-picker-close")
            .keyboardShortcut(.cancelAction)
        }
    }

    // MARK: - Stage 1: Compact Root Page

    private var compactRootPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(String(localized: "Select Model", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale), systemImage: "cpu")
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(accentColor)
                Spacer()
                if let selectedProviderTitle {
                    Text(selectedProviderTitle)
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

            if visibleCount == 0 {
                ContentUnavailableView(
                    String(localized: "No models available", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale),
                    systemImage: "sparkles",
                    description: Text(String(localized: "Please configure models in Settings", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(compactFeaturedIndices, id: \.self) { index in
                            row(index, true)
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
                    onShowAll()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.grid.2x2")
                            .font(HanlinTypography.subheadline.weight(.medium))
                            .foregroundStyle(accentColor)
                            .frame(width: HanlinControlMetrics.iconSize, height: HanlinControlMetrics.iconSize)
                            .background(accentColor.opacity(0.12), in: Circle())

                        Text(String(format: String(localized: "All Models (%lld)", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale), visibleCount))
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
        let resultCount = groups.reduce(0) { $0 + $1.indices.count }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: HanlinControlMetrics.rowSpacing) {
                Button {
                    onBack()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.backward")
                            .font(HanlinTypography.subheadline.weight(.semibold))
                        Text(String(localized: "Back", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale))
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

                Text(String(format: String(localized: "All Models (%lld)", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale), resultCount))
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 6)

            HanlinSearchField(
                text: $searchText,
                prompt: String(localized: "Search models", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale),
                accessibilityIdentifier: "hanlin-model-picker-search",
                tint: accentColor
            )
            .padding(.horizontal, HanlinControlMetrics.pageInset)
            .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.title)
                                .font(HanlinTypography.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.top, 2)

                            ForEach(group.indices, id: \.self) { index in
                                row(index, false)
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

}

@MainActor
public struct HanlinModelPickerRow<Icon: View, Badges: View>: View {
    private let title: String
    private let isSelected: Bool
    private let compact: Bool
    private let isEnabled: Bool
    private let explicitAccentColor: Color?
    @Environment(\.locale) private var locale
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    private var accentColor: Color {
        appearance.resolvedComposerControlAccent(explicit:explicitAccentColor,hostAccent:hostSurface.accent)
    }
    private let accessibilityHint: String
    private let accessibilityID: String
    private let onSelect: () -> Void
    private let icon: Icon
    private let badges: Badges

    public init(title: String, isSelected: Bool, compact: Bool, isEnabled: Bool = true,
                accentColor: Color? = nil, accessibilityHint: String = "",
                accessibilityID: String, onSelect: @escaping () -> Void,
                @ViewBuilder icon: () -> Icon, @ViewBuilder badges: () -> Badges) {
        self.title = title
        self.isSelected = isSelected
        self.compact = compact
        self.isEnabled = isEnabled
        self.explicitAccentColor = accentColor
        self.accessibilityHint = accessibilityHint
        self.accessibilityID = accessibilityID
        self.onSelect = onSelect
        self.icon = icon()
        self.badges = badges()
    }

    public var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                icon
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(HanlinTypography.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? accentColor : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    badges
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
        .disabled(!isEnabled)
        .accessibilityHint(accessibilityHint)
        .accessibilityIdentifier(accessibilityID)
    }
}

public struct HanlinModelBadgePill: View {
    private let text: String
    private let color: Color
    public init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }
    public var body: some View {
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
public struct HanlinModelBadgeRows: Layout {
    public init() {}
    private let spacing: CGFloat = 4

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(width: proposal.width ?? .infinity, subviews: subviews, origin: nil)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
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

/// The original composer model capsule, available independently of picker presentation.
@MainActor
public struct HanlinModelCapsuleLabel<Icon: View>: View {
    private let modelTitle: String?
    private let modelsEmpty: Bool
    private let temporaryRecord: Bool
    private let isOpen: Bool
    private let explicitAccent: Color?
    @Environment(\.locale) private var locale
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var hostSurface
    private var accent: Color {
        appearance.resolvedComposerControlAccent(explicit:explicitAccent,hostAccent:hostSurface.accent,
            fallback:temporaryRecord ? .primary : .hanlinHLBluefont)
    }
    private let icon: Icon

    public init(modelTitle: String?, modelsEmpty: Bool, temporaryRecord: Bool,
                isOpen: Bool, accent: Color? = nil, @ViewBuilder icon: () -> Icon) {
        self.modelTitle = modelTitle
        self.modelsEmpty = modelsEmpty
        self.temporaryRecord = temporaryRecord
        self.isOpen = isOpen
        self.explicitAccent = accent
        self.icon = icon()
    }

    public var body: some View {
        HStack(spacing: 5) {
            if let modelTitle {
                icon
                    .fixedSize(horizontal: true, vertical: true)
                Text(modelTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
            } else {
                Image(systemName: "cpu")
                    .font(HanlinTypography.fixed(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(modelsEmpty
                     ? String(localized: "Loading models…", table: "ToolIdentity", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale)
                     : String(localized: "Choose model", table: "ToolIdentity", bundle: HanlinLocalization.modelPickerBundle(for: locale), locale: locale))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(minHeight: HanlinMorphStyle.inputControlHitSize)
        .contentShape(Rectangle())
    }
}
#endif
