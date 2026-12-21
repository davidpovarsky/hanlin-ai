import HanlinLocalization
import SwiftUI
import HanlinPresentationKit
import HanlinRichUI

/// A native, live catalogue of the exact tokens used by the app and chat SDK.
/// Sample controls own local state and never call tools or modify preferences.
public struct HanlinComponentCatalogView: View {
    @State private var query = ""
    @State private var isEnabled = true
    @State private var selected = 0
    @State private var amount = 0.5
    @State private var actionCount = 0
    @State private var previewPreset = ChatMotionPreset.relaxed
    @State private var previewExpanded = true
    @State private var sampleIconSymbol = "sparkles"
    @State private var sampleIconColor = HanlinBadgePalette.oceanBlue.swatchColor
    @State private var sampleIconTitle = "Hanlin Design System"
    @State private var showsSampleIconPicker = false
    @State private var selectedSampleTag = "API"
    #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
    @State private var catalogs: [ComponentCatalogDescriptor] = []
    @State private var catalogLoadError: String?
    #endif
    @Environment(\.locale) private var locale

    private let onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?

    /// Preserves the original read-only gallery initializer.
    public init() { onUseComponent = nil }

    /// Sends the selected original OpenUI definition and its authenticated
    /// provenance only after an explicit user action. The host decides how to
    /// use that design reference; the gallery never starts authoring.
    public init(onUseComponent: (@MainActor (OpenUIComponentMetadata, HanlinComponentDefinition) -> Void)?) {
        self.onUseComponent = onUseComponent
    }

    public var body: some View {
        List {
            Section(hanlin: "Inline search") {
                #if canImport(UIKit)
                HanlinSearchField(text: $query, prompt: String(localized: "Search", bundle: HanlinLocalization.bundle),
                    accessibilityIdentifier: "hanlin-catalog-search")
                #else
                TextField(hanlin: "Search", text: $query)
                #endif
            }
            if matches(["Hanlin Ocean Blue", "Design System", "Palettes", "Lively Icon Badges", "Hero Header", "Icon Picker", "Tag Chips", "Empty State", "Environment"]) {
                Section(header: Text("Hanlin Ocean Blue · Design System")) {
                    HanlinSettingsHeroHeader(
                        title: "Hanlin Ocean Blue",
                        subtitle: "Unified squircle badges, hero headers, icon picker, tag chips, and iPad-readable inset grouped forms.",
                        symbol: sampleIconSymbol,
                        palette: .oceanBlue,
                        badgeSize: 52
                    )

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
                        ForEach(HanlinBadgePalette.allCases) { palette in
                            VStack(spacing: 4) {
                                HanlinLivelyIconBadge(symbol: "sparkles", palette: palette, size: 36)
                                Text(palette.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                    .padding(.vertical, 6)

                    Button {
                        showsSampleIconPicker = true
                    } label: {
                        HStack(spacing: 12) {
                            HanlinLivelyIconBadge(symbol: sampleIconSymbol, tintColor: sampleIconColor, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unified Icon & Color Picker")
                                    .foregroundStyle(.primary)
                                Text(sampleIconSymbol)
                                    .font(HanlinTypography.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    HanlinSettingsRowLabel(
                        title: "Unified Settings Row",
                        subtitle: "30pt lively badge with primary and secondary copy",
                        symbol: "slider.horizontal.3",
                        palette: .cobalt
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["API", "MCP", "Python", "Keychain", "Ocean Blue"], id: \.self) { tag in
                                Button {
                                    selectedSampleTag = tag
                                } label: {
                                    HanlinTagChip(
                                        tag,
                                        symbol: tag == "Keychain" ? "lock.fill" : "tag.fill",
                                        tint: tag == "Keychain" ? HanlinBadgePalette.amber.accentColor : HanlinBadgePalette.oceanBlue.accentColor,
                                        isSelected: selectedSampleTag == tag
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    HanlinEmptyStateView(
                        title: "Lively Empty State",
                        description: "Consistent ContentUnavailableView powered by HanlinLivelyIconBadge.",
                        symbol: "shippingbox.fill",
                        palette: .teal
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            }
            if matches(["Typography", "Large title", "Title", "Section heading", "Subsection heading", "Headline", "Body · עברית · English · 中文", "Secondary text", "Callout", "Supporting text", "Caption", "Metadata"]) {
                Section(hanlin: "Typography") {
                    Text("Large title", bundle: HanlinLocalization.bundle).font(HanlinTypography.largeTitle)
                    Text("Title", bundle: HanlinLocalization.bundle).font(HanlinTypography.title)
                    Text("Section heading", bundle: HanlinLocalization.bundle).font(HanlinTypography.title2)
                    Text("Subsection heading", bundle: HanlinLocalization.bundle).font(HanlinTypography.title3)
                    Text("Headline", bundle: HanlinLocalization.bundle).font(HanlinTypography.headline)
                    Text("Body · עברית · English · 中文", bundle: HanlinLocalization.bundle).font(HanlinTypography.body)
                    Text("Secondary text", bundle: HanlinLocalization.bundle).font(HanlinTypography.subheadline)
                    Text("Callout", bundle: HanlinLocalization.bundle).font(HanlinTypography.callout)
                    Text("Supporting text", bundle: HanlinLocalization.bundle).font(HanlinTypography.footnote)
                    Text("Caption", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption)
                    Text("Metadata", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption2)
                }
            }
            if matches(["System controls", "Enabled", "Selection", "First", "Second", "Value", "Action", "Menu"]) {
                Section(hanlin: "System controls") {
                    Toggle(hanlin: "Enabled", isOn: $isEnabled)
                    Picker(hanlin: "Selection", selection: $selected) {
                        Text("First", bundle: HanlinLocalization.bundle).tag(0)
                        Text("Second", bundle: HanlinLocalization.bundle).tag(1)
                    }
                    Slider(value: $amount) { Text("Value", bundle: HanlinLocalization.bundle) }
                    Button(hanlin: "Action", systemImage: "checkmark") { actionCount += 1 }
                        .disabled(!isEnabled)
                        .accessibilityIdentifier("hanlin-catalog-action")
                    Menu(hanlin: "Menu", systemImage: "ellipsis") {
                        Button(hanlin: "First action", systemImage: "star") { select(0) }
                        Button(hanlin: "Second action", systemImage: "square.and.arrow.up") { select(1) }
                    }
                    .disabled(!isEnabled)
                    LabeledContent(hanlin: "Action", value: actionCount.formatted())
                        .accessibilityIdentifier("hanlin-catalog-action-count")
                }
            }
            if matches(["Chat animations", "Smooth and relaxed", "Height reveal", "Gentle squeeze", "Quiet fade", "No animations"]) {
                Section(hanlin: "Chat animations") {
                    Picker(hanlin: "Selection", selection: $previewPreset) {
                        Text("Smooth and relaxed", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.relaxed)
                        Text("Height reveal", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.heightReveal)
                        Text("Gentle squeeze", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.gentleSqueeze)
                        Text("Quiet fade", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.quietFade)
                        Text("No animations", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.none)
                    }
                    .accessibilityIdentifier("hanlin-catalog-motion-preset")
                    DisclosureGroup(isExpanded: $previewExpanded) {
                        Text("Body · עברית · English · 中文", bundle: HanlinLocalization.bundle)
                    } label: {
                        HanlinActivityTitle(String(localized: "Chat animations", bundle: HanlinLocalization.bundle),
                            font: HanlinTypography.body, isActive: isEnabled)
                    }
                    .disclosureGroupStyle(HanlinMotionDisclosureStyle())
                    .hanlinChatMotion(previewPreset)
                    .accessibilityIdentifier("hanlin-catalog-motion-preview")
                }
            }
            if matches(["Appearance", "Accent", "Primary text", "Secondary text", "Minimum touch target", "Page inset"]) {
                Section(hanlin: "Appearance") {
                    Label(hanlin: "Accent", systemImage: "circle.fill").foregroundStyle(.tint)
                    Label(hanlin: "Primary text", systemImage: "textformat").foregroundStyle(.primary)
                    Label(hanlin: "Secondary text", systemImage: "textformat").foregroundStyle(.secondary)
                    LabeledContent(hanlin: "Minimum touch target", value: "\(Int(HanlinControlMetrics.minimumHitTarget)) pt")
                    LabeledContent(hanlin: "Page inset", value: "\(Int(HanlinControlMetrics.pageInset)) pt")
                }
            }
            #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
            HanlinComponentPreviewCatalogSection(query: query, onUseComponent: onUseComponent,
                                                 catalogs: catalogs, loadError: catalogLoadError)
            #endif
        }
        .font(HanlinTypography.body)
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(Text("Interface catalogue", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-component-catalogue")
        .sheet(isPresented: $showsSampleIconPicker) {
            HanlinUnifiedIconPickerSheet(
                title: "Unified Icon Picker",
                selectedSymbol: $sampleIconSymbol,
                selectedColor: $sampleIconColor,
                showsColorPicker: true,
                editableTitle: $sampleIconTitle
            )
        }
        #if canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
        .task {
            // The List is mounted even before its lazy preview section has rows.
            // Loading on an empty section cannot start that section's lifecycle.
            guard catalogs.isEmpty, catalogLoadError == nil else { return }
            do { catalogs = [try OpenUICatalogs.original(), try OpenUICatalogs.torah()] }
            catch { catalogLoadError = error.localizedDescription }
        }
        #endif
    }

    private func matches(_ keys: [String]) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || keys.contains { key in
            key.localizedStandardContains(term) || String(localized: String.LocalizationValue(key),
                bundle: HanlinLocalization.bundle, locale: locale).localizedStandardContains(term)
        }
    }

    private func select(_ value: Int) {
        selected = value
        actionCount += 1
    }
}
